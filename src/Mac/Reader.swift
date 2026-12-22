import Foundation
@main struct Reader {
    static func get(_ command:UInt8) -> (String,Data?) {
        if command == 3 {
            let start = fetch(0).0.components(separatedBy:" #")
            guard start.count == 3 else {return (offline,nil)}
            let deadline = ProcessInfo.processInfo.systemUptime+8
            while ProcessInfo.processInfo.systemUptime < deadline {
                usleep(150000)
                let current = fetch(0).0.components(separatedBy:" #")
                guard current.count == 3, current[1] == start[1] else { return ("共享已结束。",nil) }
                if current[2] != start[2] {return fetch(2)}
            }
            return ("8 秒内没有新落笔。",nil)
        }
        for _ in 0..<6 {
            let value = fetch(command)
            if !value.0.hasPrefix("画面更新中") {return value}
            usleep(80000)
        }
        return fetch(command)
    }
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--status") { print(fetch(0).0); return }
        if let i = args.firstIndex(of:"--read"), args.count > i+1 {
            let (note,frame) = get(args.contains("--marked") ? 2 : 1)
            print(note)
            guard let frame else { exit(1) }
            do {
                umask(0o077)
                try frame.write(to:URL(fileURLWithPath:args[i+1]),options:.withoutOverwriting)
            } catch { print(error.localizedDescription); exit(2) }
            return
        }
        while let line = readLine() {
            autoreleasepool {
                guard let req = try? JSONSerialization.jsonObject(with:Data(line.utf8)) as? JSON,
                      let id = req["id"], let method = req["method"] as? String else { return }
                var reply: JSON = ["jsonrpc":"2.0","id":id]
                let params = req["params"] as? JSON ?? [:]
                switch method {
                case "initialize":
                    reply["result"] = ["protocolVersion":params["protocolVersion"] as? String ?? "2024-11-05",
                        "capabilities":["tools":JSON()], "serverInfo":["name":"ink-screen","version":"1.0.0"]]
                case "ping": reply["result"] = JSON()
                case "tools/list":
                    let schema:JSON = ["type":"object","properties":["frame":["type":"string","enum":["live","marked","status","next"],"description":"live 当前可见屏幕，marked 最近一次落笔时的画面，status 仅检查共享状态，next 在用户要求跟看时等下一笔，最多 8 秒。"]],"additionalProperties":false]
                    reply["result"] = ["tools":[["name":"see_ink","description":"Read the user's currently shared InkScreen display and pen annotations on request. 语音或文字中用户说看我画的、我圈的这里、看标注、看墨迹屏幕时使用。Only available during active sharing. For a new stroke call again.","inputSchema":schema,"annotations":["readOnlyHint":true,"openWorldHint":false,"destructiveHint":false]] as JSON]]
                case "tools/call":
                    let mode = (params["arguments"] as? JSON)?["frame"] as? String ?? "live"
                    guard params["name"] as? String == "see_ink", let command = ["status","live","marked","next"].firstIndex(of:mode) else {
                        reply["error"] = ["code":-32602,"message":"Invalid tool or frame"]; break
                    }
                    let (note,frame) = get(UInt8(command))
                    var content: [JSON] = [["type":"text","text":note]]
                    if let frame { content.append(["type":"image","mimeType":"image/jpeg","data":frame.base64EncodedString()]) }
                    reply["result"] = ["content":content,"isError":command != 0 && frame == nil]
                case "resources/list": reply["result"] = ["resources":[]]
                case "resources/templates/list": reply["result"] = ["resourceTemplates":[]]
                case "prompts/list": reply["result"] = ["prompts":[]]
                default: reply["error"] = ["code":-32601,"message":"Method not found"]
                }
                if var data = try? JSONSerialization.data(withJSONObject:reply,options:[.withoutEscapingSlashes]) {
                    data.append(10); FileHandle.standardOutput.write(data)
                }
            }
        }
    }
}
