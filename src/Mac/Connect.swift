import Cocoa

enum LinkFailure:Error {case message(String)}
extension Ink {
    @objc func selectCodexHome(){
        let dialog = NSOpenPanel()
        dialog.title = "选择 Codex 配置目录（包含 config.toml）"
        dialog.prompt = "连接 Codex"
        dialog.canChooseFiles = false
        dialog.canChooseDirectories = true
        dialog.showsHiddenFiles = true
        dialog.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        NSApp.activate(ignoringOtherApps:true)
        if dialog.runModal() == .OK, let url = dialog.url {
            guard FileManager.default.fileExists(atPath:url.appendingPathComponent("config.toml").path) || url.lastPathComponent == ".codex" else {
                report("所选文件夹里没有 config.toml。请重新选择。")
                return
            }
            connectCodex(url)
        }
    }
    func report(_ info:String){
        let alert = NSAlert()
        alert.messageText = "InkScreen · Codex"
        alert.informativeText = info
        alert.addButton(withTitle:"好")
        NSApp.activate(ignoringOtherApps:true)
        alert.runModal()
    }
    func linkOnFirstOpen(){
        guard !prefs.bool(forKey:"codexLinked11") else {return}
        let env = ProcessInfo.processInfo.environment["CODEX_HOME"] ?? ""
        let home = env.isEmpty ? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex") : URL(fileURLWithPath:env)
        connectCodex(home, silent:true)
    }
    func connectCodex(_ home:URL,silent:Bool = false){
        let bundle = Bundle.main.bundleURL
        let reader = bundle.appendingPathComponent("Contents/MacOS/ink-reader").path
        let resource = bundle.appendingPathComponent("Contents/Resources/ink-screen/SKILL.md")
        DispatchQueue.global(qos:.userInitiated).async {
            do {
                let fm = FileManager.default
                let config = home.appendingPathComponent("config.toml")
                let skill = home.appendingPathComponent("skills/ink-screen/SKILL.md")
                let locations = ["/Applications/ChatGPT.app","/Applications/Codex.app",fm.homeDirectoryForCurrentUser.path+"/Applications/Codex.app",fm.homeDirectoryForCurrentUser.path+"/Applications/ChatGPT.app"]
                let binaries = locations.flatMap {[$0+"/Contents/Resources/codex-cli/bin/codex",$0+"/Contents/Resources/codex"]} + ["/opt/homebrew/bin/codex","/usr/local/bin/codex"]
                try fm.createDirectory(at:home,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                let text = fm.fileExists(atPath:config.path) ? try String(contentsOf:config,encoding:.utf8) : ""
                if text.range(of:#"(?m)^\s*\[\s*mcp_servers\s*\.\s*['"]?ink_screen['"]?\s*[.\]]"#,options:.regularExpression) != nil {
                    if !text.contains(reader) {throw LinkFailure.message("已有同名 ink_screen 配置，未替换。请检查 Codex 设置。")}
                } else if let cli = binaries.first(where:{fm.isExecutableFile(atPath:$0)}) {
                    let job = Process()
                    job.executableURL = URL(fileURLWithPath:cli)
                    job.arguments = ["mcp","add","ink_screen","--",reader]
                    job.environment = ProcessInfo.processInfo.environment.merging(["CODEX_HOME":home.path]) { _,new in new }
                    job.currentDirectoryURL = home
                    job.standardOutput = FileHandle.nullDevice; job.standardError = FileHandle.nullDevice
                    try job.run(); job.waitUntilExit()
                    guard job.terminationStatus == 0 else {throw LinkFailure.message("Codex 注册未完成，请从菜单栏重新选择配置目录。")}
                } else {
                    let escaped = try JSONEncoder().encode(reader)
                    let block = "\n[mcp_servers.ink_screen]\ncommand = "+String(decoding:escaped,as:UTF8.self).replacingOccurrences(of:"\\/",with:"/")+"\n"
                    let fd = open(config.path,O_WRONLY|O_APPEND|O_CREAT|O_NOFOLLOW,0o600)
                    guard fd >= 0 else {throw LinkFailure.message("配置无法写入。")}
                    let n = block.withCString { Darwin.write(fd,$0,block.utf8.count) }
                    close(fd)
                    if n != block.utf8.count {throw LinkFailure.message("无法写入 Codex 配置。")}
                }
                if !fm.fileExists(atPath:skill.path) {
                    try fm.createDirectory(at:skill.deletingLastPathComponent(),withIntermediateDirectories:true)
                    try fm.copyItem(at:resource,to:skill)
                }
                DispatchQueue.main.async {
                    self.prefs.set(true,forKey:"codexLinked11")
                    if !silent {self.report("已配置读图工具。请重启 Codex 加载。")}
                }
            } catch {
                let reason:String
                if case LinkFailure.message(let s) = error {reason = s} else {reason = error.localizedDescription}
                DispatchQueue.main.async {self.report(reason+"\n仍可使用画笔和复制截图。")}
            }
        }
    }
}
