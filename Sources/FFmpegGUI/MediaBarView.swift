import SwiftUI
import AVKit
import FFmpegKit

struct MediaBarView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ImportButtonCard()
                ForEach(model.media) { item in
                    MediaCardView(item: item)
                }
                if model.importingCount > 0 {
                    VStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("读取中…").font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(width: 90, height: 96)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(height: 122)
        .background(.bar)
    }
}

struct ImportButtonCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Button {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = false
            panel.message = "选择视频 / 音频文件（可多选）"
            if panel.runModal() == .OK {
                model.importFiles(panel.urls)
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(Color.accentColor)
                Text("导入文件")
                    .font(.caption)
                Text("或直接拖入")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 100, height: 96)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5]))
            )
        }
        .buttonStyle(.plain)
    }
}

struct MediaCardView: View {
    @EnvironmentObject var model: AppModel
    let item: MediaItem
    @StateObject private var thumbnail = Box<NSImage?>(nil)
    @StateObject private var hovering = Box(false)

    private var role: (label: String, color: Color)? {
        if model.selectedKind == .concat, let idx = model.concatIDs.firstIndex(of: item.id) {
            return ("#\(idx + 1)", .orange)
        }
        if model.primaryID == item.id { return ("主输入", .accentColor) }
        if model.secondaryID == item.id { return ("音频", .purple) }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack {
                if let thumbnail = thumbnail.value {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.15))
                        .overlay {
                            Image(systemName: item.info.hasVideo ? "film" : "waveform")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .frame(width: 148, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            Text(item.info.fileName)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(item.info.durationText + (item.info.resolutionText.map { " · \($0)" } ?? ""))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 148, alignment: .leading)
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(role != nil ? (role?.color ?? .accentColor).opacity(0.10) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(role?.color ?? .clear, lineWidth: role != nil ? 2 : 0)
        )
        .overlay(alignment: .topLeading) {
            if let role {
                Text(role.label)
                    .font(.caption2.bold())
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(role.color))
                    .foregroundStyle(.white)
                    .padding(2)
            }
        }
        .overlay(alignment: .topTrailing) {
            if hovering.value {
                Button {
                    model.removeMedia(item)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white, .black.opacity(0.5))
                }
                .buttonStyle(.plain)
                .padding(2)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 9))
        .onTapGesture { model.handleCardTap(item) }
        .onHover { hovering.value = $0 }
        .help(item.info.summaryText)
        .contextMenu {
            Button("在 Finder 中显示") {
                NSWorkspace.shared.activateFileViewerSelecting([item.info.url])
            }
            Button("移除") { model.removeMedia(item) }
        }
        .task(id: item.info.url) {
            guard item.info.hasVideo else { return }
            thumbnail.value = await Self.loadThumbnail(for: item.info.url, duration: item.info.duration)
        }
    }

    static func loadThumbnail(for url: URL, duration: Double) async -> NSImage? {
        await Task.detached(priority: .utility) {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 320, height: 180)
            let time = CMTime(seconds: min(1.0, duration * 0.1), preferredTimescale: 600)
            guard let (cgImage, _) = try? await generator.image(at: time) else { return nil }
            return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        }.value
    }
}