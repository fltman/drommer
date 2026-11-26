// Brings the app under test to the front, only when it isn't there already (activating again makes its main window
// key, and a panel that closes when it loses the keyboard, ⌘K, would close under the test). Prints "activated" when
// it asked. Reads and activates only; presses nothing.   axfront <pid>
import AppKit
guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]) else { print("usage: axfront <pid>"); exit(2) }
if NSWorkspace.shared.frontmostApplication?.processIdentifier != pid { NSRunningApplication(processIdentifier: pid)?.activate(); print("activated") }
