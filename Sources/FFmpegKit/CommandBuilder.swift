import Foundation

// MARK: - 命令计划

/// 一次任务可能包含多个 ffmpeg 步骤（如 GIF 两遍法）。
/// 参数中的 "{TOKEN}" 会在执行时替换为临时文件路径。
public struct PlannedCommand: Sendable {
    public enum TempSpec: Sendable {
        case concatList([URL])   // 生成 concat demuxer 列表文件
        case scratch(ext: String) // 由某个步骤生成的中间文件（如调色板）
    }

    public let steps: [[String]]
    public let tempSpecs: [String: TempSpec]
    public let stepWeights: [Double]
    public let estimatedDuration: Double
    public let outputURL: URL

    public init(steps: [[String]], tempSpecs: [String: TempSpec] = [:],
                stepWeights: [Double]? = nil, estimatedDuration: Double, outputURL: URL) {
        self.steps = steps
        self.tempSpecs = tempSpecs
        self.stepWeights = stepWeights ?? Array(repeating: 1.0, count: steps.count)
        self.estimatedDuration = estimatedDuration
        self.outputURL = outputURL
    }

    /// 终端可直接粘贴执行的展示形式（含 shell 引号）
    public var displayString: String {
        steps.map { args in
            "ffmpeg " + args.map { Self.shellQuote($0) }.joined(separator: " ")
        }.joined(separator: " \\\n&& ")
    }

