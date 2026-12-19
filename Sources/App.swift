import AppKit
import SwiftUI
import ServiceManagement

enum AppVersion {
    static var display: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? L10n.text("未知")
        guard let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String, !build.isEmpty else {
            return version
        }
        return "\(version) (Build \(build))"
    }
}

@MainActor final class Controller: ObservableObject {
    @Published var providers: [Provider] = []
    @Published var active = "openai"
    @Published var activeModel = ""
    @Published var selectedID = ""
    @Published var name = ""
    @Published var baseURL = ""
    @Published var secret = ""
    @Published var keyPresent = false
    @Published var items: [ModelItem] = []
    @Published var checked = Set<String>()
    @Published var defaultModel = ""
    @Published var openAIModels: [String] = []
    @Published var working = false
    @Published var message = ""
    @Published var showChoose = false
    @Published var startup = false
    var store: Store
    private let managesClients: Bool
    init(store: Store = Store(home:Store.detect(),support:Store.defaultSupport), managesClients: Bool = true) {
        self.store = store
        self.managesClients = managesClients
    }
    var snapshot: Snapshot?
    var loadedURL = "", loadedKey = ""
    var onRefresh: (() -> Void)?
    var builtin: Bool { ConfigDocument.reserved.contains(selectedID) }
    var dirty: Bool {
        guard let snapshot else { return !name.isEmpty || !baseURL.isEmpty || !secret.isEmpty }
        if selectedID.isEmpty { return !name.isEmpty || !baseURL.isEmpty || !secret.isEmpty || !checked.isEmpty }
        let p=snapshot.doc.provider(selectedID), pref=store.preference(selectedID,snapshot)
        return !secret.isEmpty || name != p.name || baseURL != p.baseURL || defaultModel != pref.model || (!builtin && checked != store.items(pref).1)
    }
    func alert(_ title: String,_ detail: String, cancel: Bool=false) -> Bool {
        let a=NSAlert();a.messageText=L10n.text(title);a.informativeText=L10n.text(detail)
        a.addButton(withTitle:L10n.text(cancel ? "继续" : "好"));if cancel { a.addButton(withTitle:L10n.text("取消")) }
        NSApp.activate(ignoringOtherApps:true)
        return a.runModal() == .alertFirstButtonReturn
    }
    func changeLanguage(_ language: InterfaceLanguage) {
        guard !working, !showChoose, L10n.selection != language else { return }
        L10n.selection = language
        if snapshot == nil { reload(); return }
        message = "" // Published: refreshes the view without replacing the form.
        onRefresh?()
    }
    func report(_ error: Error) {
        message=error.localizedDescription
        _=alert("CodexProviderBar",message)
    }
    func reload(select: String?=nil) {
        do {
            let snap=try store.load();snapshot=snap
            providers=store.providers(snap);active=snap.doc.active;activeModel=snap.doc.value("model") ?? ""
            let id=select ?? (providers.contains { $0.id==selectedID } ? selectedID : active)
            loadForm(providers.contains { $0.id==id } ? id : "openai")
            startup=SMAppService.mainApp.status == .enabled
        } catch {
            snapshot=nil;providers=[];active="";activeModel="";selectedID=""
            name="";baseURL="";secret="";keyPresent=false;items=[];checked=[];defaultModel="";openAIModels=[]
            loadedURL="";loadedKey="";message=error.localizedDescription
        }
        onRefresh?()
    }
    func loadForm(_ id: String) {
        guard let snapshot else { return }
        selectedID=id;secret="";message="";loadedKey="";openAIModels=[]
        let p=snapshot.doc.provider(id),pref=store.preference(id,snapshot)
        name=p.name;baseURL=p.baseURL;loadedURL=p.baseURL
        keyPresent=(try? LocalEnv.File(snapshot.env).key(p.envKey)) != nil
        (items,checked)=store.items(pref)
        defaultModel=pref.model
        if builtin { openAIModels=defaultModel.isEmpty ? [] : [defaultModel] }
        else if !checked.contains(defaultModel) { defaultModel=items.first { checked.contains($0.id) }?.id ?? "" }
    }
    func select(_ id: String) {
        guard !working, !showChoose, id != selectedID else { return }
        guard !dirty || alert("放弃未保存的修改？","当前内容尚未写入 Codex。",cancel:true) else { return }
        loadForm(id)
    }
    func add() {
        guard !working, !showChoose, !dirty || alert("放弃未保存的修改？","当前内容尚未写入 Codex。",cancel:true) else { return }
        selectedID="";name="";baseURL="";secret="";keyPresent=false;items=[];checked=[];defaultModel="";loadedURL="";loadedKey="";message=""
    }
    func chooseHome() {
        guard !working, !showChoose, !dirty || alert("放弃未保存的修改？","当前内容尚未写入 Codex。",cancel:true) else { return }
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.allowsMultipleSelection=false
        panel.title=L10n.text("选择 Codex 配置目录")
        panel.prompt=L10n.text("选择")
        guard panel.runModal() == .OK,let url=panel.url else { return }
        do {
            if !managesClients {
                let fixture = store.support.deletingLastPathComponent().resolvingSymlinksInPath().path
                try require(url.resolvingSymlinksInPath().path.hasPrefix(fixture + "/"), "测试仅允许使用隔离配置目录。")
            }
            let new=Store(home:url,support:store.support);_=try new.load()
            try Disk.directory(store.support)
            let path=store.support.appendingPathComponent("location.json")
            let json=try JSONSerialization.data(withJSONObject:["codex_home":new.home.path])
            try Disk.replace(path,json,expected:Disk.read(path));store=new;selectedID="";reload()
        } catch { report(error) }
    }
    func fetch() {
        guard !working,!showChoose,let snap=snapshot else { return }
        if builtin {
            guard selectedID != "openai" || (snap.doc.value("model_catalog_json") == nil && snap.doc.active=="openai") else {
                _=alert("先切换到 OpenAI","先使用「保存并切换」恢复官方动态模型清单，再获取模型。");return
            }
            working=true;message=L10n.text("正在获取官方模型…")
            Task {
                do {
                    let models=try await OfficialModels.get(home:store.home,provider:selectedID)
                    let current = try store.load()
                    try require(current.config == snap.config && current.env == snap.env && current.preferenceData == snap.preferenceData, "本地配置已更改，请重新读取后查询。")
                    openAIModels=models
                    if !defaultModel.isEmpty && !models.contains(defaultModel) { defaultModel="" }
                    message=L10n.text("已读取官方模型。")
                } catch { report(error) }
                working=false
            }
            return
        }
        do {
            let normalized=Discovery.normalize(baseURL)
            _=try Discovery.endpoint(normalized)
            let p=snap.doc.provider(selectedID)
            let key = secret.isEmpty ? (try LocalEnv.File(snap.env).key(p.envKey)) ?? "" : secret
            try require(!key.isEmpty,"请输入 API Key。")
            if secret.isEmpty && normalized != p.baseURL {
                guard alert("确认 API 地址",L10n.text("将使用现有 Key 查询：\n%@",normalized),cancel:true) else { return }
            }
            let prior=loadedURL==normalized ? items : []
            baseURL=normalized;let token=digest(Data(secret.utf8));let queryID=selectedID
            working=true;message=L10n.text("正在获取模型…")
            Task {
                defer { working=false }
                do {
                    let results=try await Discovery.get(normalized,key:key,previous:prior)
                    let current = try store.load()
                    try require(current.config == snap.config && current.env == snap.env && current.preferenceData == snap.preferenceData, "本地配置已更改，请重新读取后查询。")
                    guard selectedID==queryID,baseURL==normalized,digest(Data(secret.utf8))==token else { return }
                    checked.formIntersection(Set(results.map(\.id)))
                    items=results;loadedURL=normalized;loadedKey=token
                    if !checked.contains(defaultModel) { defaultModel=items.first { checked.contains($0.id) }?.id ?? "" }
                    message=L10n.text("获取到 %ld 个模型。",results.count);showChoose=true
                } catch { report(error) }
            }
        } catch { report(error) }
    }
    func finishChoose(_ selection: Set<String>) {
        checked=selection
        if !checked.contains(defaultModel) { defaultModel=items.first { checked.contains($0.id) }?.id ?? "" }
        showChoose=false;message=L10n.text("已选 %ld 个模型。",checked.count)
    }
    var running: [NSRunningApplication] {
        guard managesClients else { return [] }
        return NSWorkspace.shared.runningApplications.filter { a in
            ["com.openai.chat","com.openai.codex"].contains(a.bundleIdentifier ?? "") ||
                ["ChatGPT.app","Codex.app"].contains(a.bundleURL?.lastPathComponent ?? "")
        }
    }
    func launch(_ url: URL?=nil) {
        guard managesClients else { return }
        let candidates=[URL(fileURLWithPath:"/Applications/Codex.app"), URL(fileURLWithPath:"/Applications/ChatGPT.app"),
                        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Codex.app"),
                        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/ChatGPT.app")]
        guard let path=url ?? candidates.first(where:{ FileManager.default.fileExists(atPath:$0.path) }) else { _=alert("找不到 Codex","请从应用程序目录打开 Codex。");return }
        NSWorkspace.shared.openApplication(at:path,configuration:.init(),completionHandler:nil)
    }
    func perform(_ operation: @escaping () throws -> Void, after: @escaping () -> Void) {
        guard !working,!showChoose else { return }
        let apps=running
        guard apps.count<=1 else { _=alert("检测到多个客户端","请先正常退出 Codex / ChatGPT，然后重试。");return }
        if !apps.isEmpty && !alert("更新配置并重开 Codex？","请先保存客户端中正在进行的工作。旧对话可能仍使用原模型。",cancel:true) { return }
        working=true
        Task {
            defer { working=false }
            let reopen=apps.first?.bundleURL
            var stopped=false
            do {
                if let app=apps.first {
                    try require(app.terminate(),"客户端未接受退出请求。")
                    for _ in 0..<100 {
                        if app.isTerminated { break }
                        try await Task.sleep(nanoseconds:120_000_000)
                    }
                    try require(app.isTerminated,"客户端仍在运行，没有修改配置。")
                    stopped=true
                }
                try operation();after()
            } catch { report(error) }
            if stopped,let reopen { launch(reopen) }
        }
    }
    func save(_ switchTo: Bool) {
        guard let snap=snapshot,!working else { return }
        if builtin {
            let model=defaultModel, id=selectedID
            perform({try self.store.setBuiltin(id,snap,model:model,switchTo:switchTo)},after:{self.reload(select:id)});return
        }
        let id=selectedID.isEmpty ? store.uniqueID(name,snap) : selectedID
        let previous=snap.doc.provider(id)
        let p=Provider(id:id,name:name.trimmed,baseURL:baseURL,envKey:previous.envKey)
        let token=digest(Data(secret.utf8))
        guard loadedURL==baseURL && (loadedKey.isEmpty ? secret.isEmpty : token==loadedKey) && checked.contains(defaultModel) else {
            _=alert("请获取模型","地址或 Key 已变化，或尚未选择模型。");return
        }
        let key=secret,models=items,selection=checked,defaultID=defaultModel
        perform({try self.store.save(snap,provider:p,secret:key,items:models,chosen:selection,model:defaultID,switchTo:switchTo)},after:{self.reload(select:id)})
    }
    func quickSwitch(_ id: String) {
        guard !working,!showChoose,!dirty || alert("放弃未保存的修改？","切换供应商将重新加载设置。",cancel:true) else { return }
        do {
            let snap=try store.load()
            if id==snap.doc.active { return }
            let pref = store.preference(id,snap)
            let needsModel = ConfigDocument.reserved.contains(id) ? (id != "openai" && pref.model.isEmpty) : !store.items(pref).1.contains(pref.model)
            if needsModel {
                reload(select:id);onManage?();return
            }
            perform({try self.store.switchProvider(id,snap)},after:{self.reload(select:id)})
        } catch { report(error) }
    }
    var onManage:(() -> Void)?
    func delete() {
        guard let snap=snapshot,!selectedID.isEmpty,!builtin,!working else { return }
        let id=selectedID
        guard alert("删除供应商？","不会删除共用的 .env 变量。",cancel:true) else { return }
        perform({try self.store.delete(id,snap)},after:{self.reload(select:"openai")})
    }
    func undo() {
        guard !working,!showChoose,!dirty || alert("放弃未保存的修改？","撤销将重新读取配置。",cancel:true) else { return }
        guard alert("撤销最近一次配置修改？","只恢复 config.toml，不恢复 API Key。",cancel:true) else { return }
        do {
            let snap=try store.load()
            perform({try self.store.undo(snap)},after:{self.reload()})
        } catch { report(error) }
    }
    func login(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            startup=SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval { _=alert("需要批准","请在系统设置 → 通用 → 登录项中批准 CodexProviderBar。") }
        } catch { report(error) }
    }
}

