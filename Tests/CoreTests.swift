import Foundation
import Darwin
@main struct CoreTests {
    static func rejects(_ action: () throws -> Void) {
        do { try action() } catch { return }
        preconditionFailure("Expected failure")
    }
    static func acwReasoningRegression(_ home: URL) throws {
        let store = Store(home: home, support: home.appendingPathComponent("support"))
        try Disk.directory(home)
        let source = """
        model_provider = "aicodewith"
        model = "gpt-6.3-astra"
        model_reasoning_effort = "none"
        model_catalog_json = "old.json"
        [model_providers.aicodewith]
        name = "ACW"
        base_url = "https://api.aicodewith.ai/v1"
        env_key = "ACW_API_KEY"
        """
        let models = try Discovery.parse(Data(#"{"data":[{"id":"gpt-6.3-astra"},{"id":"gpt-6.2-sol"},{"id":"gpt-6.2-astra"}]}"#.utf8))
        let selected = Set(models.map(\.id))
        let astra = "gpt-6.3-astra"
        let old = try Discovery.catalog(models,selected:selected,defaultModel:astra)
        let oldURL = home.appendingPathComponent("old.json")
        try Disk.replace(oldURL,old,expected:nil)
        try Disk.replace(store.config,Data(source.utf8),expected:nil)
        try Disk.replace(store.env,Data("ACW_API_KEY=test\n".utf8),expected:nil)
        let initial = try store.load()
        try store.switchProvider("openai",initial)
        let openai = try store.load()
        precondition(openai.doc.value("model_reasoning_effort") == nil)
        try store.switchProvider("aicodewith",openai)
        let migrated = try store.load()
        precondition(migrated.doc.value("model_reasoning_effort") == "medium" && migrated.env == initial.env)
        let path = migrated.doc.value("model_catalog_json")!
        precondition(path != oldURL.path)
        let original = try Disk.read(oldURL)
        precondition(original == old)
        let updated = try Disk.read(URL(fileURLWithPath:path))!
        let entries = try Discovery.parse(updated)
        precondition(Set(entries.map(\.id)) == selected)
        let metadata = entries[0].metadata!
        let levels = metadata["supported_reasoning_levels"] as! [[String:String]]
        precondition(levels.compactMap { $0["effort"] } == ["low","medium","high","xhigh","max"])
        precondition(metadata["default_reasoning_level"] as? String == "medium")
        precondition(entries.dropFirst().allSatisfy { ($0.metadata?["supported_reasoning_levels"] as? [Any])?.isEmpty == true })
        let (unchanged, preserved) = try Discovery.acwAstraCatalog(updated,baseURL:"https://api.aicodewith.ai/v1",defaultModel:astra,effort:"high")
        precondition(unchanged == updated && preserved == "high")
        let (other, unrelated) = try Discovery.acwAstraCatalog(old,baseURL:"https://example.test/v1",defaultModel:astra,effort:"none")
        precondition(other == old && unrelated == "none")
        let native = Data(#"{"models":[{"slug":"gpt-6.3-astra","default_reasoning_level":"low","supported_reasoning_levels":[{"effort":"low","description":"Provider text"}]}]}"#.utf8)
        let (keptNative, nativeEffort) = try Discovery.acwAstraCatalog(native,baseURL:"https://api.aicodewith.ai/v1",defaultModel:astra,effort:"high")
        precondition(keptNative == native && nativeEffort == "low")
        let (_, solEffort) = try Discovery.acwAstraCatalog(old,baseURL:"https://api.aicodewith.ai/v1",defaultModel:"gpt-6.2-sol",effort:"none")
        precondition(solEffort == "none")
        // Saving the active provider also repairs an old config without switching away.
        try Disk.replace(store.config,initial.config,expected:migrated.config)
        let active = try store.load()
        try store.save(active,provider:active.doc.provider("aicodewith"),secret:"",items:models,chosen:selected,model:astra,switchTo:false)
        let saved = try store.load()
        precondition(saved.doc.value("model_reasoning_effort") == "medium" && saved.doc.value("model_catalog_json") == path)
    }
    static func main() throws {
        for (id, name, title) in [("aicodewith", "aicodewith", "ACW"), ("acw", "AI Code With", "ACW"),
                                  ("openai", "OpenAI", "GPT"), ("deepseek", "DeepSeek", "DS"),
                                  ("custom", "Custom Provider", "Custom P"), ("", "", "…")] {
            precondition(Provider.statusTitle(id:id,name:name) == title)
        }
        let source = """
        # retained
        model = "gpt-official"
        model_provider = "openai"
        [desktop]
        example = ["a",
          "b"]
        [model_providers.custom]
        name = "Custom"
        base_url = "https://api.example.test/chatgpt/v1"
        env_key = "OPENAI_API_KEY"
        model_catalog_url = "http://127.0.0.1:51187/custom.json"
        request_max_retries = 6
        [model_providers.deepseek]
        name = "DeepSeek"
        base_url = "https://api.deepseek.com"
        env_key = "DEEPSEEK_API_KEY"
        [plugins.test]
        enabled = true

        """
        let raw=Data(source.utf8)
        let doc=try ConfigDocument(raw)
        precondition(doc.active=="openai" && doc.providerIDs==["custom","deepseek"])
        let changed=try doc.rewriting(globals:["model":"deepseek-flash","model_provider":"deepseek","model_catalog_json":nil])
        let d=try ConfigDocument(changed)
        precondition(d.active=="deepseek" && d.value("model")=="deepseek-flash")
        let text=String(decoding:changed,as:UTF8.self)
        precondition(text.contains("request_max_retries = 6") && text.contains("enabled = true") && text.contains("# retained"))
        let env=try LocalEnv.File(Data("OPENAI_API_KEY='old'\nDEEPSEEK_API_KEY=xyz\nOTHER=unchanged\n".utf8))
        precondition(env.key("DEEPSEEK_API_KEY")=="xyz")
        let updated=try env.replacing("DEEPSEEK_API_KEY",secret:"new-test-key")
        let env2=try LocalEnv.File(updated)
        precondition(env2.key("DEEPSEEK_API_KEY")=="new-test-key" && env2.key("OTHER")=="unchanged")
        let url=try Discovery.endpoint("https://api.example.test/chatgpt/v1")
        precondition(url.absoluteString=="https://api.example.test/chatgpt/v1/models")
        let models=try Discovery.parse(Data(#"{"data":[{"id":"deepseek-flash"},{"id":"deepseek-v4-pro"}]}"#.utf8))
        let catalog=try Discovery.catalog(models,selected:["deepseek-flash"],defaultModel:"deepseek-flash")
        let selected=try Discovery.parse(catalog)
        precondition(selected.map(\.id)==["deepseek-flash"])
        let home=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Disk.directory(home);defer{try? FileManager.default.removeItem(at:home)}
        try acwReasoningRegression(home.appendingPathComponent("acw-reasoning"))
        print("PASS: ACW Astra reasoning catalog, saved defaults and legacy-catalog migration")
        let store=Store(home:home,support:home.appendingPathComponent("support"))
        try Disk.replace(store.config,raw,expected:nil)
        try Disk.replace(store.env,Data("DEEPSEEK_API_KEY=test\n".utf8),expected:nil)
        let snap=try store.load()
        try store.save(snap,provider:doc.provider("deepseek"),secret:"",items:models,chosen:["deepseek-flash","deepseek-v4-pro"],model:"deepseek-flash",switchTo:true)
        let next=try store.load()
        precondition(next.doc.active=="deepseek" && next.doc.value("model")=="deepseek-flash")
        try store.switchProvider("openai",next)
        let switched=try store.load()
        precondition(switched.doc.active=="openai" && switched.doc.value("model_catalog_json")==nil && switched.doc.value("model")=="gpt-official")
        try store.undo(switched)
        let undone=try store.load()
        precondition(undone.doc.active=="deepseek")
        // Preserve the Beta 4 legacy catalog and preference on first switch.
        let legacy = home.appendingPathComponent("legacy")
        try Disk.directory(legacy)
        let migration = Store(home:legacy,support:legacy.appendingPathComponent("support"))
        let migrationConfig = Data((source + "\n[profiles.deepseek]\nmodel_provider = \"deepseek\"\nmodel = \"deepseek-flash\"\n").utf8)
        try Disk.replace(migration.config,migrationConfig,expected:nil)
        try Disk.directory(legacy.appendingPathComponent("model-catalogs"))
        try Disk.replace(legacy.appendingPathComponent("model-catalogs/deepseek.json"),catalog,expected:nil)
        let migrationSnap = try migration.load()
        precondition(migration.preference("deepseek",migrationSnap).model == "deepseek-flash")
        precondition(migration.items(migration.preference("deepseek",migrationSnap)).1 == ["deepseek-flash"])
        let legacyURLConfig = Data("model_provider = \"deepseek\"\nmodel = \"deepseek-flash\"\n[model_providers.deepseek]\nname = \"DS\"\nbase_url = \"https://api.deepseek.com\"\nenv_key = \"DEEPSEEK_API_KEY\"\nmodel_catalog_url = \"http://127.0.0.1:51187/deepseek.json\"\n".utf8)
        try Disk.replace(migration.config,legacyURLConfig,expected:migrationConfig)
        let legacyURLSnap = try migration.load()
        precondition(migration.items(migration.preference("deepseek",legacyURLSnap)).1 == ["deepseek-flash"])
        let relativeConfig = Data("model_provider = \"deepseek\"\nmodel = \"deepseek-flash\"\nmodel_catalog_json = \"model-catalogs/deepseek.json\"\n".utf8)
        try Disk.replace(migration.config,relativeConfig,expected:legacyURLConfig)
        let relativeSnap = try migration.load()
        precondition(migration.items(migration.preference("deepseek",relativeSnap)).1 == ["deepseek-flash"])

        // CRUD, Key rotation, selected-only catalogue, clearing OpenAI model.
        try store.switchProvider("openai",undone)
        let beforeCreate = try store.load()
        let provider = Provider(id:store.uniqueID("New Provider",beforeCreate),name:"New Provider",baseURL:"https://example.test/v1",envKey:"")
        let initialSecret = "fake-$# value"
        try store.save(beforeCreate,provider:provider,secret:initialSecret,items:models,chosen:["deepseek-flash"],model:"deepseek-flash",switchTo:false)
        let created = try store.load()
        let saved = created.doc.provider(provider.id)
        precondition(saved.envKey.hasPrefix("CB_") && created.doc.active == "openai")
        let envFile = try LocalEnv.File(created.env)
        precondition(envFile.key(saved.envKey) == initialSecret && envFile.key("DEEPSEEK_API_KEY") == "test")
        precondition(!String(decoding:created.config,as:UTF8.self).contains(initialSecret))
        precondition(!String(decoding:created.preferenceData!,as:UTF8.self).contains(initialSecret))
        let permissions = try FileManager.default.attributesOfItem(atPath:store.env.path)[.posixPermissions] as? NSNumber
        precondition(permissions?.intValue == 0o600)
        let savedPref = store.preference(provider.id,created)
        precondition(store.items(savedPref).0.count == 2 && store.items(savedPref).1 == ["deepseek-flash"])
        try store.save(created,provider:saved,secret:"new-fake-key",items:models,chosen:["deepseek-flash"],model:"deepseek-flash",switchTo:false)
        let rotated = try store.load()
        precondition(rotated.config == created.config)
        let rotatedEnv = try LocalEnv.File(rotated.env)
        precondition(rotatedEnv.key(saved.envKey) == "new-fake-key")
        try store.switchProvider(provider.id,rotated)
        let activated = try store.load()
        precondition(activated.doc.value("model_catalog_json") == savedPref.catalog_path)
        rejects { try store.delete(provider.id,activated) }
        try store.setBuiltin("openai",activated,model:"",switchTo:true)
        let auto = try store.load()
        precondition(auto.doc.active == "openai" && auto.doc.value("model") == nil && auto.doc.value("model_catalog_json") == nil)
        try store.delete(provider.id,auto)
        let deleted = try store.load()
        precondition(!deleted.doc.providerIDs.contains(provider.id) && deleted.env == auto.env)
        try store.undo(deleted)
        let restored = try store.load()
        precondition(restored.doc.providerIDs.contains(provider.id))
        precondition(store.items(store.preference(provider.id,restored)).1 == ["deepseek-flash"])

        // A different program's edits cannot be overwritten by a stale snapshot.
        let external = restored.config + Data("\n# external edit\n".utf8)
        try Disk.replace(store.config,external,expected:restored.config)
        rejects { try store.switchProvider(provider.id,restored) }
        let conflicted = try store.load()
        precondition(conflicted.config == external && conflicted.env == restored.env)
        rejects { try store.undo(conflicted) }
        let externalEnv = restored.env! + Data("OTHER=untouched\n".utf8)
        try Disk.replace(store.env,externalEnv,expected:restored.env)
        rejects { try store.save(conflicted,provider:saved,secret:"conflict",items:models,chosen:["deepseek-flash"],model:"deepseek-flash",switchTo:false) }
        let afterConflict = try store.load()
        precondition(afterConflict.config == external && afterConflict.env == externalEnv)

        // Reproduce a failed config replacement after env and prefs have been staged.
        let rollbackConfig = afterConflict.config
        let beforeBackups = try FileManager.default.contentsOfDirectory(atPath:store.backups.path).sorted()
        precondition(chflags(store.config.path,UInt32(UF_IMMUTABLE)) == 0)
        defer { _ = chflags(store.config.path,0) }
        rejects { try store.save(afterConflict,provider:saved,secret:"rollback",items:models,chosen:["deepseek-v4-pro"],model:"deepseek-v4-pro",switchTo:true) }
        let rolledBack = try store.load()
        precondition(rolledBack.config == rollbackConfig && rolledBack.env == afterConflict.env && rolledBack.preferenceData == afterConflict.preferenceData)
        let afterBackups = try FileManager.default.contentsOfDirectory(atPath:store.backups.path).sorted()
        precondition(afterBackups == beforeBackups)
        _ = chflags(store.config.path,0)

        // dotenv safety, shared/reserved Key protection and legacy auth migration.
        let shared = Provider(id:"x",name:"X",baseURL:"",envKey:"SHARED_API_KEY")
        let shared2 = Provider(id:"y",name:"Y",baseURL:"",envKey:"SHARED_API_KEY")
        let sharedVariable = try LocalEnv.variable(shared,all:[shared,shared2],changing:true)
        precondition(sharedVariable != shared.envKey)
        let reservedVariable = try LocalEnv.variable(doc.provider("custom"),all:[],changing:true)
        precondition(reservedVariable != "OPENAI_API_KEY")
        let literals = try LocalEnv.File(Data("X='literal-$# value'\nY=\"abc\" # comment\nZ=\"$OTHER\"\nEMPTY=''\n".utf8))
        precondition(literals.key("X") == "literal-$# value" && literals.key("Y") == "abc" && literals.key("Z") == nil && literals.key("EMPTY") == nil)
        rejects { _ = try LocalEnv.File(Data("X=one\nX=two\n".utf8)).replacing("X",secret:"bad") }
        rejects { _ = try LocalEnv.File(Data("X=\"multi\nline\"\n".utf8)) }
        rejects { _ = try literals.replacing("X",secret:"bad'key") }
        rejects { _ = try ConfigDocument(Data("model = \"a\"\nmodel = \"b\"\n".utf8)) }
        let preserved = Data("# preserve formatting\nmodel_provider = 'custom'\nmodel = 'custom-model' # current\n[model_providers.custom]\nname = 'Custom'\nwire_api = 'responses'\nbase_url = 'https://example.test' # unchanged\nenv_key = 'CUSTOM_API_KEY'\n".utf8)
        let preservedDoc = try ConfigDocument(preserved)
        let noChange = try preservedDoc.rewriting(globals:["model_provider":"custom","model":"custom-model","model_catalog_json":nil],provider:preservedDoc.provider("custom"))
        precondition(noChange == preserved)
        let auth = try ConfigDocument(Data("[model_providers.legacy]\nname = \"Legacy\"\nexperimental_bearer_token = \"fake\"\nfuture_option = true\n[model_providers.legacy.auth]\ncommand = \"fake\"\n".utf8))
        let migratedAuth = try ConfigDocument(auth.rewriting(provider:Provider(id:"legacy",name:"Legacy",baseURL:"https://example.test",envKey:"LEGACY_API_KEY")))
        precondition(!migratedAuth.has("experimental_bearer_token",scope:["model_providers","legacy"]) && migratedAuth.has("future_option",scope:["model_providers","legacy"]))
        precondition(!migratedAuth.headers.contains { $0.path == ["model_providers","legacy","auth"] })
        let variableProvider = Provider(id: "collision", name: "Collision", baseURL: "https://example.test", envKey: "")
        let variable = try LocalEnv.variable(variableProvider,all:[],changing:true)
        let distinct = try LocalEnv.variable(variableProvider,all:[],changing:true,occupied:[variable])
        precondition(variable != distinct)
        // Existing Codex built-in providers remain read-only and switchable.
        let builtinHome = home.appendingPathComponent("builtin")
        try Disk.directory(builtinHome)
        let builtinStore = Store(home:builtinHome,support:builtinHome.appendingPathComponent("support"))
        try Disk.replace(builtinStore.config,Data("model_provider = \"ollama\"\nmodel = \"local-model\"\n".utf8),expected:nil)
        let builtinSnapshot = try builtinStore.load()
        precondition(builtinStore.providers(builtinSnapshot).map(\.id) == ["openai", "ollama"])
        try builtinStore.switchProvider("openai",builtinSnapshot)
        let openAI = try builtinStore.load()
        precondition(builtinStore.providers(openAI).map(\.id).contains("ollama"))
        try builtinStore.switchProvider("ollama",openAI)
        let local = try builtinStore.load()
        precondition(local.doc.active == "ollama" && local.doc.value("model") == "local-model")
        print("PASS: configuration, dotenv, legacy migration, CRUD, Key rotation, immutable catalog, switching, undo, conflict and rollback")
    }
}
