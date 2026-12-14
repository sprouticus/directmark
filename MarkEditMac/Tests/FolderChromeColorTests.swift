//
//  FolderChromeColorTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/// The colors actually set on a folder window's views, for every theme, and their contrast.
@MainActor
final class FolderChromeColorTests: XCTestCase {
  private var root: URL?
  private var controller: FolderWindowController?

  override func setUp() async throws {
    try await super.setUp()
    let folder = try FolderTestSupport.makeFolder("FolderChromeColorTests", files: ["alpha.md", "notes/beta.md"])
    root = folder

    let controller = FolderWindowController.open(folder: folder)
    self.controller = controller
    await controller.session.reload()
    controller.sidebarController.syncWithSession()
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

  func testEveryThemeIsAppliedToTheViewsAndReadable() throws {
    let controller = try XCTUnwrap(controller)
    let sidebar = controller.sidebarController
    let outline = sidebar.outlineView

    for theme in AppTheme.allCases {
      let name = "\(theme.displayName) \(theme.isDark ? "Dark" : "Light")"
      controller.applyTheme(theme)
      let palette = FolderPalette(theme: theme)
      XCTAssertEqual(controller.palette, palette, name)

      let sidebarColor = try XCTUnwrap((sidebar.view as? FolderSolidBackgroundView)?.color, name)
      let chromeColor = try XCTUnwrap(controller.window?.backgroundColor, name)
      let fieldColor = try XCTUnwrap(sidebar.filterContainer.fillColor, name)
      let placeholderColor = try XCTUnwrap(
        sidebar.filterField.placeholderAttributedString?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor, name
      )

      assertReadable(sidebar.filterField.textColor, on: fieldColor, "\(name): filter text")
      assertReadable(placeholderColor, on: fieldColor, "\(name): filter placeholder")
      assertSame(chromeColor, palette.chromeColor, "\(name): title-bar strip")
      assertSame(sidebarColor, palette.sidebarColor, "\(name): sidebar")

      // Rows: file names on the sidebar, and on the selected row
      sidebar.syncWithSession()
      for row in 0..<outline.numberOfRows {
        guard let cell = outline.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView, let text = cell.textField else {
          continue
        }

        let isSelected = outline.isRowSelected(row)
        assertReadable(text.textColor, on: isSelected ? palette.selectionColor : sidebarColor, "\(name): row \(row)")
      }

      XCTAssertEqual(sidebar.statusView.rootView.palette, palette, "\(name): sidebar empty states")
      XCTAssertEqual(controller.contentController.placeholder.rootView.palette, palette, "\(name): No File Open")

      // Status bar: the strip's color, with its words in the secondary color
      let statusBar = controller.statusBar
      XCTAssertEqual(statusBar.palette, palette, "\(name): status bar")
      XCTAssertEqual(statusBar.themeText, "\(theme.displayName) · \(theme.isDark ? "Dark" : "Light")", name)
      for color in statusBar.textColors {
        assertReadable(color, on: palette.chromeColor, "\(name): status bar text")
      }
    }
  }

  /// The name field of New File, New Folder and Rename: typed text, the cursor and selected text
  /// are readable in every theme and mode, and the filter field keeps the window's own editor.
  func testTheNameFieldIsReadableWhileTypingInEveryTheme() throws {
    let controller = try XCTUnwrap(controller)
    let root = try XCTUnwrap(root)
    let sidebar = controller.sidebarController
    controller.window?.makeKeyAndOrderFront(nil)

    for theme in AppTheme.allCases {
      let name = "\(theme.displayName) \(theme.isDark ? "Dark" : "Light")"
      controller.applyTheme(theme)
      let palette = FolderPalette(theme: theme)

      // A selected row, as after New File, so the field sits on the accent fill
      sidebar.syncWithSession()
      let file = root.appending(path: "alpha.md")
      let row = try XCTUnwrap(sidebar.row(for: file), name)
      sidebar.outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
      XCTAssertTrue(sidebar.beginRenaming(file), name)

      let field = try XCTUnwrap(sidebar.renameField, name)
      let editor = try XCTUnwrap(field.currentEditor() as? NSTextView, name)
      XCTAssertIdentical(editor, sidebar.renameFieldEditor, "\(name): the themed editor")

      // The field draws as a box in the field color
      XCTAssertTrue(field.drawsBackground, name)
      assertSame(try XCTUnwrap(field.backgroundColor, name), palette.fieldColor, "\(name): field box")
      assertReadable(field.textColor, on: palette.fieldColor, "\(name): field text")

      // Typed text
      editor.selectAll(nil)
      editor.insertText("typed name", replacementRange: editor.selectedRange())
      let typedColor = editor.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
      let editorBackground = try XCTUnwrap(editor.drawsBackground ? editor.backgroundColor : field.backgroundColor, name)
      assertReadable(typedColor ?? editor.textColor, on: editorBackground, "\(name): typed text")
      assertReadable(editor.insertionPointColor, on: editorBackground, "\(name): cursor")

      // Selected text, as when the name opens for editing
      editor.selectAll(nil)
      let selectedBackground = try XCTUnwrap(editor.selectedTextAttributes[.backgroundColor] as? NSColor, name)
      assertReadable(editor.selectedTextAttributes[.foregroundColor] as? NSColor, on: selectedBackground, "\(name): selected text")
      assertSame(selectedBackground, palette.selectionColor, "\(name): selection")

      // Escape cancels; the row's name goes back to its own colors
      _ = sidebar.control(field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:)))
      controller.window?.makeFirstResponder(sidebar.outlineView)
      XCTAssertNil(sidebar.renamingURL, name)
      XCTAssertFalse(field.drawsBackground, "\(name): back to a plain label")
    }

