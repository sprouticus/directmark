//
//  FolderViewModeTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/**
 Each folder window remembers the Markdown View Modes extension's mode and puts it on every file it shows.

 The extension isn't installed in tests, so each editor registers a stand-in button under the extension's id,
 with its four modes and icons. Like the real extension, the stand-in keeps one mode for the whole app
 and starts each editor in it.
 */
/// The extension's four modes, in its button's order, with its icon names.
private enum Mode: Int, CaseIterable {
  case source, sideBySide, overlay, mixed

  var icon: String {
    ["chevron.left.forwardslash.chevron.right", "rectangle.split.2x1", "eye", "character.cursor.ibeam"][rawValue]
  }
}

@MainActor
final class FolderViewModeTests: XCTestCase {
  private var roots: [URL] = []
  private var controllers: [FolderWindowController] = []
  private var introduced = Set<String>()

  override func setUp() async throws {
    try await super.setUp()
    introduced = FolderPreferences.introducedToolbarItemIDs
  }

  override func tearDown() async throws {
    for controller in controllers {
      _ = await controller.host.closeAll()
      controller.window?.close()
    }

    roots.forEach { try? FileManager.default.removeItem(at: $0) }
    FolderPreferences.introducedToolbarItemIDs = introduced
    controllers = []
    roots = []
    try await super.tearDown()
  }

  func testAWindowPutsItsModeOnEachFileItOpens() async throws {
    let (controller, root) = try await openWindow("FolderViewModeTests")
    let alpha = try await show(root.appending(path: "alpha.md"), in: controller)
    try await pick(.sideBySide, in: alpha, of: controller)

    // Another window picks Mixed, which the extension would start the next editor in
    try await setAppWideMode(.mixed, in: alpha)

    let beta = try await show(root.appending(path: "beta.md"), in: controller)
    try await waitForMode(.sideBySide, in: beta)
    XCTAssertEqual(controller.savedViewMode, Mode.sideBySide.icon)
    XCTAssertEqual(controller.restorableState.viewMode, Mode.sideBySide.icon, "Saved with the window for relaunching")
  }

  func testGoingBackShowsTheModePickedOnTheLaterFile() async throws {
    let (controller, root) = try await openWindow("FolderViewModeTests")
    let alpha = try await show(root.appending(path: "alpha.md"), in: controller)
    try await pick(.sideBySide, in: alpha, of: controller)

    let beta = try await show(root.appending(path: "beta.md"), in: controller)
    try await waitForMode(.sideBySide, in: beta)
    try await pick(.overlay, in: beta, of: controller)

    controller.goBackInFolder(nil)
    await controller.host.waitUntilIdle()
    XCTAssertIdentical(controller.currentEditor, alpha, "Alpha keeps its editor")
    try await waitForMode(.overlay, in: alpha)
  }

  func testTwoWindowsKeepTheirOwnModes() async throws {
    let (windowA, rootA) = try await openWindow("FolderViewModeTestsA")
    let (windowB, rootB) = try await openWindow("FolderViewModeTestsB")

    let alphaA = try await show(rootA.appending(path: "alpha.md"), in: windowA)
    try await pick(.sideBySide, in: alphaA, of: windowA)
    let alphaB = try await show(rootB.appending(path: "alpha.md"), in: windowB)
    try await pick(.overlay, in: alphaB, of: windowB)

    let betaA = try await show(rootA.appending(path: "beta.md"), in: windowA)
    let betaB = try await show(rootB.appending(path: "beta.md"), in: windowB)
    try await waitForMode(.sideBySide, in: betaA)
    try await waitForMode(.overlay, in: betaB)
    XCTAssertEqual(windowA.savedViewMode, Mode.sideBySide.icon)
    XCTAssertEqual(windowB.savedViewMode, Mode.overlay.icon)
  }

