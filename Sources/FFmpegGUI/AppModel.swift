import SwiftUI
import Combine
import FFmpegKit

struct MediaItem: Identifiable {
    let id = UUID()
    let info: MediaInfo
}

@MainActor
final class AppModel: ObservableObject {
    // 工具链
    @Published var tools: FFmpegTools?
    @Published var ffmpegVersion: String?
    @Published var locateError: String?
    @Published var capabilities = FFmpegCapabilities(filters: [])

    // 媒体池与选择
    @Published var media: [MediaItem] = []
    @Published var importingCount = 0
    @Published var importErrors: [String] = []
    @Published var primaryID: UUID?
    @Published var secondaryID: UUID?
    @Published var concatIDs: [UUID] = []

    // 操作与参数
    @Published var selectedKind: OperationKind = .convert {
        didSet { if oldValue != selectedKind { onKindChanged() } }
    }
    @Published var params = OperationParams()

    // 任务
    @Published var queue: JobQueue?
    @Published var showQueue = false
    @Published var lastRunError: String?

    init() {
        params.textWatermark.fontPath = SystemFonts.defaultChineseFont()
        Task { await locateTools() }
    }

    // MARK: 工具链

    func locateTools() async {
        let custom = UserDefaults.standard.string(forKey: "ffmpegPath")
        let result = await Task.detached(priority: .userInitiated) { () -> (FFmpegTools?, String?, FFmpegCapabilities) in
            let t = FFmpegLocator.locate(customFFmpegPath: custom)
            let caps = t.map { FFmpegCapabilities.detect(tools: $0) } ?? FFmpegCapabilities(filters: [])
            return (t, t.flatMap { FFmpegLocator.versionString($0) }, caps)
        }.value
        tools = result.0
        ffmpegVersion = result.1
        capabilities = result.2
        if let t = result.0 {
            locateError = nil
            if let queue { queue.updateTools(t) } else { queue = JobQueue(tools: t) }
        } else {
            locateError = "未找到 ffmpeg / ffprobe。请安装（brew install ffmpeg）或在设置中手动指定路径。"
        }
    }

    var outputDirectory: URL? {
        guard let path = UserDefaults.standard.string(forKey: "outputDir"), !path.isEmpty else { return nil }
        return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }

    // MARK: 导入

    func importFiles(_ urls: [URL]) {
        guard let tools else {
            importErrors = ["未找到 ffmpeg，无法读取媒体信息"]
            return
        }
        let ffprobe = tools.ffprobe
        importingCount += urls.count
        Task {
            var newItems: [MediaItem] = []
            var errors: [String] = []
            for url in urls {
                let info = await Task.detached(priority: .userInitiated) {
                    try? FFprobeService.probe(url: url, ffprobe: ffprobe)
                }.value
                importingCount -= 1
                if let info {
                    newItems.append(MediaItem(info: info))
                } else {
                    errors.append(url.lastPathComponent)
                }
            }
            media.append(contentsOf: newItems)
            if !errors.isEmpty {
                importErrors.append(contentsOf: errors.map { "无法识别：\($0)" })
            }
            autoSelect(newItems)
        }
    }

    private func autoSelect(_ newItems: [MediaItem]) {
        let videos = newItems.filter { $0.info.hasVideo }
        let audios = newItems.filter { $0.info.isAudioOnly }
        concatIDs.append(contentsOf: videos.map(\.id))

        // 同时拖入视频 + 音频 → 自动进入「视频配乐」
        if let v = videos.first, let a = audios.first {
            primaryID = v.id
            secondaryID = a.id
            selectedKind = .mixAudio
            params.mixAudio.audioEnd = a.info.duration
        } else {
            if primary == nil { primaryID = (videos.first ?? newItems.first)?.id }
            if secondary == nil { secondaryID = audios.first?.id }
        }
        syncTimeDefaults()
    }

    private func onKindChanged() {
        if selectedKind == .mixAudio || (selectedKind == .audioTrack && params.audioTrack.action == .replace) {
            if primary?.info.hasVideo != true {
                primaryID = media.first { $0.info.hasVideo }?.id
            }
            if secondary?.info.hasAudio != true || secondary?.info.hasVideo == true {
                secondaryID = media.first { $0.info.isAudioOnly }?.id
            }
        }
        if selectedKind == .concat && concatIDs.isEmpty {
            concatIDs = media.filter { $0.info.hasVideo }.map(\.id)
        }
        syncTimeDefaults()
    }

    func syncTimeDefaults() {
        if let v = primary?.info, v.duration > 0 {
            if params.trim.end <= 0 || params.trim.end > v.duration { params.trim.end = v.duration }
            params.trim.start = min(max(0, params.trim.start), max(0, v.duration - 0.1))
            if params.gif.end <= 0 || params.gif.end > v.duration { params.gif.end = min(3, v.duration) }
            params.gif.start = min(max(0, params.gif.start), max(0, params.gif.end - 0.1))
            params.mixAudio.offset = min(max(0, params.mixAudio.offset), max(0, v.duration - 0.1))
        }
        if let a = secondary?.info, a.duration > 0 {
            if params.mixAudio.audioEnd <= 0 || params.mixAudio.audioEnd > a.duration {
                params.mixAudio.audioEnd = a.duration
            }
            params.mixAudio.audioStart = min(max(0, params.mixAudio.audioStart), max(0, params.mixAudio.audioEnd - 0.1))
        }
    }

