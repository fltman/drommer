import AppKit
import DrommerAgent

/// The menu bar, built in code so the Slide menu comes from the register (DrommerAgent `Operations.commands`).
/// Standard items use AppKit's own actions, so Undo names its step ("Undo Add Slide") and Window, Full Screen
/// and the document items behave as in every Mac app.
@MainActor
enum MainMenu {
    static func build(target: AppDelegate) -> NSMenu {
        let main = NSMenu()

        let appMenu = submenu(main, appName)
        appMenu.addItem(item("menu.app.about", #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
        appMenu.addItem(.separator())
        let settings = item("menu.app.settings", #selector(AppDelegate.showSettings(_:)), ",")
        settings.target = target
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        let services = NSMenuItem(title: L10n.t("menu.app.services"), action: nil, keyEquivalent: "")
        services.submenu = NSMenu()
        NSApp.servicesMenu = services.submenu
        appMenu.addItem(services)
        appMenu.addItem(.separator())
        appMenu.addItem(item("menu.app.hide", #selector(NSApplication.hide(_:)), "h"))
        appMenu.addItem(item("menu.app.hideOthers", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
        appMenu.addItem(item("menu.app.showAll", #selector(NSApplication.unhideAllApplications(_:))))
        appMenu.addItem(.separator())
        appMenu.addItem(item("menu.app.quit", #selector(NSApplication.terminate(_:)), "q"))

        let file = submenu(main, L10n.t("menu.file"))
        file.addItem(item("menu.file.new", #selector(NSDocumentController.newDocument(_:)), "n"))
        file.addItem(item("menu.file.open", #selector(NSDocumentController.openDocument(_:)), "o"))
        let recent = NSMenuItem(title: L10n.t("menu.file.openRecent"), action: nil, keyEquivalent: "")
        let recentMenu = NSMenu(title: L10n.t("menu.file.openRecent"))
        recentMenu.addItem(item("menu.file.clearRecent", #selector(NSDocumentController.clearRecentDocuments(_:))))
        recent.submenu = recentMenu
        file.addItem(recent)
        file.addItem(.separator())
        file.addItem(item("menu.file.close", #selector(NSWindow.performClose(_:)), "w"))
        file.addItem(item("menu.file.save", #selector(NSDocument.save(_:)), "s"))
        file.addItem(item("menu.file.duplicate", #selector(NSDocument.duplicate(_:)), "s", [.command, .shift]))
        file.addItem(item("menu.file.rename", #selector(NSDocument.rename(_:))))
        file.addItem(item("menu.file.moveTo", #selector(NSDocument.move(_:))))
        file.addItem(item("menu.file.revert", #selector(NSDocument.browseVersions(_:))))
        file.addItem(.separator())
        for c in Operations.commands where c.menu == "file" { file.addItem(command(c, target: target)) }

        let edit = submenu(main, L10n.t("menu.edit"))
        edit.addItem(item("menu.edit.undo", Selector(("undo:")), "z"))
        edit.addItem(item("menu.edit.redo", Selector(("redo:")), "z", [.command, .shift]))
        edit.addItem(.separator())
        edit.addItem(item("menu.edit.cut", #selector(NSText.cut(_:)), "x"))
        edit.addItem(item("menu.edit.copy", #selector(NSText.copy(_:)), "c"))
        edit.addItem(item("menu.edit.paste", #selector(NSText.paste(_:)), "v"))
        edit.addItem(item("menu.edit.delete", #selector(NSText.delete(_:))))
        edit.addItem(item("menu.edit.selectAll", #selector(NSText.selectAll(_:)), "a"))

        let slide = submenu(main, L10n.t("menu.slide"))
        var lastGroup: String?
        for c in Operations.commands where c.menu == "slide" {
            let group = c.id.hasPrefix("slide.move") ? "move" : c.id == "slide.skip" ? "skip" : "make"
            if let lastGroup, lastGroup != group { slide.addItem(.separator()) }
            lastGroup = group
            let mi = NSMenuItem(title: L10n.t(c.titleKey), action: #selector(TalkWindowController.performCommand(_:)), keyEquivalent: c.key ?? "")
            mi.keyEquivalentModifierMask = modifiers(c.modifiers)
            mi.representedObject = c.id
            mi.identifier = NSUserInterfaceItemIdentifier(c.id)
            slide.addItem(mi)
        }

        let play = submenu(main, L10n.t("menu.play"))
        for c in Operations.commands where c.menu == "play" { play.addItem(command(c, target: target)) }

        let view = submenu(main, L10n.t("menu.view"))
        view.addItem(item("menu.view.sidebar", #selector(NSSplitViewController.toggleSidebar(_:)), "s", [.command, .control]))
        for c in Operations.commands where c.menu == "view" { view.addItem(command(c, target: target)) }

        let window = submenu(main, L10n.t("menu.window"))
        window.addItem(item("menu.window.minimize", #selector(NSWindow.performMiniaturize(_:)), "m"))
        window.addItem(item("menu.window.zoom", #selector(NSWindow.performZoom(_:))))
        window.addItem(.separator())
        for c in Operations.commands where c.menu == "window" { window.addItem(command(c, target: target)) }
        window.addItem(.separator())
        window.addItem(item("menu.window.bringAll", #selector(NSApplication.arrangeInFront(_:))))
        NSApp.windowsMenu = window

        let help = submenu(main, L10n.t("menu.help"))
        let agents = item("menu.help.agents", #selector(AppDelegate.showAgents(_:)))
        agents.target = target
        help.addItem(agents)
        NSApp.helpMenu = help

        return main
    }

    /// Validates every menu again now. AppKit validates a menu when it opens, so an item read through accessibility
    /// without opening its menu (VoiceOver's item chooser, a test's press) keeps the state it had at the last
    /// opening: Play › Stop Presenting looked disabled while a talk was being presented. Called when presenting
    /// starts or stops, which is what turns the Play menu's items on and off.
    static func revalidate() {
        func update(_ menu: NSMenu) {
            menu.update()
            for item in menu.items { if let sub = item.submenu { update(sub) } }
        }
        if let main = NSApp.mainMenu { update(main) }
    }

    /// A register command: the talk's own go to its window (and document), the app's to the app delegate.
    private static func command(_ c: Command, target: AppDelegate) -> NSMenuItem {
        let windowLevel = ["present.start", "talk.settings", "file.share", "view.inspector"].contains(c.id)
        let mi = NSMenuItem(title: L10n.t(c.titleKey),
                            action: windowLevel ? #selector(TalkWindowController.performCommand(_:)) : #selector(AppDelegate.performAppCommand(_:)),
                            keyEquivalent: c.key ?? "")
        mi.keyEquivalentModifierMask = modifiers(c.modifiers)
        mi.representedObject = c.id
        mi.identifier = NSUserInterfaceItemIdentifier(c.id)
        if !windowLevel { mi.target = target }
        return mi
    }

    /// The app's own name ("Drömmer"), as the menu bar shows it and as accessibility reads it.
    static var appName: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ProcessInfo.processInfo.processName }

    private static func submenu(_ main: NSMenu, _ title: String) -> NSMenu {
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        holder.submenu = menu
        main.addItem(holder)
        return menu
    }

    private static func item(_ key: String, _ action: Selector, _ keyEquivalent: String = "", _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let mi = NSMenuItem(title: L10n.t(key), action: action, keyEquivalent: keyEquivalent)
        if !keyEquivalent.isEmpty { mi.keyEquivalentModifierMask = mods }
        return mi
    }

    private static func modifiers(_ m: [Command.Modifier]) -> NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        for x in m {
            switch x {
            case .command: f.insert(.command)
            case .shift: f.insert(.shift)
            case .option: f.insert(.option)
            case .control: f.insert(.control)
            }
        }
        return f
    }
}
