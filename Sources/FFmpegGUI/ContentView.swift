import SwiftUI
import FFmpegKit

struct ContentView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selectedKind) {
                ForEach(OperationKind.categories, id: \.self) { category in
                    Section(category) {
                        ForEach(OperationKind.allCases.filter { $0.category == category }) { kind in
                            Label {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(kind.title)
                                    Text(kind.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: kind.icon)
                            }
                            .tag(kind)
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 300)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                    if let version = model.ffmpegVersion {
                        Text(version.split(separator: " ").prefix(3).joined(separator: " "))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else if model.locateError != nil {
                        Label("未找到 ffmpeg", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    Button {
                        model.showQueue = true
                    } label: {
                        HStack {
                            Image(systemName: "list.bullet.rectangle")
                            Text("任务队列")
                            Spacer()
                            if let count = model.queue?.runningCount, count > 0 {
                                Text("\(count)")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
        } detail: {
            WorkspaceView()
        }
        .sheet(isPresented: $model.showQueue) {
            JobQueueView()
                .environmentObject(model)
        }
        .alert("部分文件无法导入", isPresented: Binding(
            get: { !model.importErrors.isEmpty },
            set: { if !$0 { model.importErrors = [] } }
        )) {
            Button("好", role: .cancel) { model.importErrors = [] }
        } message: {
            Text(model.importErrors.joined(separator: "\n"))
        }
    }
}

// MARK: - 工作区

struct WorkspaceView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var preview = PreviewController()
    @StateObject private var audioPreview = PreviewController()
    @StateObject private var dropTargeted = Box(false)

    var body: some View {
        VStack(spacing: 0) {
            MediaBarView()
            Divider()
            HStack(spacing: 0) {
                OperationFormView()
                    .frame(minWidth: 360, idealWidth: 400, maxWidth: 460)
                Divider()
                previewArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            CommandBar()
            if let active = model.queue?.activeJob {
                Divider()
                BottomJobBar(job: active)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.importFiles(urls)
            return true
        } isTargeted: { targeted in
            dropTargeted.value = targeted
        }
        .overlay {
            if dropTargeted.value {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .background(Color.accentColor.opacity(0.06))
                    .allowsHitTesting(false)
                    .padding(4)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.showQueue = true
                } label: {
                    Label("任务队列", systemImage: "list.bullet.rectangle")
                }
            }
        }
        .onAppear {
            preview.load(model.primary?.info, tools: model.tools)
            loadAudioPreview()
        }
        .onChange(of: model.primaryID) { _, _ in
            preview.load(model.primary?.info, tools: model.tools)
        }
        .onChange(of: model.secondaryID) { _, _ in
            loadAudioPreview()
        }
        .onChange(of: model.selectedKind) { _, _ in
            loadAudioPreview()
        }
        .onChange(of: model.tools) { _, _ in
            preview.load(model.primary?.info, tools: model.tools)
            loadAudioPreview()
        }
    }

    private func loadAudioPreview() {
        if model.selectedKind == .mixAudio {
            audioPreview.load(model.secondary?.info, tools: model.tools)
        } else {
            audioPreview.load(nil, tools: model.tools)
        }
    }

    @ViewBuilder
    private var previewArea: some View {
        VStack(spacing: 12) {
            switch preview.state {
            case .empty:
                VStack(spacing: 12) {
                    Image(systemName: "square.and.arrow.down.on.square")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text("拖入视频 / 音频文件开始")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Text("支持任意 ffmpeg 可读格式；同时拖入视频与音频会自动进入「视频配乐」")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loading:
                ProgressView("读取预览…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .generating:
                VStack(spacing: 10) {
                    ProgressView()
                    Text("正在生成预览代理…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                VStack(spacing: 10) {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text(message)
                        .foregroundStyle(.secondary)
                    Text("仍可正常执行转换操作")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .ready:
                if model.primary?.info.isAudioOnly == true {
                    PlayerView(player: preview.player)
                        .frame(height: 90)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    PlayerView(player: preview.player)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                if let note = preview.proxyNote {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                rangeControls
                if model.selectedKind == .mixAudio {
                    audioMixSection
                }
                Spacer(minLength: 0)
            }
        }
        .padding(14)
    }

    @ViewBuilder
    private var rangeControls: some View {
        if let v = model.primary?.info, v.duration > 0 {
            if model.selectedKind == .trim {
                VStack(spacing: 4) {
                    RangeSlider(lower: $model.params.trim.start,
                                upper: $model.params.trim.end,
                                bounds: 0...v.duration,
                                onLowerDrag: { preview.seek(to: $0) },
                                onUpperDrag: { preview.seek(to: max(0, $0 - 0.5)) })
                    HStack {
                        Text(MediaInfo.formatTime(model.params.trim.start))
                        Spacer()
                        Button("跳到起点") { preview.seek(to: model.params.trim.start) }
                            .buttonStyle(.borderless).font(.caption)
                        Button("跳到终点") { preview.seek(to: max(0, model.params.trim.end - 0.5)) }
                            .buttonStyle(.borderless).font(.caption)
                        Spacer()
                        Text(MediaInfo.formatTime(model.params.trim.end))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            } else if model.selectedKind == .gif {
                VStack(spacing: 4) {
                    RangeSlider(lower: $model.params.gif.start,
                                upper: $model.params.gif.end,
                                bounds: 0...v.duration,
                                onLowerDrag: { preview.seek(to: $0) },
                                onUpperDrag: { preview.seek(to: max(0, $0 - 0.5)) })
                    HStack {
                        Text(MediaInfo.formatTime(model.params.gif.start))
                        Spacer()
                        Text("GIF 区间")
                        Spacer()
                        Text(MediaInfo.formatTime(model.params.gif.end))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var audioMixSection: some View {
        GroupBox {
            VStack(spacing: 8) {
                HStack {
                    Button {
                        audioPreview.togglePlay()
                    } label: {
                        Image(systemName: audioPreview.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .disabled(audioPreview.player == nil)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.secondary?.info.fileName ?? "未选择音频")
                            .font(.caption)
                            .lineLimit(1)
                        if case .generating = audioPreview.state {
                            Text("生成试听代理…").font(.caption2).foregroundStyle(.secondary)
                        } else if let a = model.secondary?.info {
                            Text("时长 \(a.durationText)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("试听选区") {
                        audioPreview.playRange(start: model.params.mixAudio.audioStart,
                                               end: model.params.mixAudio.audioEnd)
                    }
                    .disabled(audioPreview.player == nil)
                    .font(.caption)
                }
                if let a = model.secondary?.info, a.duration > 0 {
                    RangeSlider(lower: $model.params.mixAudio.audioStart,
                                upper: $model.params.mixAudio.audioEnd,
                                bounds: 0...a.duration,
                                onLowerDrag: { audioPreview.seek(to: $0) },
                                onUpperDrag: { audioPreview.seek(to: max(0, $0 - 1)) })
                    HStack {
                        Text(MediaInfo.formatTime(model.params.mixAudio.audioStart))
                        Spacer()
                        Text("音频源选区")
                        Spacer()
                        Text(MediaInfo.formatTime(model.params.mixAudio.audioEnd))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
            .padding(4)
        } label: {
            Label("音频试听", systemImage: "waveform")
                .font(.caption)
        }
    }
}

// MARK: - 命令栏

struct CommandBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let result = model.makePlan()
        VStack(alignment: .leading, spacing: 6) {
            if let plan = result.plan {
                HStack {
                    Text("将执行的命令")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(plan.displayString, forType: .string)
                    } label: {
                        Label("复制", systemImage: "doc.on.doc")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
                ScrollView(.vertical, showsIndicators: true) {
                    Text(plan.displayString)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .multilineTextAlignment(.leading)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 2)
                }
                .frame(maxHeight: 110)
                HStack(spacing: 8) {
                    Image(systemName: "arrow.right.circle.fill")
                        .foregroundStyle(.secondary)
                    Text(plan.outputURL.path)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer()
                    Button {
                        model.run()
                    } label: {
                        Label("执行", systemImage: "play.fill")
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.return, modifiers: .command)
                }
            } else {
                HStack {
                    Label(result.error ?? "请先导入媒体文件", systemImage: "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                    } label: {
                        Label("执行", systemImage: "play.fill")
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(true)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

// MARK: - 底部任务状态条

struct BottomJobBar: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var job: Job

    var body: some View {
        HStack(spacing: 10) {
            if job.status == .running {
                ProgressView(value: job.progress)
                    .frame(width: 140)
                Text("\(Int(job.progress * 100))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 38, alignment: .trailing)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            Text(job.title)
                .font(.caption)
                .lineLimit(1)
            Spacer()
            Button("查看队列") { model.showQueue = true }
                .buttonStyle(.borderless)
                .font(.caption)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.bar)
    }
}