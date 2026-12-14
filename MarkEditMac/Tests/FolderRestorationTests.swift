//
//  FolderRestorationTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/// Quitting and reopening: a folder window saved through macOS's restoration coder and brought back.
@MainActor
final class FolderRestorationTests: XCTestCase {
  private var root: URL?
  private var controllers: [FolderWindowController] = []

  override func setUp() async throws {
    try await super.setUp()
    let longFile = (1...400).map { "Line \($0)" }.joined(separator: "\n")
    let root = try FolderTestSupport.makeFolder("FolderRestorationTests", files: ["alpha.md", "notes/beta.md", "notes/deep/gamma.md", "long.md"])
    try Data(longFile.utf8).write(to: root.appending(path: "long.md"))
    self.root = root
  }

  override func tearDown() async throws {
    for controller in controllers where FolderWindowController.openControllers.contains(where: { $0 === controller }) {
      _ = await controller.host.closeAll()
      controller.window?.close()
    }

    if let root {
      try? FileManager.default.removeItem(at: root)
    }

    controllers = []
    root = nil
    try await super.tearDown()
  }

  func testAWindowComesBackAsItWas() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow(root)

    controller.session.setExpanded(root.appending(path: "notes"), true)
    controller.session.setExpanded(root.appending(path: "notes/deep"), true)
    try await open(root.appending(path: "alpha.md"), in: controller)
    try await open(root.appending(path: "notes/deep/gamma.md"), in: controller)
    try await open(root.appending(path: "notes/beta.md"), in: controller)
    controller.goBackInFolder(nil)
    await controller.host.waitUntilIdle()
    controller.sidebarWidth = 300
    controller.isSidebarCollapsed = true

    let restored = try await quitAndRestore(controller)

    XCTAssertEqual(restored.host.current?.url.lastPathComponent, "gamma.md")
    XCTAssertEqual(restored.host.history.backTarget()?.lastPathComponent, "alpha.md")
    XCTAssertEqual(restored.host.history.forwardTarget()?.lastPathComponent, "beta.md")
    XCTAssertTrue(restored.session.isExpanded(root.appending(path: "notes")))
    XCTAssertTrue(restored.session.isExpanded(root.appending(path: "notes/deep")))
    XCTAssertTrue(restored.isSidebarCollapsed)

    restored.isSidebarCollapsed = false
    XCTAssertEqual(restored.sidebarWidth, 300, accuracy: 1)
  }

  func testTheScrollPositionAndCursorComeBack() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow(root)
    try await open(root.appending(path: "long.md"), in: controller)
    let editor = try XCTUnwrap(controller.currentEditor)

    // A selection on line 50, then scrolled to line 200: the cursor is well off screen
    let line50 = lineStart(50)
    try await select(anchor: line50, head: line50 + 4, in: editor)
    await controller.scroll(to: lineStart(200))
    await controller.captureScrollPosition()
    let saved = try XCTUnwrap(controller.scrollAnchor)
    XCTAssertEqual(saved.position, lineStart(200))
    XCTAssertEqual(saved.selection, FolderSelection(anchor: line50, head: line50 + 4))

    let restored = try await quitAndRestore(controller)
    await restored.captureScrollPosition()
    XCTAssertEqual(restored.scrollAnchor?.position, lineStart(200), "The scroll position comes back as saved")
    XCTAssertEqual(restored.scrollAnchor?.selection, FolderSelection(anchor: line50, head: line50 + 4), "So does the selection, off screen")
  }

  func testAWindowWhoseFolderIsGoneIsNotReopened() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow(root)
    let coder = try encodeState(of: controller)
    try await close(controller)

    try FileManager.default.removeItem(at: root)
    self.root = nil

    let window = await restoreWindow(from: coder)
    XCTAssertNil(window)
    XCTAssertFalse(FolderWindowController.openControllers.contains { $0.session.rootURL == FolderPaths.normalized(root) })
  }

  func testAWindowWhoseFolderIsInTheTrashIsNotReopened() async throws {
    let root = try XCTUnwrap(root)
    let other = try FolderTestSupport.makeFolder("FolderRestorationTestsKept", files: ["kept.md"])
    defer { try? FileManager.default.removeItem(at: other) }

    let controller = try await openWindow(root)
    let otherController = try await openWindow(other)
    let coder = try encodeState(of: controller)
    let otherCoder = try encodeState(of: otherController)
    try await close(controller)
    try await close(otherController)

    var trashed: NSURL?
    try FileManager.default.trashItem(at: root, resultingItemURL: &trashed)
    let trashedURL = try XCTUnwrap(trashed as URL?)
    defer { try? FileManager.default.removeItem(at: trashedURL) }
    self.root = nil

    let window = await restoreWindow(from: coder)
    XCTAssertNil(window, "Not reopened on the folder in the Trash")
    XCTAssertFalse(FolderWindowController.openControllers.contains { FolderPaths.isInTrash($0.session.rootURL) })

    // Other windows restore as usual
    let otherWindow = try await XCTUnwrapAsync(await restoreWindow(from: otherCoder))
    let restored = try XCTUnwrap(FolderWindowController.openControllers.first { $0.window === otherWindow })
    controllers.append(restored)
    XCTAssertEqual(FolderPaths.comparablePath(restored.session.rootURL), FolderPaths.comparablePath(other))
  }

  func testAFolderRenamedWhileClosedReopensAtItsNewPlaceWithoutTheDeletedFile() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow(root)
    try await open(root.appending(path: "alpha.md"), in: controller)
    let coder = try encodeState(of: controller)
    try await close(controller)

    let renamed = root.deletingLastPathComponent().appending(path: root.lastPathComponent + " renamed")
    try FileManager.default.moveItem(at: root, to: renamed)
    try FileManager.default.removeItem(at: renamed.appending(path: "alpha.md"))
    self.root = renamed

    let window = try await XCTUnwrapAsync(await restoreWindow(from: coder))
    let restored = try XCTUnwrap(FolderWindowController.openControllers.first { $0.window === window })
    controllers.append(restored)
    await restored.host.waitUntilIdle()
    try await Task.sleep(for: .milliseconds(300))

    XCTAssertEqual(FolderPaths.comparablePath(restored.session.rootURL), FolderPaths.comparablePath(renamed))
    XCTAssertNil(restored.host.current)
  }

  /// Whether windows come back is decided by macOS when the app quits, from NSQuitAlwaysKeepsWindows,
  /// the key MarkEdit's "Quit always keeps windows" setting writes. That needs a real quit and relaunch,
  /// which a test can't do; this checks that folder windows have no other way back.
  func testFolderWindowsComeBackOnlyThroughTheSystemsRestoration() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow(root)
    try await open(root.appending(path: "alpha.md"), in: controller)
    controller.sidebarWidth = 300

    AppPreferences.General.quitAlwaysKeepsWindows = false
    XCTAssertFalse(ApplicationEnvironment.preferences.bool(forKey: "NSQuitAlwaysKeepsWindows"))
    AppPreferences.General.quitAlwaysKeepsWindows = true
    XCTAssertTrue(ApplicationEnvironment.preferences.bool(forKey: "NSQuitAlwaysKeepsWindows"))

    // Nothing about open folder windows is kept in preferences, where it would outlive the setting
    let folderName = root.lastPathComponent
    for defaults in [ApplicationEnvironment.preferences, UserDefaults.standard] {
      let stored = defaults.dictionaryRepresentation().filter { "\($0.value)".contains(folderName) }
      XCTAssertEqual(Array(stored.keys), [], "Folder windows are saved only in the window's restorable state")
    }
  }

  func testTheWindowRestoresAsAFolderWindowWhileShowingAFile() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow(root)
    try await open(root.appending(path: "alpha.md"), in: controller)

    XCTAssertTrue(controller.window?.restorationClass === FolderWindowController.self)
    XCTAssertEqual(controller.window?.identifier, FolderWindowController.windowIdentifier)
    XCTAssertEqual(controller.window?.isRestorable, true)
  }
}

