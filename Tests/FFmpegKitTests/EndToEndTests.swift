import Testing
import Foundation
@testable import FFmpegKit

/// 端到端验证：用真实 ffmpeg 生成测试媒体，执行 CommandBuilder 产出的命令，
/// 再用 ffprobe 校验输出。仅在本机存在 ffmpeg 时运行。
@Suite(.enabled(if: E2E.tools != nil), .serialized)
struct EndToEndTests {

    // MARK: 精确裁剪

    @Test func trimPreciseDuration() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.trim.start = 1
        p.trim.end = 3.5
        p.trim.mode = .precise
        let output = E2E.workDir.appendingPathComponent("trim_precise.mp4")
        let plan = try CommandBuilder.build(kind: .trim, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(abs(info.duration - 2.5) < 0.2, "实际时长 \(info.duration)")
        #expect(info.hasVideo && info.hasAudio)
    }

    // MARK: 转格式（流复制换容器）

    @Test func convertContainerCopy() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.convert.container = .mkv
        p.convert.videoEncoder = .copy
        p.convert.audioEncoder = .copy
        let output = E2E.workDir.appendingPathComponent("convert.mkv")
        let plan = try CommandBuilder.build(kind: .convert, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(abs(info.duration - 6) < 0.3)
        #expect(info.videoCodec == "h264")
    }

    // MARK: 提取音频

