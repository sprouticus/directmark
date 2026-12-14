//
//  FolderStatusBarTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/// The status bar across the bottom of a folder window: save state, words and lines, line and column, theme.
@MainActor
final class FolderStatusBarTests: XCTestCase {
  private var root: URL?
  private var controller: FolderWindowController?

  override func setUp() async throws {
    try await super.setUp()
    let root = try FolderTestSupport.makeFolder("FolderStatusBarTests", files: ["alpha.md", "beta.md"])
    try Data("# Heading\n\nOne **two** three.\n".utf8).write(to: root.appending(path: "alpha.md"))
    self.root = root

    let controller = FolderWindowController.open(folder: root)
    self.controller = controller
    await controller.session.reload()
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

  func testWithNoFileOpenOnlyTheThemeShows() throws {
    let statusBar = try XCTUnwrap(controller?.statusBar)
    XCTAssertFalse(statusBar.isShowingFileItems)
    XCTAssertEqual(statusBar.themeText, "\(AppTheme.current.displayName) · \(AppTheme.current.isDark ? "Dark" : "Light")")
  }

  func testWordsAreCountedWithoutMarkup() async throws {
    let controller = try XCTUnwrap(controller)
    try await open("alpha.md")

    // "Heading", "One", "two", "three": the # and ** aren't words
    try await waitFor("4 words · 4 lines") { controller.statusBar.countText }
    XCTAssertTrue(controller.statusBar.isShowingFileItems)
  }

  func testTypingMarksTheFileEditedAndCountsAgainAfterAPause() async throws {
    let controller = try XCTUnwrap(controller)
    try await open("alpha.md")
    try await waitFor("4 words · 4 lines") { controller.statusBar.countText }
    XCTAssertEqual(controller.statusBar.saveText, "Saved")

    let editor = try XCTUnwrap(controller.currentEditor)
    try await FolderTestSupport.type("Five six seven", into: editor)
    try await waitFor("Edited") { controller.statusBar.saveText }
    XCTAssertEqual(controller.statusBar.countText, "4 words · 4 lines", "Words are counted only once typing pauses")

    try await waitFor("7 words · 4 lines") { controller.statusBar.countText }

    let document = try XCTUnwrap(controller.host.current?.document)
    try await FolderEditorHost.save(document)
    try await waitFor("Saved") { controller.statusBar.saveText }
  }

  func testLineAndColumnMoveIntoTheStatusBar() async throws {
    let controller = try XCTUnwrap(controller)
    try await open("alpha.md")
    let editor = try XCTUnwrap(controller.currentEditor)
    XCTAssertTrue(editor.statusView.isHidden, "MarkEdit's own label doesn't float over the editor in folder windows")

    // Line 3 is "One **two** three."; put the cursor after "One"
    _ = try await editor.webView.evaluateJavaScript("""
      (() => { const line = window.editor.state.doc.line(3); window.editor.dispatch({ selection: { anchor: line.from + 3 } }); return true; })()
      """)
    try await waitFor("Ln 3, Col 4") { controller.statusBar.lineColumnText }
    XCTAssertEqual(controller.statusBar.isShowingLineColumn, AppPreferences.Editor.showSelectionStatus)

    // Each file keeps its own place: beta starts at the top, and alpha's comes back on return
    try await open("beta.md")
    try await waitFor("Ln 1, Col 1") { controller.statusBar.lineColumnText }
    try await open("alpha.md")
    XCTAssertEqual(controller.statusBar.lineColumnText, "Ln 3, Col 4")
  }

  func testLinesAreCountedAsTheEditorNumbersThem() {
    XCTAssertEqual(FolderWindowController.countLines(in: ""), 1)
    XCTAssertEqual(FolderWindowController.countLines(in: "one"), 1)
    XCTAssertEqual(FolderWindowController.countLines(in: "one\ntwo"), 2)
    XCTAssertEqual(FolderWindowController.countLines(in: "one\n"), 2)
  }
}

// MARK: - Private

private extension FolderStatusBarTests {
  func open(_ path: String) async throws {
    let controller = try XCTUnwrap(controller)
    let url = try XCTUnwrap(root).appending(path: path)
    controller.openFile(url, focusEditor: false)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(url))
  }

  func waitFor(_ expected: String, file: StaticString = #filePath, line: UInt = #line, _ value: () -> String) async throws {
    let matched = await FolderTestSupport.wait(timeout: .seconds(4)) { value() == expected }
    XCTAssertTrue(matched, "Expected “\(expected)”, got “\(value())”", file: file, line: line)
  }
}