// MARK: - Private

private extension FolderRestorationTests {
  func openWindow(_ root: URL) async throws -> FolderWindowController {
    let controller = FolderWindowController.open(folder: root)
    controllers.append(controller)
    await controller.session.reload()
    return controller
  }

  func open(_ url: URL, in controller: FolderWindowController) async throws {
    controller.openFile(url, focusEditor: false)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(url))
  }

  /// Where line `number` starts in long.md, whose lines read "Line 1", "Line 2" and so on.
  func lineStart(_ number: Int) -> Int {
    (1..<number).reduce(0) { $0 + "Line \($1)\n".count }
  }

  func select(anchor: Int, head: Int, in editor: EditorViewController) async throws {
    _ = try await editor.webView.evaluateJavaScript("window.editor.dispatch({ selection: { anchor: \(anchor), head: \(head) } }); true")
  }

  func encodeState(of controller: FolderWindowController) throws -> NSKeyedArchiver {
    let window = try XCTUnwrap(controller.window)
    let coder = NSKeyedArchiver(requiringSecureCoding: true)
    controller.window(window, willEncodeRestorableState: coder)
    coder.finishEncoding()
    return coder
  }

  func close(_ controller: FolderWindowController) async throws {
    _ = await controller.host.closeAll()
    controller.window?.close()
  }

  func restoreWindow(from archiver: NSKeyedArchiver) async -> NSWindow? {
    guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: archiver.encodedData) else {
      return nil
    }

    return await withCheckedContinuation { continuation in
      FolderWindowController.restoreWindow(withIdentifier: FolderWindowController.windowIdentifier, state: unarchiver) { window, _ in
        continuation.resume(returning: window)
      }
    }
  }

  /// Saves the window's state, closes it as quitting would, and restores it from the saved state.
  func quitAndRestore(_ controller: FolderWindowController) async throws -> FolderWindowController {
    let coder = try encodeState(of: controller)
    try await close(controller)

    let window = try await XCTUnwrapAsync(await restoreWindow(from: coder))
    let restored = try XCTUnwrap(FolderWindowController.openControllers.first { $0.window === window })
    controllers.append(restored)

    // Restoring opens the file and scrolls in the background
    await restored.restoreTask?.value
    await restored.host.waitUntilIdle()
    return restored
  }

  func XCTUnwrapAsync<T>(_ value: T?, file: StaticString = #filePath, line: UInt = #line) async throws -> T {
    try XCTUnwrap(value, file: file, line: line)
  }
}
