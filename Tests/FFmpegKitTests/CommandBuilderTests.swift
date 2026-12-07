import Testing
import Foundation
@testable import FFmpegKit

struct CommandBuilderTests {

    // MARK: 测试媒体

    func video(name: String = "input.mp4", duration: Double = 60, width: Int = 1920, height: Int = 1080,
               fps: Double = 30, hasAudio: Bool = true, videoCodec: String = "h264",
               audioCodec: String = "aac", sampleRate: Int = 48000) -> MediaInfo {
        MediaInfo(url: URL(fileURLWithPath: "/tmp/\(name)"), duration: duration,
                  hasVideo: true, hasAudio: hasAudio,
                  videoCodec: videoCodec, audioCodec: audioCodec,
                  width: width, height: height, fps: fps,
                  sampleRate: hasAudio ? sampleRate : nil, audioChannels: hasAudio ? 2 : nil)
    }

    func audio(name: String = "bgm.mp3", duration: Double = 120, sampleRate: Int = 44100) -> MediaInfo {
        MediaInfo(url: URL(fileURLWithPath: "/tmp/\(name)"), duration: duration,
                  hasVideo: false, hasAudio: true, audioCodec: "mp3",
                  sampleRate: sampleRate, audioChannels: 2)
    }

    func out(_ ext: String = "mp4") -> URL { URL(fileURLWithPath: "/tmp/output.\(ext)") }

    // MARK: 转格式

    @Test func convertX264() throws {
        var p = OperationParams()
        p.convert.container = .mp4
        p.convert.videoEncoder = .x264
        p.convert.crf = 23
        let plan = try CommandBuilder.build(kind: .convert, params: p, inputs: [video()], output: out())
        let args = plan.steps[0]
        #expect(args.contains("libx264"))
        #expect(args.contains("-crf"))
        #expect(args.contains("23"))
        #expect(args.contains("+faststart"))
        #expect(args.last == "/tmp/output.mp4")
    }

