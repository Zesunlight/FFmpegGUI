import Foundation

/// 输出路径建议：默认源目录 + 后缀，绝不覆盖源文件或已有文件。
public enum OutputPath {
    public static func suggest(input: URL, suffix: String, ext: String, directory: URL? = nil) -> URL {
        let dir = directory ?? input.deletingLastPathComponent()
        let base = input.deletingPathExtension().lastPathComponent
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent("\(base)_\(suffix).\(ext)")
        var index = 1
        while fm.fileExists(atPath: candidate.path) || candidate == input {
            candidate = dir.appendingPathComponent("\(base)_\(suffix)-\(index).\(ext)")
            index += 1
            if index > 9999 { break }
        }
        return candidate
    }
}