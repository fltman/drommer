// film-card.swift <out.png>: the film's card with an agent's real requests to Drömmer (scripts/film-shots.sh), drawn in
// the series' colours with the system's monospaced font. Lines starting "POST" have the method in Nattblå; lines
// starting "→" are answers (muted); the last line is green.
import AppKit
let out = CommandLine.arguments[1]
func c(_ hex: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }
let lines: [String] = [
    "# An agent, on this Mac, building a talk through Drömmer's local API",
    "",
    "POST /api/v1/documents   {\"name\": \"Agents at Work\"}",
    "→ 201 {\"document\": {\"id\": \"…\"}}",
    "",
    "POST /api/v1/documents/{id}/media?name=peaks.png   (the picture's bytes)",
    "→ 201 {\"asset\": {\"id\": \"m-…\", \"kind\": \"image\"}}",
    "",
    "POST /api/v1/documents/{id}/steps",
    "  {\"steps\": [",
    "    {\"op\": \"talk_set\", \"params\": {\"title\": \"Agents at Work\", \"duration\": 20}},",
    "    {\"op\": \"slide_add\", \"params\": {\"fields\": {\"title\": \"Agents at work\", \"media\": …}}},",
    "    {\"op\": \"slide_add\", \"params\": {\"fields\": {\"title\": \"From answers to actions\"}}},",
    "    {\"op\": \"slide_add\", \"params\": {\"fields\": {\"title\": \"Which one first?\", \"media\": {\"kind\": \"poll\", …}}}}]}",
    "→ 200 {\"applied\": [ … ]}   one step in Edit › Undo",
    "",
    "✓ Every change shows in the window as it happens, and can be undone.",
]
let size = NSSize(width: 1840, height: 1040)
let image = NSImage(size: size)
image.lockFocus()
c(0x0C0D11).setFill(); NSRect(origin: .zero, size: size).fill()
let font = NSFont.monospacedSystemFont(ofSize: 28, weight: .regular)
var y = size.height - 110
for line in lines {
    let s = NSMutableAttributedString(string: line, attributes: [.font: font, .foregroundColor: c(0xE8E9EF)])
    if line.hasPrefix("#") { s.addAttribute(.foregroundColor, value: c(0x969AA7), range: NSRange(location: 0, length: s.length)) }
    if line.hasPrefix("→") { s.addAttribute(.foregroundColor, value: c(0x969AA7), range: NSRange(location: 0, length: s.length)) }
    if line.hasPrefix("✓") { s.addAttribute(.foregroundColor, value: c(0x4CD787), range: NSRange(location: 0, length: s.length)) }
    if line.hasPrefix("POST") { s.addAttributes([.foregroundColor: c(0x5B8CFF), .font: NSFont.monospacedSystemFont(ofSize: 28, weight: .bold)], range: NSRange(location: 0, length: 4)) }
    s.draw(at: NSPoint(x: 90, y: y))
    y -= 48
}
image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("card: \(out)")
