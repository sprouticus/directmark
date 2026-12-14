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
  }

  @objc func openFolder(_ sender: Any?) {
    Task {
      await FolderWindowController.chooseFolder()
    }
  }
}
