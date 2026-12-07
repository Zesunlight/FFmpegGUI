import Foundation

public struct FFmpegTools: Equatable, Sendable {
    public let ffmpeg: URL
    public let ffprobe: URL
    public init(ffmpeg: URL, ffprobe: URL) {
        self.ffmpeg = ffmpeg
        self.ffprobe = ffprobe
    }
}

/// 探测本机 ffmpeg / ffprobe 可执行文件。
public enum FFmpegLocator {
    public static let candidateDirs = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/opt/local/bin",
        "/usr/bin",
    ]

    /// - Parameter customFFmpegPath: 用户在设置中手动指定的 ffmpeg 路径（可为空）
    public static func locate(customFFmpegPath: String? = nil) -> FFmpegTools? {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let custom = customFFmpegPath, !custom.isEmpty {
            candidates.append(URL(fileURLWithPath: (custom as NSString).expandingTildeInPath))
        }
        for dir in candidateDirs {
            candidates.append(URL(fileURLWithPath: dir).appendingPathComponent("ffmpeg"))
        }
        for ffmpeg in candidates {
            guard fm.isExecutableFile(atPath: ffmpeg.path) else { continue }
            let ffprobe = ffmpeg.deletingLastPathComponent().appendingPathComponent("ffprobe")
            guard fm.isExecutableFile(atPath: ffprobe.path) else { continue }
            // 验证可运行
            if (try? ProcessHelper.run(executable: ffmpeg, arguments: ["-version"], timeout: 10))?.status == 0 {
                return FFmpegTools(ffmpeg: ffmpeg, ffprobe: ffprobe)
            }
        }
        return nil
    }

    public static func versionString(_ tools: FFmpegTools) -> String? {
        guard let result = try? ProcessHelper.run(executable: tools.ffmpeg, arguments: ["-version"], timeout: 10),
              result.status == 0 else { return nil }
        return result.stdoutText.split(separator: "\n").first.map(String.init)
    }
}