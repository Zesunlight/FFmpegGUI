import Foundation

public enum FFprobeService {
    public enum ProbeError: LocalizedError {
        case failed(String)
        case badOutput

        public var errorDescription: String? {
            switch self {
            case .failed(let msg): return "无法读取媒体信息：\(msg)"
            case .badOutput: return "ffprobe 输出解析失败"
            }
        }
    }

    public static func probe(url: URL, ffprobe: URL) throws -> MediaInfo {
        let result = try ProcessHelper.run(
            executable: ffprobe,
            arguments: ["-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", url.path],
            timeout: 30
        )
        guard result.status == 0 else {
            throw ProbeError.failed(url.lastPathComponent)
        }
        guard let output = try? JSONDecoder().decode(FFProbeOutput.self, from: result.stdout) else {
            throw ProbeError.badOutput
        }
        return MediaInfo(url: url, probe: output)
    }
}