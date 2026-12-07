FFmpegGUI 1.0.0 —— Mac 原生可视化 ffmpeg 工具的首个发布版。拖入视频 / 音频，选操作、填参数、预览命令、直接跑，全程不用手写命令行。

## 下载

| 你的 Mac | 下载 | 大小 |
|---|---|---|
| Apple Silicon（M1 / M2 / M3 / M4） | `FFmpegGUI-1.0.0-arm64.dmg` | 2.6 MB |
| Intel（x86_64） | `FFmpegGUI-1.0.0-x86_64.dmg` | 2.9 MB |

判断方法：左上角  →「关于本机」，看「芯片」一行。Apple M 系列选第一个，Intel Core 选第二个。

安装：打开 DMG，把 FFmpegGUI 拖进 Applications 文件夹即可。

## 首次打开被拦住了？

这个版本没有经过 Apple 公证（无付费开发者证书，ad-hoc 签名），从网上下载后 Gatekeeper 会提示「无法打开」或「已损坏」。按下面任一方式处理：

- 图形界面：在「应用程序」里 **右键点 FFmpegGUI → 打开 → 再点「打开」**（只需一次）
- 终端一行命令：

```bash
xattr -dr com.apple.quarantine /Applications/FFmpegGUI.app
```

如果提示「已损坏，无法打开」，通常就是 quarantine 标记导致的，上面这条命令同样能解决。

## 系统要求

- macOS 14.0 或更高
- **需要本机已安装 ffmpeg**：`brew install ffmpeg`。App 会自动探测 Homebrew / `/usr/local` 路径，也可在设置里手动指定。文字水印（drawtext）与硬字幕烧录（libass）需要官方完整构建的 ffmpeg。

## 校验

```bash
shasum -a 256 FFmpegGUI-1.0.0-arm64.dmg
# a14c797a77d6b186d3addfcc9e1c559599afe98440a812d9baf733dce5c5acb8

shasum -a 256 FFmpegGUI-1.0.0-x86_64.dmg
# e9207a6a5967497a197d65899261ea7afc9ff41ad501ec2d7d82303b88039efa
```

## 这个版本能做什么

- **转格式**：MP4 / MOV / MKV / WebM，H.264 / H.265（含 VideoToolbox 硬件编码）/ VP9 / 流复制，音频 AAC / MP3 / Opus
- **压缩调质量**：CRF 滑杆、速度预设、分辨率缩放、目标码率
- **剪辑**：双滑块精确裁剪（帧级或流复制）、自动判断可否流复制的拼接、0.25x–4x 变速、两遍法转 GIF
- **音频**：提取音频，静音 / 替换音轨，视频配乐（起止裁剪、偏移、独立淡入淡出、混音或替换、循环铺满）
- **画面**：分辨率 / 帧率 / 旋转翻转、图片水印、文字水印、软字幕内封或硬字幕烧录
- **通用**：实时显示将执行的 ffmpeg 命令并可复制、任务队列（进度 / 日志 / 取消 / 完成后定位文件）、输出自动加后缀不覆盖源文件、AVPlayer 预览与自动代理

## 已知限制

- 未签名公证，首次打开需按上文放行
- x86_64 版为交叉编译产物，尚未在真实 Intel 机器上实机验证；如遇问题请反馈
- 第一版不含多轨时间轴剪辑与实时滤镜预览
