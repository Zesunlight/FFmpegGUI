import Foundation

/// ffprobe -print_format json -show_format -show_streams 的输出模型
public struct FFProbeOutput: Decodable {
    public struct Stream: Decodable {
        public let index: Int
        public let codec_type: String?
        public let codec_name: String?
        public let width: Int?
        public let height: Int?
        public let avg_frame_rate: String?
        public let r_frame_rate: String?
        public let sample_rate: String?
        public let channels: Int?
        public let bit_rate: String?
        public let duration: String?
        public let pix_fmt: String?
    }
    public struct Format: Decodable {
        public let duration: String?
        public let bit_rate: String?
        public let format_name: String?
        public let size: String?
    }
    public let streams: [Stream]
    public let format: Format?
}

/// 解析后的媒体信息（值类型，跨线程安全）
public struct MediaInfo: Equatable, Sendable {
    public let url: URL
    public let duration: Double
    public let hasVideo: Bool
    public let hasAudio: Bool
    public let videoCodec: String?
    public let audioCodec: String?
    public let width: Int?
    public let height: Int?
    public let fps: Double?
    public let sampleRate: Int?
    public let audioChannels: Int?
    public let container: String?
    public let fileSize: Int64?
    public let overallBitrate: Int?

    public var isAudioOnly: Bool { hasAudio && !hasVideo }
    public var fileName: String { url.lastPathComponent }
    public var fileExtension: String { url.pathExtension.lowercased() }

    public var resolutionText: String? {
        guard let w = width, let h = height else { return nil }
        return "\(w)×\(h)"
    }

    public var durationText: String { Self.formatTime(duration) }

    public var summaryText: String {
        var parts: [String] = [durationText]
        if let r = resolutionText { parts.append(r) }
        if let f = fps, f > 0 { parts.append(String(format: "%.2ffps", f)) }
        if let vc = videoCodec { parts.append(vc) }
        if let ac = audioCodec { parts.append(ac) }
        if let s = fileSize { parts.append(ByteCountFormatter.string(fromByteCount: s, countStyle: .file)) }
        return parts.joined(separator: " · ")
    }

    public static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "--:--" }
        let total = Int(seconds.rounded(.down))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        let tenth = Int((seconds - Double(total)) * 10)
        if h > 0 { return String(format: "%d:%02d:%02d.%d", h, m, s, tenth) }
        return String(format: "%02d:%02d.%d", m, s, tenth)
    }

    public static func parseRate(_ rate: String?) -> Double? {
        guard let rate else { return nil }
        let comps = rate.split(separator: "/")
        if comps.count == 2, let num = Double(comps[0]), let den = Double(comps[1]), den > 0, num > 0 {
            return num / den
        }
        if let v = Double(rate), v > 0 { return v }
        return nil
    }

    public init(url: URL, probe: FFProbeOutput) {
        self.url = url
        let video = probe.streams.first { $0.codec_type == "video" && ($0.codec_name != "mjpeg" || probe.streams.filter { $0.codec_type == "video" }.count == 1) }
        let audio = probe.streams.first { $0.codec_type == "audio" }
        // 排除封面图（attached_pic 常见 mjpeg/png 单帧流）：优先取非 mjpeg/png 视频流
        let realVideo = probe.streams.first { $0.codec_type == "video" && $0.codec_name != "mjpeg" && $0.codec_name != "png" } ?? video
        self.hasVideo = realVideo != nil
        self.hasAudio = audio != nil
        self.videoCodec = realVideo?.codec_name
        self.audioCodec = audio?.codec_name
        self.width = realVideo?.width
        self.height = realVideo?.height
        self.fps = Self.parseRate(realVideo?.avg_frame_rate) ?? Self.parseRate(realVideo?.r_frame_rate)
        self.sampleRate = audio?.sample_rate.flatMap { Int($0) }
        self.audioChannels = audio?.channels
        self.container = probe.format?.format_name
        self.fileSize = probe.format?.size.flatMap { Int64($0) }
        self.overallBitrate = probe.format?.bit_rate.flatMap { Int($0) }
        let formatDur = probe.format?.duration.flatMap { Double($0) }
        let streamDur = probe.streams.compactMap { $0.duration.flatMap { Double($0) } }.max()
        self.duration = formatDur ?? streamDur ?? 0
    }

    /// 测试与预览用的手工构造
    public init(url: URL, duration: Double, hasVideo: Bool, hasAudio: Bool,
                videoCodec: String? = nil, audioCodec: String? = nil,
                width: Int? = nil, height: Int? = nil, fps: Double? = nil,
                sampleRate: Int? = nil, audioChannels: Int? = nil,
                container: String? = nil, fileSize: Int64? = nil, overallBitrate: Int? = nil) {
        self.url = url
        self.duration = duration
        self.hasVideo = hasVideo
        self.hasAudio = hasAudio
        self.videoCodec = videoCodec
        self.audioCodec = audioCodec
        self.width = width
        self.height = height
        self.fps = fps
        self.sampleRate = sampleRate
        self.audioChannels = audioChannels
        self.container = container
        self.fileSize = fileSize
        self.overallBitrate = overallBitrate
    }
}