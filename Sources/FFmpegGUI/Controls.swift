import SwiftUI
import AppKit
import UniformTypeIdentifiers
import FFmpegKit

// MARK: - 视图局部状态容器
// 本机 SDK 中 @State 是需要 Xcode 宏插件的宏；Command Line Tools 不含该插件。
// @StateObject 是普通属性包装器，用 Box 承载视图局部状态可完全等价替代 @State。
final class Box<T>: ObservableObject {
    @Published var value: T
    init(_ value: T) { self.value = value }
}

// MARK: - 双滑块区间选择

struct RangeSlider: View {
    @Binding var lower: Double
    @Binding var upper: Double
    let bounds: ClosedRange<Double>
    var onLowerDrag: ((Double) -> Void)? = nil
    var onUpperDrag: ((Double) -> Void)? = nil

    private let trackSpace = "rangeTrack"

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let span = max(0.0001, bounds.upperBound - bounds.lowerBound)
            let lx = CGFloat((min(max(lower, bounds.lowerBound), bounds.upperBound) - bounds.lowerBound) / span) * width
            let ux = CGFloat((min(max(upper, bounds.lowerBound), bounds.upperBound) - bounds.lowerBound) / span) * width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(height: 4)
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: max(0, ux - lx), height: 4)
                    .offset(x: lx)
                handle(at: lx) { newX in
                    let v = value(for: newX, width: width)
                    lower = min(max(bounds.lowerBound, v), upper - 0.05)
                    onLowerDrag?(lower)
                }
                handle(at: ux) { newX in
                    let v = value(for: newX, width: width)
                    upper = max(min(bounds.upperBound, v), lower + 0.05)
                    onUpperDrag?(upper)
                }
            }
            .frame(height: geo.size.height)
            .coordinateSpace(name: trackSpace)
        }
        .frame(height: 24)
    }

    private func value(for x: CGFloat, width: CGFloat) -> Double {
        let ratio = Double(max(0, min(width, x)) / width)
        return bounds.lowerBound + ratio * (bounds.upperBound - bounds.lowerBound)
    }

    private func handle(at x: CGFloat, onDrag: @escaping (CGFloat) -> Void) -> some View {
        Circle()
            .fill(.white)
            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
            .frame(width: 16, height: 16)
            .overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
            .offset(x: x - 8)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(trackSpace))
                    .onChanged { g in onDrag(g.location.x) }
            )
    }
}

// MARK: - 时间输入

struct TimeField: View {
    let title: String
    @Binding var value: Double
    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            Spacer()
            TextField("", value: $value, format: .number.precision(.fractionLength(2)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 84)
                .multilineTextAlignment(.trailing)
            Text("秒")
                .foregroundStyle(.secondary)
            Text(MediaInfo.formatTime(value))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .trailing)
        }
    }
}

// MARK: - 九宫格位置选择

struct PositionPicker: View {
    @Binding var position: CornerPosition
    static let grid: [[CornerPosition]] = [
        [.topLeft, .topCenter, .topRight],
        [.middleLeft, .center, .middleRight],
        [.bottomLeft, .bottomCenter, .bottomRight],
    ]
    var body: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0..<3, id: \.self) { r in
                GridRow {
                    ForEach(0..<3, id: \.self) { c in
                        let pos = Self.grid[r][c]
                        Button {
                            position = pos
                        } label: {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(position == pos ? Color.accentColor : Color.secondary.opacity(0.2))
                                .frame(width: 28, height: 18)
                        }
                        .buttonStyle(.plain)
                        .help(pos.label)
                    }
                }
            }
        }
    }
}

// MARK: - 文件选择行

struct FilePickerRow: View {
    let title: String
    @Binding var url: URL?
    var extensions: [String] = []

    var body: some View {
        HStack {
            Text(title)
            Text(url?.lastPathComponent ?? "未选择")
                .foregroundStyle(url == nil ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button("选择…") { pick() }
        }
    }

    private func pick() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if !extensions.isEmpty {
            panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
        }
        if panel.runModal() == .OK { url = panel.url }
    }
}

// MARK: - 滑杆行

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    let valueText: (Double) -> String

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            Slider(value: $value, in: range, step: step)
            Text(valueText(value))
                .font(.callout.monospacedDigit())
                .frame(width: 72, alignment: .trailing)
        }
    }
}