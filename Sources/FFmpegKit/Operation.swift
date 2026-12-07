import Foundation

// MARK: - 操作种类

public enum OperationKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case convert, compress, trim, concat, extractAudio, speed
    case imageWatermark, textWatermark, subtitles, adjust, gif
    case audioTrack, mixAudio

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .convert: return "转格式"
        case .compress: return "压缩 / 调质量"
        case .trim: return "裁剪片段"
        case .concat: return "拼接"
        case .extractAudio: return "提取音频"
        case .speed: return "变速"
        case .imageWatermark: return "图片水印"
        case .textWatermark: return "文字水印"
        case .subtitles: return "字幕"
        case .adjust: return "画面调整"
        case .gif: return "转 GIF"
        case .audioTrack: return "静音 / 替换音轨"
        case .mixAudio: return "视频配乐"
        }
    }

    public var subtitle: String {
        switch self {
        case .convert: return "容器与编码转换"
        case .compress: return "CRF / 分辨率 / 码率"
        case .trim: return "按起止时间截取"
        case .concat: return "多段首尾相连"
        case .extractAudio: return "导出 mp3 / wav 等"
        case .speed: return "0.25x – 4x 音画同步"
        case .imageWatermark: return "Logo / 图片叠加"
        case .textWatermark: return "文字叠加"
        case .subtitles: return "内封或烧录"
        case .adjust: return "分辨率 / 帧率 / 旋转"
        case .gif: return "区间转高质量 GIF"
        case .audioTrack: return "去音轨 / 换音轨"
        case .mixAudio: return "音频渲染进视频"
        }
    }

    public var icon: String {
        switch self {
        case .convert: return "arrow.triangle.2.circlepath"
        case .compress: return "arrow.down.right.and.arrow.up.left"
        case .trim: return "scissors"
        case .concat: return "rectangle.on.rectangle"
        case .extractAudio: return "waveform"
        case .speed: return "speedometer"
        case .imageWatermark: return "photo"
        case .textWatermark: return "signature"
        case .subtitles: return "captions.bubble"
        case .adjust: return "slider.horizontal.3"
        case .gif: return "film"
        case .audioTrack: return "speaker.slash"
        case .mixAudio: return "music.note.list"
        }
    }

    public var category: String {
        switch self {
        case .convert, .compress: return "基础"
        case .trim, .concat, .speed, .gif: return "剪辑"
        case .extractAudio, .audioTrack, .mixAudio: return "音频"
        case .adjust, .imageWatermark, .textWatermark, .subtitles: return "画面"
        }
    }

    public static var categories: [String] { ["基础", "剪辑", "音频", "画面"] }

    /// 输出文件后缀
    public var outputSuffix: String {
        switch self {
        case .convert: return "conv"
        case .compress: return "compressed"
        case .trim: return "trim"
        case .concat: return "joined"
        case .extractAudio: return "audio"
        case .speed: return "speed"
        case .imageWatermark: return "wm"
        case .textWatermark: return "text"
        case .subtitles: return "sub"
        case .adjust: return "adjusted"
        case .gif: return "gif"
        case .audioTrack: return "audiotrack"
        case .mixAudio: return "bgm"
        }
    }
}

// MARK: - 通用枚举

public enum VideoEncoderChoice: String, CaseIterable, Identifiable, Sendable {
    case copy, x264, x265, hw264, hw265, vp9
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .copy: return "不重编码（流复制）"
        case .x264: return "H.264（libx264）"
        case .x265: return "H.265（libx265）"
        case .hw264: return "H.264 硬件编码（VideoToolbox）"
        case .hw265: return "H.265 硬件编码（VideoToolbox）"
        case .vp9: return "VP9（libvpx-vp9）"
        }
    }
}

public enum AudioEncoderChoice: String, CaseIterable, Identifiable, Sendable {
    case copy, aac, mp3, opus, none
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .copy: return "不重编码（流复制）"
        case .aac: return "AAC"
        case .mp3: return "MP3"
        case .opus: return "Opus"
        case .none: return "移除音频"
        }
    }
}

