# InkScreen

[简体中文](../README.md) · [macOS installer](https://github.com/Chenkai-rou/InkScreen/releases/download/v1.1.0/InkScreen-1.1-macOS-Universal.pkg) · [Windows installer](https://github.com/Chenkai-rou/InkScreen/releases/download/v1.1.0/InkScreen-1.1-Windows-x64-Setup.exe) · [Release notes and checksums](https://github.com/Chenkai-rou/InkScreen/releases/latest)

Circle a button on your screen, then ask Codex to change it. InkScreen captures the visible display under your pointer, preserving window overlap. Drawing blocks clicks on the underlying app.

<img src="assets/toolbar.png" width="528" alt="InkScreen annotation toolbar on macOS">

## Quick start

1. Install InkScreen and launch it. On macOS, allow screen recording. The macOS package supports macOS 14.2+ on Apple silicon and Intel. Windows requires x64 Windows 10 version 2004 or newer and .NET Framework 4.8. Both installers lack a distribution signature. The Windows build was cross-compiled and has not been run on Windows hardware. The app UI is in Chinese.
2. Restart Codex after setup. InkScreen registers a local MCP server and skill under `CODEX_HOME` or the default `~/.codex`. With multiple profiles, choose the folder containing `config.toml` from the InkScreen menu, then restart Codex.
3. Press **Control + Option + D** on Mac or **Ctrl + Alt + D** on Windows. Draw on the display, then ask “Use InkScreen to look at the button I just circled.” Keep sharing on until the toolbar shows 已读取 (read).
4. Press **Esc** to stop sharing and clear the in-memory images. Switching to mouse mode with the same modifiers and **M** hides your strokes but keeps sharing active.

Click the toolbar to change color, width, undo, clear or copy. Right-click to undo. Use the same modifiers with **C** to cycle colors, **W** for width, **Z** to undo, **X** to clear or **S** to copy. If the conversation cannot call tools, paste the copied image into chat.

## What gets shared

While sharing, the app refreshes a local frame about twice per second. The read-only `see_ink` tool can request a current frame, the most recent annotation, or the next stroke. There is no continuous video upload or microphone capture. The conversation client handles voice. This tool cannot move your pointer, click, type or start sharing.

The capture covers the **entire selected display**, including visible notifications. Other local processes running as your account may access the shared frames. Stopping clears the app cache, while images already sent to a conversation or copied to the clipboard remain there.

## Build on an Apple silicon Mac

Install Apple Command Line Tools. Run `./src/Mac/build.sh` for the universal package. For Windows, install NSIS and run `./src/Windows/prepare.sh` followed by `./src/Windows/build.sh`. Both packages are written to `outputs/`. See [technical notes](development.md) for the protocol and tests.

InkScreen is an independent project and is not affiliated with OpenAI.