    public static func shellQuote(_ arg: String) -> String {
        if arg.isEmpty { return "''" }
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-./:=@%+,"))
        if arg.unicodeScalars.allSatisfy({ safe.contains($0) }) { return arg }
        return "'" + arg.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

public struct CommandError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

// MARK: - 构建器

/// 纯函数：操作参数 + 输入媒体信息 → ffmpeg 参数数组。
/// 不拼接 shell 字符串，所有参数以数组传递，天然支持空格与特殊字符文件名。
public enum CommandBuilder {

    static let globalPrefix = ["-hide_banner", "-nostats", "-loglevel", "info", "-progress", "pipe:1", "-y"]

    public static func build(kind: OperationKind, params: OperationParams,
                             inputs: [MediaInfo], output: URL) throws -> PlannedCommand {
        switch kind {
        case .convert: return try buildConvert(params.convert, input: try single(inputs), output: output)
        case .compress: return try buildCompress(params.compress, input: try single(inputs), output: output)
        case .trim: return try buildTrim(params.trim, input: try single(inputs), output: output)
        case .concat: return try buildConcat(params.concat, inputs: inputs, output: output)
        case .extractAudio: return try buildExtractAudio(params.extractAudio, input: try single(inputs), output: output)
        case .speed: return try buildSpeed(params.speed, input: try single(inputs), output: output)
        case .imageWatermark: return try buildImageWatermark(params.imageWatermark, input: try single(inputs), output: output)
        case .textWatermark: return try buildTextWatermark(params.textWatermark, input: try single(inputs), output: output)
        case .subtitles: return try buildSubtitles(params.subtitles, input: try single(inputs), output: output)
        case .adjust: return try buildAdjust(params.adjust, input: try single(inputs), output: output)
        case .gif: return try buildGif(params.gif, input: try single(inputs), output: output)
        case .audioTrack: return try buildAudioTrack(params.audioTrack, inputs: inputs, output: output)
        case .mixAudio: return try buildMixAudio(params.mixAudio, inputs: inputs, output: output)
        }
    }

    static func single(_ inputs: [MediaInfo]) throws -> MediaInfo {
        guard let first = inputs.first else { throw CommandError("请先导入媒体文件") }
        return first
    }

    static func requireVideo(_ info: MediaInfo) throws {
        guard info.hasVideo else { throw CommandError("「\(info.fileName)」不是视频文件") }
    }

    // MARK: 转格式

    static func buildConvert(_ p: ConvertParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        var args = globalPrefix + ["-i", input.url.path]
        let isAudioOnly = input.isAudioOnly

        if !isAudioOnly {
            switch p.videoEncoder {
            case .copy:
                args += ["-c:v", "copy"]
            case .x264:
                args += ["-c:v", "libx264", "-crf", String(Int(p.crf)), "-preset", p.preset.rawValue, "-pix_fmt", "yuv420p"]
            case .x265:
                args += ["-c:v", "libx265", "-crf", String(Int(p.crf)), "-preset", p.preset.rawValue, "-pix_fmt", "yuv420p"]
                if p.container == .mp4 || p.container == .mov { args += ["-tag:v", "hvc1"] }
            case .hw264:
                args += ["-c:v", "h264_videotoolbox", "-b:v", bitrateString(p.hwBitrateMbps)]
            case .hw265:
                args += ["-c:v", "hevc_videotoolbox", "-b:v", bitrateString(p.hwBitrateMbps)]
                if p.container == .mp4 || p.container == .mov { args += ["-tag:v", "hvc1"] }
            case .vp9:
                args += ["-c:v", "libvpx-vp9", "-crf", String(Int(p.crf)), "-b:v", "0"]
            }
            // 容器兼容校验
            if p.container == .webm && ![.vp9, .copy].contains(p.videoEncoder) {
                throw CommandError("WebM 容器请使用 VP9 编码或流复制")
            }
            if p.videoEncoder == .vp9 && ![.webm, .mkv].contains(p.container) {
                throw CommandError("VP9 编码请搭配 WebM 或 MKV 容器")
            }
        } else {
            args += ["-vn"]
        }

        if input.hasAudio {
            switch p.audioEncoder {
            case .copy: args += ["-c:a", "copy"]
            case .aac: args += ["-c:a", "aac", "-b:a", "\(p.audioBitrateKbps)k"]
            case .mp3: args += ["-c:a", "libmp3lame", "-b:a", "\(p.audioBitrateKbps)k"]
            case .opus:
                if [.mp4, .mov].contains(p.container) { throw CommandError("Opus 音频请搭配 WebM 或 MKV 容器") }
                args += ["-c:a", "libopus", "-b:a", "\(p.audioBitrateKbps)k"]
            case .none: args += ["-an"]
            }
        } else {
            args += ["-an"]
        }

        if [.mp4, .mov].contains(p.container) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: input.duration, outputURL: output)
    }

    static func bitrateString(_ mbps: Double) -> String {
        String(format: "%.1fM", mbps)
    }

    // MARK: 压缩

    static func buildCompress(_ p: CompressParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        try requireVideo(input)
        var args = globalPrefix + ["-i", input.url.path]
        if let maxH = p.scale.maxHeight {
            args += ["-vf", "scale=-2:'min(\(maxH),ih)'"]
        }
        switch p.encoder {
        case .x264:
            args += ["-c:v", "libx264", "-crf", String(Int(p.crf)), "-preset", p.preset.rawValue, "-pix_fmt", "yuv420p"]
        case .x265:
            args += ["-c:v", "libx265", "-crf", String(Int(p.crf)), "-preset", p.preset.rawValue, "-pix_fmt", "yuv420p", "-tag:v", "hvc1"]
        case .hw264:
            args += ["-c:v", "h264_videotoolbox", "-b:v", bitrateString(p.hwBitrateMbps)]
        case .hw265:
            args += ["-c:v", "hevc_videotoolbox", "-b:v", bitrateString(p.hwBitrateMbps), "-tag:v", "hvc1"]
        default:
            throw CommandError("压缩仅支持 H.264 / H.265 编码")
        }
        if input.hasAudio {
            args += ["-c:a", "aac", "-b:a", "\(p.audioBitrateKbps)k"]
        } else {
            args += ["-an"]
        }
        args += ["-movflags", "+faststart", output.path]
        return PlannedCommand(steps: [args], estimatedDuration: input.duration, outputURL: output)
    }

    // MARK: 裁剪

    static func buildTrim(_ p: TrimParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        let start = max(0, p.start)
        let end = p.end > 0 ? min(p.end, input.duration) : input.duration
        guard end > start + 0.01 else { throw CommandError("结束时间必须大于开始时间") }
        let dur = end - start
        var args = globalPrefix + ["-ss", timeString(start), "-i", input.url.path, "-t", timeString(dur)]
        if p.mode == .fast {
            args += ["-c", "copy", "-avoid_negative_ts", "make_zero"]
        } else {
            if input.hasVideo {
                args += ["-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt", "yuv420p"]
                if input.hasAudio { args += ["-c:a", "aac", "-b:a", "192k"] } else { args += ["-an"] }
            } else {
                // 纯音频精确裁剪：按输出扩展名选编码器
                args += ["-c:a", audioCodecForExtension(output.pathExtension)]
            }
        }
        if ["mp4", "mov", "m4a"].contains(output.pathExtension.lowercased()) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: dur, outputURL: output)
    }

