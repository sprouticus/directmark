//
//  FolderMenu.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import AppKit

extension AppDelegate {
  /// Adds File › Open Folder… (⌥⇧⌘O) right below File › Open….
  ///
  /// Added in code rather than in Main.storyboard to keep upstream merges simple.
  /// ⇧⌘O stays with MarkEdit's Quick Search.
  func installFolderMenuItems() {
    guard let fileMenu = mainFileMenu else {
      return
    }

    let action = #selector(openFolder(_:))
    guard !(fileMenu.items.contains { $0.action == action }) else {
      return
    }

    let item = NSMenuItem(title: FolderStrings.openFolderMenuTitle, action: action, keyEquivalent: "o")
    item.keyEquivalentModifierMask = [.option, .shift, .command]
    item.target = self

    let openIndex = fileMenu.items.firstIndex { $0.action == #selector(NSDocumentController.openDocument(_:)) }
    fileMenu.insertItem(item, at: openIndex.map { $0 + 1 } ?? 0)

    installGoMenu()
    installViewMenuItems()
    moveShortcutsForFolders()

    if let appMenu = NSApp.mainMenu?.items.first?.submenu {
      Self.renameAppMenuItems(in: appMenu, to: Self.appName)
    }
  }

  /// Renames About, Hide and Quit MarkEdit after the app's own name, in every language,
  /// by swapping the word "MarkEdit" in each localized title.
  ///
  /// Done in code rather than in Main.storyboard to keep upstream merges simple.
  /// Help › MarkEdit Help keeps its name, because it opens MarkEdit's help.
  static func renameAppMenuItems(in appMenu: NSMenu, to appName: String) {
    let actions = [
      #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      #selector(NSApplication.hide(_:)),
      #selector(NSApplication.terminate(_:)),
    ]

    for item in appMenu.items where actions.contains(where: { $0 == item.action }) {
      item.title = item.title.replacingOccurrences(of: "MarkEdit", with: appName)
    }
  }

  /// The app's name as Finder and the Dock show it: DirectMark in this fork, from `Local.xcconfig`.
  static var appName: String {
    let info = Bundle.main.infoDictionary
    return info?["CFBundleDisplayName"] as? String ?? info?["CFBundleName"] as? String ?? "MarkEdit"
  }

  /// Adds View › Show Sidebar (⌃⌘S) and View › Filter Files (⌥⌘J) at the top of the View menu.
  ///
  /// Both go to the key folder window through the responder chain, so they're disabled in other windows.
  /// The split view controller renames Show Sidebar to Hide Sidebar while the sidebar shows.
  func installViewMenuItems() {
    guard let viewMenu = Self.viewMenu,
          !(viewMenu.items.contains { $0.action == #selector(NSSplitViewController.toggleSidebar(_:)) }) else {
      return
    }

    let sidebarItem = NSMenuItem(
      title: FolderStrings.showSidebarMenuTitle,
      action: #selector(NSSplitViewController.toggleSidebar(_:)),
      keyEquivalent: "s"
    )
    sidebarItem.keyEquivalentModifierMask = [.control, .command]

    let filterItem = NSMenuItem(
      title: FolderStrings.filterFilesMenuTitle,
      action: #selector(FolderWindowController.focusSidebarFilter(_:)),
      keyEquivalent: "j"
    )
    filterItem.keyEquivalentModifierMask = [.option, .command]

    viewMenu.insertItem(sidebarItem, at: 0)
    viewMenu.insertItem(filterItem, at: 1)
    viewMenu.insertItem(.separator(), at: 2)
  }

  /// MarkEdit's View menu, found by its Enter Full Screen item since the storyboard has no outlet for it.
  static var viewMenu: NSMenu? {
    NSApp.mainMenu?.items.compactMap(\.submenu).first { menu in
      menu.items.contains { $0.action == #selector(NSWindow.toggleFullScreen(_:)) }
    }
  }

  /// Frees ⌘P for Quick Open and ⌃⌘S for Toggle Sidebar, in every window:
  /// Print moves to ⌥⌘P (Page Setup stays ⇧⌘P) and Format › Strikethrough moves to ⇧⌘X.
  ///
  /// Done in code rather than in Main.storyboard to keep upstream merges simple.
  func moveShortcutsForFolders() {
    guard let mainMenu = NSApp.mainMenu else {
      return
    }

    let items = Self.allItems(in: mainMenu)
    for item in items where item.action == #selector(NSDocument.printDocument(_:)) {
      item.keyEquivalent = "p"
      item.keyEquivalentModifierMask = [.option, .command]
    }

    for item in items where item.action == #selector(EditorViewController.toggleStrikethrough(_:)) {
      item.keyEquivalent = "x"
      item.keyEquivalentModifierMask = [.shift, .command]
    }
  }

  static func allItems(in menu: NSMenu) -> [NSMenuItem] {
    menu.items.flatMap { item in
      [item] + (item.submenu.map { allItems(in: $0) } ?? [])
    }
  }

  /// Adds a Go menu before the Window menu, with Back (⌃⌘[) and Forward (⌃⌘]) for folder windows, and Quick Open (⌘P).
  ///
  /// ⌘[ and ⌘] are Indent Less and Indent More, ⌥⌘[ and ⌥⌘] fold and unfold in the editor,
  /// and ⌃⌘← and ⌃⌘→ go back and forward inside one file. The items go to the key folder window
  /// through the responder chain, so they're disabled in other windows.
  func installGoMenu() {
    guard let mainMenu = NSApp.mainMenu, !(mainMenu.items.contains { $0.identifier == Self.goMenuIdentifier }) else {
      return
    }

    let menu = NSMenu(title: FolderStrings.goMenuTitle)
    menu.addItem(goItem(FolderStrings.backMenuTitle, action: #selector(FolderWindowController.goBackInFolder(_:)), key: "["))
    menu.addItem(goItem(FolderStrings.forwardMenuTitle, action: #selector(FolderWindowController.goForwardInFolder(_:)), key: "]"))
    menu.addItem(.separator())

    // ⌘P: Quick Open in a folder window, which answers first in the responder chain; MarkEdit's Quick Search elsewhere
    let quickOpen = NSMenuItem(title: FolderStrings.quickOpenMenuTitle, action: #selector(quickOpen(_:)), keyEquivalent: "p")
    quickOpen.keyEquivalentModifierMask = [.command]
    menu.addItem(quickOpen)

    let item = NSMenuItem(title: FolderStrings.goMenuTitle, action: nil, keyEquivalent: "")
    item.identifier = Self.goMenuIdentifier
    item.submenu = menu

    let windowIndex = mainMenu.items.firstIndex { $0.submenu != nil && $0.submenu === NSApp.windowsMenu }
    mainMenu.insertItem(item, at: windowIndex ?? mainMenu.items.count)
  }

  /// ⌘P outside folder windows opens MarkEdit's Quick Search. Folder windows handle ⌘P themselves.
  @objc func quickOpen(_ sender: Any?) {
    quickSearch(sender)
  }

  @objc func openFolder(_ sender: Any?) {
    Task {
      await FolderWindowController.chooseFolder()
    }
  }
}

// MARK: - Private

private extension AppDelegate {
  static let goMenuIdentifier = NSUserInterfaceItemIdentifier("FolderGoMenu")

  func goItem(_ title: String, action: Selector, key: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    item.keyEquivalentModifierMask = [.control, .command]
    return item
  }
}