struct ManagementView: View {
    @ObservedObject var c: Controller
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                VStack(alignment:.leading,spacing:2) {
                    Text(L10n.text("供应商")).font(.title2.weight(.semibold))
                    Text("CodexProviderBar · \(AppVersion.display)").foregroundStyle(.secondary).font(.caption)
                }
                Spacer()
                Button { c.add() } label: { Label(L10n.text("添加"),systemImage:"plus") }.disabled(c.snapshot==nil)
                Button { c.delete() } label: { Label(L10n.text("删除供应商"), systemImage:"trash").labelStyle(.iconOnly) }.help(L10n.text("删除供应商")).disabled(c.builtin || c.selectedID.isEmpty)
            }
            Picker(L10n.text("供应商"),selection:Binding(get:{c.selectedID},set:{c.select($0)})) {
                ForEach(c.providers) { p in Text(p.id==c.active ? "●  "+p.name : p.name).tag(p.id) }
                if c.selectedID.isEmpty { Text(L10n.text("新供应商")).tag("") }
            }.labelsHidden()
            Divider()
            Grid(alignment:.leading,horizontalSpacing:18,verticalSpacing:14) {
                GridRow { Text(L10n.text("名称")); TextField(L10n.text("供应商名称"),text:$c.name).accessibilityLabel(L10n.text("供应商名称")).disabled(c.builtin) }
                GridRow { Text(L10n.text("API 地址")); TextField("https://…/v1",text:$c.baseURL).accessibilityLabel(L10n.text("API 地址")).disabled(c.builtin) }
                GridRow { Text("API Key"); SecureField(L10n.text(c.builtin ? "使用 Codex 内置登录" : (c.keyPresent ? "已配置 · 留空保持" : "输入 API Key")),text:$c.secret).accessibilityLabel("API Key").disabled(c.builtin) }
                GridRow {
                    Text(L10n.text("模型"))
                    HStack {
                        Text(c.builtin ? L10n.text("由 Codex 管理") : L10n.text("%ld 个已选模型",c.checked.count)).foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.text("获取模型…")) { c.fetch() }
                        if !c.builtin { Button(L10n.text("选择模型…")) { c.showChoose=true }.disabled(c.items.isEmpty) }
                    }
                }
                GridRow {
                    Text(L10n.text("默认模型"))
                    Picker(L10n.text("默认模型"),selection:$c.defaultModel) {
                        if c.selectedID == "openai" { Text(L10n.text("由 Codex 自动选择")).tag("") }
                        if c.builtin && c.selectedID != "openai" && c.defaultModel.isEmpty { Text(L10n.text("请选择默认模型")).tag("") }
                        if !c.builtin && c.checked.isEmpty { Text(L10n.text("请先勾选模型")).tag("") }
                        ForEach(c.builtin ? c.openAIModels : c.items.map(\.id).filter { c.checked.contains($0) },id:\.self) { Text($0).tag($0) }
                    }.labelsHidden()
                }
            }
            HStack {
                if c.working { ProgressView().controlSize(.small) }
                Text(c.message.isEmpty ? L10n.text("配置保存在 Codex 本地目录。") : c.message).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Spacer()
            }
            Spacer(minLength:0)
            Divider()
            HStack {
                Toggle(L10n.text("开机启动"),isOn:Binding(get:{c.startup},set:{c.login($0)})).toggleStyle(.checkbox)
                Spacer()
                Button(L10n.text("重新读取")) {
                    if !c.dirty || c.alert("放弃未保存的修改？","将重新读取磁盘配置。",cancel:true) { c.reload() }
                }
                Button(L10n.text("保存")) { c.save(false) }.disabled(c.snapshot==nil)
                Button(L10n.text("保存并切换")) { c.save(true) }.buttonStyle(.borderedProminent).disabled(c.snapshot==nil)
            }
        }
        .padding(24).frame(width:650,height:420)
        .disabled(c.working)
        .sheet(isPresented:$c.showChoose) { ModelChooser(items:c.items,initial:c.checked,onSave:c.finishChoose) }
    }
}
struct ModelChooser: View {
    let items:[ModelItem]
    let onSave:(Set<String>)->Void
    @State var selection:Set<String>
    @State var search=""
    @Environment(\.dismiss) private var dismiss
    init(items:[ModelItem],initial:Set<String>,onSave:@escaping(Set<String>)->Void) {
        self.items=items;self.onSave=onSave;_selection=State(initialValue:initial)
    }
    var visible:[ModelItem] { search.isEmpty ? items : items.filter { $0.id.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text(L10n.text("选择模型")).font(.title2.weight(.semibold))
            Text(L10n.text("已选 %ld / %ld",selection.count,items.count)).foregroundStyle(.secondary)
            TextField(L10n.text("搜索模型"),text:$search)
            List(visible) { m in
                Toggle(m.id,isOn:Binding(get:{selection.contains(m.id)},set:{if $0 {selection.insert(m.id)} else {selection.remove(m.id)}})).toggleStyle(.checkbox)
            }
            HStack {
                Button(L10n.text("全选")) { selection.formUnion(visible.map(\.id)) }
                Button(L10n.text("取消全选")) { selection.subtract(visible.map(\.id)) }
                Spacer()
                Button(L10n.text("取消")) { dismiss() }
                Button(L10n.text("应用选择")) { onSave(selection);dismiss() }.buttonStyle(.borderedProminent).disabled(selection.isEmpty)
            }
        }.padding(20).frame(width:530,height:410)
    }
}

