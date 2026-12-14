//
//  FolderSidebarTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import Carbon.HIToolbox
import XCTest
@testable import MarkEdit

/// The outline sidebar in a real folder window: rows, keyboard opening, filtering and open folders.
@MainActor
final class FolderSidebarTests: XCTestCase {
  private var root: URL?
  private var controller: FolderWindowController?

  override func setUp() async throws {
    try await super.setUp()

    let folder = FileManager.default.temporaryDirectory
      .appending(path: "FolderSidebarTests-\(UUID().uuidString)")
      .resolvingSymlinksInPath()

    for path in ["alpha.md", "beta.md", "notes/gamma.md", "notes/deep/delta.md", "empty/readme.txt"] {
      let url = folder.appending(path: path)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data("# \(path)\n".utf8).write(to: url)
    }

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

    if let root {
      try? FileManager.default.removeItem(at: root)
    }

    controller = nil
    root = nil
    try await super.tearDown()
  }

  func testRowsStartWithFoldersCollapsed() throws {
    XCTAssertEqual(try visibleNames(), ["notes", "alpha.md", "beta.md"])
  }

  func testTypingInTheFilterStaysClearOfItsIcons() throws {
    let sidebar = try XCTUnwrap(controller).sidebarController
    let field = sidebar.filterField
    let cell = try XCTUnwrap(field.cell as? NSSearchFieldCell)
    sidebar.focusFilter()
    field.currentEditor()?.insertText("alp")

    // The field editor holds the typed text and the placeholder while the field has focus
    let editor = try XCTUnwrap(field.currentEditor())
    let editorFrame = field.convert(editor.frame, from: editor.superview)
    XCTAssertFalse(editorFrame.intersects(cell.searchButtonRect(forBounds: field.bounds)), "Clear of the magnifying glass")
    XCTAssertFalse(editorFrame.intersects(cell.cancelButtonRect(forBounds: field.bounds)), "Clear of the clear button")
  }

  func testTheHeaderShowsOnlyTheFolderName() throws {
    let outline = try XCTUnwrap(controller).sidebarController.outlineView
    outline.layoutSubtreeIfNeeded()
    let cell = try XCTUnwrap(outline.view(atColumn: 0, row: 0, makeIfNecessary: true))
    let texts = labels(in: cell).map(\.stringValue).filter { !$0.isEmpty }
    XCTAssertEqual(texts, [try XCTUnwrap(root).lastPathComponent.uppercased()], "No file count beside the name")
  }

  func testArrowingOntoAFileOpensItWithoutTakingFocus() async throws {
    let controller = try XCTUnwrap(controller)
    let sidebar = controller.sidebarController
    controller.window?.makeFirstResponder(sidebar.outlineView)

    let row = try XCTUnwrap(sidebar.row(for: try url("beta.md")))
    sidebar.outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
    await controller.host.waitUntilIdle()

    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(try url("beta.md")))
    XCTAssertIdentical(controller.window?.firstResponder, sidebar.outlineView, "Focus stays in the sidebar")
  }

  func testReturnOpensAndClosesAFolder() throws {
    let controller = try XCTUnwrap(controller)
    let sidebar = controller.sidebarController
    let notes = try url("notes")
    let row = try XCTUnwrap(sidebar.row(for: notes))
    sidebar.outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)

    sidebar.outlineView.keyDown(with: try returnKey())
    XCTAssertTrue(controller.session.isExpanded(notes))
    XCTAssertEqual(try visibleNames(), ["notes", "deep", "gamma.md", "alpha.md", "beta.md"])

    sidebar.outlineView.keyDown(with: try returnKey())
    XCTAssertFalse(controller.session.isExpanded(notes))
  }

  func testFilterShowsMatchesInsideFoldersThenRestoresOpenFolders() throws {
    let controller = try XCTUnwrap(controller)
    let sidebar = controller.sidebarController

    sidebar.filterField.stringValue = "DELTA"
    sidebar.filterField.sendAction(sidebar.filterField.action, to: sidebar.filterField.target)
    XCTAssertEqual(try visibleNames(), ["notes", "deep", "delta.md"])
    XCTAssertFalse(controller.session.isExpanded(try url("notes")), "Filtering doesn't change which folders you opened")

    sidebar.filterField.stringValue = "zzz"
    sidebar.filterField.sendAction(sidebar.filterField.action, to: sidebar.filterField.target)
    XCTAssertEqual(try visibleNames(), [])

    sidebar.filterField.stringValue = ""
    sidebar.filterField.sendAction(sidebar.filterField.action, to: sidebar.filterField.target)
    XCTAssertEqual(try visibleNames(), ["notes", "alpha.md", "beta.md"])
  }

  func testOpeningANestedFileOpensItsFoldersAndSelectsIt() async throws {
    let controller = try XCTUnwrap(controller)
    let delta = try url("notes/deep/delta.md")
    controller.openFile(delta, focusEditor: false)
    await controller.host.waitUntilIdle()
    controller.sidebarController.syncWithSession()

    let row = try XCTUnwrap(controller.sidebarController.row(for: delta))
    XCTAssertEqual(controller.sidebarController.outlineView.selectedRow, row)
  }

  func testFilterFilesShowsAHiddenSidebarAndFocusesTheField() throws {
    let controller = try XCTUnwrap(controller)
    let split = try XCTUnwrap(controller.window?.contentViewController as? NSSplitViewController)
    let sidebarItem = try XCTUnwrap(split.splitViewItems.first)

    sidebarItem.isCollapsed = true
    controller.focusSidebarFilter(nil)

    XCTAssertFalse(sidebarItem.isCollapsed)
    let editor = controller.window?.firstResponder as? NSText
    XCTAssertIdentical(editor?.delegate as AnyObject?, controller.sidebarController.filterField)
  }

  func testAFolderMadeInTheWindowStaysListedWhileEmpty() async throws {
    let controller = try XCTUnwrap(controller)
    let made = try XCTUnwrap(root).appending(path: "made", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: made, withIntermediateDirectories: false)

    await controller.session.reload()
    controller.sidebarController.syncWithSession()
    XCTAssertFalse(try visibleNames().contains("made"), "Empty folders stay hidden")

    controller.session.keepFolder(made)
    await controller.session.reload()
    controller.sidebarController.syncWithSession()
    XCTAssertTrue(try visibleNames().contains("made"))
    XCTAssertFalse(try visibleNames().contains("empty"), "Other empty folders stay hidden")
  }
}

// MARK: - Private

private extension FolderSidebarTests {
  func url(_ path: String) throws -> URL {
    try XCTUnwrap(root).appending(path: path)
  }

  func labels(in view: NSView) -> [NSTextField] {
    view.subviews.flatMap { subview in
      [subview as? NSTextField].compactMap { $0 } + labels(in: subview)
    }
  }

  /// Names of the rows on screen, without the header.
  func visibleNames() throws -> [String] {
    let outline = try XCTUnwrap(controller).sidebarController.outlineView
    return (0..<outline.numberOfRows).compactMap {
      guard let item = outline.item(atRow: $0) as? FolderSidebarItem, !item.isHeader else {
        return nil
      }

      return item.title
    }
  }

  func returnKey() throws -> NSEvent {
    try XCTUnwrap(NSEvent.keyEvent(
      with: .keyDown,
      location: .zero,
      modifierFlags: [],
      timestamp: ProcessInfo.processInfo.systemUptime,
      windowNumber: controller?.window?.windowNumber ?? 0,
      context: nil,
      characters: "\r",
      charactersIgnoringModifiers: "\r",
      isARepeat: false,
      keyCode: UInt16(kVK_Return)
    ))
  }
}
