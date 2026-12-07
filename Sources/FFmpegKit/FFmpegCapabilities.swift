import Foundation

/// 运行时探测 ffmpeg 滤镜能力（精简构建可能缺少 drawtext / subtitles 等）。
public struct FFmpegCapabilities: Sendable {
    public let filters: Set<String>

    public init(filters: Set<String>) {
        self.filters = filters
    }

    public var hasDrawtext: Bool { filters.contains("drawtext") }
    public var hasSubtitles: Bool { filters.contains("subtitles") }

    public static func detect(tools: FFmpegTools) -> FFmpegCapabilities {
        guard let result = try? ProcessHelper.run(executable: tools.ffmpeg,
                                                  arguments: ["-hide_banner", "-filters"],
                                                  timeout: 15),
              result.status == 0 else {
            return FFmpegCapabilities(filters: [])
        }
        var names = Set<String>()
        for line in result.stdoutText.split(separator: "\n") {
            // 行格式: " T.. drawtext          V->V       Draw text on top of video frames..."
            let comps = line.split(separator: " ", omittingEmptySubsequences: true)
            if comps.count >= 2 {
                names.insert(String(comps[1]))
            }
        }
        return FFmpegCapabilities(filters: names)
    }
}

/// 系统字体探测（不同 macOS 版本字体路径不同）
public enum SystemFonts {
    public static func defaultChineseFont() -> String {
        let candidates = [
            "/System/Library/Fonts/PingFang.ttc",
            "/System/Library/Fonts/STHeiti Medium.ttc",
            "/System/Library/Fonts/Hiragino Sans GB.ttc",
            "/System/Library/Fonts/Helvetica.ttc",
        ]
        return candidates.first { FileManager.default.fileExists(atPath: $0) } ?? candidates[0]
    }
}