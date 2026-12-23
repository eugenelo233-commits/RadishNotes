import AppKit
// A temporary QA bundle must never fall back to the user's real data if Finder relaunches it.
if Bundle.main.object(forInfoDictionaryKey:"RadishRequiresIsolatedData") as? Bool == true,
   ProcessInfo.processInfo.environment["RADISH_DATA_DIR"] == nil { exit(0) }
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
