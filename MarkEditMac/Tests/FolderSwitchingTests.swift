//
//  FolderSwitchingTests.swift
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import AppKit
import Carbon.HIToolbox
import XCTest
@testable import MarkEdit

/**
 Switching files inside a folder window, with real editors: no text may be lost, undo stays with each file,
 and keys typed during a switch go to the new file.
 */
@MainActor
final class FolderSwitchingTests: XCTestCase {
  private var root: URL?
  private var controller: FolderWindowController?

  override func setUp() async throws {
    try await super.setUp()

    let folder = FileManager.default.temporaryDirectory
      .appending(path: "FolderSwitchingTests-\(UUID().uuidString)")
      .resolvingSymlinksInPath()

    try FileManager.default.createDirectory(at: folder.appending(path: "sub"), withIntermediateDirectories: true)
    for index in 0..<6 {
      let path = index < 4 ? "file\(index).md" : "sub/file\(index).md"
      try Data("# File \(index)\n".utf8).write(to: folder.appending(path: path))
    }

    root = folder
    let controller = FolderWindowController.open(folder: folder)
    self.controller = controller
    await controller.session.reload()

    controller.window?.makeKeyAndOrderFront(nil)
  }

  override func tearDown() async throws {
    if let controller {
      controller.host.saver = FolderEditorHost.save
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

  func testFiftyRapidSwitchesWhileTypingLoseNoText() async throws {
    let controller = try XCTUnwrap(controller)
    let files = try allFiles()
    var generator = SeededGenerator(seed: 42)
    var typed: [URL: [String]] = [:]

    for round in 0..<50 {
      let target = files[Int(generator.next() % UInt64(files.count))]
      controller.openFile(target, focusEditor: round.isMultiple(of: 2))

      // Wait for only some switches, so others pile up and the newest wins
      if round.isMultiple(of: 3) {
        await controller.host.waitUntilIdle()
      }

      // Type into whichever editor is on screen right now, which may be the file being left
      guard let editor = controller.currentEditor, let fileURL = editor.document?.fileURL else {
        continue
      }

      let marker = "<m\(round)>"
      try await type(marker, into: editor)
      typed[FolderPaths.normalized(fileURL), default: []].append(marker)
      XCTAssertLessThanOrEqual(controller.host.openFiles.count, FolderEditorCache.defaultCapacity + 1)
    }

    await controller.host.waitUntilIdle()
    XCTAssertLessThanOrEqual(controller.host.openFiles.count, FolderEditorCache.defaultCapacity)
    XCTAssertGreaterThan(typed.values.joined().count, 40, "Most rounds should have typed a marker")

    let closed = await controller.host.closeAll()
    XCTAssertTrue(closed)

    for file in files {
      let text = try String(contentsOf: file, encoding: .utf8)
      let expected = typed[FolderPaths.normalized(file)] ?? []
      for marker in expected {
        XCTAssertEqual(text.components(separatedBy: marker).count - 1, 1, "\(marker) should be in \(file.lastPathComponent) once")
      }

      // No marker typed into another file ended up here
      let others = typed.filter { $0.key != FolderPaths.normalized(file) }.values.joined()
      for marker in others {
        XCTAssertFalse(text.contains(marker), "\(marker) leaked into \(file.lastPathComponent)")
      }
    }
  }

  func testUndoStaysWithEachFile() async throws {
    let controller = try XCTUnwrap(controller)
    let files = try allFiles()
    let fileA = files[0]
    let fileB = files[1]

    try await switchTo(fileA)
    let editorA = try XCTUnwrap(controller.currentEditor)
    try await type(" alpha", into: editorA)

    try await switchTo(fileB)
    let editorB = try XCTUnwrap(controller.currentEditor)
    XCTAssertNotIdentical(editorA, editorB, "Each file has its own editor")
    try await type(" beta", into: editorB)

    try await switchTo(fileA)
    XCTAssertIdentical(controller.currentEditor, editorA, "Returning to a recent file reuses its editor")

    try await undo(in: editorA)
    let textA = try await text(of: editorA)
    XCTAssertFalse(textA.contains("alpha"), "Undo in A removes A's edit")

    let textB = try await text(of: editorB)
    XCTAssertTrue(textB.contains("beta"), "Undo in A leaves B alone")
    XCTAssertTrue(try String(contentsOf: fileB, encoding: .utf8).contains("beta"), "B was saved when it was left")
  }

  func testOldestFileClosesPastFiveAndKeepsNoUndo() async throws {
    let controller = try XCTUnwrap(controller)
    let files = try allFiles()

    try await switchTo(files[0])
    let firstEditor = try XCTUnwrap(controller.currentEditor)
    try await type(" first", into: firstEditor)

    for file in files.dropFirst() {
      try await switchTo(file)
    }

    XCTAssertEqual(controller.host.openFiles.count, 5)
    XCTAssertNil(controller.host.entry(for: files[0]), "The least recently used file was closed")
    XCTAssertNil(FolderPaths.openDocument(for: files[0]))
    XCTAssertTrue(try String(contentsOf: files[0], encoding: .utf8).contains("first"), "It was saved before closing")

    try await switchTo(files[0])
    let reopened = try XCTUnwrap(controller.currentEditor)
    let canUndo = try await reopened.bridge.history.canUndo()
    XCTAssertFalse(canUndo, "A reopened file starts with no undo")
  }

  func testFailedSaveStaysOnTheFile() async throws {
    let controller = try XCTUnwrap(controller)
    let files = try allFiles()
    try await switchTo(files[0])
    try await type(" unsaved", into: try XCTUnwrap(controller.currentEditor))

    controller.host.saver = { _ in
      throw CocoaError(.fileWriteNoPermission)
    }

    // A click on another file, typing straight away, then a click on a third file
    let window = try XCTUnwrap(controller.window)
    controller.openFile(files[1], focusEditor: true)
    for character in "qrs" {
      window.sendEvent(try keyEvent(String(character), window: window))
    }

    controller.openFile(files[2], focusEditor: true)
    XCTAssertEqual(controller.contentHeldKeyCount, 3, "Keys typed during the switch are held")
    await controller.host.waitUntilIdle()

    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(files[0]))
    XCTAssertEqual(controller.session.selection, controller.session.currentFile)

    // The switch didn't happen, so the held keys go into the file still showing
    let editor = try XCTUnwrap(controller.currentEditor)
    XCTAssertTrue(editor.webView.isFirstResponder, "The cursor is back in the file still showing")
    let editorText = try await waitForText(containing: "qrs", in: editor)
    XCTAssertTrue(editorText.contains("unsaved"))
    XCTAssertTrue(editorText.hasSuffix(" unsavedqrs"), "Held keys land in the file still showing, after its text")
    XCTAssertNil(FolderPaths.openDocument(for: files[1]), "The file clicked was never opened")
    XCTAssertNil(FolderPaths.openDocument(for: files[2]))

    if let window = controller.window, let sheet = window.attachedSheet {
      window.endSheet(sheet)
    }

    controller.host.saver = FolderEditorHost.save
    try await switchTo(files[1])
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(files[1]))
    XCTAssertTrue(try String(contentsOf: files[0], encoding: .utf8).contains("unsavedqrs"))
    XCTAssertFalse(try String(contentsOf: files[1], encoding: .utf8).contains("qrs"))
  }

