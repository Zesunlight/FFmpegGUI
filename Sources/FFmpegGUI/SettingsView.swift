import SwiftUI
import AppKit
import FFmpegKit

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsTab()
                .tabItem { Label("常规", systemImage: "gearshape") }
            AboutTab()
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .frame(width: 560, height: 420)
    }
}

// MARK: - 常规

private struct GeneralSettingsTab: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("ffmpegPath") private var ffmpegPath = ""
    @AppStorage("outputDir") private var outputDir = ""

    var body: some View {
        Form {
            Section("ffmpeg") {
                TextField("ffmpeg 路径（留空自动探测）", text: $ffmpegPath, prompt: Text("/opt/homebrew/bin/ffmpeg"))
                    .onSubmit { Task { await model.locateTools() } }
                HStack {
                    Button("选择…") {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseDirectories = false
                        panel.canChooseFiles = true
                        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin")
                        if panel.runModal() == .OK, let url = panel.url {
                            ffmpegPath = url.path
                            Task { await model.locateTools() }
                        }
                    }
                    Button("重新探测") { Task { await model.locateTools() } }
                    Spacer()
                }
                if let version = model.ffmpegVersion {
                    Label(version, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                if let error = model.locateError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Section("输出目录") {
                TextField("输出目录（留空 = 源文件所在目录）", text: $outputDir)
                HStack {
                    Button("选择…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.allowsMultipleSelection = false
                        if panel.runModal() == .OK, let url = panel.url {
                            outputDir = url.path
                        }
                    }
                    Button("恢复默认") { outputDir = "" }
                    Spacer()
                }
                Text("输出文件自动追加操作后缀，重名自动递增编号，绝不覆盖源文件。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(8)
    }
}

// MARK: - 关于

private struct AboutTab: View {
    @EnvironmentObject var model: AppModel

    private var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("FFmpegGUI")
                .font(.title2.bold())
            Text("版本 \(appVersion)")
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Text("Mac 上的可视化 ffmpeg 工具\n拖入文件，选操作，填参数，一键执行")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Divider()
                .frame(width: 240)
            HStack(spacing: 6) {
                Text("作者")
                    .foregroundStyle(.secondary)
                Link("Zesunlight", destination: URL(string: "https://github.com/Zesunlight")!)
            }
            .font(.callout)
            Link("github.com/Zesunlight", destination: URL(string: "https://github.com/Zesunlight")!)
                .font(.caption)
            if let version = model.ffmpegVersion {
                Text("基于 \(version)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }
}