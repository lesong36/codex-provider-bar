import Foundation

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { L10n.core(message) }
}
func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    if !(try condition()) { throw Problem(message) }
}
func matches(_ pattern: String, _ text: String) -> Bool {
    text.range(of: pattern, options: .regularExpression) != nil
}
func captures(_ pattern: String, _ text: String) -> [String]? {
    guard let r = try? NSRegularExpression(pattern: pattern),
          let m = r.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
    return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
}
extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
func quoted(_ value: String) -> String {
    // TOML basic string escapes (JSON with slash escaping disabled).
    let data = try! JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes])
    return String(decoding: data, as: UTF8.self)
}
func stringValue(_ input: String) throws -> String {
    let value = input.trimmed
    if value.hasPrefix("'"), value.hasSuffix("'"), value.count >= 2 {
        return String(value.dropFirst().dropLast())
    }
    guard let s = try? JSONSerialization.jsonObject(with: Data(value.utf8), options: .fragmentsAllowed) as? String else {
        throw Problem("配置字段不是受支持的单行字符串。")
    }
    return s
}
struct ConfigDocument {
    struct Entry {
        let scope: [String]
        let key: String
        let value: String
        let range: Range<Int>
    }
    struct Header { let path: [String]; let line: Int; let array: Bool }
    var lines: [String]
    var entries: [Entry] = []
    var headers: [Header] = []
    let newline: String
    static let globals = ["model_provider", "model", "model_catalog_json", "model_reasoning_effort"]
    static let auth = ["env_key", "experimental_bearer_token", "requires_openai_auth", "auth", "gateway_oauth"]
    static let managed = ["name", "base_url", "wire_api", "model_catalog_url"] + auth
    static let builtinNames = ["openai":"OpenAI", "ollama":"Ollama", "lmstudio":"LM Studio", "amazon-bedrock":"Amazon Bedrock", "amazon-bedrock-runtime":"Amazon Bedrock Runtime", "gcp":"Google Vertex AI"]
    static let reserved = Array(builtinNames.keys)