  func testTypingRightAfterAClickLandsOnlyInTheNewFile() async throws {
    let controller = try XCTUnwrap(controller)
    let window = try XCTUnwrap(controller.window)
    let files = try allFiles()

    try await switchTo(files[0], focusEditor: true)
    let editorA = try XCTUnwrap(controller.currentEditor)
    let textBefore = try await text(of: editorA)

    // A click on another file, then typing straight away, before the switch has finished
    controller.openFile(files[1], focusEditor: true)
    let responder = try XCTUnwrap(window.firstResponder as? NSView)
    XCTAssertFalse(responder.isDescendant(of: editorA.view), "The file being left stops taking keystrokes")

    for character in "xyz" {
      window.sendEvent(try keyEvent(String(character), window: window))
    }

    XCTAssertEqual(controller.contentHeldKeyCount, 3, "Keys typed during the switch are held")
    await controller.host.waitUntilIdle()
    let editorB = try XCTUnwrap(controller.currentEditor)
    XCTAssertNotIdentical(editorA, editorB)
    XCTAssertTrue(editorB.webView.isFirstResponder, "The cursor is in the new file")

    let textB = try await waitForText(containing: "xyz", in: editorB)
    XCTAssertTrue(textB.contains("xyz"), "Keys typed during the switch go to the new file")

    let textA = try await text(of: editorA)
    XCTAssertEqual(textA, textBefore, "Nothing typed during the switch lands in the file being left")
    XCTAssertFalse(try String(contentsOf: files[0], encoding: .utf8).contains("x"))
  }

