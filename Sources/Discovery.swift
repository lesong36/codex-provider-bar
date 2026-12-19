import Foundation
import CryptoKit

func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

struct ModelItem: Identifiable {
    let id: String
    let name: String
    let metadata: [String: Any]?
    var cache: [String: Any] { ["id": id, "name": name, "metadata": metadata.map { $0 as Any } ?? NSNull()] }
}
enum Discovery {
    static func normalize(_ input: String) -> String {
        let raw = input.trimmed
        guard let c = URLComponents(string: raw), c.scheme == "https", c.host?.lowercased() == "api.aicodewith.ai",
              c.port == nil, c.user == nil, c.password == nil, c.query == nil, c.fragment == nil else { return raw }
        let path = c.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return ["","v1","chatgpt/v1","v1/responses","chatgpt/v1/responses","v1/models","chatgpt/v1/models"].contains(path)
            ? "https://api.aicodewith.ai/v1" : raw
    }
    static func endpoint(_ value: String) throws -> URL {
        guard let c = URLComponents(string: normalize(value)), let host = c.host, !host.isEmpty,
              c.user == nil, c.password == nil, c.query == nil, c.fragment == nil,
              c.scheme == "https" || (c.scheme == "http" && ["localhost","127.0.0.1","::1","[::1]"].contains(host)),
              let url = c.url else { throw Problem("API 地址无效。远程地址需要 HTTPS。") }
        return url.appendingPathComponent("models")
    }
    static func parse(_ data: Data) throws -> [ModelItem] {
        try require(data.count <= 8*1024*1024, "模型清单过大。")
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem("模型接口未返回 JSON 对象。") }
        for k in ["has_more", "next_page", "next_cursor"] {
            if let v = root[k], !(v is NSNull), (v as? Bool) != false, (v as? String) != "" { throw Problem("接口返回分页清单，请勿保存不完整列表。") }
        }
        let native = root["models"] is [Any]
        guard let list = (native ? root["models"] : root["data"]) as? [Any], list.count <= 2000 else { throw Problem("模型清单格式不支持或超过 2000 个。") }
        var seen = Set<String>(), result: [ModelItem] = []
        for item in list {
            guard let m = item as? [String: Any], let id = m[native ? "slug" : "id"] as? String, !id.trimmed.isEmpty, id.count <= 300,
                  id.rangeOfCharacter(from: .controlCharacters) == nil, !seen.contains(id) else { continue }
            if native && ((m["visibility"] as? String ?? "list") != "list" || (m["supported_in_api"] as? Bool) == false) { continue }
            seen.insert(id)
            result.append(ModelItem(id: id, name: m["display_name"] as? String ?? id, metadata: native ? m : nil))
        }
        try require(!result.isEmpty, "供应商返回空模型清单。")
        return result
    }
    static func catalog(_ items: [ModelItem], selected: Set<String>, defaultModel: String) throws -> Data {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        try require(!selected.isEmpty && selected.contains(defaultModel) && selected.allSatisfy { byID[$0] != nil }, "请勾选模型并选择默认模型。")
        var remaining = selected
        remaining.remove(defaultModel)
        let ordered = [defaultModel] + items.map(\.id).filter { remaining.remove($0) != nil }
        let models = ordered.enumerated().map { i, id -> [String: Any] in
            var m: [String: Any] = [
                "slug":id,"display_name":id,"base_instructions":"Help the user with their coding tasks.",
                "supported_reasoning_levels":[],"shell_type":"shell_command","visibility":"list",
                "supported_in_api":true,"priority":i,"support_verbosity":false,
                "truncation_policy":["mode":"tokens","limit":10000],"experimental_supported_tools":[]
            ]
            for (k,v) in byID[id]?.metadata ?? [:] { m[k] = v }
            m["slug"] = id; m["visibility"] = "list"; m["priority"] = i
            return m
        }
        return try JSONSerialization.data(withJSONObject: ["models":models], options: [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
    }
    static func cached(_ data: Data) throws -> [ModelItem] {
        guard data.count <= 8*1024*1024, let all = try JSONSerialization.jsonObject(with: data) as? [[String: Any]], all.count <= 2000 else { throw Problem("模型缓存不合法。") }
        var seen = Set<String>()
        return all.compactMap { v in
            guard let id=v["id"] as? String, !id.trimmed.isEmpty, id.count <= 300, id.rangeOfCharacter(from: .controlCharacters) == nil, seen.insert(id).inserted else { return nil }
            return ModelItem(id:id,name:v["name"] as? String ?? id,metadata:v["metadata"] as? [String:Any])
        }
    }
    static func get(_ base: String, key: String, previous: [ModelItem]) async throws -> [ModelItem] {
        let url = try endpoint(base)
        try require(!key.isEmpty && key.rangeOfCharacter(from: .controlCharacters) == nil, "请输入有效 API Key。")
        var req = URLRequest(url: url, timeoutInterval: 18)
        req.httpMethod = "GET"; req.setValue("Bearer " + key, forHTTPHeaderField:"Authorization")
        req.setValue("application/json", forHTTPHeaderField:"Accept")
        req.setValue("CodexProviderBar/3.0", forHTTPHeaderField:"User-Agent")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 25
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        let (bytes,response) = try await session.bytes(for:req)
        guard let http = response as? HTTPURLResponse else { throw Problem("模型接口响应无效。") }
        var data = Data()
        let limit = http.statusCode == 200 ? 8*1024*1024 : 16384
        for try await byte in bytes {
            if data.count == limit { if http.statusCode == 200 { throw Problem("模型清单过大。") }; break }
            data.append(byte)
        }
        guard http.statusCode == 200 else {
            var detail = ""
            if let root = try? JSONSerialization.jsonObject(with:data) as? [String:Any] {
                detail = ((root["error"] as? [String:Any])?["message"] as? String ?? root["error"] as? String ?? root["message"] as? String ?? "")
                    .replacingOccurrences(of:key,with:L10n.core("[已隐藏]"))
                    .replacingOccurrences(of:#"(?i)bearer\s+[^\s,;]+"#,with:L10n.core("Bearer [已隐藏]"),options:.regularExpression)
                    .replacingOccurrences(of:"(?i)sk-[a-z0-9_-]{6,}",with:L10n.core("[已隐藏]"),options:.regularExpression)
            }
            let safeURL = url.absoluteString.replacingOccurrences(of:key,with:L10n.core("[已隐藏]"))
            throw Problem("HTTP \(http.statusCode) · \(safeURL)\n\(String(detail.prefix(240)))")
        }
        let old = Dictionary(previous.map { ($0.id,$0) }, uniquingKeysWith: { first, _ in first })
        return try parse(data).map { ModelItem(id:$0.id,name:$0.name,metadata:$0.metadata ?? old[$0.id]?.metadata) }
    }
}
final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
