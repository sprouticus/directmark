//
//  FolderEditorHost.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import AppKit
import MarkEditKit

@MainActor
protocol FolderEditorHostDelegate: AnyObject {
  /// A switch is starting. The editor on screen must stop taking clicks, and keystrokes too with `takeFocus`.
  func folderEditorHost(_ host: FolderEditorHost, willSwitchTakingFocus takeFocus: Bool)

  /// The file on screen changed, or nil for none.
  func folderEditorHost(_ host: FolderEditorHost, didShow entry: FolderEditorHost.Entry?)

  /// No more switches are waiting. With `focusEditor`, the cursor goes into the editor.
  func folderEditorHost(_ host: FolderEditorHost, didFinishSwitchingFocusingEditor focusEditor: Bool)

  /// A switch didn't happen: the file is open in another window, or it failed to save or open.
  func folderEditorHost(_ host: FolderEditorHost, didNotSwitchTo url: URL, error: Error?)
}

/**
 Opens the files of one folder window, each with its own editor, and swaps which one is on screen.

 Each file stays an ordinary `EditorDocument`, so MarkEdit's saving, autosave, versions and revert keep working.
 An editor is never shared by two open files: a document asks its editor for the text when it saves,
 so a shared editor could hand one file's text to another file's save.

 Switches run one at a time. A request made during a switch replaces any request still waiting,
 so the newest click wins. The file being left is saved first; if that fails, the window stays on it.
 The most recently used files keep their editors (undo, cursor, scroll); older ones are saved and closed,
 and their editor is reused for the next file.
 */
@MainActor
final class FolderEditorHost {
  final class Entry {
    /// Where the file is now. Follows renames and moves.
    fileprivate(set) var url: URL
    let document: EditorDocument
    let editor: EditorViewController

    init(url: URL, document: EditorDocument, editor: EditorViewController) {
      self.url = url
      self.document = document
      self.editor = editor
    }
  }

  struct Request: Equatable {
    let url: URL
    let move: FolderHistory.Move
    let focusEditor: Bool
  }

  /// Saves one document, throwing if the save failed. Replaceable in tests.
  typealias Saver = @MainActor (EditorDocument) async throws -> Void

  weak var delegate: FolderEditorHostDelegate?

  /// The window controller that moves to whichever document is on screen.
  weak var windowController: NSWindowController?

  /// The folder the window shows. Files moved out of it are closed once they're off screen.
  var rootURL: URL?

  var saver: Saver = FolderEditorHost.save

  private(set) var history = FolderHistory()
  private(set) var cache = FolderEditorCache()
  private(set) var current: Entry?
  private(set) var isSwitching = false
  private(set) var isClosed = false

  private var entries: [URL: Entry] = [:]
  private var spareEditor: EditorViewController?
  private var pending: Request?
  private var inFlight: Request?
  private var focusRequested = false
  private var hasBlockedInput = false
  private var needsReconcile = false
  private var idleContinuations: [CheckedContinuation<Void, Never>] = []

  var openFiles: [URL] {
    cache.files
  }

  var editors: [EditorViewController] {
    entries.values.map(\.editor) + [spareEditor].compactMap { $0 }
  }

  func holds(_ document: NSDocument) -> Bool {
    entries.values.contains { $0.document === document }
  }

  func entry(for document: NSDocument) -> Entry? {
    entries.values.first { $0.document === document }
  }

  func entry(for url: URL) -> Entry? {
    entries[FolderPaths.normalized(url)]
  }

  /// Asks to show `request.url`. Returns at once; the switch runs in the background.
  func open(_ request: Request) {
    guard !isClosed else {
      return
    }

    let url = FolderPaths.normalized(request.url)
    let request = Request(url: url, move: request.move, focusEditor: request.focusEditor)

    if isSwitching {
      // The newest request wins; asking again for the file being opened cancels anything newer
      pending = url == inFlight?.url ? nil : request
      if request.focusEditor {
        focusRequested = true
      }

      // The editor stops taking input for the switch, unless it already has for an earlier request
      if request.focusEditor || !hasBlockedInput {
        hasBlockedInput = true
        delegate?.folderEditorHost(self, willSwitchTakingFocus: request.focusEditor)
      }

      return
    }

    if url == current?.url {
      if request.focusEditor {
        delegate?.folderEditorHost(self, didFinishSwitchingFocusingEditor: true)
      }

      return
    }

    isSwitching = true
    pending = request
    focusRequested = request.focusEditor
    hasBlockedInput = true
    delegate?.folderEditorHost(self, willSwitchTakingFocus: request.focusEditor)

    Task {
      await drain()
    }
  }