  func testFileOpenInItsOwnWindowComesForwardInstead() async throws {
    let controller = try XCTUnwrap(controller)
    let files = try allFiles()
    try await switchTo(files[0])

    let (opened, _) = try await NSDocumentController.shared.openDocument(withContentsOf: files[2], display: false)
    let document = try XCTUnwrap(opened as? EditorDocument)
    document.makeWindowControllers()
    defer { document.close() }

    controller.openFile(files[2], focusEditor: true)
    await controller.host.waitUntilIdle()

    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(files[0]), "The folder window stays on its file")
    XCTAssertEqual(controller.session.selection, controller.session.currentFile, "The sidebar goes back to the open file")
    XCTAssertFalse(controller.host.holds(document))
    XCTAssertTrue(document.windowControllers.first is EditorWindowController, "The file stays in its own window")
  }

  func testWindowTitleShowsFileNameAndLocation() async throws {
    let controller = try XCTUnwrap(controller)
    let window = try XCTUnwrap(controller.window)
    let folderName = controller.session.folderName
    XCTAssertEqual(window.title, folderName)

    let files = try allFiles()
    let nested = try XCTUnwrap(files.first { $0.lastPathComponent == "file4.md" })
    try await switchTo(nested)
    XCTAssertEqual(window.title, "file4.md")
    XCTAssertEqual(window.subtitle, "\(folderName)/sub")
    XCTAssertTrue(controller.session.isExpanded(try XCTUnwrap(controller.session.ancestorFolders(of: nested).first)))

    try await switchTo(files[0])
    XCTAssertEqual(window.title, "file0.md")
    XCTAssertEqual(window.subtitle, folderName)
  }

  func testClosingTheWindowSavesAndClosesEveryFile() async throws {
    let controller = try XCTUnwrap(controller)
    let window = try XCTUnwrap(controller.window)
    let files = try allFiles()

    try await switchTo(files[0])
    try await type(" left", into: try XCTUnwrap(controller.currentEditor))
    try await switchTo(files[1])
    try await type(" showing", into: try XCTUnwrap(controller.currentEditor))

    // The close button, as a person would use it
    window.performClose(nil)
    let deadline = ContinuousClock.now + .seconds(5)
    while window.isVisible, ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
    }

    XCTAssertFalse(window.isVisible)
    XCTAssertTrue(controller.host.isClosed)
    XCTAssertFalse(FolderWindowController.openControllers.contains { $0 === controller })
    XCTAssertNil(FolderPaths.openDocument(for: files[0]))
    XCTAssertNil(FolderPaths.openDocument(for: files[1]))
    XCTAssertTrue(try String(contentsOf: files[0], encoding: .utf8).contains("left"))
    XCTAssertTrue(try String(contentsOf: files[1], encoding: .utf8).contains("showing"))
  }

  func testGlobalHotKeyCountsFolderWindows() throws {
    let window = try XCTUnwrap(controller?.window)
    XCTAssertTrue(window.isDocumentWindow)
  }
}

// MARK: - Back and Forward

extension FolderSwitchingTests {
  func testBackAndForwardShortcutsAreFreeWithTheCursorInTheEditor() async throws {
    let controller = try XCTUnwrap(controller)
    let files = try allFiles()
    try await switchTo(files[0], focusEditor: true)
    let editor = try XCTUnwrap(controller.currentEditor)

    // The editor leaves ⌃⌘[ and ⌃⌘] alone, so WebKit hands them on to the menu
    let backTaken = try await editorTakesKey(.leftBracket, modifiers: "ctrlKey: true", in: editor)
    let forwardTaken = try await editorTakesKey(.rightBracket, modifiers: "ctrlKey: true", in: editor)
    XCTAssertFalse(backTaken, "The editor must not use ⌃⌘[")
    XCTAssertFalse(forwardTaken, "The editor must not use ⌃⌘]")

    // The check works: the editor does take ⌥⌘[ (Fold), which is why Back doesn't use it
    let foldTaken = try await editorTakesKey(.leftBracket, modifiers: "altKey: true", in: editor)
    XCTAssertTrue(foldTaken, "⌥⌘[ is the editor's Fold")
  }

