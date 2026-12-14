//
//  FolderManagementTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/// The sidebar's right-click actions in a real folder window: rename keeps files open, new items, trash.
@MainActor
final class FolderManagementTests: XCTestCase {
  private var root: URL?
  private var controller: FolderWindowController?
  private var alerts: [NSAlert] = []
  private var trashed: [URL] = []

  override func setUp() async throws {
    try await super.setUp()

    let folder = try FolderTestSupport.makeFolder("FolderManagementTests", files: ["a.md", "b.md", "sub/c.md"])
    root = folder

    let controller = FolderWindowController.open(folder: folder)
    self.controller = controller
    await controller.session.reload()
    controller.sidebarController.syncWithSession()
    controller.window?.makeKeyAndOrderFront(nil)
  }

  override func tearDown() async throws {
    if let controller {
      _ = await controller.host.closeAll()
      controller.window?.close()
    }

    for url in trashed + [root].compactMap({ $0 }) {
      try? FileManager.default.removeItem(at: url)
    }

    controller = nil
    root = nil
    alerts = []
    trashed = []
    try await super.tearDown()
  }

  func testRenamingTheOpenFileKeepsItOpenWithItsUndo() async throws {
    let controller = try XCTUnwrap(controller)
    try await switchTo(try url("a.md"))
    let editor = try XCTUnwrap(controller.currentEditor)
    try await FolderTestSupport.type(" typed", into: editor)

    let renamed = await controller.renameItem(try url("a.md"), to: "renamed")
    XCTAssertEqual(renamed?.lastPathComponent, "renamed.md", "The old extension is kept")
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(try url("renamed.md")))
    XCTAssertIdentical(controller.currentEditor, editor)
    XCTAssertEqual(controller.window?.title, "renamed.md")
    XCTAssertNotNil(controller.sidebarController.row(for: try url("renamed.md")))
    XCTAssertNil(controller.sidebarController.row(for: try url("a.md")))

