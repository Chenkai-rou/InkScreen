# 连接、检查和卸载

[返回首页](../README.md)

## 找到正确的配置

InkScreen 用启动进程获得的 `CODEX_HOME`，没有设置时使用当前用户目录下的 `.codex`。从图形界面启动的程序可能没有继承终端里的环境变量。若使用多个配置，先停止共享，再从菜单栏或托盘的「连接其他 Codex 配置目录」选择包含 `config.toml` 的文件夹。修改后请重启 Codex。

| 系统 | 应用目录 | 自动注册时机 |
| --- | --- | --- |
| macOS | `~/Applications/InkScreen.app` | 首次打开 |
| Windows | `%LOCALAPPDATA%\Programs\InkScreen` | 运行安装程序 |

接入时会尝试在 `config.toml` 注册 `mcp_servers.ink_screen`，并在 `skills/ink-screen/SKILL.md` 写入使用说明。若已有同名配置，先检查读图程序的路径。不要将整个 Codex 配置文件贴到公开的 Issue。

## 快速定位问题

**工具栏没有出现。** 从菜单栏或托盘手动启动，以排除快捷键冲突。在 Mac 上还要检查「系统设置 → 隐私与安全性 → 屏幕与系统音频录制」，更新后可能需要重新授权并重开应用。

**工具栏存在，但对话看不到。** 先执行下方对应平台的命令。它只读共享状态，不返回图像。若显示共享中，检查目标 Codex 配置中的工具是否启用，再打开一个支持工具的对话。看到「已读取」只表示有本地调用方取到了图像。

macOS 终端

```sh
"$HOME/Applications/InkScreen.app/Contents/MacOS/ink-reader" --status
```

Windows PowerShell

```powershell
& "$env:LOCALAPPDATA\Programs\InkScreen\ink-reader.exe" --status
```

**对话只看到聊天窗口。** 保持共享，请求「看我最近一次落笔的快照」，对应 `marked` 模式。切回鼠标模式后，当前画面不会显示旧笔迹。停止共享或清空笔迹后，旧快照无法恢复。

**对话无法调用工具。** 点击工具栏里的复制按钮，再粘贴到输入框。可选的技能回退方式会在工作目录写入临时 JPEG，读取后应清除。若操作中断，请检查残留的临时文件。

## 卸载

1. 停止共享，退出 InkScreen 和 Codex。
2. Windows 从「已安装的应用」卸载。卸载器尝试移除自己添加且保持原样的配置。Mac 将个人应用程序目录中的 InkScreen 移入废纸篓。
3. 逐一检查曾连接的配置目录。如有残留，仅移除指向本应用的 `[mcp_servers.ink_screen]` 配置和对应的 `skills/ink-screen` 技能目录。保留其他工具和个人改动。
4. 再次打开 Codex。已发送到对话的内容仍遵循对话服务的保留设置。
