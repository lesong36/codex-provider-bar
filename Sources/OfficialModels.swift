import Foundation
import Darwin

enum OfficialModels {
    static func get(home:URL, provider:String = "openai") async throws -> [String] {
        try await Task.detached(priority:.userInitiated) { try read(home:home, provider:provider) }.value
    }
    private static func read(home:URL, provider:String) throws -> [String] {
        let fm=FileManager.default
        var candidates:[String]=[]
        for parent in ["/Applications",fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path] {
            for app in ["Codex.app","ChatGPT.app"] {
                candidates += [parent+"/"+app+"/Contents/Resources/codex-cli/bin/codex",parent+"/"+app+"/Contents/Resources/codex"]
            }
        }
        candidates += ["/opt/homebrew/bin/codex","/usr/local/bin/codex"]
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        candidates += path.split(separator: ":").filter { $0.hasPrefix("/") }.map { String($0) + "/codex" }
        guard let cli=candidates.first(where:{fm.isExecutableFile(atPath:$0)}) else { throw Problem("找不到 Codex app-server。请使用官方自动模型选择。") }
        return try read(home:home, cli:URL(fileURLWithPath:cli), provider:provider)
    }
    static func read(home:URL, cli:URL, provider:String = "openai") throws -> [String] {
        let process=Process(), input=Pipe(), output=Pipe()
        process.executableURL=cli;process.arguments=["app-server"]
        process.currentDirectoryURL=home
        var env=ProcessInfo.processInfo.environment;env["CODEX_HOME"]=home.path;process.environment=env
        process.standardInput=input;process.standardOutput=output;process.standardError=FileHandle.nullDevice
        try process.run()
        defer {
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
            try? output.fileHandleForReading.close()
        }
        let start=ProcessInfo.processInfo.systemUptime
        var buffer=Data()
        func call(_ id:Int?,_ method:String,_ params:[String:Any]) throws -> [String:Any] {
            var message:[String:Any]=["method":method,"params":params]
            if let id { message["id"]=id }
            var bytes=try JSONSerialization.data(withJSONObject:message);bytes.append(10)
            try input.fileHandleForWriting.write(contentsOf:bytes)
            guard let id else { return [:] }
            while ProcessInfo.processInfo.systemUptime-start<20 {
                while let newline=buffer.firstIndex(of:10) {
                    let row=Data(buffer[..<newline]);buffer.removeSubrange(...newline)
                    guard let obj=try? JSONSerialization.jsonObject(with:row) as? [String:Any],obj["id"] as? Int==id else { continue }
                    if obj["error"] != nil { throw Problem("Codex 拒绝模型发现，请检查版本与登录。") }
                    return obj["result"] as? [String:Any] ?? [:]
                }
                var descriptor=pollfd(fd:output.fileHandleForReading.fileDescriptor,events:Int16(POLLIN),revents:0)
                let result=poll(&descriptor,1,250)
                if result<0 { throw Problem("Codex 模型查询失败。") }
                if result==0 { continue }
                var chunk=[UInt8](repeating:0,count:8192)
                let n=chunk.withUnsafeMutableBytes { Darwin.read(descriptor.fd,$0.baseAddress,8192) }
                if n<=0 { throw Problem("Codex app-server 已退出。") }
                buffer.append(contentsOf:chunk.prefix(n))
                try require(buffer.count<=8*1024*1024,"官方模型响应过大。")
            }
            throw Problem("Codex 模型发现超时。")
        }
        _=try call(1,"initialize",["clientInfo":["name":"codexproviderbar","title":"CodexProviderBar","version":"3.0"],"capabilities":["experimentalApi":true]])
        _=try call(nil,"initialized",[:])
        var results:[String]=[],seen=Set<String>(),cursor:String?
        for i in 2...51 {
            var params:[String:Any]=["modelProvider":provider,"includeHidden":false,"limit":50]
            if let cursor { params["cursor"]=cursor }
            let r=try call(i,"model/list",params)
            for entry in r["data"] as? [[String:Any]] ?? [] {
                if let model=(entry["model"] ?? entry["id"]) as? String,entry["hidden"] as? Bool != true,seen.insert(model).inserted { results.append(model) }
            }
            cursor=r["nextCursor"] as? String
            if cursor==nil || cursor=="" { try require(!results.isEmpty,"官方模型清单为空。");return results }
        }
        throw Problem("官方模型清单分页过多。")
    }
}