    try await FolderTestSupport.undo(in: editor)
    let text = try await FolderTestSupport.text(of: editor)
    XCTAssertFalse(text.contains(" typed"), "Undo still works after the rename")
  }

  func testRenamingAFolderKeepsItsOpenFilesOpen() async throws {
    let controller = try XCTUnwrap(controller)
    try await switchTo(try url("sub/c.md"))
    let editorC = try XCTUnwrap(controller.currentEditor)
    try await switchTo(try url("a.md"))

    let renamed = await controller.renameItem(try url("sub"), to: "notes")
    XCTAssertEqual(renamed?.lastPathComponent, "notes")

    let movedC = FolderPaths.normalized(try url("notes/c.md"))
    XCTAssertIdentical(controller.host.entry(for: movedC)?.editor, editorC, "The file inside keeps its editor")
    XCTAssertEqual(controller.host.history.backTarget(exists: FolderPaths.fileExists), movedC, "Back follows the rename")

    controller.host.goBack()
    await controller.host.waitUntilIdle()
    XCTAssertIdentical(controller.currentEditor, editorC)
  }

  func testAskingBeforeANonMarkdownExtension() async throws {
    let controller = try XCTUnwrap(controller)
    answerAlerts(with: .alertFirstButtonReturn) // Keep ".md"

    let kept = await controller.renameItem(try url("a.md"), to: "plan.txt")
    XCTAssertEqual(kept?.lastPathComponent, "plan.md")
    XCTAssertEqual(alerts.last?.messageText, "Change the extension to “.txt”?")
    XCTAssertEqual(alerts.last?.informativeText, "“plan.txt” won’t appear in the sidebar, because it only lists markdown files.")
    XCTAssertEqual(alerts.last?.buttons.map(\.title), ["Keep “.md”", "Use “.txt”"])

    answerAlerts(with: .alertSecondButtonReturn) // Use ".txt"
    let changed = await controller.renameItem(try url("plan.md"), to: "plan.txt")
    XCTAssertEqual(changed?.lastPathComponent, "plan.txt")
    XCTAssertNil(controller.session.node(for: try url("plan.txt")), "It leaves the sidebar")
  }

  func testAnInvalidNameExplainsAndKeepsTheNameOpen() async throws {
    let controller = try XCTUnwrap(controller)
    answerAlerts(with: .alertFirstButtonReturn)

    let result = await controller.renameItem(try url("b.md"), to: "a/b")
    XCTAssertNil(result)
    XCTAssertEqual(alerts.last?.messageText, FolderStrings.renameInvalidCharacters)
    XCTAssertEqual(controller.sidebarController.renamingURL, try url("b.md"))
  }

  func testANameAlreadyTakenIsRefused() async throws {
    let controller = try XCTUnwrap(controller)
    answerAlerts(with: .alertFirstButtonReturn)

    let result = await controller.renameItem(try url("a.md"), to: "b.md")
    XCTAssertNil(result)
    XCTAssertEqual(alerts.count, 1)
    XCTAssertEqual(try String(contentsOf: try url("b.md"), encoding: .utf8), "# b.md\n", "Nothing was replaced")
  }

  func testNewFileIsNamedThenOpens() async throws {
    let controller = try XCTUnwrap(controller)
    let sidebar = controller.sidebarController

    let madeResult = await controller.createFile(near: try url("sub/c.md"))

    let made = try XCTUnwrap(madeResult)
    XCTAssertEqual(made.lastPathComponent, "Untitled.md")
    XCTAssertEqual(made.deletingLastPathComponent().lastPathComponent, "sub", "Made in the clicked file's folder")
    XCTAssertEqual(sidebar.renamingURL, made)

    // Type a name and leave the field, as the user would
    let row = try XCTUnwrap(sidebar.row(for: made))
    let cell = try XCTUnwrap(sidebar.outlineView.view(atColumn: 0, row: row, makeIfNecessary: false) as? NSTableCellView)
    cell.textField?.currentEditor()?.string = "Meeting notes"
    controller.window?.makeFirstResponder(sidebar.outlineView)

    let named = FolderPaths.normalized(try url("sub/Meeting notes.md"))
    let opened = await FolderTestSupport.wait { controller.host.current?.url == named && !controller.host.isSwitching }
    XCTAssertTrue(opened, "Current: \(controller.host.current?.url.lastPathComponent ?? "none")")
    XCTAssertFalse(FolderPaths.fileExists(made))
  }

  func testNewFolderStaysListedWhileEmpty() async throws {
    let controller = try XCTUnwrap(controller)
    let madeResult = await controller.createFolder(near: try XCTUnwrap(root))
    let made = try XCTUnwrap(madeResult)

    XCTAssertEqual(made.lastPathComponent, "untitled folder")
    XCTAssertNotNil(controller.sidebarController.row(for: made))
    XCTAssertEqual(controller.sidebarController.renamingURL, made)
  }

  func testTrashingTheOpenFileSavesItFirstAndShowsTheEmptyState() async throws {
    let controller = try XCTUnwrap(controller)
    try await switchTo(try url("a.md"))
    try await FolderTestSupport.type(" last words", into: try XCTUnwrap(controller.currentEditor))

    let inTrashResult = await controller.trashItem(try url("a.md"))

    let inTrash = try XCTUnwrap(inTrashResult)
    trashed.append(inTrash)

    XCTAssertNil(controller.host.current)
    XCTAssertNil(controller.currentEditor)
    XCTAssertEqual(controller.window?.title, controller.session.folderName)
    XCTAssertTrue(try String(contentsOf: inTrash, encoding: .utf8).contains(" last words"), "Saved before trashing")
    XCTAssertNil(controller.session.node(for: try url("a.md")))
  }

  func testTrashingAFolderAsksWithItsItemCount() async throws {
    let controller = try XCTUnwrap(controller)
    try Data().write(to: try url("sub/picture.png"))
    try Data().write(to: try url("sub/notes.txt"))
    await controller.session.reload()

    answerAlerts(with: .alertSecondButtonReturn) // Cancel
    let cancelled = await controller.trashItem(try url("sub"))
    XCTAssertNil(cancelled)
    XCTAssertTrue(FolderPaths.fileExists(try url("sub")))
    XCTAssertEqual(alerts.last?.messageText, "Move “sub” to the Trash?")
    XCTAssertEqual(alerts.last?.informativeText, "It contains 3 items, including 2 that aren’t shown in the sidebar.")
    XCTAssertEqual(alerts.last?.buttons.map(\.title), ["Move to Trash", "Cancel"])

    answerAlerts(with: .alertFirstButtonReturn) // Move to Trash
    let inTrashResult = await controller.trashItem(try url("sub"))
    let inTrash = try XCTUnwrap(inTrashResult)
    trashed.append(inTrash)
    XCTAssertFalse(FolderPaths.fileExists(try url("sub")))
  }

  func testAnEmptyFolderGoesWithoutAskingButOneWithOnlyHiddenFilesAsks() async throws {
    let controller = try XCTUnwrap(controller)
    answerAlerts(with: .alertSecondButtonReturn) // Cancel, if asked

    let emptyResult = await controller.createFolder(near: try XCTUnwrap(root))
    let empty = try XCTUnwrap(emptyResult)
    controller.window?.makeFirstResponder(controller.sidebarController.outlineView) // Leave the name as it is
    let emptyTrashResult = await controller.trashItem(empty)
    let emptyInTrash = try XCTUnwrap(emptyTrashResult)
    trashed.append(emptyInTrash)
    XCTAssertTrue(alerts.isEmpty, "Nothing in it, so no question")
    XCTAssertFalse(FolderPaths.fileExists(empty))

    let hiddenOnly = try url("hidden-only")
    try FileManager.default.createDirectory(at: hiddenOnly, withIntermediateDirectories: false)
    try Data().write(to: hiddenOnly.appending(path: ".DS_Store"))
    controller.session.keepFolder(hiddenOnly)
    await controller.session.reload()

    let kept = await controller.trashItem(hiddenOnly)
    XCTAssertNil(kept, "Cancelled")
    XCTAssertEqual(alerts.last?.informativeText, "It contains 1 item, including 1 that isn’t shown in the sidebar.")
    XCTAssertTrue(FolderPaths.fileExists(hiddenOnly))
  }

  func testMenuItemsForARowAndForEmptySpace() throws {
    let controller = try XCTUnwrap(controller)
    let rowTitles = controller.sidebarMenuItems(for: try url("a.md")).map(\.title)
    XCTAssertEqual(rowTitles, ["New File", "New Folder", "", "Rename", "Reveal in Finder", "", "Move to Trash"])

    let spaceTitles = controller.sidebarMenuItems(for: nil).map(\.title)
    XCTAssertEqual(spaceTitles, ["New File", "New Folder", "", "Reveal in Finder"])
  }
}

// MARK: - Private

private extension FolderManagementTests {
  func url(_ path: String) throws -> URL {
    try XCTUnwrap(root).appending(path: path)
  }

  func switchTo(_ url: URL) async throws {
    let controller = try XCTUnwrap(controller)
    controller.openFile(url, focusEditor: false)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(url))
  }

  func answerAlerts(with response: NSApplication.ModalResponse) {
    controller?.alertResponder = { [weak self] alert in
      self?.alerts.append(alert)
      return response
    }
  }
}
