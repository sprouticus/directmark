//
//  FolderShortcutTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import MarkEditCore
import XCTest
@testable import MarkEdit

/**
 The shortcuts moved for folder windows: Print to ⌥⌘P and Strikethrough to ⇧⌘X, freeing ⌘P for Quick Open
 and ⌃⌘S for Toggle Sidebar. They apply in every window.
 */
@MainActor
final class FolderShortcutTests: XCTestCase {
  private struct Shortcut: Hashable {
    let key: String
    let modifiers: NSEvent.ModifierFlags.RawValue

    init(_ key: String, _ modifiers: NSEvent.ModifierFlags) {
      self.key = key
      self.modifiers = modifiers.intersection([.command, .shift, .option, .control]).rawValue
    }

    /// The same key press however the menu item spells it: "P" with ⌘ is "p" with ⇧⌘.
    init(of item: NSMenuItem) {
      let key = item.keyEquivalent
      var modifiers = item.keyEquivalentModifierMask
      if key != key.lowercased() {
        modifiers.insert(.shift)
      }

      self.init(key.lowercased(), modifiers)
    }
  }

  private var window: NSWindow?

  override func setUp() async throws {
    try await super.setUp()
    // Tests skip part of launch, so add the folder menu items here; adding them twice changes nothing
    NSApp.appDelegate?.installFolderMenuItems()
  }

  override func tearDown() async throws {
    window?.close()
    window = nil
    try await super.tearDown()
  }