  /// Puts back a saved history, such as after relaunching. Its current file must be the one on screen.
  func restoreHistory(_ restored: FolderHistory) {
    guard restored.current == current?.url else {
      history = FolderHistory(backList: restored.backList, current: current?.url, forwardList: restored.forwardList)
      return
    }

    history = restored
  }

  /// Opens the previous file in the history, if any.
  func goBack() {
    if let url = history.backTarget(exists: FolderPaths.fileExists) {
      open(Request(url: url, move: .back, focusEditor: false))
    }
  }

  /// Opens the next file in the history, if any.
  func goForward() {
    if let url = history.forwardTarget(exists: FolderPaths.fileExists) {
      open(Request(url: url, move: .forward, focusEditor: false))
    }
  }

  /**
   Catches up with files that were renamed, moved or deleted on disk, by this app or another.

   A file renamed or moved within the folder keeps its editor, undo and place in the history.
   One moved out of the folder or deleted is closed if it's off screen; the file on screen stays
   until the window switches away from it, so nothing disappears while it's being edited.
   Runs between switches, never during one.
   */
  func reconcile() async {
    guard !isClosed else {
      return
    }

    needsReconcile = true
    if isSwitching {
      await waitUntilIdle()
      return
    }

    isSwitching = true
    await drain()
  }

  /**
   Follows a rename or move made in this window: each held file at or inside `oldURL` learns its new location
   at once, keeping its editor and undo, rather than waiting for the system to tell it.
   */
  func noteMove(from oldURL: URL, to newURL: URL) async {
    for entry in entries.values {
      if let moved = FolderPaths.replacingPrefix(of: entry.url, from: oldURL, to: newURL) {
        entry.document.fileURL = moved
      }
    }

    await reconcile()
  }

  /**
   Saves and closes every held file at or inside `url`, such as before it goes to the Trash.
   The file on screen closes too, leaving the empty state. Returns false, closing nothing, if a file couldn't be saved.
   */
  func closeFiles(within url: URL) async -> Bool {
    guard !isClosed else {
      return true
    }

    // Take a turn between switches, so none starts while files are closing
    while isSwitching {
      await waitUntilIdle()
    }

    isSwitching = true
    let closed = await saveAndCloseFiles(within: url)

    // Then any switch asked for meanwhile
    await drain()
    return closed
  }

  /// True when the file is in the window's folder and still on disk.
  func isInFolder(_ url: URL) -> Bool {
    guard let rootURL else {
      return true
    }

    return FolderPaths.isWithin(url, folder: rootURL) && FolderPaths.fileExists(url)
  }

  /// Waits until no switch is running.
  func waitUntilIdle() async {
    guard isSwitching else {
      return
    }

    await withCheckedContinuation {
      idleContinuations.append($0)
    }
  }

  /**
   Saves and closes every file, for closing the window. Returns false, leaving everything open,
   if a file couldn't be saved.
   */
  func closeAll() async -> Bool {
    guard !isClosed else {
      return true
    }

    pending = nil
    await waitUntilIdle()

    // Save everything before closing anything, so a failure leaves the window as it was
    let ordered = [current].compactMap { $0 } + entries.values.filter { $0 !== current }
    for entry in ordered {
      do {
        try await saver(entry.document)
      } catch {
        delegate?.folderEditorHost(self, didNotSwitchTo: entry.url, error: error)
        return false
      }
    }

    isClosed = true
    if let current, let windowController {
      current.document.removeWindowController(windowController)
    }

    current = nil
    delegate?.folderEditorHost(self, didShow: nil)

    for entry in ordered {
      close(entry, keepingEditor: false)
    }

    spareEditor = nil
    return true
  }
}

// MARK: - Saving

extension FolderEditorHost {
  /// Copies the text out of the document's editor and saves it if anything changed.
  static func save(_ document: EditorDocument) async throws {
    guard document.fileURL != nil else {
      return
    }

    let savedText = document.stringValue
    await withCheckedContinuation { continuation in
      document.updateContent {
        continuation.resume()
      }
    }

    let textChanged = document.stringValue != savedText
    guard textChanged || document.isDocumentEdited || document.hasUnautosavedChanges else {
      return
    }

    let observer = FolderSaveObserver()
    let saved = await withCheckedContinuation { continuation in
      observer.continuation = continuation
      document.save(
        withDelegate: observer,
        didSave: #selector(FolderSaveObserver.document(_:didSave:contextInfo:)),
        contextInfo: nil
      )
    }

    guard saved else {
      // AppKit has already shown the error
      throw CocoaError(.userCancelled)
    }

    document.markContentClean()
  }
}

