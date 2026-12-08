# FFmpegGUI

Mac 原生可视化 ffmpeg 工具。拖入视频 / 音频 → 选操作 → 填参数 → 预览命令 → 执行，全程无需手写命令行。

![平台](https://img.shields.io/badge/macOS-14%2B-blue) ![Swift](https://img.shields.io/badge/Swift-6-orange)

## 界面预览

主界面：左侧选操作、中间填参数、右侧看画面，底部实时显示将要执行的 ffmpeg 命令，确认无误再点「执行」。

![主界面](docs/screenshots/main.jpg)

裁剪片段：预览下方双滑块选区，支持帧级精确裁剪与流复制快速裁剪两种模式。

![裁剪片段](docs/screenshots/trim.jpg)

视频配乐：视频与音频同时导入会自动识别角色，音频选区可试听，偏移、淡入淡出、音量、时长对齐逐项可调。

![视频配乐](docs/screenshots/mix-audio.jpg)

任务队列：实时进度、日志、取消，完成后可直接在 Finder 中定位或打开输出文件。

![任务队列](docs/screenshots/job-queue.jpg)

## 功能

**基础**
- 转格式：MP4 / MOV / MKV / WebM 容器，H.264 / H.265（软件或 VideoToolbox 硬件编码）/ VP9 / 流复制，音频 AAC / MP3 / Opus
- 压缩 / 调质量：CRF 滑杆、速度预设、分辨率缩放、目标码率

**剪辑**
- 裁剪片段：预览下方双滑块选区，精确裁剪（帧级）或快速裁剪（流复制）
- 拼接：参数一致自动流复制（秒级），不一致统一重编码（自动缩放补齐、缺失音轨补静音）
- 变速：0.25x–4x，atempo 自动级联，音调不变、音画同步
- 转 GIF：区间 + 宽度 + 帧率，palettegen/paletteuse 两遍法保证色彩

**音频**
- 提取音频：MP3 / M4A / WAV / FLAC
- 静音 / 替换音轨：去音轨、外部音频替换（截断 / 补静音 / 循环）
- **视频配乐**：视频 + 音频同时拖入自动识别角色；音频源起止裁剪（可试听）、放置偏移、独立淡入淡出、配乐/原声音量、混音或替换、超长截断 / 循环铺满 / 播完即止；视频画面流复制不重编码

**画面**
- 画面调整：分辨率（含自定义）、帧率、旋转 / 翻转
- 图片水印：九宫格位置、宽度百分比、不透明度、边距
- 文字水印：中文支持、字号 / 颜色 / 位置 / 底框（需完整版 ffmpeg 的 drawtext）
- 字幕：内封软字幕（mov_text）或烧录硬字幕（需 libass）

**通用**
- 每个操作实时展示将执行的 ffmpeg 命令，可一键复制到终端
- 任务队列：实时进度（`-progress pipe:1`）、日志、取消、失败原因、完成后 Finder 定位 / 直接打开
- 输出自动加后缀、重名递增，绝不覆盖源文件
- AVPlayer 预览；系统不支持的格式自动生成临时预览代理（不影响输出质量）
- 设置：ffmpeg 路径（自动探测 Homebrew / usr/local）、默认输出目录

## 下载安装

到 [Releases](../../releases) 页面按芯片下载对应 DMG：

| 芯片 | 文件 |
|---|---|
| Apple Silicon（M 系列） | `FFmpegGUI-<version>-arm64.dmg` |
| Intel | `FFmpegGUI-<version>-x86_64.dmg` |

打开 DMG，把 FFmpegGUI 拖进 Applications 即可。应用未做 Apple 公证，首次打开请右键选择「打开」，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/FFmpegGUI.app
```

运行前需系统已安装 ffmpeg（`brew install ffmpeg`）。

## 从源码构建

仅需 Command Line Tools，无需完整 Xcode：

```bash
./Scripts/build_app.sh release arm64        # 产出 build/FFmpegGUI.app（本机原生）
./Scripts/build_app.sh release x86_64       # Intel 版
./Scripts/build_dmg.sh 1.0.0 arm64          # 产出 build/FFmpegGUI-1.0.0-arm64.dmg
./Scripts/build_dmg.sh 1.0.0 x86_64         # 产出 build/FFmpegGUI-1.0.0-x86_64.dmg
./Scripts/build_dmg.sh 1.0.0 all            # 两个包一次出齐
```

`build_dmg.sh` 会构建、ad-hoc 签名、打包压缩 DMG，并在收尾时重新挂载校验应用与签名，最后打印体积与 SHA256。

本地运行已构建的应用：

```bash
open build/FFmpegGUI.app
```

开发调试：

```bash
swift build && swift run FFmpegGUI
```

## 测试

```bash
swift test
```

- `CommandBuilderTests`：36 项单元测试，覆盖每个操作的参数构建、特殊字符文件名、变速级联、配乐滤镜组合、容器兼容校验、进度解析等
- `EndToEndTests`：真实 ffmpeg 端到端验证 —— 用 testsrc/sine 生成测试媒体，执行构建出的命令，ffprobe 校验时长 / 编码 / 分辨率 / 音轨，volumedetect 校验混音结果（本机 ffmpeg 缺少 drawtext/libass 时对应两项自动跳过）

## 架构

```
Sources/
├── FFmpegKit/            # 纯逻辑库（可独立测试）
│   ├── MediaInfo.swift        # ffprobe JSON 解析
│   ├── FFmpegLocator.swift    # ffmpeg/ffprobe 探测
│   ├── FFmpegCapabilities.swift # 滤镜能力运行时检测
│   ├── Operation.swift        # 13 类操作的参数模型
│   ├── CommandBuilder.swift   # 纯函数：参数 → ffmpeg 参数数组（不拼 shell）
│   ├── JobRunner.swift        # 串行队列、进度解析、日志、取消
│   └── OutputPath.swift       # 防覆盖输出路径
└── FFmpegGUI/            # SwiftUI 界面
    ├── AppModel.swift         # 媒体池、选择、参数、执行入口
    ├── PreviewController.swift # AVPlayer + 代理预览兜底
    ├── ContentView.swift      # 主界面 / 工作区 / 命令栏
    ├── OperationForms.swift   # 13 个操作表单
    ├── MediaBarView.swift     # 媒体卡片（缩略图、角色标记）
    ├── JobQueueView.swift     # 任务队列
    └── Controls.swift         # 双滑块、时间输入、九宫格等
```

设计要点：
- 命令以参数数组传给 `Process`，不经过 shell，天然支持空格 / 引号 / 中文文件名
- 「操作」是独立参数模型 + 纯函数构建器，新增操作只需加一个枚举分支和一个表单，为后续时间轴编辑预留扩展
- 本机 SDK 的 `@State` 是宏而 Command Line Tools 不含其插件，视图局部状态用 `@StateObject + Box` 等价实现（见 Controls.swift 注释）

## 已知限制

- 本机当前的 ffmpeg 为精简构建（无 libfreetype / libass），**文字水印**与**硬字幕**会在界面中明确提示不可用；执行 `brew reinstall ffmpeg` 换回官方完整构建后自动恢复，其余功能不受影响
- 第一版不含多轨时间轴剪辑与实时滤镜预览

## 许可证

[MIT](LICENSE) © 2026 一朵深渊