    // Lexical scan ignores comments and quoted strings, tracks array/inline-table balance.
    // Multiline strings are deliberately refused rather than editing uncertain boundaries.
    static func scan(_ line: String) throws -> (String, Int, Int) {
        var output = "", quote: Character? = nil, escaped = false, square = 0, curly = 0
        var i = line.startIndex
        while i < line.endIndex {
            let c = line[i]
            if let q = quote {
                output.append(c)
                if escaped { escaped = false }
                else if q == "\"" && c == "\\" { escaped = true }
                else if c == q { quote = nil }
            } else {
                if c == "#" { break }
                if c == "\"" || c == "'" {
                    let rest = line[i...]
                    try require(!rest.hasPrefix(String(repeating: String(c), count: 3)), "配置含多行字符串，本版拒绝修改。")
                    quote = c
                } else if c == "[" { square += 1 }
                else if c == "]" { square -= 1 }
                else if c == "{" { curly += 1 }
                else if c == "}" { curly -= 1 }
                output.append(c)
            }
            i = line.index(after: i)
        }
        try require(quote == nil && !escaped, "配置含未结束的字符串。")
        return (output.trimmed, square, curly)
    }
    static func path(_ raw: String) throws -> [String] {
        // Quoted simple names and bare keys. Reject complex keys rather than guessing.
        let pattern = #"^\s*([A-Za-z0-9_-]+|"[^"\\]+"|'[^']+')\s*(?:\.\s*(.*))?$"#
        var rest = raw, out: [String] = []
        while true {
            guard let parts = captures(pattern, rest), !parts[0].isEmpty else { throw Problem("配置使用了复杂 TOML 键，未修改。") }
            let part = parts[0]
            out.append(part.hasPrefix("\"") || part.hasPrefix("'") ? try stringValue(part) : part)
            if parts[1].isEmpty { return out }
            rest = parts[1]
        }
    }
    init(_ data: Data) throws {
        guard let text = String(data: data, encoding: .utf8), data.count <= 8*1024*1024 else { throw Problem("config.toml 无法读取或过大。") }
        newline = text.contains("\r\n") ? "\r\n" : "\n"
        lines = text.components(separatedBy: newline)
        var scope: [String] = [], i = 0
        while i < lines.count {
            let (code, _, _) = try Self.scan(lines[i])
            if code.isEmpty { i += 1; continue }
            if code.hasPrefix("[") {
                let array = code.hasPrefix("[[")
                let n = array ? 2 : 1
                try require(code.hasSuffix(array ? "]]" : "]") && code.count > n*2, "配置表头不合法。")
                scope = try Self.path(String(code.dropFirst(n).dropLast(n)))
                if scope.first == "model_providers" {
                    try require(!array && scope.count >= 2 && matches("^[A-Za-z0-9_-]{1,64}$", scope[1]), "不支持特殊供应商表结构。")
                }
                headers.append(Header(path: scope, line: i, array: array))
                i += 1; continue
            }
            guard let eq = code.firstIndex(of: "=") else { throw Problem("配置含不支持的 TOML 语法。") }
            let keys = try Self.path(String(code[..<eq]))
            if scope.isEmpty && keys.first == "model_providers" { throw Problem("请将内联供应商配置迁移为标准 [model_providers.id] 表。") }
            if scope.isEmpty && keys.count > 1 && Self.globals.contains(keys[0]) { throw Problem("不支持点号形式的全局模型字段。") }
            if scope.first == "model_providers" && keys.count > 1 && Self.managed.contains(keys[0]) { throw Problem("不支持该供应商的点号认证配置。") }
            let start = i, first = String(code[code.index(after: eq)...]).trimmed
            let (_, s, c) = try Self.scan(first)
            var square = s, curly = c, all = first
            while square > 0 || curly > 0 {
                i += 1
                try require(i < lines.count, "配置含未闭合的数组或表。")
                let (part, a, b) = try Self.scan(lines[i])
                square += a; curly += b; all += "\n" + part
            }
            try require(square == 0 && curly == 0 && !first.isEmpty, "配置字段结构不合法。")
            if keys.count == 1 { entries.append(Entry(scope: scope, key: keys[0], value: all, range: start..<(i+1))) }
            i += 1
        }
        for scope in [[]] + providerIDs.map({ ["model_providers", $0] }) {
            let keys = entries.filter { $0.scope == scope }.map(\.key)
            try require(Set(keys).count == keys.count, "配置存在重复字段，未修改。")
        }
        for e in entries where (e.scope.isEmpty && Self.globals.contains(e.key)) ||
            (e.scope.first == "model_providers" && e.scope.count == 2 && ["name","base_url","wire_api","env_key","model_catalog_url"].contains(e.key)) {
            _ = try stringValue(e.value)
        }
        let providerHeaders = headers.filter { $0.path.first == "model_providers" && $0.path.count == 2 }.map { $0.path[1] }
        try require(Set(providerHeaders).count == providerHeaders.count && Set(providerHeaders) == Set(providerIDs), "供应商表结构不完整或重复。")
    }
    var providerIDs: [String] {
        Array(Set(headers.filter { $0.path.first == "model_providers" && $0.path.count >= 2 }.map { $0.path[1] })).sorted()
    }
    func value(_ key: String, scope: [String] = []) -> String? {
        guard let e = entries.first(where: { $0.scope == scope && $0.key == key }) else { return nil }
        return try? stringValue(e.value)
    }
    func has(_ key: String, scope: [String] = []) -> Bool { entries.contains { $0.scope == scope && $0.key == key } }
    var active: String { value("model_provider") ?? "openai" }
    func provider(_ id: String) -> Provider {
        let scope = ["model_providers", id]
        return Provider(id: id, name: Self.builtinNames[id] ?? value("name", scope: scope) ?? id,
                        baseURL: value("base_url", scope: scope) ?? "", envKey: value("env_key", scope: scope) ?? "")
    }
    func rewriting(globals: [String: String?] = [:], provider: Provider? = nil, delete: String? = nil) throws -> Data {
        var remove = Set<Int>(), insert: [Int:[String]] = [:]
        if !globals.isEmpty {
            try require(!has("profile"), "存在全局 profile，请先在 Codex 中处理。")
            for key in globals.keys.sorted() {
                try require(Self.globals.contains(key), "不支持的全局字段。")
                let desired = globals[key] ?? nil
                if value(key) == desired { continue }
                let found = entries.filter { $0.scope.isEmpty && $0.key == key }
                for e in found { remove.formUnion(e.range) }
                if let desired { insert[0, default: []].append("\(key) = \(quoted(desired))") }
            }
        }
        if let id = provider?.id ?? delete {
            try require(matches("^[A-Za-z0-9_-]{1,64}$", id) && !Self.reserved.contains(id), "不能修改内置供应商。")
            let root = ["model_providers", id]
            let values: [(String,String)] = provider.map { [("name",$0.name),("base_url",$0.baseURL),("wire_api","responses"),("env_key",$0.envKey)] } ?? []
            let providerUnchanged = provider != nil && values.allSatisfy { value($0.0,scope:root) == $0.1 }
                && !Self.managed.filter { key in !values.contains { $0.0 == key } }.contains { has($0,scope:root) }
                && !headers.contains { $0.path.starts(with:root) && $0.path.count > 2 && Self.auth.contains($0.path[2]) }
            for (idx, h) in headers.enumerated() where h.path.starts(with: root) {
                let end = idx + 1 < headers.count ? headers[idx+1].line : lines.count
                let isAuth = h.path.count > 2 && Self.auth.contains(h.path[2])
                if delete != nil || isAuth { remove.formUnion(h.line..<end) }
                else if h.path == root && !providerUnchanged {
                    for e in entries where e.scope == root && Self.managed.contains(e.key) { remove.formUnion(e.range) }
                }
            }
            if provider != nil && !providerUnchanged {
                let existing = headers.first { $0.path == root }
                let at = existing.map { $0.line + 1 } ?? lines.count
                if existing == nil { insert[at, default: []].append(contentsOf: ["", "[model_providers.\(id)]"]) }
                insert[at, default: []].append(contentsOf: values.map { "\($0.0) = \(quoted($0.1))" })
            }
        }
        var result: [String] = []
        for i in 0...lines.count {
            result += insert[i] ?? []
            if i < lines.count && !remove.contains(i) { result.append(lines[i]) }
        }
        let data = Data(result.joined(separator: newline).utf8)
        _ = try ConfigDocument(data)
        return data
    }
}
struct Provider: Identifiable, Equatable {
    static func statusTitle(id: String, name: String?) -> String {
        switch id {
        case "": return "…"
        case "openai": return "GPT"
        case "deepseek": return "DS"
        case "aicodewith", "acw": return "ACW"
        default: return String((name ?? id).prefix(8))
        }
    }
    var id: String
    var name: String
    var baseURL: String
    var envKey: String
    var builtin: Bool { ConfigDocument.reserved.contains(id) }
}