    @Test func extractAudioMP3() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.extractAudio.format = .mp3
        let output = E2E.workDir.appendingPathComponent("extract.mp3")
        let plan = try CommandBuilder.build(kind: .extractAudio, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.isAudioOnly)
        #expect(abs(info.duration - 6) < 0.3)
    }

    // MARK: 拼接（流复制）

    @Test func concatFast() throws {
        let tools = try #require(E2E.tools)
        let a = try #require(E2E.video)
        let b = try #require(E2E.video2)
        var p = OperationParams()
        p.concat.mode = .fast
        let output = E2E.workDir.appendingPathComponent("concat_fast.mp4")
        let plan = try CommandBuilder.build(kind: .concat, params: p, inputs: [a, b], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(abs(info.duration - 12) < 0.4, "实际时长 \(info.duration)")
    }

    // MARK: 拼接（不同分辨率统一重编码）

    @Test func concatReencodeDifferentSize() throws {
        let tools = try #require(E2E.tools)
        let a = try #require(E2E.video)
        let small = try #require(E2E.videoSmall)
        var p = OperationParams()
        p.concat.mode = .auto
        let output = E2E.workDir.appendingPathComponent("concat_reencode.mp4")
        let plan = try CommandBuilder.build(kind: .concat, params: p, inputs: [a, small], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.width == 640 && info.height == 360)
        #expect(abs(info.duration - 12) < 0.5, "实际时长 \(info.duration)")
        #expect(info.hasAudio)
    }

    // MARK: 变速

    @Test func speed2x() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.speed.factor = 2
        let output = E2E.workDir.appendingPathComponent("speed.mp4")
        let plan = try CommandBuilder.build(kind: .speed, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(abs(info.duration - 3) < 0.25, "实际时长 \(info.duration)")
        #expect(info.hasAudio)
    }

    // MARK: GIF 两遍法

    @Test func gifTwoPass() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.gif.start = 0
        p.gif.end = 2
        p.gif.width = 240
        p.gif.fps = 10
        let output = E2E.workDir.appendingPathComponent("out.gif")
        let plan = try CommandBuilder.build(kind: .gif, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.width == 240)
        #expect(abs(info.duration - 2) < 0.3)
    }

    // MARK: 视频配乐（替换原声 + 偏移 + 淡入淡出 + 截断）

    @Test func mixAudioReplaceWithOffsetAndFades() throws {
        let tools = try #require(E2E.tools)
        let video = try #require(E2E.video)
        let audio = try #require(E2E.audio)
        var p = OperationParams()
        p.mixAudio.audioStart = 2
        p.mixAudio.audioEnd = 6      // 取 4s
        p.mixAudio.offset = 1        // 视频第 1s 进入
        p.mixAudio.fadeIn = 0.5
        p.mixAudio.fadeOut = 0.5
        p.mixAudio.mode = .replace
        p.mixAudio.tail = .truncate
        let output = E2E.workDir.appendingPathComponent("mix_replace.mp4")
        let plan = try CommandBuilder.build(kind: .mixAudio, params: p, inputs: [video, audio], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.hasVideo && info.hasAudio)
        #expect(info.videoCodec == "h264")  // 视频流复制
        #expect(abs(info.duration - 6) < 0.35, "视频时长应保持 ≈6s，实际 \(info.duration)")
        // 音轨应约 5s（1s 偏移 + 4s 音频）
        let audioDur = try E2E.audioStreamDuration(output, tools: tools)
        #expect(abs(audioDur - 5) < 0.4, "音轨时长 \(audioDur)")
        // 有声音（非静音）
        let mean = try E2E.meanVolume(output, tools: tools)
        #expect(mean > -50, "mean_volume \(mean) dB")
    }

    // MARK: 视频配乐（与原声混音）

    @Test func mixAudioWithOriginal() throws {
        let tools = try #require(E2E.tools)
        let video = try #require(E2E.video)
        let audio = try #require(E2E.audio)
        var p = OperationParams()
        p.mixAudio.audioStart = 0
        p.mixAudio.audioEnd = 6
        p.mixAudio.offset = 0
        p.mixAudio.mode = .mix
        p.mixAudio.audioVolume = 0.9
        p.mixAudio.originalVolume = 0.7
        let output = E2E.workDir.appendingPathComponent("mix_both.mp4")
        let plan = try CommandBuilder.build(kind: .mixAudio, params: p, inputs: [video, audio], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.hasAudio)
        let mean = try E2E.meanVolume(output, tools: tools)
        #expect(mean > -40, "混音后 mean_volume \(mean) dB")
    }

    // MARK: 视频配乐（循环铺满，特殊字符文件名）

    @Test func mixAudioLoopSpecialFilename() throws {
        let tools = try #require(E2E.tools)
        let video = try #require(E2E.videoSpecial)
        let audio = try #require(E2E.audioShort)
        var p = OperationParams()
        p.mixAudio.audioStart = 0
        p.mixAudio.audioEnd = 2      // 2s 片段循环铺满 6s 视频
        p.mixAudio.offset = 0
        p.mixAudio.tail = .loop
        p.mixAudio.mode = .replace
        let output = E2E.workDir.appendingPathComponent("mix_loop.mp4")
        let plan = try CommandBuilder.build(kind: .mixAudio, params: p, inputs: [video, audio], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        let audioDur = try E2E.audioStreamDuration(output, tools: tools)
        #expect(abs(audioDur - 6) < 0.4, "循环后音轨应 ≈6s，实际 \(audioDur)")
        #expect(info.hasVideo)
    }

    // MARK: 移除音轨

    @Test func audioTrackRemove() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.audioTrack.action = .remove
        let output = E2E.workDir.appendingPathComponent("muted.mp4")
        let plan = try CommandBuilder.build(kind: .audioTrack, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.hasVideo && !info.hasAudio)
    }

    // MARK: 图片水印

    @Test func imageWatermark() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        let logo = try #require(E2E.logo)
        var p = OperationParams()
        p.imageWatermark.imageURL = logo
        p.imageWatermark.widthPercent = 15
        p.imageWatermark.position = .topRight
        let output = E2E.workDir.appendingPathComponent("wm.mp4")
        let plan = try CommandBuilder.build(kind: .imageWatermark, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.width == 640 && info.height == 360)
        #expect(abs(info.duration - 6) < 0.3)
    }

    // MARK: 文字水印（中文 + 特殊字符；需要完整版 ffmpeg 的 drawtext）

    @Test(.enabled(if: E2E.capabilities?.hasDrawtext == true))
    func textWatermarkChinese() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.textWatermark.text = "测试水印 100%: it's"
        p.textWatermark.position = .bottomLeft
        p.textWatermark.fontPath = SystemFonts.defaultChineseFont()
        let output = E2E.workDir.appendingPathComponent("text_wm.mp4")
        let plan = try CommandBuilder.build(kind: .textWatermark, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(abs(info.duration - 6) < 0.3)
    }

    // MARK: 硬字幕（需要完整版 ffmpeg 的 libass）

    @Test(.enabled(if: E2E.capabilities?.hasSubtitles == true))
    func subtitlesHardBurn() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        let srt = try #require(E2E.srt)
        var p = OperationParams()
        p.subtitles.subtitleURL = srt
        p.subtitles.mode = .hard
        let output = E2E.workDir.appendingPathComponent("subbed.mp4")
        let plan = try CommandBuilder.build(kind: .subtitles, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(abs(info.duration - 6) < 0.3)
    }

    // MARK: 软字幕

    @Test func subtitlesSoftMux() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        let srt = try #require(E2E.srt)
        var p = OperationParams()
        p.subtitles.subtitleURL = srt
        p.subtitles.mode = .soft
        let output = E2E.workDir.appendingPathComponent("softsub.mp4")
        let plan = try CommandBuilder.build(kind: .subtitles, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let result = try ProcessHelper.run(executable: tools.ffprobe,
                                           arguments: ["-v", "quiet", "-select_streams", "s", "-show_entries", "stream=codec_name", "-of", "csv=p=0", output.path])
        #expect(result.stdoutText.contains("mov_text"))
    }

    // MARK: 画面调整（自定义尺寸 + 旋转）

    @Test func adjustCustomSizeRotate() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.adjust.useCustomSize = true
        p.adjust.customWidth = 320
        p.adjust.customHeight = 240
        p.adjust.rotation = .cw90
        let output = E2E.workDir.appendingPathComponent("rotated.mp4")
        let plan = try CommandBuilder.build(kind: .adjust, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.width == 240 && info.height == 320)
    }

    // MARK: 压缩（硬件编码）

    @Test func compressHardwareEncoder() throws {
        let tools = try #require(E2E.tools)
        let input = try #require(E2E.video)
        var p = OperationParams()
        p.compress.encoder = .hw264
        p.compress.hwBitrateMbps = 1
        let output = E2E.workDir.appendingPathComponent("hw.mp4")
        let plan = try CommandBuilder.build(kind: .compress, params: p, inputs: [input], output: output)
        try E2E.runPlan(plan, tools: tools)
        let info = try FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
        #expect(info.videoCodec == "h264")
        #expect(abs(info.duration - 6) < 0.3)
    }
}