    // MARK: 选择

    var primary: MediaItem? { media.first { $0.id == primaryID } }
    var secondary: MediaItem? { media.first { $0.id == secondaryID } }
    var concatItems: [MediaItem] { concatIDs.compactMap { id in media.first { $0.id == id } } }

    func handleCardTap(_ item: MediaItem) {
        switch selectedKind {
        case .mixAudio:
            if item.info.hasVideo { primaryID = item.id } else { secondaryID = item.id }
        case .audioTrack where params.audioTrack.action == .replace:
            if item.info.hasVideo { primaryID = item.id } else { secondaryID = item.id }
        case .concat:
            if item.info.hasVideo {
                if let idx = concatIDs.firstIndex(of: item.id) { concatIDs.remove(at: idx) }
                else { concatIDs.append(item.id) }
            }
        default:
            primaryID = item.id
        }
        syncTimeDefaults()
    }

    func removeMedia(_ item: MediaItem) {
        media.removeAll { $0.id == item.id }
        concatIDs.removeAll { $0 == item.id }
        if primaryID == item.id { primaryID = media.first?.id }
        if secondaryID == item.id { secondaryID = media.first { $0.info.isAudioOnly }?.id }
        syncTimeDefaults()
    }

    func moveConcatItem(_ id: UUID, offset: Int) {
        guard let idx = concatIDs.firstIndex(of: id) else { return }
        let target = idx + offset
        guard target >= 0 && target < concatIDs.count else { return }
        concatIDs.swapAt(idx, target)
    }

    // MARK: 命令与执行

    var builderInputs: [MediaInfo] {
        switch selectedKind {
        case .concat:
            return concatItems.map(\.info)
        case .mixAudio:
            guard let v = primary?.info, let a = secondary?.info else { return [] }
            return [v, a]
        case .audioTrack where params.audioTrack.action == .replace:
            guard let v = primary?.info else { return [] }
            if let a = secondary?.info { return [v, a] }
            return [v]
        default:
            guard let p = primary?.info else { return [] }
            return [p]
        }
    }

    var outputExtension: String {
        let inputExt = primary?.info.fileExtension ?? concatItems.first?.info.fileExtension ?? "mp4"
        switch selectedKind {
        case .convert: return params.convert.container.rawValue
        case .extractAudio: return params.extractAudio.format.fileExtension
        case .gif: return "gif"
        case .compress: return "mp4"
        case .concat:
            return ["mkv", "webm"].contains(inputExt) ? inputExt : "mp4"
        case .subtitles where params.subtitles.mode == .soft:
            return ["mp4", "mov", "mkv", "m4v"].contains(inputExt) ? inputExt : "mkv"
        case .mixAudio, .audioTrack:
            return ["mp4", "mov", "mkv", "m4v"].contains(inputExt) ? inputExt : "mp4"
        default:
            return inputExt.isEmpty ? "mp4" : inputExt
        }
    }

    var suggestedOutput: URL? {
        guard let input = primary?.info ?? concatItems.first?.info else { return nil }
        return OutputPath.suggest(input: input.url,
                                  suffix: selectedKind.outputSuffix,
                                  ext: outputExtension,
                                  directory: outputDirectory)
    }

    func makePlan() -> (plan: PlannedCommand?, error: String?) {
        guard tools != nil else { return (nil, locateError ?? "未找到 ffmpeg") }
        if selectedKind == .textWatermark && !capabilities.hasDrawtext {
            return (nil, "当前 ffmpeg 为精简构建，缺少 drawtext 滤镜（libfreetype）。可执行 brew reinstall ffmpeg 安装完整版，或在设置中指定完整版路径。")
        }
        if selectedKind == .subtitles && params.subtitles.mode == .hard && !capabilities.hasSubtitles {
            return (nil, "当前 ffmpeg 为精简构建，缺少 subtitles 滤镜（libass），无法烧录硬字幕；软字幕不受影响。可执行 brew reinstall ffmpeg 安装完整版。")
        }
        guard let output = suggestedOutput else { return (nil, "请先导入媒体文件") }
        do {
            let plan = try CommandBuilder.build(kind: selectedKind, params: params,
                                                inputs: builderInputs, output: output)
            return (plan, nil)
        } catch {
            return (nil, error.localizedDescription)
        }
    }

    func run() {
        guard let queue else { return }
        let result = makePlan()
        guard let plan = result.plan else {
            lastRunError = result.error
            return
        }
        let name = primary?.info.fileName ?? "多文件"
        _ = queue.enqueue(title: "\(selectedKind.title) · \(name)", plan: plan)
        lastRunError = nil
    }
}