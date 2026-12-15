//
//  FolderAppearanceTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import SwiftUI
import XCTest
@testable import MarkEdit

/**
 Folder windows, their editors and Quick Open follow MarkEdit's Appearance setting: Light, Dark, or System,
 where they follow macOS. The toolbar's light/dark button changes the same setting, and Settings shows its change.

 macOS itself can't be switched to dark from a test without changing the Mac's own appearance,
 so a macOS change while set to System is checked by hand; it can't be tested automatically.
 */
@MainActor
final class FolderAppearanceTests: XCTestCase {
  private var root: URL?
  private var controller: FolderWindowController?
  private var settingsWindow: NSWindow?
  private var observation: NSKeyValueObservation?
  private var savedAppearance: Appearance = .system

  override func setUp() async throws {
    try await super.setUp()
    savedAppearance = AppPreferences.General.appearance
    setAppearance(.system)

    // As AppDelegate does at launch, which tests skip: a change in the app's look updates every window's theme
    observation = NSApp.observe(\.effectiveAppearance) { _, _ in
      Task { @MainActor in
        AppTheme.current.updateAppearance()
      }
    }

    let folder = try FolderTestSupport.makeFolder("FolderAppearanceTests", files: ["alpha.md", "beta.md"])
    root = folder
    let controller = FolderWindowController.open(folder: folder)
    self.controller = controller
    await controller.session.reload()
    controller.window?.makeKeyAndOrderFront(nil)
    controller.openFile(folder.appending(path: "alpha.md"), focusEditor: false)
    await controller.host.waitUntilIdle()
  }

  override func tearDown() async throws {
    observation = nil
    settingsWindow?.close()
    settingsWindow = nil

    if let controller {
      controller.quickOpenPanel.window?.orderOut(nil)
      controller.quickOpenPanel.close()
      _ = await controller.host.closeAll()
      controller.window?.close()
    }

    if let root {
      try? FileManager.default.removeItem(at: root)
    }

    setAppearance(savedAppearance)
    AppTheme.current.updateAppearance()
    controller = nil
    root = nil
    try await super.tearDown()
  }

  func testTheWindowEditorsAndQuickOpenFollowLightDarkAndSystem() async throws {
    let controller = try XCTUnwrap(controller)
    controller.quickOpen(nil)
    let macOSIsDark = NSApp.effectiveAppearance.isDarkMode

    for (appearance, isDark) in [(Appearance.dark, true), (.light, false), (.dark, true), (.system, macOSIsDark), (.light, false), (.system, macOSIsDark)] {
      setAppearance(appearance)
      try await settle()
      try assertLooks(isDark: isDark, "\(appearance)")
    }

    XCTAssertNil(NSApp.appearance, "System leaves the look to macOS")
  }

  func testChoosingSystemInSettingsClearsTheToolbarsLook() async throws {
    let controller = try XCTUnwrap(controller)
    let macOSIsDark = NSApp.effectiveAppearance.isDarkMode

    // Settings is opened while the setting is System, and stays built, as in the app
    let popUp = try showGeneralSettings()
    XCTAssertEqual(popUp.titleOfSelectedItem, Localized.Settings.system)

    // The toolbar button picks the opposite of what's showing
    controller.toggleFolderAppearance(nil)
    try await settle()
    XCTAssertEqual(AppPreferences.General.appearance, macOSIsDark ? .light : .dark)
    try assertLooks(isDark: !macOSIsDark, "after the toolbar button")
    XCTAssertEqual(popUp.titleOfSelectedItem, macOSIsDark ? Localized.Settings.light : Localized.Settings.dark, "Settings shows the change")

    // Choosing System in Settings hands the look back to macOS
    let systemIndex = popUp.indexOfItem(withTitle: Localized.Settings.system)
    popUp.menu?.performActionForItem(at: systemIndex)
    try await settle()
    XCTAssertEqual(AppPreferences.General.appearance, .system)
    XCTAssertNil(NSApp.appearance, "Nothing pins the look any more")

    controller.quickOpen(nil)
    try await settle()
    try assertLooks(isDark: macOSIsDark, "System again")
  }

