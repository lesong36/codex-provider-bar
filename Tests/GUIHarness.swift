import AppKit

// This bundle uses an isolated fixture, a separate app identity and the
// production UI. Client launch/termination is disabled for the test run.
@main struct GUIHarness {
    @MainActor static func main() {
        let fixture = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("fixture", isDirectory: true)
        let store = Store(home: fixture.appendingPathComponent("codex"), support: fixture.appendingPathComponent("support"))
        let app = NSApplication.shared
        if Bundle.main.object(forInfoDictionaryKey: "CodexBarTestDarkAppearance") as? Bool == true {
            app.appearance = NSAppearance(named: .darkAqua)
        }
        let delegate = AppDelegate(controller: Controller(store: store, managesClients: false), showManagementOnLaunch: true)
        app.delegate = delegate
        // Inspect the live AppKit status item/menu after application launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard let menu = delegate.status?.menu, let snapshot = try? store.load() else { return }
            delegate.menuWillOpen(menu)
            let active = menu.items.first { ($0.representedObject as? String) == snapshot.doc.active }
            precondition(active?.state == .on)
            precondition(menu.items.first?.title.contains(snapshot.doc.value("model") ?? "自动") == true)
            precondition(delegate.status.button?.image?.isTemplate == true)
            precondition(menu.items.contains { $0.title == "撤销配置修改…" && $0.action != nil })
            precondition(menu.items.contains { $0.title == "版本 \(AppVersion.display)" && !$0.isEnabled })
            if Bundle.main.object(forInfoDictionaryKey: "CodexBarTestRetina") as? Bool == true,
               let screen = NSScreen.screens.first(where: { $0.backingScaleFactor >= 2 }), let window = delegate.window {
                let frame = screen.visibleFrame
                window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
            }
            let scaling = delegate.window?.backingScaleFactor ?? 0
            let result = "PASS: live AppKit menu, active provider, default model, template icon, actions, version \(AppVersion.display); screen scale \(scaling)\n"
            try? Data(result.utf8).write(to: fixture.appendingPathComponent("menu-check.txt"))
            if Bundle.main.object(forInfoDictionaryKey: "CodexBarTestDirectory") as? Bool == true,
               let index = menu.items.firstIndex(where: { $0.title == "选择配置目录…" }) {
                menu.performActionForItem(at: index)
            }
            if Bundle.main.object(forInfoDictionaryKey: "CodexBarTestMenuSwitch") as? Bool == true {
                Task {
                    do {
                        try await verifyMenuSwitch(delegate, store: store, menu: menu)
                        try Data("PASS: AppKit menu action switch to fixture and back to OpenAI; catalog synchronized\n".utf8)
                            .write(to: fixture.appendingPathComponent("menu-switch-check.txt"))
                    } catch {
                        try? Data("FAIL: \(error.localizedDescription)\n".utf8)
                            .write(to: fixture.appendingPathComponent("menu-switch-check.txt"))
                    }
                }
            }
        }
        withExtendedLifetime(delegate) { app.run() }
    }
    @MainActor static func verifyMenuSwitch(_ delegate: AppDelegate, store: Store, menu: NSMenu) async throws {
        let initial = try store.load()
        let provider = Provider(id: "menu-fixture", name: "Menu fixture", baseURL: "http://127.0.0.1:9/v1", envKey: "")
        let model = ModelItem(id: "fixture-model", name: "Fixture model", metadata: nil)
        try store.save(initial, provider: provider, secret: "fake-menu-key", items: [model], chosen: [model.id], model: model.id, switchTo: false)
        delegate.menuWillOpen(menu)
        try await choose(provider.id, delegate: delegate, menu: menu)
        let changed = try store.load()
        try require(changed.doc.active == provider.id && changed.doc.value("model") == model.id && changed.doc.value("model_catalog_json") != nil, "menu provider switch did not synchronize model/catalog")
        delegate.menuWillOpen(menu)
        try require(menu.items.first(where: { ($0.representedObject as? String) == provider.id })?.state == .on, "menu did not mark active provider")
        try await choose("openai", delegate: delegate, menu: menu)
        let restored = try store.load()
        try require(restored.doc.active == "openai" && restored.doc.value("model_catalog_json") == nil, "menu OpenAI restore did not clear custom catalog")
    }
    @MainActor static func choose(_ id: String, delegate: AppDelegate, menu: NSMenu) async throws {
        guard let index = menu.items.firstIndex(where: { ($0.representedObject as? String) == id && $0.isEnabled }) else {
            throw Problem("menu item unavailable: \(id)")
        }
        menu.performActionForItem(at: index)
        for _ in 0..<100 where delegate.controller.working {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try require(!delegate.controller.working, "menu action timed out")
    }
}