// MARK: - 测试媒体与执行辅助

enum E2E {
    static let tools: FFmpegTools? = FFmpegLocator.locate()
    static let capabilities: FFmpegCapabilities? = tools.map { FFmpegCapabilities.detect(tools: $0) }

    static let workDir: URL = {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FFmpegGUIE2E-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func generate(_ name: String, args: [String]) -> MediaInfo? {
        guard let tools else { return nil }
        let output = workDir.appendingPathComponent(name)
        let result = try? ProcessHelper.run(executable: tools.ffmpeg,
                                            arguments: ["-hide_banner", "-loglevel", "error", "-y"] + args + [output.path],
                                            timeout: 120)
        guard result?.status == 0 else { return nil }
        return try? FFprobeService.probe(url: output, ffprobe: tools.ffprobe)
    }

    /// 6s 640x360 30fps H.264 + 440Hz AAC
    static let video: MediaInfo? = generate("video.mp4", args: [
        "-f", "lavfi", "-i", "testsrc2=duration=6:size=640x360:rate=30",
        "-f", "lavfi", "-i", "sine=frequency=440:duration=6",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-shortest",
    ])

    /// 同参数第二段（880Hz），用于流复制拼接
    static let video2: MediaInfo? = generate("video2.mp4", args: [
        "-f", "lavfi", "-i", "testsrc2=duration=6:size=640x360:rate=30",
        "-f", "lavfi", "-i", "sine=frequency=880:duration=6",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-shortest",
    ])

    /// 不同分辨率段，触发重编码拼接
    static let videoSmall: MediaInfo? = generate("video_small.mp4", args: [
        "-f", "lavfi", "-i", "testsrc2=duration=6:size=320x180:rate=30",
        "-f", "lavfi", "-i", "sine=frequency=660:duration=6",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-shortest",
    ])

    /// 特殊字符文件名
    static let videoSpecial: MediaInfo? = generate("测 试's video.mp4", args: [
        "-f", "lavfi", "-i", "testsrc2=duration=6:size=640x360:rate=30",
        "-f", "lavfi", "-i", "sine=frequency=440:duration=6",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-shortest",
    ])

    /// 10s 880Hz MP3
    static let audio: MediaInfo? = generate("audio.mp3", args: [
        "-f", "lavfi", "-i", "sine=frequency=880:duration=10",
        "-c:a", "libmp3lame", "-b:a", "128k",
    ])

    /// 3s 短音频（循环测试）
    static let audioShort: MediaInfo? = generate("short.mp3", args: [
        "-f", "lavfi", "-i", "sine=frequency=1200:duration=3",
        "-c:a", "libmp3lame", "-b:a", "128k",
    ])

    /// 水印 PNG
    static let logo: URL? = {
        guard let tools else { return nil }
        let output = workDir.appendingPathComponent("logo.png")
        let result = try? ProcessHelper.run(executable: tools.ffmpeg, arguments: [
            "-hide_banner", "-loglevel", "error", "-y",
            "-f", "lavfi", "-i", "color=red:size=100x50:duration=0.1",
            "-frames:v", "1", output.path,
        ], timeout: 60)
        return result?.status == 0 ? output : nil
    }()

    /// SRT 字幕
    static let srt: URL? = {
        let url = workDir.appendingPathComponent("subs.srt")
        let content = """
        1
        00:00:00,500 --> 00:00:02,000
        第一行字幕 Hello

        2
        00:00:02,500 --> 00:00:04,000
        第二行字幕 World
        """
        do { try content.write(to: url, atomically: true, encoding: .utf8); return url }
        catch { return nil }
    }()

    /// 执行命令计划（物化临时文件 + 逐步骤执行）
    static func runPlan(_ plan: PlannedCommand, tools: FFmpegTools) throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("e2e-run-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }

        var tokens: [String: String] = [:]
        for (token, spec) in plan.tempSpecs {
            switch spec {
            case .concatList(let urls):
                let file = tmp.appendingPathComponent("list.txt")
                let content = urls.map { "file '" + $0.path.replacingOccurrences(of: "'", with: "'\\''") + "'" }
                    .joined(separator: "\n")
                try content.write(to: file, atomically: true, encoding: .utf8)
                tokens[token] = file.path
            case .scratch(let ext):
                tokens[token] = tmp.appendingPathComponent("inter.\(ext)").path
            }
        }
        for step in plan.steps {
            let args = step.map { arg -> String in
                var a = arg
                for (token, path) in tokens { a = a.replacingOccurrences(of: "{\(token)}", with: path) }
                return a
            }
            let result = try ProcessHelper.run(executable: tools.ffmpeg, arguments: args, timeout: 180)
            #expect(result.status == 0, "ffmpeg 失败：\(String(result.stderrText.suffix(1500)))")
            guard result.status == 0 else { return }
        }
    }

    static func audioStreamDuration(_ url: URL, tools: FFmpegTools) throws -> Double {
        let result = try ProcessHelper.run(executable: tools.ffprobe, arguments: [
            "-v", "quiet", "-select_streams", "a:0",
            "-show_entries", "stream=duration", "-of", "csv=p=0", url.path,
        ])
        return Double(result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }

    static func meanVolume(_ url: URL, tools: FFmpegTools) throws -> Double {
        let result = try ProcessHelper.run(executable: tools.ffmpeg, arguments: [
            "-hide_banner", "-i", url.path, "-af", "volumedetect", "-f", "null", "-",
        ], timeout: 120)
        for line in result.stderrText.split(separator: "\n") {
            if line.contains("mean_volume:"),
               let value = line.split(separator: " ").first(where: { Double($0) != nil }).flatMap({ Double($0) }) {
                return value
            }
        }
        return -100
    }
}