// MARK: - Private

private extension FolderEditorHost {
  func drain() async {
    while needsReconcile || pending != nil {
      if needsReconcile {
        needsReconcile = false
        await followMovedFiles()
      }

      guard let request = pending else {
        continue
      }

      pending = nil
      inFlight = request
      await perform(request)
      inFlight = nil

      if pending == nil {
        let focusEditor = focusRequested
        focusRequested = false
        hasBlockedInput = false
        delegate?.folderEditorHost(self, didFinishSwitchingFocusingEditor: focusEditor)
      }

      // Still one at a time: requests made meanwhile wait in `pending`
      await closeExtraFiles()
    }

    isSwitching = false
    idleContinuations.forEach { $0.resume() }
    idleContinuations.removeAll()
  }

  func perform(_ request: Request) async {
    let url = request.url
    guard url != current?.url, !isClosed else {
      return
    }

    // A file is edited in one place at a time: if another window has it, bring that window forward
    if entries[url] == nil, let document = FolderPaths.openDocument(for: url) {
      focusRequested = false
      document.showWindows()
      delegate?.folderEditorHost(self, didNotSwitchTo: url, error: nil)
      return
    }

    if let current {
      do {
        try await saver(current.document)
      } catch {
        // Stay on the file that didn't save, and drop anything newer
        pending = nil
        delegate?.folderEditorHost(self, didNotSwitchTo: url, error: error)
        return
      }
    }

    let entry: Entry
    do {
      if let existing = entries[url] {
        entry = existing
      } else {
        entry = try await openEntry(for: url)
      }
    } catch {
      delegate?.folderEditorHost(self, didNotSwitchTo: url, error: error)
      return
    }

    if let windowController {
      current?.document.removeWindowController(windowController)
      entry.document.addWindowController(windowController)
    }

    current = entry
    cache.use(url)
    history.record(url, move: request.move)
    delegate?.folderEditorHost(self, didShow: entry)
  }

  func openEntry(for url: URL) async throws -> Entry {
    if spareEditor == nil {
      await EditorPreloader.shared.prepareViewController()
    }

    let (document, alreadyOpen) = try await NSDocumentController.shared.openDocument(withContentsOf: url, display: false)
    guard let document = document as? EditorDocument else {
      throw CocoaError(.fileReadCorruptFile)
    }

    // Opened elsewhere while this switch was waiting
    if alreadyOpen && !holds(document) {
      document.showWindows()
      throw CocoaError(.userCancelled)
    }

    // The file's text is decoded in the background; wait for it before giving the document an editor
    let deadline = ContinuousClock.now + .seconds(5)
    while !document.isContentReady, ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }

    let editor = spareEditor ?? EditorPreloader.shared.takeViewController()
    spareEditor = nil

    document.setFolderHostViewController(editor)
    editor.representedObject = document

    let entry = Entry(url: url, document: document, editor: editor)
    entries[url] = entry