  func testSettingsShowsTheThemeChosenFromTheToolbar() async throws {
    let controller = try XCTUnwrap(controller)
    let savedTheme = AppPreferences.Editor.lightTheme
    defer { AppPreferences.Editor.lightTheme = savedTheme }

    setAppearance(.light)
    AppPreferences.Editor.lightTheme = AppTheme.GitHubLight.selectionName
    try await settle()

    // Settings › Editor is built while GitHub is the light theme
    let themeMenus = showSettings(EditorSettingsView()).filter { $0.itemTitles.contains(AppTheme.Dracula.displayName) }
    let lightThemeMenu = try XCTUnwrap(themeMenus.first, "Light theme menu, above the dark one")
    XCTAssertEqual(lightThemeMenu.titleOfSelectedItem, AppTheme.GitHubLight.displayName)

    let item = NSMenuItem()
    item.representedObject = AppTheme.SolarizedLight.selectionName
    controller.selectFolderTheme(item)
    try await settle()

    XCTAssertEqual(AppPreferences.Editor.lightTheme, AppTheme.SolarizedLight.selectionName)
    XCTAssertEqual(lightThemeMenu.titleOfSelectedItem, AppTheme.SolarizedLight.displayName, "Settings shows the change")
  }
}

// MARK: - Private

private extension FolderAppearanceTests {
  /// As Settings › General does.
  func setAppearance(_ appearance: Appearance) {
    NSApp.appearance = appearance.resolved()
    AppPreferences.General.appearance = appearance
  }

  func settle() async throws {
    try await Task.sleep(for: .milliseconds(300))
    await controller?.host.waitUntilIdle()
  }

  func assertLooks(isDark: Bool, _ message: String, file: StaticString = #filePath, line: UInt = #line) throws {
    let controller = try XCTUnwrap(controller, file: file, line: line)
    let window = try XCTUnwrap(controller.window, file: file, line: line)
    let editor = try XCTUnwrap(controller.currentEditor, file: file, line: line)

    XCTAssertEqual(AppTheme.current.isDark, isDark, "\(message): theme", file: file, line: line)
    XCTAssertEqual(window.effectiveAppearance.isDarkMode, isDark, "\(message): folder window", file: file, line: line)
    XCTAssertEqual(editor.webView.effectiveAppearance.isDarkMode, isDark, "\(message): editor", file: file, line: line)
    XCTAssertEqual(controller.palette, FolderPalette(theme: AppTheme.current), "\(message): sidebar colors", file: file, line: line)

    if let panel = controller.quickOpenPanel.window {
      XCTAssertEqual(panel.effectiveAppearance.isDarkMode, isDark, "\(message): Quick Open", file: file, line: line)
    }
  }

  /// Settings › General in a window of its own, with its Appearance menu.
  func showGeneralSettings() throws -> NSPopUpButton {
    try XCTUnwrap(showSettings(GeneralSettingsView()).first { $0.itemTitles.contains(Localized.Settings.system) }, "Appearance menu")
  }

  /// A Settings pane in a window of its own, as Settings keeps it, and its menus from the top.
  func showSettings(_ pane: some View) -> [NSPopUpButton] {
    let host = NSHostingView(rootView: pane)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    window.orderFront(nil)
    settingsWindow = window
    host.layoutSubtreeIfNeeded()

    return popUpButtons(in: host).sorted { $0.convert($0.bounds, to: nil).maxY > $1.convert($1.bounds, to: nil).maxY }
  }

  func popUpButtons(in view: NSView) -> [NSPopUpButton] {
    view.subviews.flatMap { subview in
      [subview as? NSPopUpButton].compactMap { $0 } + popUpButtons(in: subview)
    }
  }
}
