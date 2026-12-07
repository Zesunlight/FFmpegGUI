import SwiftUI
import FFmpegKit

struct JobQueueView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("任务队列")
                    .font(.headline)
                Spacer()
                Button("清除已完成") { model.queue?.clearFinished() }
                Button("关闭") { model.showQueue = false }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(14)
            Divider()
            if let queue = model.queue {
                JobListContent(queue: queue)
            } else {
                ContentUnavailableView("ffmpeg 未就绪", systemImage: "exclamationmark.triangle",
                                       description: Text("请先在设置中配置 ffmpeg 路径"))
            }
        }
        .frame(width: 680, height: 540)
    }
}

struct JobListContent: View {
    @ObservedObject var queue: JobQueue

    var body: some View {
        if queue.jobs.isEmpty {
            ContentUnavailableView("暂无任务", systemImage: "tray",
                                   description: Text("执行操作后，任务会显示在这里"))
        } else {
            List {
                ForEach(queue.jobs) { job in
                    JobRow(job: job, onCancel: { queue.cancel(job) })
                }
            }
        }
    }
}

struct JobRow: View {
    @ObservedObject var job: Job
    let onCancel: () -> Void
    @StateObject private var showLog = Box(false)

    private var statusColor: Color {
        switch job.status {
        case .queued: return .secondary
        case .running: return .accentColor
        case .succeeded: return .green
        case .failed: return .red
        case .cancelled: return .orange
        }
    }

    private var statusIcon: String {
        switch job.status {
        case .queued: return "clock"
        case .running: return "gearshape.2"
        case .succeeded: return "checkmark.circle.fill"
        case .failed: return "xmark.octagon.fill"
        case .cancelled: return "slash.circle"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: statusIcon)
                    .foregroundStyle(statusColor)
                Text(job.title)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text(job.status.label)
                    .font(.caption)
                    .foregroundStyle(statusColor)
                if !job.status.isFinished {
                    Button("取消", action: onCancel)
                        .buttonStyle(.borderless)
                        .font(.caption)
                }
            }
            if job.status == .running {
                HStack(spacing: 8) {
                    ProgressView(value: job.progress)
                    Text("\(Int(job.progress * 100))%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 40, alignment: .trailing)
                }
            }
            if job.status == .succeeded {
                HStack(spacing: 6) {
                    Text(job.outputURL.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer()
                    Button("在 Finder 中显示") {
                        NSWorkspace.shared.activateFileViewerSelecting([job.outputURL])
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    Button("打开") {
                        NSWorkspace.shared.open(job.outputURL)
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
            }
            if let error = job.errorSummary {
                Text(error)
                    .font(.caption.monospaced())
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                    .lineLimit(6)
            }
            DisclosureGroup("日志", isExpanded: $showLog.value) {
                ScrollView {
                    Text(job.log.isEmpty ? "（暂无日志）" : job.log)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                }
                .frame(height: 150)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))
            }
            .font(.caption)
        }
        .padding(.vertical, 4)
    }
}