@MainActor final class AppDelegate:NSObject,NSApplicationDelegate,NSMenuDelegate {
    let controller: Controller
    private let showManagementOnLaunch: Bool
    init(controller: Controller, showManagementOnLaunch: Bool = false) {
        self.controller = controller
        self.showManagementOnLaunch = showManagementOnLaunch
    }
    private(set) var status:NSStatusItem!
    private(set) var window:NSWindow?
    func applicationDidFinishLaunching(_ notification:Notification) {
        NSApp.setActivationPolicy(.accessory)
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        let menu=NSMenu();menu.delegate=self;menu.autoenablesItems=false;status.menu=menu
        controller.onRefresh={ [weak self] in self?.updateStatus() }
        controller.onManage={ [weak self] in self?.manage() }
        controller.reload()
        if controller.snapshot==nil || showManagementOnLaunch { manage() }
    }
    func updateStatus() {
        let p = controller.providers.first { $0.id == controller.active }
        let button=status.button
        if let url=Bundle.main.url(forResource:"StatusIcon",withExtension:"png"),let icon=NSImage(contentsOf:url) {
            icon.size=NSSize(width:16,height:16);icon.isTemplate=true;button?.image=icon
        } else { button?.image=NSImage(systemSymbolName:"arrow.left.arrow.right",accessibilityDescription:"CodexProviderBar") }
        button?.imagePosition = .imageLeading
        button?.title=controller.active.isEmpty ? "…" : (["openai":"GPT","aicodewith":"ACW","deepseek":"DS"][controller.active] ?? String((p?.name ?? controller.active).prefix(8)))
        button?.toolTip=(p?.name ?? controller.active)+" · "+(controller.activeModel.isEmpty ? L10n.text("自动") : controller.activeModel)
    }
    func menuWillOpen(_ menu:NSMenu) {
        // Re-read active provider without discarding an open, unsaved editor.
        if !controller.working && !controller.showChoose && !controller.dirty { controller.reload() }
        let diskSnapshot = try? controller.store.load()
        let menuProviders = diskSnapshot.map { controller.store.providers($0) } ?? []
        let active = diskSnapshot?.doc.active ?? ""
        let model = diskSnapshot?.doc.value("model") ?? ""
        if let diskSnapshot {
            controller.active = diskSnapshot.doc.active; controller.activeModel = model
        } else { controller.active = ""; controller.activeModel = "" }
        updateStatus()
        menu.removeAllItems()
        let info=NSMenuItem(title:diskSnapshot == nil ? L10n.text("未找到可读的 Codex 配置") : L10n.text("当前本地默认模型 · %@",model.isEmpty ? L10n.text("自动") : model),action:nil,keyEquivalent:"")
        info.isEnabled=false;menu.addItem(info);menu.addItem(.separator())
        for p in menuProviders {
            let item=NSMenuItem(title:p.name,action:#selector(switchItem(_:)),keyEquivalent:"")
            item.target=self;item.representedObject=p.id;item.state=p.id==active ? .on : .off
            item.isEnabled = !controller.working && !controller.showChoose;menu.addItem(item)
        }
        let available = !controller.working && !controller.showChoose
        menu.addItem(.separator())
        add(menu,"管理供应商…",#selector(manage));add(menu,"打开 Codex",#selector(openCodex),enabled:available)
        menu.addItem(.separator());add(menu,"选择配置目录…",#selector(directory),enabled:available);add(menu,"撤销配置修改…",#selector(undo),enabled:available && diskSnapshot != nil)
        menu.addItem(.separator())
        let languageMenu = NSMenu()
        languageMenu.autoenablesItems = false
        for language in InterfaceLanguage.allCases {
            let item = NSMenuItem(title: language.title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = language.rawValue
            item.state = L10n.selection == language ? .on : .off
            item.isEnabled = available
            languageMenu.addItem(item)
        }
        let languageItem = NSMenuItem(title: L10n.text("语言 / Language"), action: nil, keyEquivalent: "")
        languageItem.submenu = languageMenu
        languageItem.isEnabled = available
        menu.addItem(languageItem)
        let version = NSMenuItem(title:L10n.text("版本 %@",AppVersion.display),action:nil,keyEquivalent:"")
        version.isEnabled = false
        menu.addItem(version)
        add(menu,"退出 CodexProviderBar",#selector(quit),enabled:available)
    }
    func add(_ menu:NSMenu,_ title:String,_ action:Selector,enabled:Bool=true) {
        let item=NSMenuItem(title:L10n.text(title),action:action,keyEquivalent:"");item.target=self;item.isEnabled=enabled;menu.addItem(item)
    }
    @objc func selectLanguage(_ item: NSMenuItem) {
        if let raw = item.representedObject as? String, let language = InterfaceLanguage(rawValue: raw) {
            controller.changeLanguage(language)
        }
    }
    @objc func switchItem(_ item:NSMenuItem) { if let id=item.representedObject as? String { controller.quickSwitch(id) } }
    @objc func manage() {
        if window==nil {
            let w=NSWindow(contentRect:NSRect(x:0,y:0,width:650,height:420),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
            w.title="CodexProviderBar";w.isReleasedWhenClosed=false
            w.contentView=NSHostingView(rootView:ManagementView(c:controller));w.center();window=w
        }
        window?.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
    }
    @objc func directory() { manage();controller.chooseHome() }
    @objc func undo() { controller.undo() }
    @objc func openCodex() { controller.launch() }
    @objc func quit() {
        guard !controller.working, !controller.showChoose else { return }
        guard !controller.dirty || controller.alert("放弃未保存的修改？","退出前尚未保存的内容将丢失。",cancel:true) else { return }
        NSApp.terminate(nil)
    }
}

#if !CODEXBAR_GUI_TEST
@main struct NativeMain {
    @MainActor static func main() {
        let app=NSApplication.shared
        let delegate=AppDelegate(controller: Controller());app.delegate=delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

#endif