    @Test func convertWebMRejectsX264() {
        var p = OperationParams()
        p.convert.container = .webm
        p.convert.videoEncoder = .x264
        #expect(throws: (any Error).self) {
            try CommandBuilder.build(kind: .convert, params: p, inputs: [video()], output: out("webm"))
        }
    }

    @Test func convertOpusInMP4Rejected() {
        var p = OperationParams()
        p.convert.container = .mp4
        p.convert.audioEncoder = .opus
        #expect(throws: (any Error).self) {
            try CommandBuilder.build(kind: .convert, params: p, inputs: [video()], output: out())
        }
    }

    @Test func convertAudioOnlyIgnoresVideo() throws {
        var p = OperationParams()
        p.convert.videoEncoder = .x264
        let plan = try CommandBuilder.build(kind: .convert, params: p, inputs: [audio()], output: out())
        let args = plan.steps[0]
        #expect(args.contains("-vn"))
        #expect(!args.contains("libx264"))
    }

    @Test func convertNoAudioInputAddsAn() throws {
        var p = OperationParams()
        p.convert.videoEncoder = .copy
        let plan = try CommandBuilder.build(kind: .convert, params: p,
                                            inputs: [video(hasAudio: false)], output: out())
        let args = plan.steps[0]
        #expect(args.contains("-an"))
        let idx = try #require(args.firstIndex(of: "-c:v"))
        #expect(args[idx + 1] == "copy")
    }

    // MARK: 裁剪

    @Test func trimPrecise() throws {
        var p = OperationParams()
        p.trim.start = 5
        p.trim.end = 12.5
        p.trim.mode = .precise
        let plan = try CommandBuilder.build(kind: .trim, params: p, inputs: [video()], output: out())
        let args = plan.steps[0]
        #expect(args[try #require(args.firstIndex(of: "-ss")) + 1] == "5.000")
        #expect(args[try #require(args.firstIndex(of: "-t")) + 1] == "7.500")
        #expect(args.contains("libx264"))
        #expect(abs(plan.estimatedDuration - 7.5) < 0.001)
    }

    @Test func trimFastCopy() throws {
        var p = OperationParams()
        p.trim.start = 1
        p.trim.end = 3
        p.trim.mode = .fast
        let plan = try CommandBuilder.build(kind: .trim, params: p, inputs: [video()], output: out())
        let args = plan.steps[0]
        #expect(args.contains("copy"))
        #expect(!args.contains("libx264"))
    }

    @Test func trimInvalidRange() {
        var p = OperationParams()
        p.trim.start = 10
        p.trim.end = 5
        #expect(throws: (any Error).self) {
            try CommandBuilder.build(kind: .trim, params: p, inputs: [video()], output: out())
        }
    }

    // MARK: 变速

    @Test func atempoChain() {
        #expect(CommandBuilder.atempoChain(4.0) == ["atempo=2", "atempo=2"])
        #expect(CommandBuilder.atempoChain(0.25) == ["atempo=0.5", "atempo=0.5"])
        #expect(CommandBuilder.atempoChain(1.5) == ["atempo=1.5"])
        #expect(CommandBuilder.atempoChain(3.0) == ["atempo=2", "atempo=1.5"])
    }

    @Test func speed() throws {
        var p = OperationParams()
        p.speed.factor = 2
        let plan = try CommandBuilder.build(kind: .speed, params: p, inputs: [video()], output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(filter.contains("setpts=PTS/2"))
        #expect(filter.contains("atempo=2"))
        #expect(abs(plan.estimatedDuration - 30) < 0.001)
    }

    // MARK: 拼接

    @Test func concatAutoFastCompatible() throws {
        let inputs = [video(name: "a.mp4"), video(name: "b.mp4")]
        let plan = try CommandBuilder.build(kind: .concat, params: OperationParams(), inputs: inputs, output: out())
        let args = plan.steps[0]
        #expect(args.contains("concat"))
        #expect(args.contains("{LIST}"))
        #expect(args.contains("copy"))
        if case .concatList(let urls)? = plan.tempSpecs["LIST"] {
            #expect(urls.count == 2)
        } else {
            Issue.record("缺少拼接列表")
        }
    }

    @Test func concatAutoReencodeIncompatible() throws {
        let inputs = [video(name: "a.mp4"), video(name: "b.mp4", width: 1280, height: 720)]
        let plan = try CommandBuilder.build(kind: .concat, params: OperationParams(), inputs: inputs, output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(filter.contains("concat=n=2:v=1:a=1"))
        #expect(filter.contains("scale=1920:1080"))
    }

    @Test func concatReencodeMissingAudioGetsSilence() throws {
        var p = OperationParams()
        p.concat.mode = .reencode
        let inputs = [video(name: "a.mp4"), video(name: "b.mp4", hasAudio: false)]
        let plan = try CommandBuilder.build(kind: .concat, params: p, inputs: inputs, output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(filter.contains("anullsrc"))
    }

    @Test func concatNeedsTwo() {
        #expect(throws: (any Error).self) {
            try CommandBuilder.build(kind: .concat, params: OperationParams(), inputs: [video()], output: out())
        }
    }

    // MARK: 提取音频

    @Test func extractMP3() throws {
        var p = OperationParams()
        p.extractAudio.format = .mp3
        p.extractAudio.bitrateKbps = 320
        let plan = try CommandBuilder.build(kind: .extractAudio, params: p, inputs: [video()], output: out("mp3"))
        let args = plan.steps[0]
        #expect(args.contains("libmp3lame"))
        #expect(args.contains("320k"))
        #expect(args.contains("-vn"))
    }

    @Test func extractWAV() throws {
        var p = OperationParams()
        p.extractAudio.format = .wav
        let plan = try CommandBuilder.build(kind: .extractAudio, params: p, inputs: [video()], output: out("wav"))
        #expect(plan.steps[0].contains("pcm_s16le"))
    }

    // MARK: GIF

    @Test func gifTwoPasses() throws {
        var p = OperationParams()
        p.gif.start = 1
        p.gif.end = 4
        p.gif.width = 480
        p.gif.fps = 12
        let plan = try CommandBuilder.build(kind: .gif, params: p, inputs: [video()], output: out("gif"))
        #expect(plan.steps.count == 2)
        #expect(plan.steps[0].contains(where: { $0.contains("palettegen") }))
        #expect(plan.steps[1].contains(where: { $0.contains("paletteuse") }))
        #expect(plan.tempSpecs["PALETTE"] != nil)
        #expect(abs(plan.estimatedDuration - 3) < 0.001)
    }

    // MARK: 视频配乐

    @Test func mixBasicReplace() throws {
        var p = OperationParams()
        p.mixAudio.audioStart = 10
        p.mixAudio.audioEnd = 40
        p.mixAudio.offset = 5
        p.mixAudio.fadeIn = 2
        p.mixAudio.fadeOut = 3
        p.mixAudio.mode = .replace
        p.mixAudio.tail = .truncate
        let plan = try CommandBuilder.build(kind: .mixAudio, params: p,
                                            inputs: [video(), audio()], output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(filter.contains("atrim=start=10.000:end=40.000"))
        #expect(filter.contains("afade=t=in:st=0:d=2"))
        #expect(filter.contains("afade=t=out:st=27.000:d=3"))
        #expect(filter.contains("adelay=5000:all=1"))
        #expect(filter.contains("anull[aout]"))
        #expect(args.contains("copy"))
        #expect(!filter.contains("amix"))
    }

    @Test func mixWithOriginal() throws {
        var p = OperationParams()
        p.mixAudio.audioEnd = 30
        p.mixAudio.mode = .mix
        p.mixAudio.audioVolume = 0.8
        p.mixAudio.originalVolume = 0.5
        let plan = try CommandBuilder.build(kind: .mixAudio, params: p,
                                            inputs: [video(), audio()], output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(filter.contains("volume=0.8"))
        #expect(filter.contains("volume=0.5"))
        #expect(filter.contains("amix=inputs=2"))
        #expect(filter.contains("normalize=0"))
    }

    @Test func mixTruncateToVideoEnd() throws {
        var p = OperationParams()
        p.mixAudio.audioStart = 0
        p.mixAudio.audioEnd = 120
        p.mixAudio.offset = 50
        p.mixAudio.tail = .truncate
        p.mixAudio.mode = .replace
        let plan = try CommandBuilder.build(kind: .mixAudio, params: p,
                                            inputs: [video(), audio()], output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(filter.contains("atrim=end=10.000"))
    }

    @Test func mixLoop() throws {
        var p = OperationParams()
        p.mixAudio.audioStart = 0
        p.mixAudio.audioEnd = 8
        p.mixAudio.offset = 0
        p.mixAudio.tail = .loop
        p.mixAudio.mode = .replace
        let plan = try CommandBuilder.build(kind: .mixAudio, params: p,
                                            inputs: [video(), audio(sampleRate: 44100)], output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(filter.contains("aloop=loop=7:size=352800"))
        #expect(filter.contains("atrim=end=60.000"))
    }

    @Test func mixOffsetOutOfRange() {
        var p = OperationParams()
        p.mixAudio.offset = 100
        #expect(throws: (any Error).self) {
            try CommandBuilder.build(kind: .mixAudio, params: p, inputs: [video(), audio()], output: out())
        }
    }

    @Test func mixVideoWithoutAudioFallsBackToReplace() throws {
        var p = OperationParams()
        p.mixAudio.audioEnd = 30
        p.mixAudio.mode = .mix
        let plan = try CommandBuilder.build(kind: .mixAudio, params: p,
                                            inputs: [video(hasAudio: false), audio()], output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(!filter.contains("amix"))
        #expect(filter.contains("anull[aout]"))
    }

    // MARK: 音轨处理

    @Test func audioRemove() throws {
        var p = OperationParams()
        p.audioTrack.action = .remove
        let plan = try CommandBuilder.build(kind: .audioTrack, params: p, inputs: [video()], output: out())
        let args = plan.steps[0]
        #expect(args.contains("-an"))
        #expect(args.contains("copy"))
    }

    @Test func audioReplaceLoop() throws {
        var p = OperationParams()
        p.audioTrack.action = .replace
        p.audioTrack.align = .loop
        let plan = try CommandBuilder.build(kind: .audioTrack, params: p,
                                            inputs: [video(), audio()], output: out())
        let args = plan.steps[0]
        #expect(args.contains("-stream_loop"))
        #expect(args.contains("-shortest"))
    }

    // MARK: 水印 / 字幕 / 调整

    @Test func imageWatermarkScaleAndPosition() throws {
        var p = OperationParams()
        p.imageWatermark.imageURL = URL(fileURLWithPath: "/tmp")
        p.imageWatermark.widthPercent = 10
        p.imageWatermark.position = .topLeft
        p.imageWatermark.margin = 12
        let plan = try CommandBuilder.build(kind: .imageWatermark, params: p, inputs: [video()], output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-filter_complex")) + 1]
        #expect(filter.contains("scale=192:-2"))
        #expect(filter.contains("overlay=12:12"))
    }

    @Test func textWatermarkEscaping() throws {
        var p = OperationParams()
        p.textWatermark.text = "It's 100%: ok"
        let plan = try CommandBuilder.build(kind: .textWatermark, params: p, inputs: [video()], output: out())
        let args = plan.steps[0]
        let filter = args[try #require(args.firstIndex(of: "-vf")) + 1]
        #expect(filter.contains("It\\'s 100\\%\\: ok"))
    }

    @Test func drawtextEscape() {
        #expect(CommandBuilder.escapeDrawtext("a'b:c%d\\e") == "a\\'b\\:c\\%d\\\\e")
    }

    @Test func adjustFilters() throws {
        var p = OperationParams()
        p.adjust.scale = .p720
        p.adjust.fps = 30
        p.adjust.rotation = .cw90
        let plan = try CommandBuilder.build(kind: .adjust, params: p, inputs: [video()], output: out())
        let args = plan.steps[0]
        let vf = args[try #require(args.firstIndex(of: "-vf")) + 1]
        #expect(vf == "scale=-2:'min(720,ih)',fps=30,transpose=1")
    }

    @Test func adjustNothingSelected() {
        #expect(throws: (any Error).self) {
            try CommandBuilder.build(kind: .adjust, params: OperationParams(), inputs: [video()], output: out())
        }
    }

    @Test func subtitlesSoftMP4() throws {
        var p = OperationParams()
        p.subtitles.subtitleURL = URL(fileURLWithPath: "/tmp")
        p.subtitles.mode = .soft
        let plan = try CommandBuilder.build(kind: .subtitles, params: p, inputs: [video()], output: out())
        #expect(plan.steps[0].contains("mov_text"))
    }

    @Test func subtitlesHardMissingFile() {
        var p = OperationParams()
        p.subtitles.subtitleURL = URL(fileURLWithPath: "/tmp/sub title's.srt")
        p.subtitles.mode = .hard
        #expect(CommandBuilder.escapeFilterPath("/tmp/a'b.srt") == "/tmp/a\\'b.srt")
        #expect(throws: (any Error).self) {
            try CommandBuilder.build(kind: .subtitles, params: p, inputs: [video()], output: out())
        }
    }

    // MARK: 输出路径与展示

    @Test func outputPathNeverOverwritesInput() {
        let input = URL(fileURLWithPath: "/tmp/definitely_missing_file_xyz.mp4")
        let suggested = OutputPath.suggest(input: input, suffix: "trim", ext: "mp4")
        #expect(suggested != input)
        #expect(suggested.lastPathComponent == "definitely_missing_file_xyz_trim.mp4")
    }

    @Test func shellQuoteSpecialChars() {
        #expect(PlannedCommand.shellQuote("/tmp/a b.mp4") == "'/tmp/a b.mp4'")
        #expect(PlannedCommand.shellQuote("it's") == "'it'\\''s'")
        #expect(PlannedCommand.shellQuote("-crf") == "-crf")
    }

    @Test func specialCharFilenamePassedAsArray() throws {
        let input = MediaInfo(url: URL(fileURLWithPath: "/tmp/我的 视频's.mp4"), duration: 10,
                              hasVideo: true, hasAudio: true, videoCodec: "h264", audioCodec: "aac",
                              width: 1920, height: 1080, fps: 30, sampleRate: 48000, audioChannels: 2)
        var p = OperationParams()
        p.trim.start = 0
        p.trim.end = 5
        let plan = try CommandBuilder.build(kind: .trim, params: p, inputs: [input], output: out())
        #expect(plan.steps[0].contains("/tmp/我的 视频's.mp4"))
    }

    // MARK: 进度解析

    @Test func progressParsing() {
        var fraction: Double = 0
        JobQueue.parseProgressLine("out_time_us=30000000", estimated: 60) { fraction = $0 }
        #expect(abs(fraction - 0.5) < 0.0001)
        JobQueue.parseProgressLine("out_time=00:00:15.000000", estimated: 60) { fraction = $0 }
        #expect(abs(fraction - 0.25) < 0.0001)
        JobQueue.parseProgressLine("progress=end", estimated: 60) { fraction = $0 }
        #expect(abs(fraction - 1.0) < 0.0001)
    }
}