    // The filter field still edits with the window's own editor
    sidebar.focusFilter()
    XCTAssertNotIdentical(sidebar.filterField.currentEditor(), sidebar.renameFieldEditor)
  }

  /// The title-bar strip over the editor side is the chrome color in a window that isn't in front,
  /// with no file open and with one, in every theme.
  func testTheStripIsTheChromeColorWhenInactiveWithOrWithoutAFile() async throws {
    let controller = try XCTUnwrap(controller)
    let root = try XCTUnwrap(root)
    let window = try XCTUnwrap(controller.window)
    let content = controller.contentController

    // Another folder window in front, as with the Journal window behind
    let other = try FolderTestSupport.makeFolder("FolderChromeColorTestsFront", files: ["front.md"])
    defer { try? FileManager.default.removeItem(at: other) }
    let front = FolderWindowController.open(folder: other)
    front.window?.makeKeyAndOrderFront(nil)
    controller.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: window))
    XCTAssertFalse(window.isKeyWindow)
    XCTAssertFalse(window.isMainWindow)

    for hasFile in [false, true] {
      if hasFile {
        controller.openFile(root.appending(path: "alpha.md"), focusEditor: false)
        await controller.host.waitUntilIdle()
      }

      for theme in AppTheme.allCases {
        let name = "\(theme.displayName) \(theme.isDark ? "Dark" : "Light"), \(hasFile ? "file open" : "no file")"
        controller.applyTheme(theme)
        window.contentView?.layoutSubtreeIfNeeded()
        let palette = FolderPalette(theme: theme)

        // macOS's own title-bar background, which took the empty editor's color, stays hidden
        let systemBackgrounds = controller.splitView.editorTitlebarBackgrounds
        XCTAssertFalse(systemBackgrounds.isEmpty, "\(name): the system's title-bar background is found")
        XCTAssertTrue(systemBackgrounds.allSatisfy(\.isHidden), "\(name): hidden")
        assertSame(try XCTUnwrap(window.backgroundColor), palette.chromeColor, "\(name): window")

        if hasFile {
          // The editor paints its own strip, in the folder palette's color
          XCTAssertTrue(content.titlebarStrip.isHidden, name)
          assertSame(try XCTUnwrap(FolderWindowController.chromeColor(in: window, theme: theme)), palette.chromeColor, "\(name): editor's strip")
        } else {
          XCTAssertFalse(content.titlebarStrip.isHidden, name)
          XCTAssertGreaterThan(content.titlebarStrip.frame.height, 0, name)
          assertSame(try XCTUnwrap(content.titlebarStrip.color), palette.chromeColor, "\(name): strip")
          XCTAssertLessThanOrEqual(content.placeholder.frame.maxY, content.titlebarStrip.frame.minY + 0.5, "\(name): empty state below the strip")
        }
      }
    }

    front.window?.close()
  }

  func testSelectedRowUsesTheAccentAndItsText() async throws {
    let controller = try XCTUnwrap(controller)
    let root = try XCTUnwrap(root)
    controller.applyTheme(.SolarizedLight)
    controller.openFile(root.appending(path: "alpha.md"), focusEditor: true)
    await FolderTestSupport.wait { controller.session.currentFile != nil }
    controller.sidebarController.syncWithSession()

    let outline = controller.sidebarController.outlineView
    let row = try XCTUnwrap(controller.sidebarController.row(for: root.appending(path: "alpha.md")))
    XCTAssertTrue(outline.isRowSelected(row))

    // The editor has the focus, and the row still shows the accent
    let rowView = try XCTUnwrap(outline.rowView(atRow: row, makeIfNecessary: true) as? FolderSidebarRowView)
    XCTAssertEqual(rowView.palette, FolderPalette(theme: .SolarizedLight))
    XCTAssertTrue(rowView.isEmphasized)
    let cell = try XCTUnwrap(outline.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView)
    assertSame(try XCTUnwrap(cell.textField?.textColor), FolderPalette(theme: .SolarizedLight).selectionTextColor, "selected row text")
  }
}

// MARK: - Private

private extension FolderChromeColorTests {
  func rgb(_ color: NSColor) -> FolderPalette.RGB? {
    guard let srgb = color.usingColorSpace(.sRGB) else {
      return nil
    }

    return .init(red: srgb.redComponent * 255, green: srgb.greenComponent * 255, blue: srgb.blueComponent * 255)
  }

  func assertReadable(_ foreground: NSColor?, on background: NSColor, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
    guard let foreground, let fore = rgb(foreground), let back = rgb(background) else {
      return XCTFail("\(message): no color", file: file, line: line)
    }

    let contrast = fore.contrast(with: back)
    XCTAssertGreaterThanOrEqual(contrast, FolderPalette.minimumTextContrast, "\(message): \(String(format: "%.2f", contrast))", file: file, line: line)
  }

  func assertSame(_ color: NSColor, _ expected: NSColor, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(rgb(color)?.description, rgb(expected)?.description, message, file: file, line: line)
  }
}
