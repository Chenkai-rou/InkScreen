# 构建与测试

[返回首页](../README.md) · [安装和排查](setup.md)

## 从源码打包

当前脚本以 **Apple 芯片 Mac** 为构建主机。从仓库根目录运行。构建产物写入 `outputs/`，工具链和中间文件均由 Git 忽略。建议在干净的工作目录构建。

### macOS

需要 Apple Command Line Tools 和包含 ScreenCaptureKit 的 macOS SDK。脚本分别编译 arm64 与 x86_64 程序，再合并架构并生成仅面向当前用户的安装包。应用为本地临时签名，安装包没有发行证书签名。

```sh
./src/Mac/build.sh
python3 tests/check_reader.py
```

### Windows x64

安装 NSIS，确保 `makensis` 在 PATH 中。准备脚本从 Microsoft 和 NuGet 下载 .NET 8.0.19 的 macOS arm64 运行时、Roslyn 4.11.0 和 .NET Framework 4.8 引用程序集。构建脚本交叉编译两个 Windows 程序并调用 NSIS。

```sh
./src/Windows/prepare.sh
./src/Windows/build.sh
```

在 Windows 机器安装后可用 Python 3 运行以下检查。仅测试标准输入输出接口，不验证桌面采集。

```powershell
python tests/check_reader.py "$env:LOCALAPPDATA\Programs\InkScreen\ink-reader.exe"
```

## 从画笔到对话

| 职责 | macOS | Windows |
| --- | --- | --- |
| 快捷键、屏幕采集和状态 | [main.swift](../src/Mac/main.swift) | [Ink.cs](../src/Windows/Ink.cs) |
| 画布和工具栏 | [Ink.swift](../src/Mac/Ink.swift) | [Native.cs](../src/Windows/Native.cs) |
| 本地进程通信 | [Bridge.swift](../src/Mac/Bridge.swift) | [Pipe.cs](../src/Windows/Pipe.cs) |
| MCP 标准输入输出 | [Reader.swift](../src/Mac/Reader.swift) | [Reader.cs](../src/Windows/Reader.cs) |
| Codex 配置 | [Connect.swift](../src/Mac/Connect.swift) | [Setup.cs](../src/Windows/Setup.cs) |

主进程在内存中保存画面和笔迹。读图进程 `ink-reader` 通过 macOS Unix 域套接字或 Windows 命名管道请求帧，再通过标准输入输出为 Codex 提供 MCP 工具。主进程不会启动网络监听器。

### `ink_screen` → `see_ink`

| `frame` | 返回内容 |
| --- | --- |
| `status` | 文本形式的共享状态，不取图 |
| `live`（默认） | 当前可见画面，鼠标模式下不含笔迹 |
| `marked` | 最近一次有效标注快照，可在切到其他窗口后使用 |
| `next` | 等待下次落笔，最长约 8 秒。共享结束或超时即返回 |

图像响应包含文本和 JPEG。笔迹边界以显示器左上角为原点，顺序是左、上、右、下。macOS 用逻辑点，Windows 用像素。图像长边最多 2048 像素。将坐标映射到图像时，分别按图像和显示器的宽高比例换算。

## 人工回归检查

在不含私人信息的测试桌面上进行。缺陷报告请写明操作系统版本、缩放比例、显示器布局和复现步骤。

- 让两个窗口部分重叠，确认读图只包含露出的区域。在副屏开启共享，确认读图范围与指针所在屏幕一致。
- 在测试按钮上画圈，确认底层按钮未触发。换色、撤销、清空，检查画面与笔迹坐标。
- 切换到鼠标模式，再点同一按钮。确认按钮能触发，`marked` 仍能读取标注而 `live` 显示当前画面。
- 请求 `next` 后落笔，检查结果。再次请求并按 Esc，检查旧会话无画面返回。
- 结束共享，确认 `status` 报告未共享，`live` 和 `marked` 均不再返回图片。

提交变更前运行对应平台的检查，并注明没有验证的部分。请勿提交真实桌面截图、Codex 配置或安装包。