public enum ContainerChoice: String, CaseIterable, Identifiable, Sendable {
    case mp4, mov, mkv, webm
    public var id: String { rawValue }
    public var label: String { rawValue.uppercased() }
}

public enum PresetChoice: String, CaseIterable, Identifiable, Sendable {
    case ultrafast, veryfast, medium, slow
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .ultrafast: return "ultrafast（最快）"
        case .veryfast: return "veryfast（很快）"
        case .medium: return "medium（均衡）"
        case .slow: return "slow（高压缩比）"
        }
    }
}

public enum ScaleChoice: String, CaseIterable, Identifiable, Sendable {
    case original, p1080, p720, p480
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .original: return "保持原分辨率"
        case .p1080: return "最高 1080p"
        case .p720: return "最高 720p"
        case .p480: return "最高 480p"
        }
    }
    public var maxHeight: Int? {
        switch self {
        case .original: return nil
        case .p1080: return 1080
        case .p720: return 720
        case .p480: return 480
        }
    }
}

public enum CornerPosition: String, CaseIterable, Identifiable, Sendable {
    case topLeft, topCenter, topRight, middleLeft, center, middleRight, bottomLeft, bottomCenter, bottomRight
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .topLeft: return "左上"
        case .topCenter: return "上中"
        case .topRight: return "右上"
        case .middleLeft: return "左中"
        case .center: return "居中"
        case .middleRight: return "右中"
        case .bottomLeft: return "左下"
        case .bottomCenter: return "下中"
        case .bottomRight: return "右下"
        }
    }
}

// MARK: - 各操作参数

public struct ConvertParams: Equatable, Sendable {
    public var container: ContainerChoice = .mp4
    public var videoEncoder: VideoEncoderChoice = .x264
    public var crf: Double = 23
    public var preset: PresetChoice = .medium
    public var hwBitrateMbps: Double = 6
    public var audioEncoder: AudioEncoderChoice = .aac
    public var audioBitrateKbps: Int = 192
    public init() {}
}

public struct CompressParams: Equatable, Sendable {
    public var encoder: VideoEncoderChoice = .x264
    public var crf: Double = 26
    public var preset: PresetChoice = .medium
    public var scale: ScaleChoice = .original
    public var hwBitrateMbps: Double = 4
    public var audioBitrateKbps: Int = 128
    public init() {}
}

public struct TrimParams: Equatable, Sendable {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case precise, fast
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .precise: return "精确裁剪（重编码，帧级准确）"
            case .fast: return "快速裁剪（流复制，关键帧对齐）"
            }
        }
    }
    public var start: Double = 0
    public var end: Double = 0
    public var mode: Mode = .precise
    public init() {}
}

public struct ConcatParams: Equatable, Sendable {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case auto, fast, reencode
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .auto: return "自动（参数一致时流复制）"
            case .fast: return "强制流复制（要求参数一致）"
            case .reencode: return "统一重编码（兼容不同参数）"
            }
        }
    }
    public var mode: Mode = .auto
    public init() {}
}

public struct ExtractAudioParams: Equatable, Sendable {
    public enum Format: String, CaseIterable, Identifiable, Sendable {
        case mp3, m4a, wav, flac
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .mp3: return "MP3（通用）"
            case .m4a: return "M4A / AAC（苹果生态）"
            case .wav: return "WAV（无损未压缩）"
            case .flac: return "FLAC（无损压缩）"
            }
        }
        public var fileExtension: String { rawValue }
    }
    public var format: Format = .mp3
    public var bitrateKbps: Int = 192
    public init() {}
}

public struct SpeedParams: Equatable, Sendable {
    public var factor: Double = 1.5
    public var removeAudio: Bool = false
    public init() {}
}

public struct ImageWatermarkParams: Equatable, Sendable {
    public var imageURL: URL?
    public var position: CornerPosition = .bottomRight
    public var margin: Int = 20
    public var widthPercent: Double = 15
    public var opacity: Double = 1.0
    public init() {}
}

