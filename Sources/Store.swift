import Foundation
import Darwin

enum Disk {
    static let fm = FileManager.default
    static func isLink(_ url: URL) -> Bool {
        guard let attrs = try? fm.attributesOfItem(atPath:url.path) else { return false }
        return (attrs[.type] as? FileAttributeType) == .typeSymbolicLink
    }
    static func read(_ url: URL) throws -> Data? {
        try require(!isLink(url), L10n.core("不允许读取符号链接：%@", url.lastPathComponent))
        if !fm.fileExists(atPath:url.path) { return nil }
        let attrs = try fm.attributesOfItem(atPath:url.path)
        try require(attrs[.type] as? FileAttributeType == .typeRegular, "文件类型不受支持。")
        try require(((attrs[.size] as? NSNumber)?.intValue ?? 0) <= 20*1024*1024, "文件过大。")
        return try Data(contentsOf:url)
    }
    static func directory(_ url: URL) throws {
        try require(!isLink(url), "目录为符号链接，拒绝写入。")
        try fm.createDirectory(at:url,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    }
    static func replace(_ url: URL, _ data: Data?, expected: Data?) throws {
        try require(try read(url) == expected, "文件已被其他程序修改，请重新读取。")
        guard let data = data else { if expected != nil { try fm.removeItem(at:url) }; return }
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".codexbar-"+UUID().uuidString)
        try require(fm.createFile(atPath:tmp.path,contents:data,attributes:[.posixPermissions:0o600]), "暂存文件失败。")
        defer { try? fm.removeItem(at:tmp) }
        let handle = try FileHandle(forWritingTo:tmp); try handle.synchronize(); try handle.close()
        try require(try read(url) == expected, "文件已被其他程序修改，请重新读取。")
        try require(rename(tmp.path,url.path) == 0, L10n.core("无法替换 %@。", url.lastPathComponent))
    }
    static func immutable(_ url: URL, _ data: Data) throws {
        if let old = try read(url) { try require(old == data,"模型缓存内容异常。"); return }
        try replace(url,data,expected:nil)
    }
}
struct Preference: Codable {
    var model: String = ""
    var effort: String = ""
    var catalog_mode: String = "auto"
    var catalog_path: String = ""
    var catalog_url: String = ""
    var model_source_url: String?
    var available_path: String?
    var observed_catalog_url: String?
    // Beta preferences occasionally omit fields.
    enum CodingKeys: String, CodingKey { case model,effort,catalog_mode,catalog_path,catalog_url,model_source_url,available_path,observed_catalog_url }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        model = try c.decodeIfPresent(String.self,forKey:.model) ?? ""
        effort = try c.decodeIfPresent(String.self,forKey:.effort) ?? ""
        catalog_mode = try c.decodeIfPresent(String.self,forKey:.catalog_mode) ?? "auto"
        catalog_path = try c.decodeIfPresent(String.self,forKey:.catalog_path) ?? ""
        catalog_url = try c.decodeIfPresent(String.self,forKey:.catalog_url) ?? ""
        model_source_url = try c.decodeIfPresent(String.self,forKey:.model_source_url)
        available_path = try c.decodeIfPresent(String.self,forKey:.available_path)
        observed_catalog_url = try c.decodeIfPresent(String.self,forKey:.observed_catalog_url)
    }
}
struct Snapshot {
    let config: Data
    let doc: ConfigDocument
    let env: Data?
    let preferences: [String:Preference]
    let preferenceData: Data?
}
final class Store {
    let home: URL
    let support: URL
    var config: URL { home.appendingPathComponent("config.toml") }
    var env: URL { home.appendingPathComponent(".env") }
    var prefs: URL { support.appendingPathComponent("settings.json") }
    var backups: URL { home.appendingPathComponent("provider-switch-backups") }
    init(home: URL, support: URL) { self.home = home.standardizedFileURL; self.support = support }
    static var defaultSupport: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/CodexBar") }
    static func detect() -> URL {
        let file = defaultSupport.appendingPathComponent("location.json")
        if let data = try? Data(contentsOf:file), let obj = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
           let path = obj["codex_home"] as? String, !path.isEmpty { return URL(fileURLWithPath:(path as NSString).expandingTildeInPath) }
        if let home = ProcessInfo.processInfo.environment["CODEX_HOME"], !home.isEmpty { return URL(fileURLWithPath:(home as NSString).expandingTildeInPath) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    }
    func load() throws -> Snapshot {
        guard let data = try Disk.read(config) else { throw Problem("没有找到 config.toml，请选择 Codex 配置目录。") }
        let raw = try Disk.read(prefs)
        let saved = try raw.map { try JSONDecoder().decode([String:Preference].self,from:$0) } ?? [:]
        return Snapshot(config:data,doc:try ConfigDocument(data),env:try Disk.read(env),preferences:saved,preferenceData:raw)
    }
    func key(_ id: String) -> String { home.path+"|"+id }
    func providers(_ snapshot: Snapshot) -> [Provider] {
        var ids = Set(snapshot.doc.providerIDs)
        if ConfigDocument.reserved.contains(snapshot.doc.active) { ids.insert(snapshot.doc.active) }
        for id in ConfigDocument.reserved where snapshot.preferences[key(id)] != nil { ids.insert(id) }
        ids.remove("openai")
        return (["openai"] + ids.sorted()).map { snapshot.doc.provider($0) }
    }
    func preference(_ id: String, _ snap: Snapshot) -> Preference {
        let doc = snap.doc, scope = ["model_providers",id]
        var p = snap.preferences[key(id)] ?? Preference()
        if snap.preferences[key(id)] == nil {
            let profile = ["profiles",id]
            if doc.value("model_provider",scope:profile) == id {
                p.model = doc.value("model",scope:profile) ?? ""
                p.effort = doc.value("model_reasoning_effort",scope:profile) ?? ""
                p.catalog_path = doc.value("model_catalog_json",scope:profile) ?? ""
            }
            let legacy = home.appendingPathComponent("model-catalogs/\(id).json")
            if p.catalog_path.isEmpty && FileManager.default.fileExists(atPath:legacy.path) { p.catalog_path = legacy.path }
            if !p.catalog_path.isEmpty { p.catalog_mode = "local" }
        }
        let currentURL = doc.value("model_catalog_url",scope:scope)
        if id == doc.active {
            p.model = doc.value("model") ?? ""; p.effort = doc.value("model_reasoning_effort") ?? ""
            p.catalog_path = doc.value("model_catalog_json") ?? ""; p.catalog_mode = p.catalog_path.isEmpty ? "auto" : "local"
        }
        if (p.observed_catalog_url != nil || p.model_source_url != nil), p.observed_catalog_url != currentURL {
            p.catalog_mode = "auto"; p.catalog_path = ""; p.available_path = nil
        }
        // Beta's retired local catalog service sometimes left only its URL in config.
        if p.catalog_mode != "local", !ConfigDocument.reserved.contains(id),
           currentURL == "http://127.0.0.1:51187/\(id).json" {
            let fallback = home.appendingPathComponent("model-catalogs/\(id).json")
            if FileManager.default.fileExists(atPath:fallback.path) {
                p.catalog_mode = "local"; p.catalog_path = fallback.path
            }
        }
        if !p.catalog_path.isEmpty { p.catalog_path = catalogURL(p.catalog_path).path }
        if let path=p.available_path, !path.isEmpty { p.available_path=catalogURL(path).path }
        let otherOwner = snap.preferences.contains { k,v in k.hasPrefix(home.path+"|") && k != key(id) && !v.catalog_path.isEmpty && catalogURL(v.catalog_path).path == p.catalog_path }
        if ConfigDocument.reserved.contains(id) {
            if otherOwner { p.model = ""; p.effort = "" }
            p.catalog_mode = "auto"; p.catalog_path = ""; p.available_path = nil
            return p
        }
        if otherOwner || (p.model_source_url != nil && p.model_source_url != doc.provider(id).baseURL) {
            p.catalog_mode = "auto"; p.catalog_path = ""; p.available_path = nil
        }
        return p
    }
    private func catalogURL(_ path: String) -> URL {
        let expanded = (path as NSString).expandingTildeInPath
        return URL(fileURLWithPath:expanded,relativeTo:home.appendingPathComponent("",isDirectory:true)).standardizedFileURL
    }
    func items(_ p: Preference) -> ([ModelItem], Set<String>) {
        guard p.catalog_mode == "local", !p.catalog_path.isEmpty,
              let data = try? Disk.read(URL(fileURLWithPath:p.catalog_path)), let models = try? Discovery.parse(data) else { return ([],[]) }
        let selected = Set(models.map(\.id))
        if let path=p.available_path, let raw=try? Disk.read(URL(fileURLWithPath:path)), let cache=try? Discovery.cached(raw) {
            let ids=Set(cache.map(\.id))
            return (cache+models.filter { !ids.contains($0.id) },selected)
        }
        return (models,selected)
    }
    func uniqueID(_ name: String, _ snap: Snapshot) -> String {
        let raw = name.lowercased().replacingOccurrences(of:"[^a-z0-9_-]+",with:"-",options:.regularExpression).trimmingCharacters(in:CharacterSet(charactersIn:"-_"))
        let base = raw.isEmpty ? "provider-"+String(digest(Data(name.utf8)).prefix(8)) : String(raw.prefix(48))
        var id = base, i=2
        let used = Set(snap.doc.providerIDs + ConfigDocument.reserved)
        while used.contains(id) { id=base+"-\(i)"; i+=1 }
        return id
    }
    func globals(_ id: String, _ p: Preference) -> [String:String?] {
        ["model_provider":id,"model":p.model.isEmpty ? nil : p.model,
         "model_reasoning_effort":p.effort.isEmpty ? nil : p.effort,
         "model_catalog_json":ConfigDocument.reserved.contains(id) || p.catalog_mode != "local" ? nil : p.catalog_path]
    }
    private func managedCatalogFolder(_ id: String) throws -> URL {
        let modelRoot = home.appendingPathComponent("model-catalogs")
        let appRoot = modelRoot.appendingPathComponent("codexbar")
        let folder = appRoot.appendingPathComponent(id)
        for dir in [modelRoot, appRoot, folder] { try Disk.directory(dir) }
        return folder
    }
    func save(_ snap: Snapshot, provider input: Provider, secret: String, items: [ModelItem], chosen: Set<String>, model: String, switchTo: Bool) throws {
        var p=input
        try require(!p.builtin && matches("^[A-Za-z0-9_-]{1,64}$",p.id) && !p.name.trimmed.isEmpty, "供应商名称或标识不合法。")
        _ = try Discovery.endpoint(p.baseURL)
        let oldPref=preference(p.id,snap)
        let local=try LocalEnv.File(snap.env)
        p.envKey = try LocalEnv.variable(p,all:providers(snap),changing:!secret.isEmpty,occupied:Set(local.assignments.map(\.key)))
        let scope=["model_providers",p.id]
        if secret.isEmpty {
            try require(local.key(p.envKey) != nil && !ConfigDocument.auth.filter { $0 != "env_key" }.contains { snap.doc.has($0,scope:scope) }
                        && !snap.doc.headers.contains { $0.path.starts(with:scope) && $0.path.count>2 && ConfigDocument.auth.contains($0.path[2]) }, "请重新输入 API Key 以迁移认证。")
        }
        let envData: Data? = secret.isEmpty ? snap.env : try local.replacing(p.envKey,secret:secret)
        let rawCatalog = try Discovery.catalog(items,selected:chosen,defaultModel:model)
        let (data, effort) = try Discovery.acwAstraCatalog(rawCatalog,baseURL:p.baseURL,defaultModel:model,
                                                        effort:oldPref.model == model ? oldPref.effort : "")
        let available=try JSONSerialization.data(withJSONObject:items.map(\.cache),options:[.sortedKeys])
        let folder = try managedCatalogFolder(p.id)
        let catalog=folder.appendingPathComponent(digest(data)+".json")
        let cache=folder.appendingPathComponent("available-"+digest(available)+".json")
        try Disk.immutable(catalog,data); try Disk.immutable(cache,available)
        var pref=Preference()
        pref.model=model; pref.effort=effort
        pref.catalog_mode="local";pref.catalog_path=catalog.path;pref.available_path=cache.path;pref.model_source_url=p.baseURL
        let activate=switchTo || snap.doc.active==p.id
        var ps=snap.preferences
        if activate && snap.doc.active != p.id { ps[key(snap.doc.active)]=preference(snap.doc.active,snap) }
        ps[key(p.id)]=pref
        let new=try snap.doc.rewriting(globals:activate ? globals(p.id,pref) : [:],provider:p)
        try commit(snap,new:new,newEnv:envData,newPrefs:ps)
    }
    func switchProvider(_ id: String, _ snap: Snapshot) throws {
        var p=preference(id,snap)
        let provider=snap.doc.provider(id)
        if provider.builtin {
            try require(id == "openai" || !p.model.isEmpty, "请先选择默认模型。")
        } else {
            try require(snap.doc.providerIDs.contains(id), "供应商未配置。")
            guard p.catalog_mode == "local", !p.catalog_path.isEmpty,
                  let raw = try? Disk.read(URL(fileURLWithPath:p.catalog_path)),
                  let models = try? Discovery.parse(raw), models.contains(where: { $0.id == p.model }) else {
                throw Problem("请先获取、勾选并保存该供应商模型。")
            }
            let scope=["model_providers",id]
            try require(matches(LocalEnv.namePattern,provider.envKey) && !ConfigDocument.auth.filter { $0 != "env_key" }.contains { snap.doc.has($0,scope:scope) }
                        && !snap.doc.headers.contains { $0.path.starts(with:scope) && $0.path.count>2 && ConfigDocument.auth.contains($0.path[2]) }, "请先在管理界面迁移局部 API Key。")
            let (data, effort) = try Discovery.acwAstraCatalog(raw,baseURL:provider.baseURL,defaultModel:p.model,effort:p.effort)
            p.effort = effort
            if data != raw {
                let catalog = try managedCatalogFolder(id).appendingPathComponent(digest(data)+".json")
                try Disk.immutable(catalog,data)
                p.catalog_path = catalog.path
            }
        }
        var ps=snap.preferences
        if snap.doc.active != id { ps[key(snap.doc.active)]=preference(snap.doc.active,snap) }
        ps[key(id)]=p
        let new=try snap.doc.rewriting(globals:globals(id,p),provider:provider.builtin ? nil : provider)
        try commit(snap,new:new,newEnv:snap.env,newPrefs:ps)
    }
    func setBuiltin(_ id: String, _ snap: Snapshot, model: String, switchTo: Bool) throws {
        try require(ConfigDocument.reserved.contains(id), "供应商不是内置供应商。")
        try require(id == "openai" || !model.isEmpty, "请先选择默认模型。")
        var p=preference(id,snap)
        if p.model != model { p.effort="" };p.model=model
        var ps=snap.preferences
        if switchTo && snap.doc.active != id { ps[key(snap.doc.active)]=preference(snap.doc.active,snap) }
        ps[key(id)]=p
        let new = (switchTo || snap.doc.active==id) ? try snap.doc.rewriting(globals:globals(id,p)) : snap.config
        try commit(snap,new:new,newEnv:snap.env,newPrefs:ps)
    }
    func delete(_ id: String,_ snap: Snapshot) throws {
        try require(id != snap.doc.active && snap.doc.providerIDs.contains(id), "请先切换到其他供应商。")
        // Keep the provider's preference so config-only undo can restore it.
        try commit(snap,new:snap.doc.rewriting(delete:id),newEnv:snap.env,newPrefs:snap.preferences)
    }
    func commit(_ snap: Snapshot,new: Data,newEnv: Data?,newPrefs: [String:Preference]) throws {
        try Disk.directory(backups); try Disk.directory(support)
        let lockURL=backups.appendingPathComponent(".lock")
        let fd=open(lockURL.path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
        try require(fd >= 0,"无法锁定配置。"); defer { close(fd) }
        try require(flock(fd,LOCK_EX)==0,"无法锁定配置。");defer { flock(fd,LOCK_UN) }
        try require(try Disk.read(config)==snap.config && Disk.read(env)==snap.env && Disk.read(prefs)==snap.preferenceData,"本地配置已更改，请重新读取。")
        _ = try ConfigDocument(new)
        let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        let prefData=try encoder.encode(newPrefs)
        var backup: URL?
        var didEnv=false,didPref=false
        do {
            if newEnv != snap.env { try Disk.replace(env,newEnv,expected:snap.env);didEnv=true }
            if prefData != snap.preferenceData { try Disk.replace(prefs,prefData,expected:snap.preferenceData);didPref=true }
            if new != snap.config {
                let name=String(Int64(Date().timeIntervalSince1970*1_000_000_000))+"-"+digest(new)+".toml"
                let path=backups.appendingPathComponent(name)
                try Disk.replace(path,snap.config,expected:nil)
                backup=path
                try Disk.replace(config,new,expected:snap.config)
            }
        } catch {
            var rollbackFailed=false
            if let backup { do { try Disk.replace(backup,nil,expected:snap.config) } catch { rollbackFailed=true } }
            if didPref { do { try Disk.replace(prefs,snap.preferenceData,expected:prefData) } catch { rollbackFailed=true } }
            if didEnv { do { try Disk.replace(env,snap.env,expected:newEnv) } catch { rollbackFailed=true } }
            if rollbackFailed { throw Problem("写入失败且文件已被其他程序修改，自动回滚不完整，请检查配置。") }
            throw error
        }
    }
    func undo(_ snap: Snapshot) throws {
        let all=try FileManager.default.contentsOfDirectory(at:backups,includingPropertiesForKeys:nil).filter { $0.pathExtension=="toml" }.sorted { $0.lastPathComponent<$1.lastPathComponent }
        guard let last=all.last,last.deletingPathExtension().lastPathComponent.hasSuffix("-"+digest(snap.config)),let old=try Disk.read(last) else { throw Problem("未找到匹配当前配置的备份。") }
        try commit(snap,new:old,newEnv:snap.env,newPrefs:snap.preferences)
    }
}
