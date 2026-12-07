import SwiftUI
import AVKit
import CryptoKit
import FFmpegKit

/// 预览播放控制：AVFoundation 可直接播放则原样播放；
/// 否则用 ffmpeg 生成临时 H.264/AAC 代理（缓存于 Caches，不影响输出质量）。
@MainActor
final class PreviewController: ObservableObject {
    enum State: Equatable {
        case empty, loading, generating, ready, failed(String)
    }

    @Published var state: State = .empty
    @Published var player: AVPlayer?
    @Published var proxyNote: String?
    @Published var isPlaying = false

    private var currentURL: URL?
    private var loadTask: Task<Void, Never>?
    private var boundaryObserver: Any?

    func load(_ info: MediaInfo?, tools: FFmpegTools?) {
        loadTask?.cancel()
        removeBoundary()
        guard let info else {
            currentURL = nil
            player?.pause()
            player = nil
            state = .empty
            proxyNote = nil
            isPlaying = false
            return
        }
        if currentURL == info.url, player != nil { return }
        currentURL = info.url
        player?.pause()
        player = nil
        isPlaying = false
        proxyNote = nil
        state = .loading
        let url = info.url
        let audioOnly = info.isAudioOnly
        loadTask = Task {
            let asset = AVURLAsset(url: url)
            let playable = (try? await asset.load(.isPlayable)) ?? false
            if Task.isCancelled { return }
            if playable {
                player = AVPlayer(url: url)
                state = .ready
                return
            }
            guard let tools else {
                state = .failed("该格式暂不支持预览")
                return
            }
            state = .generating
            let proxy = await Self.generateProxy(for: url, audioOnly: audioOnly, tools: tools)
            if Task.isCancelled { return }
            if let proxy {
                player = AVPlayer(url: proxy)
                state = .ready
                proxyNote = "原格式不受系统预览支持，已生成临时预览代理（不影响输出质量）"
            } else {
                state = .failed("无法生成预览代理")
            }
        }
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        player.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func togglePlay() {
        guard let player else { return }
        if isPlaying { player.pause(); isPlaying = false }
        else { player.play(); isPlaying = true }
    }

    /// 试听 [start, end) 区间，到 end 自动暂停
    func playRange(start: Double, end: Double) {
        guard let player else { return }
        removeBoundary()
        seek(to: start)
        let endTime = NSValue(time: CMTime(seconds: end, preferredTimescale: 600))
        boundaryObserver = player.addBoundaryTimeObserver(forTimes: [endTime], queue: .main) { [weak self] in
            self?.player?.pause()
            self?.isPlaying = false
        }
        player.play()
        isPlaying = true
    }

    private func removeBoundary() {
        if let observer = boundaryObserver, let player {
            player.removeTimeObserver(observer)
        }
        boundaryObserver = nil
    }

    static func generateProxy(for url: URL, audioOnly: Bool, tools: FFmpegTools) async -> URL? {
        let fm = FileManager.default
        let cacheDir = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FFmpegGUI/proxies", isDirectory: true)
        try? fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let hash = SHA256.hash(data: Data(url.path.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        let dest = cacheDir.appendingPathComponent(hash + (audioOnly ? ".m4a" : ".mp4"))
        if fm.fileExists(atPath: dest.path) { return dest }
        let ffmpeg = tools.ffmpeg
        return await Task.detached(priority: .userInitiated) {
            var args = ["-hide_banner", "-loglevel", "error", "-y", "-i", url.path]
            if audioOnly {
                args += ["-vn", "-c:a", "aac", "-b:a", "160k"]
            } else {
                args += ["-vf", "scale=-2:'min(720,ih)'",
                         "-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-pix_fmt", "yuv420p",
                         "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart"]
            }
            args += [dest.path]
            let result = try? ProcessHelper.run(executable: ffmpeg, arguments: args, timeout: 600)
            return result?.status == 0 ? dest : nil
        }.value
    }
}

/// AVPlayerView 包装
struct PlayerView: NSViewRepresentable {
    let player: AVPlayer?

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.showsFullScreenToggleButton = true
        view.player = player
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}