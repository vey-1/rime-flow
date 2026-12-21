"""Adapt only the disposable Hamster checkout to separate app/extension sandboxes."""
from pathlib import Path
import plistlib


def replace(path, old, new):
    path = Path(path)
    data = path.read_text(encoding="utf8")
    if data.count(old) != 1:
        raise ValueError(f"Unexpected Hamster source: {path} {old}")
    path.write_text(data.replace(old, new), encoding="utf8")


kit = Path("Packages/HamsterKit/Sources")
keyboard = Path("Packages/HamsterKeyboardKit/Sources")
replace(kit / "Extensions/UserDefaults+.swift",
        "UserDefaults(suiteName: HamsterConstants.appGroupName)!", "UserDefaults.standard")
shared = """FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)!"""
replace(kit / "Persistent/PersistentController.swift", shared,
        "FileManager.sandboxDirectory")
replace(kit / "Extensions/FileManager+.swift", shared,
        "FileManager.sandboxDirectory")
replace(keyboard / "KeyboardKit/Keyboard/KeyboardContext.swift",
        """let data = try Data(contentsOf: FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("/build/hamster.plist"))
      self.hamsterConfiguration = try PropertyListDecoder().decode(HamsterConfiguration.self, from: data)""",
        """let settings = Bundle.main.bundleURL.appendingPathComponent("FlowSupport/hamster.yaml")
      self.hamsterConfiguration = try HamsterConfigurationRepositories.shared.loadFromYAML(settings)""")
replace(keyboard / "RimeContext/RimeContext.swift",
        "    // 设置初始输入方案\n    setupRimeInputSchema()",
        """    self.schemas = Rime.shared.getSchemas().sorted()
    self.selectSchemas = schemas.filter { $0.schemaId == "wanxiang" }
    resetCurrentSchema()
    setupRimeInputSchema()""")
replace(keyboard / "RimeContext/RimeContext.swift",
        """sharedSupportDir: FileManager.appGroupSharedSupportDirectoryURL.path,
      userDataDir: hasFullAccess ? FileManager.appGroupUserDataDirectoryURL.path : FileManager.sandboxUserDataDirectory.path""",
        """sharedSupportDir: Bundle.main.bundleURL.appendingPathComponent("FlowSupport").path,
      userDataDir: FileManager.appGroupUserDataDirectoryURL.path""")
replace(keyboard / "RimeContext/RimeContext.swift",
        "func start(hasFullAccess: Bool) async {",
        """func start(hasFullAccess: Bool) async {
    // No App Group required. Seed once without overwriting a user's writable copy.
    let fm = FileManager.default
    let dst = FileManager.appGroupUserDataDirectoryURL
    if !fm.fileExists(atPath: dst.path) {
      let stage = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      do {
        try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: Bundle.main.bundleURL.appendingPathComponent("FlowSeed"), to: stage)
        try fm.moveItem(at: stage, to: dst)
      } catch {
        try? fm.removeItem(at: stage)
        Logger.statistics.error("Flow seed failed")
        return
      }
    }""")
info = Path("HamsterKeyboard/Info.plist")
plist = plistlib.loads(info.read_bytes())
plist["NSExtension"]["NSExtensionAttributes"]["RequestsOpenAccess"] = False
info.write_bytes(plistlib.dumps(plist))
for name in ["Hamster/Hamster.entitlements", "HamsterKeyboard/HamsterKeyboard.entitlements"]:
    Path(name).write_bytes(plistlib.dumps({}))
proj = Path("Hamster.xcodeproj/project.pbxproj")
data = proj.read_text(encoding="utf8").replace("dev.fuxiao.app.Hamster", "org.vey1.rimeflow.pilot")
data = data.replace("INFOPLIST_KEY_CFBundleDisplayName = HamsterKeyboard;", 'INFOPLIST_KEY_CFBundleDisplayName = "Rime Flow";')
data = data.replace("INFOPLIST_KEY_CFBundleDisplayName = Hamster;", 'INFOPLIST_KEY_CFBundleDisplayName = "Rime Flow Pilot";')
proj.write_text(data, encoding="utf8")
