// The window number of an app's largest on-screen window whose title starts with a prefix (0: none), for
// `screencapture -l` of Drömmer's own windows only; its windows are listed on stderr. Reads only.
//   windowid <pid> <title prefix>      windowid <pid> --sheet   (its untitled window wider than 300 points)
//   windowid <pid> --largest   (its widest ordinary window, layer 0)
import CoreGraphics
import Foundation
let a = CommandLine.arguments
guard a.count == 3, let pid = Int32(a[1]) else { print("usage: windowid <pid> <title prefix> | --sheet | --largest"); exit(2) }
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let mine = list.filter { ($0[kCGWindowOwnerPID as String] as? Int32) == pid }
func width(_ w: [String: Any]) -> Double { (w[kCGWindowBounds as String] as? [String: Double])?["Width"] ?? 0 }
func name(_ w: [String: Any]) -> String { (w[kCGWindowName as String] as? String) ?? "" }
let match: [String: Any]?
switch a[2] {
case "--sheet": match = mine.filter { name($0).isEmpty && width($0) > 300 }.max { width($0) < width($1) }
case "--largest": match = mine.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }.max { width($0) < width($1) }
default: match = mine.filter { name($0).hasPrefix(a[2]) }.max { width($0) < width($1) }
}
for w in mine { FileHandle.standardError.write(Data("  window \(w[kCGWindowNumber as String] ?? 0) \"\(name(w))\" width \(width(w))\n".utf8)) }
print(match?[kCGWindowNumber as String] as? Int ?? 0)