    static func audioCodecForExtension(_ ext: String) -> String {
        switch ext.lowercased() {
        case "wav": return "pcm_s16le"
        case "flac": return "flac"
        case "mp3": return "libmp3lame"
        case "m4a", "aac", "mp4", "mov": return "aac"
        case "ogg", "opus": return "libopus"
        default: return "aac"
        }
    }

    // MARK: 拼接

    static func buildConcat(_ p: ConcatParams, inputs: [MediaInfo], output: URL) throws -> PlannedCommand {
        guard inputs.count >= 2 else { throw CommandError("拼接至少需要 2 个文件") }
        for info in inputs { try requireVideo(info) }
        let total = inputs.reduce(0) { $0 + $1.duration }

        let first = inputs[0]
        let compatible = inputs.allSatisfy { info in
            info.videoCodec == first.videoCodec
            && info.width == first.width && info.height == first.height
            && abs((info.fps ?? 0) - (first.fps ?? 0)) < 0.5
            && info.hasAudio == first.hasAudio
            && (!info.hasAudio || (info.audioCodec == first.audioCodec && info.sampleRate == first.sampleRate))
        }

        let useFast: Bool
        switch p.mode {
        case .auto: useFast = compatible
        case .fast:
            guard compatible else { throw CommandError("文件编码 / 分辨率 / 帧率不一致，无法流复制拼接，请改用「统一重编码」") }
            useFast = true
        case .reencode: useFast = false
        }

        if useFast {
            var args = globalPrefix + ["-f", "concat", "-safe", "0", "-i", "{LIST}", "-c", "copy"]
            if ["mp4", "mov"].contains(output.pathExtension.lowercased()) { args += ["-movflags", "+faststart"] }
            args += [output.path]
            return PlannedCommand(steps: [args],
                                  tempSpecs: ["LIST": .concatList(inputs.map(\.url))],
                                  estimatedDuration: total, outputURL: output)
        }

        // 统一重编码：以第一个文件的分辨率 / 帧率为基准
        let w = first.width ?? 1280, h = first.height ?? 720
        let fps = first.fps ?? 30
        var filter = ""
        var concatInputs = ""
        for (i, info) in inputs.enumerated() {
            filter += "[\(i):v]scale=\(w):\(h):force_original_aspect_ratio=decrease,pad=\(w):\(h):(ow-iw)/2:(oh-ih)/2,setsar=1,fps=\(formatNum(fps))[v\(i)];"
            if info.hasAudio {
                filter += "[\(i):a]aresample=48000[a\(i)];"
            } else {
                filter += "anullsrc=channel_layout=stereo:sample_rate=48000,atrim=duration=\(timeString(info.duration))[a\(i)];"
            }
            concatInputs += "[v\(i)][a\(i)]"
        }
        filter += "\(concatInputs)concat=n=\(inputs.count):v=1:a=1[vout][aout]"
        var args = globalPrefix
        for info in inputs { args += ["-i", info.url.path] }
        args += ["-filter_complex", filter, "-map", "[vout]", "-map", "[aout]",
                 "-c:v", "libx264", "-crf", "20", "-preset", "medium", "-pix_fmt", "yuv420p",
                 "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", output.path]
        return PlannedCommand(steps: [args], estimatedDuration: total, outputURL: output)
    }

    // MARK: 提取音频