    await editor.waitUntilLoaded()
    await editor.waitUntilEditorReset()
    return entry
  }

  func saveAndCloseFiles(within url: URL) async -> Bool {
    let targets = entries.values.filter { FolderPaths.isWithin($0.url, folder: url) }
    for entry in targets {
      do {
        try await saver(entry.document)
      } catch {
        delegate?.folderEditorHost(self, didNotSwitchTo: entry.url, error: error)
        return false
      }
    }

    for entry in targets {
      if entry === current {
        if let windowController {
          entry.document.removeWindowController(windowController)
        }

        current = nil
        delegate?.folderEditorHost(self, didShow: nil)
      }

      history.remove(entry.url)
      close(entry, keepingEditor: true)
    }

    return true
  }

  /// Re-files each held file under its current location, then closes those that left the folder while off screen.
  func followMovedFiles() async {
    var currentMoved = false
    for entry in Array(entries.values) {
      guard let fileURL = entry.document.fileURL.map(FolderPaths.normalized), fileURL != entry.url else {
        continue
      }

      let oldURL = entry.url
      entries[oldURL] = nil
      entry.url = fileURL
      entries[fileURL] = entry
      cache.replace(oldURL, with: fileURL)

      if rootURL.map({ FolderPaths.isWithin(fileURL, folder: $0) }) ?? true {
        history.replace(oldURL, with: fileURL)
      } else {
        history.remove(oldURL)
      }

      currentMoved = currentMoved || entry === current
    }

    if currentMoved {
      delegate?.folderEditorHost(self, didShow: current)
    }

    await closeFilesOutsideFolder()
  }

  /// Saves and closes files that are off screen and no longer in the folder. A deleted file with unsaved edits stays.
  func closeFilesOutsideFolder() async {
    for entry in Array(entries.values) where entry !== current && !isInFolder(entry.url) {
      let deleted = !FolderPaths.fileExists(entry.url)
      if deleted && entry.document.isDocumentEdited {
        continue
      }

      if !deleted {
        guard (try? await saver(entry.document)) != nil else {
          continue
        }
      }

      // The window may have switched to it while saving
      if entry !== current, entries[entry.url] === entry {
        history.remove(entry.url)
        close(entry, keepingEditor: true)
      }
    }
  }

  func closeExtraFiles() async {
    // A file that left the folder closes as soon as it's off screen
    await closeFilesOutsideFolder()

    let keep = Set([current?.url].compactMap { $0 })
    for url in cache.filesToClose(keeping: keep) {
      guard let entry = entries[url] else {
        cache.remove(url)
        continue
      }

      // A file that won't save stays open, so nothing is lost
      guard (try? await saver(entry.document)) != nil, entry !== current else {
        continue
      }

      close(entry, keepingEditor: true)
    }
  }

  func close(_ entry: Entry, keepingEditor: Bool) {
    // Closed while still listed, so the document knows a folder window holds it
    entry.document.close()
    entries[entry.url] = nil
    cache.remove(entry.url)

    entry.document.setFolderHostViewController(nil)
    entry.editor.representedObject = nil

    if keepingEditor && spareEditor == nil {
      spareEditor = entry.editor
    }
  }
}

/// Receives NSDocument's save callback, which only comes as an Objective-C selector.
private final class FolderSaveObserver: NSObject {
  var continuation: CheckedContinuation<Bool, Never>?

  @objc func document(_ document: NSDocument, didSave: Bool, contextInfo: UnsafeMutableRawPointer?) {
    continuation?.resume(returning: didSave)
    continuation = nil
  }
}

/// Comparing file URLs from the sidebar with those AppKit keeps, which can differ in symlinks such as /private.
enum FolderPaths {
  static func normalized(_ url: URL) -> URL {
    url.standardizedFileURL.resolvingSymlinksInPath()
  }

  /// The path without a trailing slash, for comparing a folder's URL with its files'.
  static func comparablePath(_ url: URL) -> String {
    let path = normalized(url).path(percentEncoded: false)
    return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
  }

  /// True when `url` is in a Trash: the home folder's (`.Trash`), another disk's (`.Trashes`),
  /// or the one the system names for that disk.
  static func isInTrash(_ url: URL) -> Bool {
    let components = normalized(url).pathComponents
    if components.contains(".Trash") || components.contains(".Trashes") {
      return true
    }

    guard let trash = try? FileManager.default.url(for: .trashDirectory, in: .userDomainMask, appropriateFor: url, create: false) else {
      return false
    }

    return isWithin(url, folder: trash)
  }

  /// True when `url` is `folder` or inside it.
  static func isWithin(_ url: URL, folder: URL) -> Bool {
    let path = comparablePath(url)
    let folderPath = comparablePath(folder)
    return path == folderPath || path.hasPrefix(folderPath == "/" ? "/" : folderPath + "/")
  }

  /// `url` with the `from` prefix replaced by `to`, if it's inside `from`, such as after renaming a folder.
  static func replacingPrefix(of url: URL, from: URL, to: URL) -> URL? {
    guard isWithin(url, folder: from) else {
      return nil
    }

    let rest = comparablePath(url).dropFirst(comparablePath(from).count)
    return URL(filePath: comparablePath(to) + rest, directoryHint: url.hasDirectoryPath ? .isDirectory : .notDirectory)
  }

  static func fileExists(_ url: URL) -> Bool {
    FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
  }

  static func openDocument(for url: URL) -> NSDocument? {
    let target = normalized(url)
    return NSDocumentController.shared.documents.first {
      $0.fileURL.map(normalized) == target
    }
  }
}
