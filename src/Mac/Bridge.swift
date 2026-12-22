import Foundation
import Darwin

typealias JSON = [String: Any]
let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/InkScreen")
let socketPath = base.appendingPathComponent(ProcessInfo.processInfo.arguments.contains("--test") ? "test.sock" : "view.sock").path
let offline = "画面未共享。打开 InkScreen，在目标屏幕上按 ⌃⌥D，然后保持共享。"
func address(_ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
    var a = sockaddr_un()
    a.sun_family = sa_family_t(AF_UNIX)
    let bytes = socketPath.utf8CString
    guard bytes.count <= MemoryLayout.size(ofValue: a.sun_path) else { return -1 }
    withUnsafeMutableBytes(of: &a.sun_path) { target in
        bytes.withUnsafeBytes { target.copyBytes(from: $0) }
    }
    let len = socklen_t(MemoryLayout<sockaddr_un>.size)
    a.sun_len = UInt8(len)
    return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, len) } }
}
func configure(_ fd: Int32) {
    var timeout = timeval(tv_sec: 4, tv_usec: 0)
    var one: Int32 = 1
    setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&one,4)
    for opt in [SO_RCVTIMEO, SO_SNDTIMEO] {
        setsockopt(fd,SOL_SOCKET,opt,&timeout,socklen_t(MemoryLayout<timeval>.size))
    }
}
@discardableResult func sendAll(_ fd: Int32, _ data: Data) -> Bool {
    data.withUnsafeBytes { raw in
        var sent = 0
        while sent < data.count {
            let n = Darwin.write(fd, raw.baseAddress! + sent, data.count-sent)
            if n <= 0 { return false }
            sent += n
        }
        return true
    }
}
final class Publisher {
    var listener: Int32 = -1
    func start(_ provide: @escaping (UInt8) -> (String,Data?)) -> Bool {
        do {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true, attributes: [.posixPermissions:0o700])
        } catch { return false }
        guard chmod(base.path,0o700) == 0 else { return false }
        let fd = socket(AF_UNIX,SOCK_STREAM,0)
        guard fd >= 0 else { return false }
        unlink(socketPath)
        guard address({ bind(fd,$0,$1) }) == 0, listen(fd,8) == 0 else { close(fd); return false }
        listener = fd
        DispatchQueue.global(qos:.utility).async {
            while true {
                let client = accept(fd,nil,nil)
                if client < 0 { break }
                DispatchQueue.global(qos:.utility).async {
                    defer { close(client) }
                    configure(client)
                    var uid: uid_t = 0, gid: gid_t = 0, command: UInt8 = 0
                    guard getpeereid(client,&uid,&gid) == 0, uid == getuid(),
                          Darwin.read(client,&command,1) == 1, command <= 2 else { return }
                    let (note,frame) = DispatchQueue.main.sync { provide(command) }
                    let header = note.replacingOccurrences(of:"\n",with:" ") + "\n"
                    sendAll(client,Data(header.utf8))
                    if let data = frame { sendAll(client,data) }
                }
            }
        }
        return true
    }
    func stop() {
        if listener >= 0 { close(listener); listener = -1; unlink(socketPath) }
    }
}
func fetch(_ command: UInt8) -> (String,Data?) {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return (offline,nil) }
    defer { close(fd) }
    configure(fd)
    guard address({ connect(fd,$0,$1) }) == 0, sendAll(fd,Data([command])) else { return (offline,nil) }
    var data = Data(), buf = [UInt8](repeating:0,count:65536)
    while data.count < 20_000_000 {
        let n = Darwin.read(fd,&buf,65536)
        if n < 0 { return ("读取超时，请重试。",nil) }
        if n == 0 { break }
        data.append(buf,count:n)
    }
    guard let end = data.firstIndex(of:10) else { return (offline,nil) }
    let note = String(decoding:data[..<end],as:UTF8.self)
    let img = data[(end+1)...]
    return (note,img.starts(with:[255,216]) && img.suffix(2) == Data([255,217]) ? Data(img) : nil)
}
