import SwiftUI
import FFmpegKit

struct OperationFormView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            switch model.selectedKind {
            case .convert: ConvertForm()
            case .compress: CompressForm()
            case .trim: TrimForm()
            case .concat: ConcatForm()
            case .extractAudio: ExtractAudioForm()
            case .speed: SpeedForm()
            case .imageWatermark: ImageWatermarkForm()
            case .textWatermark: TextWatermarkForm()
            case .subtitles: SubtitlesForm()
            case .adjust: AdjustForm()
            case .gif: GifForm()
            case .audioTrack: AudioTrackForm()
            case .mixAudio: MixAudioForm()
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - 转格式

struct ConvertForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<ConvertParams> { $model.params.convert }

    private var videoEncoders: [VideoEncoderChoice] {
        p.wrappedValue.container == .webm ? [.copy, .vp9] : [.copy, .x264, .x265, .hw264, .hw265]
    }

    var body: some View {
        Section("输出容器") {
            Picker("容器", selection: p.container) {
                ForEach(ContainerChoice.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        if model.primary?.info.isAudioOnly == true {
            Section {
                Label("当前输入为纯音频，视频编码设置将被忽略", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else {
            Section("视频编码") {
                Picker("编码器", selection: p.videoEncoder) {
                    ForEach(videoEncoders) { Text($0.label).tag($0) }
                }
                if [.x264, .x265, .vp9].contains(p.wrappedValue.videoEncoder) {
                    SliderRow(title: "CRF", value: p.crf, range: 16...34, step: 1) { String(Int($0)) }
                    Text("数值越小越清晰、文件越大；23 为默认")
                        .font(.caption2).foregroundStyle(.secondary)
                    Picker("速度预设", selection: p.preset) {
                        ForEach(PresetChoice.allCases) { Text($0.label).tag($0) }
                    }
                }
                if [.hw264, .hw265].contains(p.wrappedValue.videoEncoder) {
                    SliderRow(title: "码率", value: p.hwBitrateMbps, range: 1...20, step: 0.5) { String(format: "%.1f Mbps", $0) }
                    Text("硬件编码速度极快，同码率画质略低于软件编码")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        Section("音频编码") {
            Picker("编码器", selection: p.audioEncoder) {
                ForEach(AudioEncoderChoice.allCases) { Text($0.label).tag($0) }
            }
            if [.aac, .mp3, .opus].contains(p.wrappedValue.audioEncoder) {
                Picker("码率", selection: p.audioBitrateKbps) {
                    ForEach([128, 192, 256, 320], id: \.self) { Text("\($0) kbps").tag($0) }
                }
            }
        }
        .onChange(of: p.wrappedValue.container) { _, container in
            if container == .webm && ![.copy, .vp9].contains(p.wrappedValue.videoEncoder) {
                p.wrappedValue.videoEncoder = .vp9
            } else if container != .webm && p.wrappedValue.videoEncoder == .vp9 {
                p.wrappedValue.videoEncoder = .x264
            }
            if [.mp4, .mov].contains(container) && p.wrappedValue.audioEncoder == .opus {
                p.wrappedValue.audioEncoder = .aac
            }
        }
    }
}

// MARK: - 压缩

struct CompressForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<CompressParams> { $model.params.compress }

    var body: some View {
        Section("编码器") {
            Picker("编码器", selection: p.encoder) {
                ForEach([VideoEncoderChoice.x264, .x265, .hw264, .hw265]) { Text($0.label).tag($0) }
            }
            if [.x264, .x265].contains(p.wrappedValue.encoder) {
                SliderRow(title: "CRF", value: p.crf, range: 18...32, step: 1) { String(Int($0)) }
                Text("推荐 23–28；28 以上体积明显减小但画质下降")
                    .font(.caption2).foregroundStyle(.secondary)
                Picker("速度预设", selection: p.preset) {
                    ForEach(PresetChoice.allCases) { Text($0.label).tag($0) }
                }
            } else {
                SliderRow(title: "码率", value: p.hwBitrateMbps, range: 1...16, step: 0.5) { String(format: "%.1f Mbps", $0) }
            }
        }
        Section("分辨率") {
            Picker("缩放", selection: p.scale) {
                ForEach(ScaleChoice.allCases) { Text($0.label).tag($0) }
            }
        }
        Section("音频") {
            Picker("音频码率", selection: p.audioBitrateKbps) {
                ForEach([96, 128, 192, 256], id: \.self) { Text("\($0) kbps").tag($0) }
            }
        }
    }
}

// MARK: - 裁剪

struct TrimForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<TrimParams> { $model.params.trim }

    var body: some View {
        Section("裁剪模式") {
            Picker("模式", selection: p.mode) {
                ForEach(TrimParams.Mode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Text(p.wrappedValue.mode == .fast
                 ? "流复制不重编码，速度极快；起点按关键帧对齐，可能有 1–2 秒偏差。"
                 : "重编码逐帧准确，速度较慢；输出画质接近无损（CRF 18）。")
                .font(.caption2).foregroundStyle(.secondary)
        }
        Section("时间范围") {
            TimeField(title: "开始", value: p.start)
            TimeField(title: "结束", value: p.end)
            Text("拖动右侧预览下方的双滑块可快速选区")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - 拼接

struct ConcatForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<ConcatParams> { $model.params.concat }

    var body: some View {
        Section("拼接模式") {
            Picker("模式", selection: p.mode) {
                ForEach(ConcatParams.Mode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Text("编码 / 分辨率 / 帧率一致时可流复制（秒级完成）；不一致时统一重编码，以第一个文件为基准缩放补齐。")
                .font(.caption2).foregroundStyle(.secondary)
        }
        Section("拼接顺序（点击上方卡片加入 / 移除）") {
            if model.concatItems.isEmpty {
                Text("尚未选择视频")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(model.concatItems.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 8) {
                        Text("\(index + 1).")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 22, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.info.fileName).font(.caption).lineLimit(1).truncationMode(.middle)
                            Text(item.info.summaryText).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button {
                            model.moveConcatItem(item.id, offset: -1)
                        } label: { Image(systemName: "chevron.up") }
                            .buttonStyle(.borderless)
                            .disabled(index == 0)
                        Button {
                            model.moveConcatItem(item.id, offset: 1)
                        } label: { Image(systemName: "chevron.down") }
                            .buttonStyle(.borderless)
                            .disabled(index == model.concatItems.count - 1)
                    }
                }
            }
        }
    }
}

// MARK: - 提取音频

struct ExtractAudioForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<ExtractAudioParams> { $model.params.extractAudio }

    var body: some View {
        Section("输出格式") {
            Picker("格式", selection: p.format) {
                ForEach(ExtractAudioParams.Format.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
        if [.mp3, .m4a].contains(p.wrappedValue.format) {
            Section("码率") {
                Picker("码率", selection: p.bitrateKbps) {
                    ForEach([128, 192, 256, 320], id: \.self) { Text("\($0) kbps").tag($0) }
                }
            }
        }
    }
}

// MARK: - 变速

struct SpeedForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<SpeedParams> { $model.params.speed }

    var body: some View {
        Section("倍率") {
            SliderRow(title: "速度", value: p.factor, range: 0.25...4, step: 0.05) { String(format: "%.2fx", $0) }
            HStack(spacing: 6) {
                ForEach([0.5, 1.25, 1.5, 2.0, 3.0], id: \.self) { f in
                    Button(String(format: "%gx", f)) { p.wrappedValue.factor = f }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            Text("音频自动级联 atempo 保持音调不变，音画同步。")
                .font(.caption2).foregroundStyle(.secondary)
        }
        Section {
            Toggle("移除音频", isOn: p.removeAudio)
                .disabled(model.primary?.info.isAudioOnly == true)
        }
    }
}

// MARK: - 图片水印

struct ImageWatermarkForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<ImageWatermarkParams> { $model.params.imageWatermark }

    var body: some View {
        Section("水印图片") {
            FilePickerRow(title: "图片", url: p.imageURL, extensions: ["png", "jpg", "jpeg", "webp", "heic", "bmp", "tiff", "gif"])
            Text("推荐带透明通道的 PNG")
                .font(.caption2).foregroundStyle(.secondary)
        }
        Section("位置与大小") {
            LabeledContent("位置") { PositionPicker(position: p.position) }
            SliderRow(title: "宽度", value: p.widthPercent, range: 5...50, step: 1) { "\(Int($0))% 画面宽" }
            SliderRow(title: "不透明度", value: p.opacity, range: 0.1...1, step: 0.05) { "\(Int($0 * 100))%" }
            Stepper("边距 \(p.wrappedValue.margin) px", value: p.margin, in: 0...200, step: 4)
        }
    }
}

// MARK: - 文字水印

struct TextWatermarkForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<TextWatermarkParams> { $model.params.textWatermark }

    var body: some View {
        if !model.capabilities.hasDrawtext {
            Section {
                Label("当前 ffmpeg 缺少 drawtext 滤镜（精简构建）。执行 brew reinstall ffmpeg 安装完整版后可用。", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        Section("文字") {
            TextField("水印文字", text: p.text, prompt: Text("例如：© 2026 我的频道"))
            Stepper("字号 \(p.wrappedValue.fontSize)", value: p.fontSize, in: 12...160, step: 2)
            Picker("颜色", selection: p.color) {
                Text("白色").tag("white")
                Text("黑色").tag("black")
                Text("黄色").tag("yellow")
                Text("红色").tag("red")
                Text("青色").tag("cyan")
            }
            Toggle("半透明底框", isOn: p.box)
        }
        Section("位置") {
            LabeledContent("位置") { PositionPicker(position: p.position) }
            SliderRow(title: "不透明度", value: p.opacity, range: 0.1...1, step: 0.05) { "\(Int($0 * 100))%" }
            Stepper("边距 \(p.wrappedValue.margin) px", value: p.margin, in: 0...200, step: 4)
        }
    }
}

// MARK: - 字幕

struct SubtitlesForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<SubtitlesParams> { $model.params.subtitles }

    var body: some View {
        Section("字幕文件") {
            FilePickerRow(title: "字幕", url: p.subtitleURL, extensions: ["srt", "ass", "ssa", "vtt"])
        }
        Section("方式") {
            Picker("方式", selection: p.mode) {
                ForEach(SubtitlesParams.Mode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            if p.wrappedValue.mode == .hard && !model.capabilities.hasSubtitles {
                Label("当前 ffmpeg 缺少 subtitles 滤镜（精简构建），硬字幕不可用；软字幕不受影响。执行 brew reinstall ffmpeg 安装完整版后可用。", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Text(p.wrappedValue.mode == .soft
                 ? "软字幕作为独立轨道封装（MP4/MOV 转 mov_text），播放器中可开关，不重编码。"
                 : "硬字幕渲染进画面（支持 ASS 样式），任何播放器可见，需重编码。")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - 画面调整

struct AdjustForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<AdjustParams> { $model.params.adjust }

    var body: some View {
        Section("分辨率") {
            Picker("缩放", selection: p.scale) {
                ForEach(ScaleChoice.allCases) { Text($0.label).tag($0) }
            }
            .disabled(p.wrappedValue.useCustomSize)
            Toggle("自定义尺寸（拉伸到指定宽高）", isOn: p.useCustomSize)
            if p.wrappedValue.useCustomSize {
                Stepper("宽 \(p.wrappedValue.customWidth)", value: p.customWidth, in: 16...7680, step: 2)
                Stepper("高 \(p.wrappedValue.customHeight)", value: p.customHeight, in: 16...4320, step: 2)
            }
        }
        Section("帧率") {
            Picker("帧率", selection: p.fps) {
                Text("保持原帧率").tag(0)
                ForEach([24, 25, 30, 60], id: \.self) { Text("\($0) fps").tag($0) }
            }
        }
        Section("旋转 / 翻转") {
            Picker("旋转", selection: p.rotation) {
                ForEach(AdjustParams.Rotation.allCases) { Text($0.label).tag($0) }
            }
        }
    }
}

// MARK: - GIF

struct GifForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<GifParams> { $model.params.gif }

    var body: some View {
        Section("时间范围") {
            TimeField(title: "开始", value: p.start)
            TimeField(title: "结束", value: p.end)
            Text("拖动右侧预览下方的双滑块可快速选区")
                .font(.caption2).foregroundStyle(.secondary)
        }
        Section("输出") {
            Stepper("宽度 \(p.wrappedValue.width) px", value: p.width, in: 160...960, step: 40)
            SliderRow(title: "帧率", value: Binding(
                get: { Double(p.wrappedValue.fps) },
                set: { p.wrappedValue.fps = Int($0) }
            ), range: 5...25, step: 1) { "\(Int($0)) fps" }
            Text("两遍法（palettegen + paletteuse）保证色彩质量；文件偏大时降低宽度或帧率。")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

// MARK: - 静音 / 替换音轨

struct AudioTrackForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<AudioTrackParams> { $model.params.audioTrack }

    var body: some View {
        Section("操作") {
            Picker("操作", selection: p.action) {
                ForEach(AudioTrackParams.Action.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
        if p.wrappedValue.action == .replace {
            Section("时长对齐") {
                Picker("对齐", selection: p.align) {
                    ForEach(AudioTrackParams.Align.allCases) { Text($0.label).tag($0) }
                }
                Text("在上方媒体栏点击音频卡片指定替换音轨；视频画面不重编码。")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        } else {
            Section {
                Text("移除全部音轨，视频画面不重编码，秒级完成。")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - 视频配乐

struct MixAudioForm: View {
    @EnvironmentObject var model: AppModel
    private var p: Binding<MixAudioParams> { $model.params.mixAudio }

    var body: some View {
        Section("音频源裁剪") {
            if model.secondary != nil {
                TimeField(title: "开始", value: p.audioStart)
                TimeField(title: "结束", value: p.audioEnd)
                Text("也可拖动右侧「音频试听」的双滑块，并点击「试听选区」")
                    .font(.caption2).foregroundStyle(.secondary)
            } else {
                Label("请在上方媒体栏选择音频文件", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Section("放置位置") {
            if let v = model.primary?.info, v.duration > 0 {
                SliderRow(title: "偏移", value: p.offset, range: 0...max(0.1, v.duration - 0.1), step: 0.1) {
                    MediaInfo.formatTime($0)
                }
                Text("音频从视频的第 \(MediaInfo.formatTime(p.wrappedValue.offset)) 处开始出现")
                    .font(.caption2).foregroundStyle(.secondary)
            } else {
                Label("请先导入视频", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        Section("淡入淡出") {
            SliderRow(title: "淡入", value: p.fadeIn, range: 0...10, step: 0.1) { String(format: "%.1f s", $0) }
            SliderRow(title: "淡出", value: p.fadeOut, range: 0...10, step: 0.1) { String(format: "%.1f s", $0) }
        }
        Section("混音") {
            Picker("模式", selection: p.mode) {
                ForEach(MixAudioParams.MixMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            SliderRow(title: "配乐音量", value: p.audioVolume, range: 0...2, step: 0.05) { "\(Int($0 * 100))%" }
            if p.wrappedValue.mode == .mix {
                if model.primary?.info.hasAudio == true {
                    SliderRow(title: "原声音量", value: p.originalVolume, range: 0...2, step: 0.05) { "\(Int($0 * 100))%" }
                } else {
                    Text("视频本身无音轨，将直接以配乐作为音轨")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        Section("时长对齐") {
            Picker("对齐", selection: p.tail) {
                ForEach(MixAudioParams.Tail.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Text("视频画面不重编码（流复制），只处理音频，速度快。")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}