  func testPrintAndStrikethroughMoved() throws {
    let items = try menuItems()
    let print = try XCTUnwrap(items.first { $0.action == #selector(NSDocument.printDocument(_:)) })
    let pageSetup = try XCTUnwrap(items.first { $0.action == #selector(NSDocument.runPageLayout(_:)) })
    let strikethrough = try XCTUnwrap(items.first { $0.action == #selector(EditorViewController.toggleStrikethrough(_:)) })

    XCTAssertEqual(Shortcut(of: print), Shortcut("p", [.option, .command]))
    XCTAssertEqual(Shortcut(of: pageSetup), Shortcut("p", [.shift, .command]), "Page Setup stays ⇧⌘P")
    XCTAssertEqual(Shortcut(of: strikethrough), Shortcut("x", [.shift, .command]))
  }

  func testNoMenuItemUsesTheFreedOrMovedShortcutsTwice() throws {
    let items = try menuItems().filter { !$0.keyEquivalent.isEmpty }
    let counts = items.reduce(into: [Shortcut: Int]()) { $0[Shortcut(of: $1), default: 0] += 1 }

    XCTAssertEqual(counts[Shortcut("p", [.command])], 1, "Only Quick Open uses ⌘P")
    XCTAssertEqual(counts[Shortcut("s", [.control, .command])], 1, "Only Show Sidebar uses ⌃⌘S")
    XCTAssertEqual(counts[Shortcut("j", [.option, .command])], 1, "Only Filter Files uses ⌥⌘J")
    XCTAssertEqual(counts[Shortcut("p", [.option, .command])], 1, "Only Print uses ⌥⌘P")
    XCTAssertEqual(counts[Shortcut("x", [.shift, .command])], 1, "Only Strikethrough uses ⇧⌘X")
  }

  func testSidebarAndFilterItemsAreInTheViewMenu() throws {
    let viewMenu = try XCTUnwrap(AppDelegate.viewMenu)
    let sidebar = try XCTUnwrap(viewMenu.items.first { $0.action == #selector(NSSplitViewController.toggleSidebar(_:)) })
    let filter = try XCTUnwrap(viewMenu.items.first { $0.action == #selector(FolderWindowController.focusSidebarFilter(_:)) })

    XCTAssertEqual(Shortcut(of: sidebar), Shortcut("s", [.control, .command]))
    XCTAssertEqual(Shortcut(of: filter), Shortcut("j", [.option, .command]))
  }

  func testStrikethroughTooltipMatchesTheMenu() {
    XCTAssertEqual(NSToolbarItem(itemIdentifier: .toggleStrikethrough).shortcutHint, "⇧ ⌘ X")
  }

  func testEditorLeavesTheShortcutsToTheMenu() async throws {
    // A heading under the cursor gives Fold something to fold, for the check at the end
    let editor = try await makeEditor(text: "# Title\n\nword", selection: .init(anchor: 0, head: 0))

    // With the cursor in the editor, the page must not use these, so WebKit hands them on to the menu
    for (key, modifiers) in [("p", ""), ("x", "shiftKey: true"), ("s", "ctrlKey: true"), ("p", "altKey: true"), ("j", "altKey: true")] {
      let taken = try await editorTakesKey(key, modifiers: modifiers, in: editor)
      XCTAssertFalse(taken, "The editor must not use ⌘\(key) with \(modifiers)")
    }

    // The check works: the editor does take ⌥⌘[ (Fold) on a heading
    let foldTaken = try await editorTakesKey("[", modifiers: "altKey: true", in: editor)
    XCTAssertTrue(foldTaken)
  }

  func testStrikethroughMenuItemStillFormats() async throws {
    let editor = try await makeEditor(text: "word", selection: .init(anchor: 0, head: 4))
    let item = try XCTUnwrap(try menuItems().first { $0.action == #selector(EditorViewController.toggleStrikethrough(_:)) })
    let action = try XCTUnwrap(item.action)

    XCTAssertTrue(NSApp.sendAction(action, to: editor, from: item))
    let deadline = ContinuousClock.now + .seconds(3)
    var text = try await editorText(editor)
    while text != "~~word~~", ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
      text = try await editorText(editor)
    }

    XCTAssertEqual(text, "~~word~~")
  }
}

// MARK: - Private

private extension FolderShortcutTests {
  func menuItems() throws -> [NSMenuItem] {
    AppDelegate.allItems(in: try XCTUnwrap(NSApp.mainMenu))
  }

  func makeEditor(text: String, selection: SelectionRange? = nil) async throws -> EditorViewController {
    let editor = EditorViewController()
    let window = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 640, height: 480),
      styleMask: [.titled],
      backing: .buffered,
      defer: false
    )

    window.isReleasedWhenClosed = false
    window.contentView = editor.view
    window.orderFront(nil)
    self.window = window

    let deadline = ContinuousClock.now + .seconds(10)
    while !editor.hasFinishedLoading, ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(10))
    }

    XCTAssertTrue(editor.hasFinishedLoading)
    _ = try await editor.bridge.core.resetEditor(text: text, selectionRange: selection, documentChanged: true)
    window.makeFirstResponder(editor.webView)
    return editor
  }

  func editorText(_ editor: EditorViewController) async throws -> String {
    let value = try await editor.webView.evaluateJavaScript("window.editor.state.doc.toString()")
    return try XCTUnwrap(value as? String)
  }

  /// Sends a ⌘ key press into the editor page and reports whether the editor used it.
  /// `modifiers` adds to ⌘, as JavaScript keyboard event options such as `shiftKey: true`.
  func editorTakesKey(_ key: String, modifiers: String, in editor: EditorViewController) async throws -> Bool {
    let shownKey = modifiers.contains("shiftKey") ? key.uppercased() : key
    let code = key == "[" ? "BracketLeft" : "Key\(key.uppercased())"
    let keyCode = key == "[" ? 219 : Int(Character(key.uppercased()).asciiValue ?? 0)
    let extra = modifiers.isEmpty ? "" : "\(modifiers), "

    let script = """
      (() => {
        const event = new KeyboardEvent('keydown', {
          key: '\(shownKey)', code: '\(code)', keyCode: \(keyCode), which: \(keyCode),
          metaKey: true, \(extra)bubbles: true, cancelable: true,
        });
        window.editor.contentDOM.dispatchEvent(event);
        return event.defaultPrevented;
      })()
      """

    let taken = try await editor.webView.evaluateJavaScript(script)
    return try XCTUnwrap(taken as? Bool)
  }
}
