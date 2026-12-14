//
//  FolderToolbarTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/// The folder window's toolbar: its layout, MarkEdit's buttons following the file on screen, and the folder's own buttons.
@MainActor
final class FolderToolbarTests: XCTestCase {
  private var root: URL?
  private var controller: FolderWindowController?
  private var otherRoot: URL?
  private var otherController: FolderWindowController?

  override func setUp() async throws {
    try await super.setUp()
    root = try FolderTestSupport.makeFolder("FolderToolbarTests", files: ["alpha.md", "beta.md", "notes/gamma.md"])
  }

  override func tearDown() async throws {
    for controller in [controller, otherController].compactMap({ $0 }) {
      _ = await controller.host.closeAll()
      controller.window?.close()
    }

    for folder in [root, otherRoot].compactMap({ $0 }) {
      try? FileManager.default.removeItem(at: folder)
    }

    otherController = nil
    otherRoot = nil

    controller = nil
    root = nil
    try await super.tearDown()
  }

  func testTheToolbarHasTheFolderLayout() async throws {
    let window = try await openWindow().window
    let toolbar = try XCTUnwrap(window?.toolbar)
    let identifiers = toolbar.items.map(\.itemIdentifier)

    XCTAssertEqual(toolbar.identifier, "FolderWindowToolbar", "Saved apart from single-file windows")
    XCTAssertTrue(toolbar.allowsUserCustomization)
    XCTAssertEqual(identifiers, FolderToolbar.defaultItems)
    XCTAssertTrue(toolbar.items.filter { $0.itemIdentifier == .folderBack || $0.itemIdentifier == .folderForward }.allSatisfy(\.isNavigational))
  }

  func testMarkEditButtonsAreDisabledWithNoFileOpen() async throws {
    let window = try await openWindow().window
    let toolbar = try XCTUnwrap(window?.toolbar)
    let bold = try XCTUnwrap(toolbar.items.first { $0.itemIdentifier == .toggleBold })

    XCTAssertFalse(bold.isEnabled)
    XCTAssertEqual(bold.label, NSToolbarItem.with(identifier: .toggleBold) {}.label)
  }

  func testBoldAfterASwitchChangesOnlyTheFileOnScreen() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow()
    try await open(root.appending(path: "alpha.md"), in: controller)
    let alphaEditor = try XCTUnwrap(controller.currentEditor)
    try await open(root.appending(path: "beta.md"), in: controller)
    let betaEditor = try XCTUnwrap(controller.currentEditor)
    XCTAssertNotIdentical(alphaEditor, betaEditor)

    let alphaBefore = try await FolderTestSupport.text(of: alphaEditor)
    let betaBefore = try await FolderTestSupport.text(of: betaEditor)

    try click(.toggleBold, in: controller)
    var betaAfter = betaBefore
    for _ in 0..<100 where betaAfter == betaBefore {
      try await Task.sleep(for: .milliseconds(20))
      betaAfter = try await FolderTestSupport.text(of: betaEditor)
    }

