import AppKit

// This bundle uses an isolated fixture, a separate app identity and the
// production UI. Client launch/termination is disabled for the test run.
@main struct GUIHarness {
    @MainActor static func main() {
        let fixture = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("fixture", isDirectory: true)
        let store = Store(home: fixture.appendingPathComponent("codex"), support: fixture.appendingPathComponent("support"))
        if let raw = Bundle.main.object(forInfoDictionaryKey: "CodexBarTestLanguage") as? String,
           let language = InterfaceLanguage(rawValue: raw) { L10n.selection = language }
        let expectedLanguage = ProcessInfo.processInfo.environment["CODEXBAR_EXPECT_UI_LANGUAGE"]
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
            if let expectedLanguage { verifyLanguage(menu, expected: expectedLanguage) }
            let active = menu.items.first { ($0.representedObject as? String) == snapshot.doc.active }
            precondition(active?.state == .on)
            precondition(menu.items.first?.title.contains(snapshot.doc.value("model") ?? L10n.text("自动")) == true)
            precondition(delegate.status.button?.image?.isTemplate == true)
            precondition(menu.items.contains { $0.title == L10n.text("撤销配置修改…") && $0.action != nil })
            precondition(menu.items.contains { $0.title == L10n.text("版本 %@",AppVersion.display) && !$0.isEnabled })
            if Bundle.main.object(forInfoDictionaryKey: "CodexBarTestRetina") as? Bool == true,
               let screen = NSScreen.screens.first(where: { $0.backingScaleFactor >= 2 }), let window = delegate.window {
                let frame = screen.visibleFrame
                window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
            }
            if Bundle.main.object(forInfoDictionaryKey: "CodexBarTestLanguageSwitch") as? Bool == true {
                verifyLanguageSwitch(delegate, menu: menu, expectedSystemLanguage: expectedLanguage)
                let unchanged = try? store.load()
                precondition(unchanged?.config == snapshot.config && unchanged?.env == snapshot.env &&
                             unchanged?.preferenceData == snapshot.preferenceData)
                try? Data("PASS: English / Simplified Chinese menu actions, saved language, unchanged unsaved editor, system mode\n".utf8)
                    .write(to: fixture.appendingPathComponent("language-check.txt"))
            }
            let scaling = delegate.window?.backingScaleFactor ?? 0
            let result = "PASS: live AppKit menu, active provider, default model, template icon, actions, version \(AppVersion.display); screen scale \(scaling)\n"
            try? Data(result.utf8).write(to: fixture.appendingPathComponent("menu-check.txt"))
            if Bundle.main.object(forInfoDictionaryKey: "CodexBarTestDirectory") as? Bool == true,
               let index = menu.items.firstIndex(where: { $0.title == L10n.text("选择配置目录…") }) {
                menu.performActionForItem(at: index)
            }
            if Bundle.main.object(forInfoDictionaryKey: "CodexBarTestMenuSwitch") as? Bool == true {
                Task {
                    do {
                        try await verifyMenuSwitch(delegate, store: store, menu: menu)
                        try Data("PASS: AppKit menu action switch to ACW and back to OpenAI; badge and catalog synchronized\n".utf8)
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
    @MainActor static func verifyLanguage(_ menu: NSMenu, expected: String) {
        precondition(expected == "en" || expected == "zh-Hans")
        let english = expected == "en"
        precondition(L10n.text("供应商") == (english ? "Providers" : "供应商"))
        precondition(menu.items.contains { $0.title == (english ? "Manage Providers…" : "管理供应商…") })
        precondition(Problem("文件过大。").localizedDescription == (english ? "The file is too large." : "文件过大。"))
        let languageMenu = menu.items.first { $0.title == (english ? "Language / 语言" : "语言 / Language") }?.submenu
        precondition(languageMenu?.items.map(\.title) == [english ? "Follow System" : "跟随系统", "English", "简体中文"])
        precondition(languageMenu?.items.filter { $0.state == .on }.map { $0.representedObject as? String } == [L10n.selection.rawValue])
    }
    @MainActor static func verifyLanguageSwitch(_ delegate: AppDelegate, menu: NSMenu, expectedSystemLanguage: String?) {
        let original = L10n.selection
        let controller = delegate.controller
        controller.add()
        controller.name = "unsaved fixture"
        controller.baseURL = "https://example.test/v1"
        controller.secret = "fake-unsaved-key"
        for language in [InterfaceLanguage.english, .simplifiedChinese, .system] {
            delegate.menuWillOpen(menu)
            guard let languageMenu = menu.items.first(where: { $0.title == L10n.text("语言 / Language") })?.submenu,
                  let index = languageMenu.items.firstIndex(where: { ($0.representedObject as? String) == language.rawValue }) else {
                preconditionFailure("Language menu action unavailable: \(language)")
            }
            languageMenu.performActionForItem(at: index)
            precondition(L10n.selection == language)
            precondition(controller.dirty && controller.name == "unsaved fixture" &&
                         controller.baseURL == "https://example.test/v1" && controller.secret == "fake-unsaved-key")
            delegate.menuWillOpen(menu)
            if let expected = language == .system ? expectedSystemLanguage : language.rawValue {
                verifyLanguage(menu, expected: expected)
            }
        }
        controller.changeLanguage(original)
        controller.reload()
        delegate.menuWillOpen(menu)
    }
    @MainActor static func verifyMenuSwitch(_ delegate: AppDelegate, store: Store, menu: NSMenu) async throws {
        let initial = try store.load()
        let provider = Provider(id: "aicodewith", name: "aicodewith", baseURL: "http://127.0.0.1:9/v1", envKey: "")
        let model = ModelItem(id: "fixture-model", name: "Fixture model", metadata: nil)
        try store.save(initial, provider: provider, secret: "fake-menu-key", items: [model], chosen: [model.id], model: model.id, switchTo: false)
        delegate.menuWillOpen(menu)
        try await choose(provider.id, delegate: delegate, menu: menu)
        let changed = try store.load()
        try require(changed.doc.active == provider.id && changed.doc.value("model") == model.id && changed.doc.value("model_catalog_json") != nil, "menu provider switch did not synchronize model/catalog")
        delegate.menuWillOpen(menu)
        try require(delegate.status.button?.title == "ACW", "ACW menu bar title was truncated")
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
