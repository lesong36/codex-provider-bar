import Foundation
import Network

private final class MockHTTP {
    let listener: NWListener
    let queue = DispatchQueue(label: "CodexBar.discovery-tests")
    private var requests: [String] = []
    private let ready = DispatchSemaphore(value: 0)
    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.stateUpdateHandler = { [weak self] state in
            if case .ready = state { self?.ready.signal() }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.start(queue: self.queue)
            self.receive(connection, data: Data())
        }
        listener.start(queue: queue)
        try require(ready.wait(timeout: .now() + 5) == .success, "Mock HTTP failed to start")
    }
    deinit { listener.cancel() }
    var base: String { "http://127.0.0.1:\(listener.port!.rawValue)" }
    var recorded: [String] { queue.sync { requests } }
    private func receive(_ connection: NWConnection, data: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] chunk, _, done, error in
            guard let self else { connection.cancel(); return }
            var bytes = data
            bytes.append(chunk ?? Data())
            guard let request = String(data: bytes, encoding: .utf8), request.contains("\r\n\r\n") else {
                if done || error != nil || bytes.count > 16384 { connection.cancel() }
                else { self.receive(connection, data: bytes) }
                return
            }
            self.requests.append(request)
            let path = request.components(separatedBy: " ")[1]
            var status = "200 OK", extra = ""
            var body = #"{"data":[{"id":"model-a"},{"id":"model-b"},{"id":"model-a"},{"id":"model-c"}]}"#
            if path.hasSuffix("/bad/models") {
                status = "400 Bad Request"
                body = #"{"error":{"message":"Wrong endpoint fake-test-key Bearer extra-vendor-key and sk-acw-fake-example"}}"#
            } else if path == "/redirect/models" {
                status = "302 Found"; extra = "Location: /other/models\r\n"; body = ""
            } else if !request.lowercased().contains("authorization: bearer fake-test-key\r\n") {
                status = "401 Unauthorized"; body = ""
            }
            let response = "HTTP/1.1 \(status)\r\n\(extra)Content-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}

@main struct DiscoveryTests {
    static func reject(_ operation: () throws -> Void) throws {
        do { try operation() } catch { return }
        throw Problem("Expected rejection")
    }
    static func rejectHTTP(_ base: String, key: String = "fake-test-key") async throws -> String {
        do { _ = try await Discovery.get(base, key: key, previous: []) } catch { return error.localizedDescription }
        throw Problem("Expected HTTP failure")
    }
    static func main() async throws {
        for alias in ["", "/v1/", "/chatgpt/v1", "/v1/responses", "/chatgpt/v1/models"] {
            let endpoint = try Discovery.endpoint("https://api.aicodewith.ai" + alias)
            precondition(endpoint.absoluteString == "https://api.aicodewith.ai/v1/models")
        }
        let custom = try Discovery.endpoint("https://api.aicodewith.ai.evil.test/chatgpt/v1")
        precondition(custom.absoluteString == "https://api.aicodewith.ai.evil.test/chatgpt/v1/models")
        for url in ["https://api.aicodewith.ai@evil.test/v1", "https://example.test/v1?key=fake", "http://example.test/v1"] {
            try reject { _ = try Discovery.endpoint(url) }
        }
        for body in [#"{"data":[]}"#, #"{"data":[{"id":"test"}],"has_more":true}"#, #"{"data":[{"id":"test"}],"next_cursor":"page"}"#, #"{"error":{}}"#] {
            try reject { _ = try Discovery.parse(Data(body.utf8)) }
        }
        let mixed = try Discovery.parse(Data(#"{"data":[null,{"id":"valid"},42]}"#.utf8))
        precondition(mixed.map(\.id) == ["valid"])
        let native = try Discovery.parse(Data(#"{"models":[{"slug":"model-b","display_name":"B","context_window":64000},{"slug":"hidden","visibility":"hide"},{"slug":"unsupported","supported_in_api":false}]}"#.utf8))
        precondition(native.map(\.id) == ["model-b"])
        let server = try MockHTTP()
        let found = try await Discovery.get(server.base + "/v1", key: "fake-test-key", previous: native)
        precondition(found.map(\.id) == ["model-a", "model-b", "model-c"])
        precondition(found[1].metadata?["context_window"] as? Int == 64000)
        let catalog = try Discovery.catalog(found, selected: ["model-b", "model-c"], defaultModel: "model-c")
        let chosen = try Discovery.parse(catalog)
        precondition(chosen.map(\.id) == ["model-c", "model-b"])
        precondition(chosen[1].metadata?["context_window"] as? Int == 64000 && chosen[0].metadata?["context_window"] == nil)
        try reject { _ = try Discovery.catalog(found, selected: ["model-b"], defaultModel: "model-c") }
        let duplicate = try Discovery.catalog(found + found, selected: ["model-b", "model-c"], defaultModel: "model-c")
        let deduplicated = try Discovery.parse(duplicate)
        precondition(deduplicated.count == 2)
        let cache = try JSONSerialization.data(withJSONObject: found.map(\.cache))
        let cached = try Discovery.cached(cache)
        precondition(cached.map(\.id) == found.map(\.id))
        let auth = try await rejectHTTP(server.base + "/v1", key: "invalid")
        precondition(auth.contains("401"))
        let before = server.recorded.count
        let redirect = try await rejectHTTP(server.base + "/redirect")
        precondition(redirect.contains("302") && server.recorded.count == before + 1)
        precondition(server.recorded.first?.contains("GET /v1/models ") == true)
        let bad = try await rejectHTTP(server.base + "/bad")
        precondition(bad.contains("400") && bad.contains("/bad/models") && bad.contains("Wrong endpoint"))
        for secret in ["fake-test-key", "extra-vendor-key", "sk-acw-fake-example"] { precondition(!bad.contains(secret)) }
        let pathKey = try await rejectHTTP(server.base + "/fake-test-key/bad")
        precondition(pathKey.contains(L10n.core("[已隐藏]") + "/bad/models") && !pathKey.contains("fake-test-key"))
        print("PASS: native HTTP Bearer GET, metadata, catalog/cache, dedup, pagination, redirect refusal, and error redaction")
        try testRPC()
    }
    static func testRPC() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let cli = home.appendingPathComponent("mock-codex")
        let script = #"""
        #!/bin/sh
        test "$1" = app-server && test "$CODEX_HOME" -ef "$PWD" || exit 1
        IFS= read -r line
        case "$line" in *'"initialize"'*) ;; *) exit 1;; esac
        echo '{"id":1,"result":{}}'
        IFS= read -r line
        case "$line" in *'"initialized"'*) ;; *) exit 1;; esac
        IFS= read -r line
        case "$line" in *'"modelProvider":"openai"'*) ;; *) exit 1;; esac
        echo '{"id":2,"result":{"data":[{"model":"one"},{"model":"hidden","hidden":true}],"nextCursor":"page"}}'
        IFS= read -r line
        case "$line" in *'"cursor":"page"'*) ;; *) exit 1;; esac
        echo '{"id":3,"result":{"data":[{"model":"one"},{"id":"two"}],"nextCursor":null}}'
        """#
        try Data(script.utf8).write(to: cli)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
        let models = try OfficialModels.read(home: home, cli: cli)
        precondition(models == ["one", "two"])
        print("PASS: native mock app-server initialize, official provider, pagination, hidden filtering, dedup and isolated CODEX_HOME")
    }
}
