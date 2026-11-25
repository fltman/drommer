import DrommerCore
import Testing

struct CommandSearchTests {
    let entries = [
        PaletteEntry(id: 0, title: "Add Slide", path: "Slide › Add Slide", enabled: true),
        PaletteEntry(id: 1, title: "Delete Slide", path: "Slide › Delete Slide", enabled: false, reason: "Select a slide first."),
        PaletteEntry(id: 2, title: "Present", path: "Play › Present", enabled: true),
        PaletteEntry(id: 3, title: "Stop Presenting", path: "Play › Stop Presenting", enabled: false),
        PaletteEntry(id: 4, title: "Lägg till bild", path: "Bild › Lägg till bild", enabled: true),
        PaletteEntry(id: 5, title: "Talk Settings…", path: "File › Talk Settings…", enabled: true),
    ]

    @Test func titleBeatsMenuName() {
        #expect(CommandSearch.rank("present", in: entries).map(\.id).first == 2)
    }

    @Test func theMenuNameFindsItsCommands() {
        #expect(Set(CommandSearch.rank("play", in: entries).map(\.id)) == [2, 3])
    }

    @Test func runnableFirstAmongEquals() {
        // "slide" is a word of both titles and both paths: Add Slide (on) before Delete Slide (off).
        #expect(CommandSearch.rank("slide", in: entries).map(\.id).prefix(2) == [0, 1])
    }

    @Test func typosAndAccentsAreForgiven() {
        #expect(CommandSearch.rank("setings", in: entries).map(\.id) == [5])
        #expect(CommandSearch.rank("lagg bild", in: entries).map(\.id) == [4])
    }

    @Test func emptyListsEverythingInMenuOrderAndNothingMatchesIsEmpty() {
        #expect(CommandSearch.rank("  ", in: entries, limit: 3).map(\.id) == [0, 1, 2])
        #expect(CommandSearch.rank("xylophone", in: entries).isEmpty)
    }

    @Test func offCommandsKeepTheirReason() {
        #expect(CommandSearch.rank("delete", in: entries).first?.reason == "Select a slide first.")
    }

    @Test func shortcutsReadAsTheMenusDrawThem() {
        #expect(PaletteEntry.shortcut(key: "n", control: false, option: false, shift: true, command: true) == "⇧⌘N")
        #expect(PaletteEntry.shortcut(key: "\u{8}", control: false, option: false, shift: false, command: true) == "⌘⌫")
        #expect(PaletteEntry.shortcut(key: "\u{F700}", control: false, option: true, shift: false, command: true) == "⌥⌘↑")
        #expect(PaletteEntry.shortcut(key: "Z", control: false, option: false, shift: false, command: true) == "⇧⌘Z")
        #expect(PaletteEntry.shortcut(key: "", control: false, option: false, shift: false, command: true) == nil)
    }
}
