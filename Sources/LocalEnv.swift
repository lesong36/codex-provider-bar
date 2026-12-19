import Foundation
enum LocalEnv {
    static let namePattern = "^[A-Za-z_][A-Za-z0-9_]*$"
    struct Assignment { let key: String; let line: Int; let literal: String? }
    struct File {
        var lines: [String]
        let newline: String
        let bom: Bool
        let assignments: [Assignment]
        init(_ data: Data?) throws {
            let raw = data ?? Data()
            try require(raw.count <= 2*1024*1024, ".env 文件过大。")
            guard var source = String(data:raw,encoding:.utf8) else { throw Problem(".env 不是 UTF-8。") }
            bom = source.hasPrefix("\u{FEFF}")
            if bom { source.removeFirst() }
            newline = source.contains("\r\n") ? "\r\n" : "\n"
            lines = source.components(separatedBy:newline)
            var result: [Assignment] = []
            for (i,line) in lines.enumerated() {
                if line.trimmed.isEmpty || line.trimmed.hasPrefix("#") { continue }
                guard let parts = captures(#"^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$"#, line) else { throw Problem(".env 含复杂语法，未修改。") }
                let value = parts[1], literal: String?
                if value.hasPrefix("'") {
                    guard let m = captures(#"^'([^']*)'\s*(?:#.*)?$"#,value) else { throw Problem(".env 含多行或复杂引号。") }
                    literal = m[0]
                } else if value.hasPrefix("\"") {
                    guard let m = captures(#"^"((?:[^"\\]|\\.)*)"\s*(?:#.*)?$"#,value) else { throw Problem(".env 含多行或复杂引号。") }
                    literal = m[0].contains("$") || m[0].contains("\\") ? nil : m[0]
                } else {
                    try require(!value.hasSuffix("\\"), ".env 含续行。")
                    let v = value.replacingOccurrences(of:#"\s+#.*$"#,with:"",options:.regularExpression).trimmed
                    literal = matches(##"^[^\s$'"\\#]+$"##,v) ? v : nil
                }
                result.append(Assignment(key:parts[0],line:i,literal:literal))
            }
            assignments = result
        }
        func key(_ name: String) -> String? {
            let found = assignments.filter { $0.key == name }
            guard found.count == 1, let value = found[0].literal, !value.isEmpty else { return nil }
            return value
        }
        func replacing(_ name: String, secret: String) throws -> Data {
            try require(matches(LocalEnv.namePattern,name) && !secret.isEmpty && !secret.contains("'") && secret.rangeOfCharacter(from:.controlCharacters)==nil, "API Key 或变量名不合法。")
            let found = assignments.filter { $0.key == name }
            try require(found.count <= 1, ".env 变量重复定义。")
            var result = lines
            let assignment = "\(name)='\(secret)'"
            if let f = found.first { result[f.line] = assignment }
            else { if result.last == "" { result.removeLast() }; result += [assignment,""] }
            return Data(((bom ? "\u{FEFF}" : "") + result.joined(separator:newline)).utf8)
        }
    }
    static func variable(_ p: Provider, all: [Provider], changing: Bool, occupied: Set<String> = []) throws -> String {
        let old = p.envKey
        if !changing {
            try require(matches(namePattern,old), "请重新输入 API Key。")
            return old
        }
        let others = Set(all.filter { $0.id != p.id }.map(\.envKey))
        if matches(namePattern,old), !old.uppercased().hasPrefix("CODEX_"), old != "OPENAI_API_KEY",
           old.uppercased().hasSuffix("_API_KEY") || old.uppercased().hasSuffix("_TOKEN"), !others.contains(old) { return old }
        let slug = p.id.uppercased().replacingOccurrences(of:"[^A-Z0-9_]",with:"_",options:.regularExpression)
        let base = "CB_" + String(slug.prefix(35)) + "_" + String(digest(Data(p.id.utf8)).prefix(8)).uppercased() + "_API_KEY"
        var name = base, n = 2
        while others.contains(name) || occupied.contains(name) { name = base + "_\(n)"; n += 1 }
        return name
    }
}
