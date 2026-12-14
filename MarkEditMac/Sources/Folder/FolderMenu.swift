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
    moveShortcutsForFolders()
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

  /// Adds a Go menu before the Window menu, with Back (⌃⌘[) and Forward (⌃⌘]) for folder windows.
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

    let item = NSMenuItem(title: FolderStrings.goMenuTitle, action: nil, keyEquivalent: "")
    item.identifier = Self.goMenuIdentifier
    item.submenu = menu

    let windowIndex = mainMenu.items.firstIndex { $0.submenu != nil && $0.submenu === NSApp.windowsMenu }
    mainMenu.insertItem(item, at: windowIndex ?? mainMenu.items.count)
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