  func testWithoutTheExtensionThereIsNoModeAndNoButton() async throws {
    let (controller, root) = try await openWindow("FolderViewModeTests")
    try await open(root.appending(path: "alpha.md"), in: controller)
    await controller.applyViewMode()

    XCTAssertNil(controller.savedViewMode)
    let viewModeButton = ExtensionToolbarController.identifier(for: FolderWindowController.viewModeItemID)
    XCTAssertFalse(controller.window?.toolbar?.items.contains { $0.itemIdentifier == viewModeButton } ?? true)
  }
}

// MARK: - Private

private extension FolderViewModeTests {
  func openWindow(_ name: String) async throws -> (FolderWindowController, URL) {
    let root = try FolderTestSupport.makeFolder(name, files: ["alpha.md", "beta.md"])
    roots.append(root)

    let controller = FolderWindowController.open(folder: root)
    controllers.append(controller)
    await controller.session.reload()
    return (controller, root)
  }

  func open(_ url: URL, in controller: FolderWindowController) async throws {
    controller.openFile(url, focusEditor: false)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(url))
  }

  /// Opens a file and gives its editor the stand-in view-mode button, as the extension does while the file loads.
  func show(_ url: URL, in controller: FolderWindowController) async throws -> EditorViewController {
    try await open(url, in: controller)
    let editor = try XCTUnwrap(controller.currentEditor)
    guard FolderWindowController.viewModeSpec(in: editor) == nil else {
      return editor
    }

    let segmentList = Mode.allCases.map {
      "{ title: 'Mode \($0.rawValue)', icon: '\($0.icon)', action() { setMode(\($0.rawValue)); }, state() { return { isSelected: window.viewMode === \($0.rawValue) }; } }"
    }

    let segments = segmentList.joined(separator: ", ")

    _ = try await editor.webView.evaluateJavaScript("""
      window.setMode = mode => { window.viewMode = mode; localStorage.setItem('folder-tests.view-mode', String(mode)); };
      window.viewMode = Number(localStorage.getItem('folder-tests.view-mode') ?? 0);
      MarkEdit.addToolbarItem({
        id: '\(FolderWindowController.viewModeItemID)', type: 'segmented', title: 'View Mode', icon: 'eye',
        segments: [\(segments)]
      });
      true;
      """)

    let registered = await FolderTestSupport.wait { FolderWindowController.viewModeSpec(in: editor) != nil }
    XCTAssertTrue(registered, "The stand-in button should register")
    return editor
  }

  /// Picks a mode on the button, as a click on its segment does.
  func pick(_ mode: Mode, in editor: EditorViewController, of controller: FolderWindowController) async throws {
    let segment = try XCTUnwrap(FolderWindowController.viewModeSpec(in: editor)?.segments?[mode.rawValue])
    await withCheckedContinuation { continuation in
      editor.bridge.api.handleMainMenuAction(id: segment.actionID) { _ in
        continuation.resume()
      }
    }

    try await waitForMode(mode, in: editor)

    // The window reads the mode while it's in front and before leaving the file
    let read = await FolderTestSupport.wait(timeout: .seconds(3)) {
      controller.captureViewMode(from: editor)
      return controller.savedViewMode == mode.icon
    }

    XCTAssertTrue(read, "The window should remember \(mode)")
  }

  func setAppWideMode(_ mode: Mode, in editor: EditorViewController) async throws {
    _ = try await editor.webView.evaluateJavaScript("localStorage.setItem('folder-tests.view-mode', '\(mode.rawValue)'); true")
  }

  func waitForMode(_ mode: Mode, in editor: EditorViewController, file: StaticString = #filePath, line: UInt = #line) async throws {
    var shown: Int?
    for _ in 0..<150 {
      shown = try await editor.webView.evaluateJavaScript("window.viewMode") as? Int
      if shown == mode.rawValue {
        return
      }

      try await Task.sleep(for: .milliseconds(20))
    }

    XCTFail("Expected \(mode), the editor shows \(String(describing: shown))", file: file, line: line)
  }
}
