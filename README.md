<div align="center">

# InkScreen · 屏幕画笔

**在屏幕上圈出想改的地方，让 Codex 看懂你说的「这里」。**

[下载 macOS 版](https://github.com/Chenkai-rou/InkScreen/releases/download/v1.1.0/InkScreen-1.1-macOS-Universal.pkg) · [下载 Windows 版](https://github.com/Chenkai-rou/InkScreen/releases/download/v1.1.0/InkScreen-1.1-Windows-x64-Setup.exe) · [更新记录](https://github.com/Chenkai-rou/InkScreen/releases) · [English](docs/README.en.md)

<img src="docs/assets/toolbar.png" width="528" alt="macOS 画笔工具栏，带八种颜色、笔宽、撤销、清空、复制和关闭按钮">

</div>

在浏览器里发现按钮太宽？按下快捷键，圈住它，然后在 Codex 里说：

> 看我刚圈的按钮。保留文字，把左右留白各减 8 像素。

<table>
<tr>
<td align="center" width="38%"><img src="docs/assets/marked.png" width="260" alt="读图实测局部，橙色圈住蓝色按钮，红线标在按钮下方"><br><sub>macOS 读图实测，局部裁切</sub></td>
<td>

InkScreen 采集鼠标所在显示器的可见画面，保留窗口遮挡关系，再合成你的笔迹。画笔模式会拦住点击，圈按钮时不会按下它。

Codex 可按需读取**当前画面**或**最近一次落笔快照**。切回聊天窗口后，仍可让它看刚才的标注。共享结束后两张图都会清空。

</td>
</tr>
</table>

## 安装

| 平台 | 安装包 | 要求 |
| --- | --- | --- |
| macOS | [Universal · .pkg](https://github.com/Chenkai-rou/InkScreen/releases/download/v1.1.0/InkScreen-1.1-macOS-Universal.pkg) | macOS 14.2 或更新，Apple 芯片或 Intel |
| Windows | [x64 · Setup.exe](https://github.com/Chenkai-rou/InkScreen/releases/download/v1.1.0/InkScreen-1.1-Windows-x64-Setup.exe) | Windows 10 2004 或更新、Windows 11，.NET Framework 4.8 |

两个安装包均未使用发行证书签名，系统可能弹出警告。[查看 SHA-256 校验值](https://github.com/Chenkai-rou/InkScreen/releases/download/v1.1.0/SHA256SUMS.txt)。Windows 版由 macOS 交叉编译，尚未在 Windows 实机验证。

1. **安装并打开 InkScreen。** Mac 首次使用需允许屏幕录制。Windows 安装完后可从系统托盘找到笔尖图标。
2. **完全退出并重启 Codex。** Mac 在首次打开时、Windows 在安装时注册本地 MCP 工具和配套技能。InkScreen 无需单独的 API Key。
3. **在要修改的项目中打开对话。** 在目标屏幕上开启共享并画圈，用文字或支持工具调用的语音对话说明要求。看到「已读取」后，可以按 <kbd>Esc</kbd> 结束。

## 只记两个键位

| 动作 | macOS | Windows |
| --- | --- | --- |
| 开启画笔与共享，再按一次结束 | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>D</kbd> | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>D</kbd> |
| 停止共享并清空 | <kbd>Esc</kbd> | <kbd>Esc</kbd> |

颜色、粗细、鼠标模式、撤销、清空和复制都能点工具栏。右键撤销一笔，拖动工具栏左端可移动它。**鼠标模式会暂时隐藏笔迹，屏幕仍在共享。**

<details>
<summary>展开其他快捷键</summary>

| 功能 | macOS | Windows |
| --- | --- | --- |
| 八色轮换 | ⌃⌥C | Ctrl + Alt + C |
| 三档笔宽 | ⌃⌥W | Ctrl + Alt + W |
| 画笔与鼠标切换 | ⌃⌥M | Ctrl + Alt + M |
| 撤销一笔 | ⌃⌥Z | Ctrl + Alt + Z |
| 清空笔迹 | ⌃⌥X | Ctrl + Alt + X |
| 复制当前截图 | ⌃⌥S | Ctrl + Alt + S |

</details>

## Codex 能看到什么？

- **开启共享期间**，本地画面约每半秒刷新一次。Codex 调用工具时才收到图像，也能按要求等待下一笔。画面不会作为连续视频自动发到每轮对话。
- **范围是整个显示器**，包括其他可见窗口和通知。开始前请隐藏敏感内容。受保护的内容可能显示为空白。
- **读图工具只读**，无法替你开启共享、点击或输入。InkScreen 不录音，语音由对话客户端处理。同一系统账户下的其他本地程序也可能访问共享接口。
- **停止后**，应用释放画面缓存。已进入对话或复制到剪贴板的图片不会被撤回。

## 找不到画面？

先保持共享，告诉 Codex「用 InkScreen 的 see_ink 看我刚圈的地方」。多配置用户可从菜单栏或系统托盘选择「连接其他 Codex 配置目录」，选中含 `config.toml` 的目录并重启 Codex。若当前语音模式无法调用工具，点「复制」并将截图粘贴到对话。

[连接与卸载指南](docs/setup.md) · [构建与测试](docs/development.md) · [提交问题](https://github.com/Chenkai-rou/InkScreen/issues/new)

InkScreen 是独立开发的桌面工具，与 OpenAI 无隶属关系。
