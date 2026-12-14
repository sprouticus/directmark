//
//  FolderSidebarMenu.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import MarkEditKit

/**
 The sidebar's right-click menu: New File, New Folder, Rename, Reveal in Finder and Move to Trash.

 New items are made on disk at once, named Untitled or "untitled folder", and their names open for editing.
 A renamed file that's open stays open with its undo. Trashing saves and closes any open files inside first.
 */
extension FolderWindowController {
  /// The menu for a row, or for the empty space below the rows when `url` is nil.
  func sidebarMenuItems(for url: URL?) -> [NSMenuItem] {
    let node = url.flatMap { session.node(for: $0) }
    let target = node?.url ?? session.rootURL

    var items = [
      menuItem(FolderStrings.newFileMenuTitle, #selector(newFileFromMenu(_:)), target),
      menuItem(FolderStrings.newFolderMenuTitle, #selector(newFolderFromMenu(_:)), target),
      .separator(),
    ]

    if node != nil {
      items.append(menuItem(FolderStrings.renameMenuTitle, #selector(renameFromMenu(_:)), target))
    }

    items.append(menuItem(FolderStrings.revealMenuTitle, #selector(revealFromMenu(_:)), target))

    if node != nil {
      items.append(.separator())
      items.append(menuItem(FolderStrings.trashMenuTitle, #selector(trashFromMenu(_:)), target))
    }

    return items
  }

  /// Makes an Untitled file in `folder` (or in the folder of a file) and opens its name for editing.
  @discardableResult
  func createFile(near url: URL) async -> URL? {
    let folder = Self.folder(for: url, session: session)
    let preferred = AppPreferences.General.newFilenameExtension.rawValue
    let pathExtension = FolderScanner.markdownExtensions.contains(preferred) ? preferred : "md"

    do {
      let newURL = try FolderFileOperations.createFile(in: folder, pathExtension: pathExtension)
      pendingNewFile = FolderPaths.normalized(newURL)
      await showNewItem(newURL)
      return newURL
    } catch {
      presentFolderError(error)
      return nil
    }
  }

  /// Makes an "untitled folder" in `folder` (or in the folder of a file) and opens its name for editing.
  @discardableResult
  func createFolder(near url: URL) async -> URL? {
    let folder = Self.folder(for: url, session: session)

    do {
      let newURL = try FolderFileOperations.createFolder(in: folder)
      session.keepFolder(newURL)
      await showNewItem(newURL)
      return newURL
    } catch {
      presentFolderError(error)
      return nil
    }
  }

  /**
   Renames `url` to `typedName`, asking first if a file would get a non-markdown extension.
   Returns where the item is afterwards, or nil if it wasn't renamed.
   */
  @discardableResult
  func renameItem(_ url: URL, to typedName: String) async -> URL? {
    let isFolder = session.node(for: url)?.isFolder ?? url.hasDirectoryPath
    let name: String

    switch FolderFileOperations.checkRename(of: url, isFolder: isFolder, to: typedName) {
    case .unchanged:
      return nil
    case .invalid(let message):
      await showAlert(title: message, message: nil, buttons: [FolderStrings.okButton])
      sidebarController.beginRenaming(url)
      return nil
    case let .confirmExtension(typed, kept, newExtension, oldExtension):
      let response = await showAlert(
        title: FolderStrings.changeExtensionTitle(newExtension),
        message: FolderStrings.changeExtensionMessage(typed),
        buttons: [FolderStrings.keepExtensionButton(oldExtension), FolderStrings.useExtensionButton(newExtension)]
      )

      name = response == .alertSecondButtonReturn ? typed : kept
      guard name != url.lastPathComponent else {
        return nil
      }
    case .ready(let ready):
      name = ready
    }

    let destination = url.deletingLastPathComponent().appending(path: name, directoryHint: isFolder ? .isDirectory : .notDirectory)
    do {
      try await FolderFileOperations.move(url, to: destination)
    } catch {
      presentFolderError(error)
      return nil
    }

    session.noteMove(from: url, to: destination)
    await host.noteMove(from: url, to: destination)
    await refreshFromDisk()
    return destination
  }

  /// Moves `url` to the Trash, asking first for a folder that holds anything, hidden files included.
  /// Open files inside are saved and closed first.
  /// Returns where it ended up in the Trash, or nil if it wasn't trashed.
  @discardableResult
  func trashItem(_ url: URL, confirm: Bool = true) async -> URL? {
    let isFolder = session.node(for: url)?.isFolder ?? url.hasDirectoryPath
    let total = isFolder ? FolderFileOperations.itemCount(in: url) : 0

    // A folder with nothing at all in it goes without asking
    if confirm, isFolder, total > 0 {
      let node = session.node(for: url)
      let hidden = max(0, total - Self.rowCount(node?.children ?? []))
      let response = await showAlert(
        title: FolderStrings.trashFolderTitle(url.lastPathComponent),
        message: FolderStrings.trashFolderMessage(total: total, hidden: hidden),
        buttons: [FolderStrings.trashButton, FolderStrings.cancelButton]
      )

      guard response == .alertFirstButtonReturn else {
        return nil
      }
    }

    guard await host.closeFiles(within: url) else {
      return nil
    }

    do {
      let trashedURL = try await FolderFileOperations.trash(url)
      await refreshFromDisk()
      return trashedURL
    } catch {
      presentFolderError(error)
      await refreshFromDisk()
      return nil
    }
  }

  /// Renaming in the sidebar ended. A new file opens once it has its name.
  func sidebarDidRename(_ url: URL, to name: String?) {
    Task {
      var finalURL = url
      if let name, let renamed = await renameItem(url, to: name) {
        finalURL = renamed
      }

      guard pendingNewFile == FolderPaths.normalized(url), sidebarController.renamingURL == nil else {
        return
      }

      pendingNewFile = nil
      openFile(finalURL, focusEditor: true)
    }
  }
}

// MARK: - Menu Actions

extension FolderWindowController {
  @objc func newFileFromMenu(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else {
      return
    }

    Task {
      await createFile(near: url)
    }
  }

  @objc func newFolderFromMenu(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else {
      return
    }

    Task {
      await createFolder(near: url)
    }
  }

  @objc func renameFromMenu(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else {
      return
    }

    sidebarController.beginRenaming(url)
  }

  @objc func revealFromMenu(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else {
      return
    }

    NSWorkspace.shared.activateFileViewerSelecting([url])
  }

  @objc func trashFromMenu(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else {
      return
    }

    Task {
      await trashItem(url)
    }
  }
}

// MARK: - Private

private extension FolderWindowController {
  static func folder(for url: URL, session: FolderSession) -> URL {
    if FolderPaths.comparablePath(url) == FolderPaths.comparablePath(session.rootURL) {
      return session.rootURL
    }

    return session.node(for: url)?.isFolder == true ? url : url.deletingLastPathComponent()
  }

  /// The rows the sidebar shows for `nodes`: every file and folder, counting into folders.
  static func rowCount(_ nodes: [FolderNode]) -> Int {
    nodes.reduce(into: 0) { count, node in
      count += 1 + rowCount(node.children)
    }
  }

  func menuItem(_ title: String, _ action: Selector, _ url: URL) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = self
    item.representedObject = url
    return item
  }

  /// Lists a new item, opening its folders and clearing any filter that would hide it, then starts renaming it.
  func showNewItem(_ url: URL) async {
    sidebarController.clearFilter()
    await session.reload()

    for folder in session.ancestorFolders(of: url) where !session.isExpanded(folder) {
      session.setExpanded(folder, true)
    }

    session.selection = session.node(for: url)?.url ?? url
    sidebarController.syncWithSession()
    sidebarController.beginRenaming(url)
  }

  @discardableResult
  func showAlert(title: String, message: String?, buttons: [String]) async -> NSApplication.ModalResponse {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message ?? ""
    for title in buttons {
      let button = alert.addButton(withTitle: title)
      button.hasDestructiveAction = title == FolderStrings.trashButton
    }

    if let alertResponder = alertResponder {
      return alertResponder(alert)
    }

    guard let window else {
      return alert.runModal()
    }

    return await alert.beginSheetModal(for: window)
  }

  func presentFolderError(_ error: Error) {
    Logger.log(.error, "Folder window file operation failed: \(error.localizedDescription)")
    guard let window, window.attachedSheet == nil else {
      return
    }

    if let alertResponder {
      _ = alertResponder(NSAlert(error: error))
      return
    }

    window.presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil)
  }
}