public struct TextWatermarkParams: Equatable, Sendable {
    public var text: String = ""
    public var fontSize: Int = 36
    public var color: String = "white"
    public var position: CornerPosition = .bottomRight
    public var margin: Int = 24
    public var opacity: Double = 1.0
    public var box: Bool = false
    public var fontPath: String = "/System/Library/Fonts/PingFang.ttc"
    public init() {}
}

public struct SubtitlesParams: Equatable, Sendable {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case soft, hard
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .soft: return "内封软字幕（可开关，不重编码）"
            case .hard: return "烧录硬字幕（渲染进画面）"
            }
        }
    }
    public var subtitleURL: URL?
    public var mode: Mode = .soft
    public init() {}
}

public struct AdjustParams: Equatable, Sendable {
    public enum Rotation: String, CaseIterable, Identifiable, Sendable {
        case none, cw90, ccw90, r180, hflip, vflip
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .none: return "不旋转"
            case .cw90: return "顺时针 90°"
            case .ccw90: return "逆时针 90°"
            case .r180: return "旋转 180°"
            case .hflip: return "水平翻转"
            case .vflip: return "垂直翻转"
            }
        }
    }
    public var scale: ScaleChoice = .original
    public var customWidth: Int = 1280
    public var customHeight: Int = 720
    public var useCustomSize: Bool = false
    public var fps: Int = 0   // 0 = 保持原帧率
    public var rotation: Rotation = .none
    public init() {}
}

public struct GifParams: Equatable, Sendable {
    public var start: Double = 0
    public var end: Double = 3
    public var width: Int = 480
    public var fps: Int = 12
    public init() {}
}

public struct AudioTrackParams: Equatable, Sendable {
    public enum Action: String, CaseIterable, Identifiable, Sendable {
        case remove, replace
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .remove: return "移除音轨（静音）"
            case .replace: return "替换为外部音频"
            }
        }
    }
    public enum Align: String, CaseIterable, Identifiable, Sendable {
        case trimToVideo, padSilence, loop
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .trimToVideo: return "以视频为准（音频超长截断）"
            case .padSilence: return "音频不足补静音"
            case .loop: return "音频循环铺满视频"
            }
        }
    }
    public var action: Action = .remove
    public var align: Align = .trimToVideo
    public init() {}
}

public struct MixAudioParams: Equatable, Sendable {
    public enum MixMode: String, CaseIterable, Identifiable, Sendable {
        case mix, replace
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .mix: return "与原声混音"
            case .replace: return "替换原声"
            }
        }
    }
    public enum Tail: String, CaseIterable, Identifiable, Sendable {
        case truncate, loop, stop
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .truncate: return "超出视频长度自动截断"
            case .loop: return "循环铺满到视频结尾"
            case .stop: return "播完即止（可长于视频）"
            }
        }
    }
    public var audioStart: Double = 0
    public var audioEnd: Double = 0     // 0 = 到音频结尾（导入时自动填充）
    public var offset: Double = 0       // 音频出现在视频时间轴上的位置（秒）
    public var fadeIn: Double = 0
    public var fadeOut: Double = 0
    public var audioVolume: Double = 1.0
    public var originalVolume: Double = 1.0
    public var mode: MixMode = .mix
    public var tail: Tail = .truncate
    public init() {}
}

/// 全部操作的参数集合（AppModel 持有，表单直接绑定）
public struct OperationParams: Equatable, Sendable {
    public var convert = ConvertParams()
    public var compress = CompressParams()
    public var trim = TrimParams()
    public var concat = ConcatParams()
    public var extractAudio = ExtractAudioParams()
    public var speed = SpeedParams()
    public var imageWatermark = ImageWatermarkParams()
    public var textWatermark = TextWatermarkParams()
    public var subtitles = SubtitlesParams()
    public var adjust = AdjustParams()
    public var gif = GifParams()
    public var audioTrack = AudioTrackParams()
    public var mixAudio = MixAudioParams()
    public init() {}
}