    XCTAssertNotEqual(betaAfter, betaBefore, "Bold should change the file on screen")
    let alphaAfter = try await FolderTestSupport.text(of: alphaEditor)
    XCTAssertEqual(alphaAfter, alphaBefore, "Bold must not change a file that isn't on screen")
  }

  func testBoldInOneWindowNeverChangesAFileInAnotherWindow() async throws {
    let root = try XCTUnwrap(root)
    let otherRoot = try FolderTestSupport.makeFolder("FolderToolbarTestsOther", files: ["delta.md"])
    self.otherRoot = otherRoot

    let windowA = try await openWindow()
    let windowB = FolderWindowController.open(folder: otherRoot)
    otherController = windowB
    await windowB.session.reload()

    try await open(otherRoot.appending(path: "delta.md"), in: windowB)
    let deltaEditor = try XCTUnwrap(windowB.currentEditor)
    try await open(root.appending(path: "alpha.md"), in: windowA)
    let alphaEditor = try XCTUnwrap(windowA.currentEditor)
    try await open(root.appending(path: "beta.md"), in: windowA)
    let betaEditor = try XCTUnwrap(windowA.currentEditor)
    XCTAssertNotIdentical(betaEditor, deltaEditor)

    let alphaBefore = try await FolderTestSupport.text(of: alphaEditor)
    let betaBefore = try await FolderTestSupport.text(of: betaEditor)
    let deltaBefore = try await FolderTestSupport.text(of: deltaEditor)

    try click(.toggleBold, in: windowA)
    var betaAfter = betaBefore
    for _ in 0..<100 where betaAfter == betaBefore {
      try await Task.sleep(for: .milliseconds(20))
      betaAfter = try await FolderTestSupport.text(of: betaEditor)
    }

    XCTAssertNotEqual(betaAfter, betaBefore, "Bold should change the file on screen in window A")
    let alphaAfter = try await FolderTestSupport.text(of: alphaEditor)
    let deltaAfter = try await FolderTestSupport.text(of: deltaEditor)
    XCTAssertEqual(alphaAfter, alphaBefore, "Bold must not change window A's earlier file")
    XCTAssertEqual(deltaAfter, deltaBefore, "Bold in window A must never change a file in window B")
    XCTAssertIdentical(windowB.toolbarEditor, deltaEditor, "Window B's buttons stay on its own file")
  }

  func testGoingBackPointsTheButtonsAtTheEditorShown() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow()
    try await open(root.appending(path: "alpha.md"), in: controller)
    try await open(root.appending(path: "beta.md"), in: controller)
    controller.goBackInFolder(nil)
    await controller.host.waitUntilIdle()

    let alphaEditor = try XCTUnwrap(controller.currentEditor)
    XCTAssertIdentical(controller.toolbarEditor, alphaEditor)
    XCTAssertTrue(controller.validateToolbarItem(try item(.folderForward, in: controller)))
    XCTAssertFalse(controller.validateToolbarItem(try item(.folderBack, in: controller)))
  }

  func testTheThemeMenuSetsTheThemeForTheAppearanceShowing() async throws {
    let controller = try await openWindow()
    let menu = NSMenu()
    controller.updateThemeMenu(menu)

    let themes = menu.items.filter { $0.action == #selector(FolderWindowController.selectFolderTheme(_:)) }
    XCTAssertEqual(themes.count, (AppTheme.allCases + AppTheme.installedCssThemes()).count)
    XCTAssertEqual(themes.filter { $0.state == .on }.compactMap { $0.representedObject as? String }, [AppTheme.current.selectionName])

    let isDark = NSApp.isDarkMode
    let previous = isDark ? AppPreferences.Editor.darkTheme : AppPreferences.Editor.lightTheme
    defer {
      if isDark {
        AppPreferences.Editor.darkTheme = previous
      } else {
        AppPreferences.Editor.lightTheme = previous
      }
    }

    let pick = try XCTUnwrap(themes.first { $0.state == .off && ($0.representedObject as? String) != nil })
    controller.selectFolderTheme(pick)
    XCTAssertEqual(isDark ? AppPreferences.Editor.darkTheme : AppPreferences.Editor.lightTheme, pick.representedObject as? String)
  }

  func testTheAppearanceButtonSwitchesTheAppearanceSetting() async throws {
    let controller = try await openWindow()
    let previousSetting = AppPreferences.General.appearance
    let previousAppearance = NSApp.appearance
    defer {
      AppPreferences.General.appearance = previousSetting
      NSApp.appearance = previousAppearance
    }

    let wasDark = controller.window?.effectiveAppearance.isDarkMode ?? false
    controller.toggleFolderAppearance(nil)
    XCTAssertEqual(AppPreferences.General.appearance, wasDark ? .light : .dark)
    XCTAssertEqual(NSApp.appearance?.isDarkMode, !wasDark)
  }

  func testNewFileMakesAFileBesideTheSelectedRow() async throws {
    let root = try XCTUnwrap(root)
    let controller = try await openWindow()
    controller.session.setExpanded(root.appending(path: "notes"), true)
    try await open(root.appending(path: "notes/gamma.md"), in: controller)

    controller.newFileFromToolbar(nil)
    let made = await FolderTestSupport.wait {
      FileManager.default.fileExists(atPath: root.appending(path: "notes/Untitled.md").path(percentEncoded: false))
    }

    XCTAssertTrue(made, "New File should make Untitled.md in the selected file's folder")
  }
}

// MARK: - Private

private extension FolderToolbarTests {
  func openWindow() async throws -> FolderWindowController {
    let controller = FolderWindowController.open(folder: try XCTUnwrap(root))
    self.controller = controller
    await controller.session.reload()
    return controller
  }

  func open(_ url: URL, in controller: FolderWindowController) async throws {
    controller.openFile(url, focusEditor: false)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(url))
  }

  func item(_ identifier: NSToolbarItem.Identifier, in controller: FolderWindowController) throws -> NSToolbarItem {
    try XCTUnwrap(controller.window?.toolbar?.items.first { $0.itemIdentifier == identifier })
  }

  func click(_ identifier: NSToolbarItem.Identifier, in controller: FolderWindowController) throws {
    let item = try item(identifier, in: controller)
    XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item))
  }
}