  func testBackAndForwardMenuItemsAreTheOnlyOnesWithTheirShortcuts() throws {
    let appDelegate = try XCTUnwrap(NSApp.appDelegate)
    appDelegate.installGoMenu()
    let mainMenu = try XCTUnwrap(NSApp.mainMenu)

    let back = allItems(in: mainMenu).filter { $0.keyEquivalent == "[" && $0.keyEquivalentModifierMask == [.control, .command] }
    let forward = allItems(in: mainMenu).filter { $0.keyEquivalent == "]" && $0.keyEquivalentModifierMask == [.control, .command] }
    XCTAssertEqual(back.map(\.action), [#selector(FolderWindowController.goBackInFolder(_:))])
    XCTAssertEqual(forward.map(\.action), [#selector(FolderWindowController.goForwardInFolder(_:))])
  }

  func testBackAndForwardFollowHistory() async throws {
    let controller = try XCTUnwrap(controller)
    let files = try allFiles()
    try await switchTo(files[0])
    try await switchTo(files[1])
    try await switchTo(files[2])

    controller.goBackInFolder(nil)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(files[1]))

    controller.goBackInFolder(nil)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(files[0]))
    XCTAssertEqual(controller.session.selection, controller.session.currentFile, "The sidebar follows Back")

    controller.goForwardInFolder(nil)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(files[1]))
  }
}

// MARK: - Private

private extension FolderSwitchingTests {
  func allFiles() throws -> [URL] {
    let root = try XCTUnwrap(root)
    return (0..<6).map { index in
      root.appending(path: index < 4 ? "file\(index).md" : "sub/file\(index).md")
    }
  }

  func switchTo(_ url: URL, focusEditor: Bool = false) async throws {
    let controller = try XCTUnwrap(controller)
    controller.openFile(url, focusEditor: focusEditor)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(url))
  }

  /// Types at the end of the file and leaves the cursor after the new text, like real typing.
  func type(_ text: String, into editor: EditorViewController) async throws {
    let literal = try XCTUnwrap(String(data: try JSONEncoder().encode(text), encoding: .utf8))
    _ = try await editor.webView.evaluateJavaScript("""
      (() => {
        const end = window.editor.state.doc.length;
        const text = \(literal);
        window.editor.dispatch({
          changes: { from: end, insert: text },
          selection: { anchor: end + text.length },
          userEvent: 'input.type',
        });
        return true;
      })()
      """)
  }

  func text(of editor: EditorViewController) async throws -> String {
    let value = try await editor.webView.evaluateJavaScript("window.editor.state.doc.toString()")
    return try XCTUnwrap(value as? String)
  }

  func undo(in editor: EditorViewController) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      editor.bridge.history.undo { result in
        continuation.resume(with: result.mapError { $0 as Error })
      }
    }
  }

  func waitForText(containing part: String, in editor: EditorViewController) async throws -> String {
    let deadline = ContinuousClock.now + .seconds(3)
    var value = try await text(of: editor)
    while !value.contains(part), ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
      value = try await text(of: editor)
    }

    return value
  }

  /// Sends a ⌘ key press into the editor page and reports whether the editor used it.
  enum BracketKey: String {
    case leftBracket = "key: '[', code: 'BracketLeft', keyCode: 219, which: 219"
    case rightBracket = "key: ']', code: 'BracketRight', keyCode: 221, which: 221"
  }

  /// `modifiers` adds to ⌘, as JavaScript keyboard event options such as `ctrlKey: true`.
  func editorTakesKey(_ key: BracketKey, modifiers: String, in editor: EditorViewController) async throws -> Bool {
    let script = """
      (() => {
        const event = new KeyboardEvent('keydown', {
          \(key.rawValue), metaKey: true, \(modifiers), bubbles: true, cancelable: true,
        });
        window.editor.contentDOM.dispatchEvent(event);
        return event.defaultPrevented;
      })()
      """

    let taken = try await editor.webView.evaluateJavaScript(script)
    return try XCTUnwrap(taken as? Bool)
  }

  func allItems(in menu: NSMenu) -> [NSMenuItem] {
    menu.items.flatMap { item in
      [item] + (item.submenu.map { allItems(in: $0) } ?? [])
    }
  }

  func keyEvent(_ characters: String, window: NSWindow) throws -> NSEvent {
    try XCTUnwrap(NSEvent.keyEvent(
      with: .keyDown,
      location: .zero,
      modifierFlags: [],
      timestamp: ProcessInfo.processInfo.systemUptime,
      windowNumber: window.windowNumber,
      context: nil,
      characters: characters,
      charactersIgnoringModifiers: characters,
      isARepeat: false,
      keyCode: UInt16(kVK_ANSI_X)
    ))
  }
}

/// A small repeatable random number generator, so a failing run can be replayed.
private struct SeededGenerator: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    state = seed
  }

  mutating func next() -> UInt64 {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return state >> 33
  }
}
