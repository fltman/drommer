import AppKit

// AppKit's own lifecycle: NSDocument gives the agent API windows it can open and undo it can reach.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
