// A contact sheet: pictures in a labelled grid, one PNG (e2e-a11y's contrast run, 2026-12-01: the app's windows in every
// state it measured, to see Drömmer's accent hold under a foreign system accent, in light and in dark).
//
//   contactsheet --out sheet.png [--columns 4] [--width 480] <label>=<picture.png>…
//
// Each picture is scaled to the cell's width, its label under it. Exit 0: written; 2: usage; 1: nothing readable.
import AppKit

var args = Array(CommandLine.arguments.dropFirst())
func take(_ flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    defer { args.removeSubrange(i...i + 1) }
    return args[i + 1]
}
guard let out = take("--out") else {
    FileHandle.standardError.write(Data("usage: contactsheet --out <png> [--columns n] [--width pt] <label>=<png>…\n".utf8)); exit(2)
}
let columns = take("--columns").flatMap(Int.init) ?? 4
let cell = CGFloat(take("--width").flatMap(Double.init) ?? 480)
let items: [(String, NSImage)] = args.compactMap { a in
    guard let eq = a.firstIndex(of: "=") else { return nil }
    guard let image = NSImage(contentsOfFile: String(a[a.index(after: eq)...])) else { return nil }
    return (String(a[..<eq]), image)
}
guard !items.isEmpty else { FileHandle.standardError.write(Data("contactsheet: no readable pictures\n".utf8)); exit(1) }

let gap: CGFloat = 16, label: CGFloat = 34
let heights = items.map { cell * $0.1.size.height / max($0.1.size.width, 1) }
let rows = stride(from: 0, to: items.count, by: columns).map { Array($0..<min($0 + columns, items.count)) }
let rowHeights = rows.map { r in (r.map { heights[$0] }.max() ?? 0) + label }
let width = CGFloat(columns) * (cell + gap) + gap
let height = rowHeights.reduce(gap) { $0 + $1 + gap }
let scale: CGFloat = 2
guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8,
                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
else { exit(1) }
rep.size = NSSize(width: width, height: height)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor(white: 0.5, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()
let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white]
var top = height - gap
for (r, row) in rows.enumerated() {
    for (c, i) in row.enumerated() {
        let x = gap + CGFloat(c) * (cell + gap)
        let h = heights[i]
        items[i].1.draw(in: NSRect(x: x, y: top - h, width: cell, height: h))
        NSString(string: items[i].0).draw(in: NSRect(x: x, y: top - h - label + 4, width: cell, height: label - 6), withAttributes: attrs)
    }
    top -= rowHeights[r] + gap
}
NSGraphicsContext.restoreGraphicsState()
guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
do { try png.write(to: URL(fileURLWithPath: out)) } catch { exit(1) }
print(out)