    static func buildExtractAudio(_ p: ExtractAudioParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        guard input.hasAudio else { throw CommandError("「\(input.fileName)」没有音轨") }
        var args = globalPrefix + ["-i", input.url.path, "-vn", "-map", "0:a:0"]
        switch p.format {
        case .mp3: args += ["-c:a", "libmp3lame", "-b:a", "\(p.bitrateKbps)k"]
        case .m4a: args += ["-c:a", "aac", "-b:a", "\(p.bitrateKbps)k", "-movflags", "+faststart"]
        case .wav: args += ["-c:a", "pcm_s16le"]
        case .flac: args += ["-c:a", "flac"]
        }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: input.duration, outputURL: output)
    }

    // MARK: 变速

    static func buildSpeed(_ p: SpeedParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        let f = p.factor
        guard f >= 0.25 && f <= 4.0 && abs(f - 1.0) > 0.001 else {
            throw CommandError("变速倍率需在 0.25 – 4 之间且不等于 1")
        }
        var args = globalPrefix + ["-i", input.url.path]
        let keepAudio = input.hasAudio && !p.removeAudio
        if input.hasVideo {
            if keepAudio {
                let chain = atempoChain(f).joined(separator: ",")
                args += ["-filter_complex",
                         "[0:v]setpts=PTS/\(formatNum(f))[v];[0:a]\(chain)[a]",
                         "-map", "[v]", "-map", "[a]"]
            } else {
                args += ["-vf", "setpts=PTS/\(formatNum(f))", "-an"]
            }
            args += ["-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt", "yuv420p"]
            if keepAudio { args += ["-c:a", "aac", "-b:a", "192k"] }
        } else {
            guard input.hasAudio else { throw CommandError("文件既无视频也无音频") }
            if p.removeAudio { throw CommandError("纯音频文件不能移除音频") }
            args += ["-af", atempoChain(f).joined(separator: ","),
                     "-c:a", audioCodecForExtension(output.pathExtension)]
        }
        if ["mp4", "mov"].contains(output.pathExtension.lowercased()) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: input.duration / f, outputURL: output)
    }

    /// atempo 单滤镜只支持 0.5–2.0，超出范围级联
    public static func atempoChain(_ factor: Double) -> [String] {
        var f = factor
        var parts: [String] = []
        while f > 2.0 { parts.append("atempo=2"); f /= 2.0 }
        while f < 0.5 { parts.append("atempo=0.5"); f /= 0.5 }
        parts.append("atempo=\(formatNum(f))")
        return parts
    }

    // MARK: 图片水印

    static func buildImageWatermark(_ p: ImageWatermarkParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        try requireVideo(input)
        guard let image = p.imageURL else { throw CommandError("请选择水印图片") }
        guard FileManager.default.fileExists(atPath: image.path) else { throw CommandError("水印图片不存在") }
        let videoW = input.width ?? 1280
        let targetW = max(2, Int(Double(videoW) * p.widthPercent / 100.0 / 2.0) * 2)
        let m = p.margin
        let (x, y) = overlayPosition(p.position, margin: m)
        let filter = "[1:v]format=rgba,colorchannelmixer=aa=\(formatNum(p.opacity)),scale=\(targetW):-2[wm];[0:v][wm]overlay=\(x):\(y)[v]"
        var args = globalPrefix + ["-i", input.url.path, "-i", image.path,
                                   "-filter_complex", filter, "-map", "[v]"]
        if input.hasAudio { args += ["-map", "0:a", "-c:a", "copy"] }
        args += ["-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt", "yuv420p"]
        if ["mp4", "mov"].contains(output.pathExtension.lowercased()) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: input.duration, outputURL: output)
    }

    static func overlayPosition(_ pos: CornerPosition, margin: Int) -> (String, String) {
        let m = String(margin)
        switch pos {
        case .topLeft: return (m, m)
        case .topCenter: return ("(W-w)/2", m)
        case .topRight: return ("W-w-\(m)", m)
        case .middleLeft: return (m, "(H-h)/2")
        case .center: return ("(W-w)/2", "(H-h)/2")
        case .middleRight: return ("W-w-\(m)", "(H-h)/2")
        case .bottomLeft: return (m, "H-h-\(m)")
        case .bottomCenter: return ("(W-w)/2", "H-h-\(m)")
        case .bottomRight: return ("W-w-\(m)", "H-h-\(m)")
        }
    }

    static func drawtextPosition(_ pos: CornerPosition, margin: Int) -> (String, String) {
        let m = String(margin)
        switch pos {
        case .topLeft: return (m, m)
        case .topCenter: return ("(w-text_w)/2", m)
        case .topRight: return ("w-text_w-\(m)", m)
        case .middleLeft: return (m, "(h-text_h)/2")
        case .center: return ("(w-text_w)/2", "(h-text_h)/2")
        case .middleRight: return ("w-text_w-\(m)", "(h-text_h)/2")
        case .bottomLeft: return (m, "h-text_h-\(m)")
        case .bottomCenter: return ("(w-text_w)/2", "h-text_h-\(m)")
        case .bottomRight: return ("w-text_w-\(m)", "h-text_h-\(m)")
        }
    }

    // MARK: 文字水印

    static func buildTextWatermark(_ p: TextWatermarkParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        try requireVideo(input)
        let text = p.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw CommandError("请输入水印文字") }
        let (x, y) = drawtextPosition(p.position, margin: p.margin)
        var color = p.color
        if p.opacity < 0.999 { color += "@\(formatNum(p.opacity))" }
        var filter = "drawtext=fontfile='\(escapeFilterPath(p.fontPath))':text='\(escapeDrawtext(text))'"
        filter += ":fontsize=\(p.fontSize):fontcolor=\(color):x=\(x):y=\(y)"
        if p.box { filter += ":box=1:boxcolor=black@0.4:boxborderw=8" }
        var args = globalPrefix + ["-i", input.url.path, "-vf", filter]
        if input.hasAudio { args += ["-c:a", "copy"] } else { args += ["-an"] }
        args += ["-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt", "yuv420p"]
        if ["mp4", "mov"].contains(output.pathExtension.lowercased()) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: input.duration, outputURL: output)
    }

    /// drawtext 文本转义：\ ' : % 为特殊字符
    public static func escapeDrawtext(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: ":", with: "\\:")
            .replacingOccurrences(of: "%", with: "\\%")
    }

    /// filter 内单引号包裹的路径转义：\ 与 '
    public static func escapeFilterPath(_ path: String) -> String {
        path.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
    }

    // MARK: 字幕

    static func buildSubtitles(_ p: SubtitlesParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        try requireVideo(input)
        guard let sub = p.subtitleURL else { throw CommandError("请选择字幕文件（srt / ass）") }
        guard FileManager.default.fileExists(atPath: sub.path) else { throw CommandError("字幕文件不存在") }
        let ext = output.pathExtension.lowercased()
        if p.mode == .soft {
            var args = globalPrefix + ["-i", input.url.path, "-i", sub.path,
                                       "-map", "0", "-map", "1", "-c", "copy"]
            if ["mp4", "mov", "m4v"].contains(ext) {
                args += ["-c:s", "mov_text", "-movflags", "+faststart"]
            } else if ext == "mkv" {
                args += ["-c:s", sub.pathExtension.lowercased() == "ass" ? "ass" : "srt"]
            } else {
                throw CommandError("软字幕仅支持 MP4 / MOV / MKV 容器")
            }
            args += [output.path]
            return PlannedCommand(steps: [args], estimatedDuration: input.duration, outputURL: output)
        }
        let filter = "subtitles=filename='\(escapeFilterPath(sub.path))'"
        var args = globalPrefix + ["-i", input.url.path, "-vf", filter,
                                   "-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt", "yuv420p"]
        if input.hasAudio { args += ["-c:a", "copy"] } else { args += ["-an"] }
        if ["mp4", "mov"].contains(ext) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: input.duration, outputURL: output)
    }

    // MARK: 画面调整

    static func buildAdjust(_ p: AdjustParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        try requireVideo(input)
        var filters: [String] = []
        if p.useCustomSize {
            let w = max(2, p.customWidth / 2 * 2), h = max(2, p.customHeight / 2 * 2)
            filters.append("scale=\(w):\(h)")
        } else if let maxH = p.scale.maxHeight {
            filters.append("scale=-2:'min(\(maxH),ih)'")
        }
        if p.fps > 0 { filters.append("fps=\(p.fps)") }
        switch p.rotation {
        case .none: break
        case .cw90: filters.append("transpose=1")
        case .ccw90: filters.append("transpose=2")
        case .r180: filters.append("transpose=1,transpose=1")
        case .hflip: filters.append("hflip")
        case .vflip: filters.append("vflip")
        }
        guard !filters.isEmpty else { throw CommandError("请至少选择一项调整（分辨率 / 帧率 / 旋转）") }
        var args = globalPrefix + ["-i", input.url.path, "-vf", filters.joined(separator: ",")]
        if input.hasAudio { args += ["-c:a", "copy"] } else { args += ["-an"] }
        args += ["-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt", "yuv420p"]
        if ["mp4", "mov"].contains(output.pathExtension.lowercased()) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: input.duration, outputURL: output)
    }

    // MARK: GIF（两遍法）

    static func buildGif(_ p: GifParams, input: MediaInfo, output: URL) throws -> PlannedCommand {
        try requireVideo(input)
        let start = max(0, p.start)
        let end = p.end > 0 ? min(p.end, input.duration) : input.duration
        guard end > start + 0.05 else { throw CommandError("结束时间必须大于开始时间") }
        guard p.width >= 16 && p.fps >= 1 && p.fps <= 50 else { throw CommandError("GIF 宽度或帧率超出合理范围") }
        let dur = end - start
        let scale = "fps=\(p.fps),scale=\(p.width):-2:flags=lanczos"
        let pass1 = globalPrefix + ["-ss", timeString(start), "-t", timeString(dur), "-i", input.url.path,
                                    "-vf", "\(scale),palettegen=stats_mode=diff", "{PALETTE}"]
        let pass2 = globalPrefix + ["-ss", timeString(start), "-t", timeString(dur), "-i", input.url.path,
                                    "-i", "{PALETTE}",
                                    "-lavfi", "\(scale)[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle",
                                    "-loop", "0", output.path]
        return PlannedCommand(steps: [pass1, pass2],
                              tempSpecs: ["PALETTE": .scratch(ext: "png")],
                              stepWeights: [0.25, 0.75],
                              estimatedDuration: dur, outputURL: output)
    }

    // MARK: 静音 / 替换音轨

    static func buildAudioTrack(_ p: AudioTrackParams, inputs: [MediaInfo], output: URL) throws -> PlannedCommand {
        let video = try single(inputs)
        try requireVideo(video)
        if p.action == .remove {
            let args = globalPrefix + ["-i", video.url.path, "-map", "0:v:0", "-c:v", "copy", "-an", output.path]
            return PlannedCommand(steps: [args], estimatedDuration: video.duration, outputURL: output)
        }
        guard inputs.count >= 2 else { throw CommandError("请选择要替换的音频文件") }
        let audio = inputs[1]
        guard audio.hasAudio else { throw CommandError("「\(audio.fileName)」没有音轨") }
        var args = globalPrefix + ["-i", video.url.path]
        if p.align == .loop { args += ["-stream_loop", "-1"] }
        args += ["-i", audio.url.path, "-map", "0:v:0", "-map", "1:a:0", "-c:v", "copy",
                 "-c:a", "aac", "-b:a", "192k"]
        if p.align == .padSilence { args += ["-af", "apad"] }
        args += ["-shortest"]
        if ["mp4", "mov"].contains(output.pathExtension.lowercased()) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        return PlannedCommand(steps: [args], estimatedDuration: video.duration, outputURL: output)
    }

    // MARK: 视频配乐（音视频合成）

    static func buildMixAudio(_ p: MixAudioParams, inputs: [MediaInfo], output: URL) throws -> PlannedCommand {
        guard inputs.count >= 2 else { throw CommandError("请同时导入视频和音频文件") }
        let video = inputs[0], audio = inputs[1]
        try requireVideo(video)
        guard audio.hasAudio else { throw CommandError("「\(audio.fileName)」没有音轨") }

        let srcStart = max(0, p.audioStart)
        let srcEnd = p.audioEnd > 0 ? min(p.audioEnd, audio.duration) : audio.duration
        guard srcEnd > srcStart + 0.01 else { throw CommandError("音频结束时间必须大于开始时间") }
        let seg = srcEnd - srcStart
        guard p.offset >= 0 && p.offset < video.duration else { throw CommandError("放置位置需在视频时长范围内") }
        let remaining = video.duration - p.offset

        let playDur: Double
        var loopCount = 1
        switch p.tail {
        case .truncate: playDur = min(seg, remaining)
        case .loop:
            playDur = remaining
            loopCount = max(1, Int((remaining / seg).rounded(.up)))
        case .stop: playDur = seg
        }

        let fadeIn = min(max(0, p.fadeIn), playDur)
        let fadeOut = min(max(0, p.fadeOut), max(0, playDur - fadeIn))

        var chain = "atrim=start=\(timeString(srcStart)):end=\(timeString(srcEnd)),asetpts=PTS-STARTPTS"
        if p.tail == .loop && loopCount > 1 {
            let sampleRate = audio.sampleRate ?? 48000
            let samples = max(1, Int(seg * Double(sampleRate)))
            chain += ",aloop=loop=\(loopCount - 1):size=\(samples)"
            chain += ",atrim=end=\(timeString(playDur)),asetpts=PTS-STARTPTS"
        } else if playDur < seg - 0.005 {
            chain += ",atrim=end=\(timeString(playDur)),asetpts=PTS-STARTPTS"
        }
        if abs(p.audioVolume - 1.0) > 0.001 { chain += ",volume=\(formatNum(p.audioVolume))" }
        if fadeIn > 0.01 { chain += ",afade=t=in:st=0:d=\(timeString(fadeIn))" }
        if fadeOut > 0.01 { chain += ",afade=t=out:st=\(timeString(max(0, playDur - fadeOut))):d=\(timeString(fadeOut))" }
        if p.offset > 0.001 { chain += ",adelay=\(Int(p.offset * 1000)):all=1" }
        chain += ",aresample=48000"

        var filter = "[1:a]\(chain)[bgm];"
        let mixWithOriginal = p.mode == .mix && video.hasAudio
        if mixWithOriginal {
            var orig = "[0:a]"
            if abs(p.originalVolume - 1.0) > 0.001 { orig += "volume=\(formatNum(p.originalVolume))," }
            orig += "aresample=48000[orig];"
            let durationMode = p.tail == .stop ? "longest" : "first"
            filter += "\(orig)[orig][bgm]amix=inputs=2:duration=\(durationMode):normalize=0:dropout_transition=0[aout]"
        } else {
            filter += "[bgm]anull[aout]"
        }

        var args = globalPrefix + ["-i", video.url.path, "-i", audio.url.path,
                                   "-filter_complex", filter,
                                   "-map", "0:v:0", "-map", "[aout]",
                                   "-c:v", "copy", "-c:a", "aac", "-b:a", "192k"]
        if ["mp4", "mov"].contains(output.pathExtension.lowercased()) { args += ["-movflags", "+faststart"] }
        args += [output.path]
        let estimated = max(video.duration, p.offset + playDur)
        return PlannedCommand(steps: [args], estimatedDuration: estimated, outputURL: output)
    }

    // MARK: 工具

    static func timeString(_ t: Double) -> String {
        String(format: "%.3f", max(0, t))
    }

    static func formatNum(_ v: Double) -> String {
        let s = String(format: "%.4f", v)
        // 去掉多余的 0
        var trimmed = s
        while trimmed.hasSuffix("0") { trimmed.removeLast() }
        if trimmed.hasSuffix(".") { trimmed.removeLast() }
        return trimmed
    }
}