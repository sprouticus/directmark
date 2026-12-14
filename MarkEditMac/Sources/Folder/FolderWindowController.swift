//
//  FolderWindowController.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import AppKit
import MarkEditKit

/**
 A window for one folder: a sidebar listing its markdown files, and the editor for the file picked there.

 The window controller moves to whichever file's document is on screen, so the title, the "Edited" mark,
 Save and Revert all work on that file. `FolderEditorHost` does the switching.
 */
@MainActor
final class FolderWindowController: NSWindowController {
  let session: FolderSession
  let host = FolderEditorHost()

  /// Folder windows aren't owned by a document, so this list keeps them alive while open.
  private(set) static var openControllers: [FolderWindowController] = []

  private enum Layout {
    static let windowSize = CGSize(width: 1100, height: 720)
    static let minimumWindowSize = CGSize(width: 600, height: 400)
  }

  private(set) var contentController = FolderContentViewController()
  private var watcher: FolderWatcher?
  let quickOpenPanel = FolderQuickOpen()

  /// A file just made from the right-click menu, which opens once its name is set.
  var pendingNewFile: URL?

  /// Answers alerts in place of the user, for tests. Nil shows them.
  var alertResponder: ((NSAlert) -> NSApplication.ModalResponse)?
  private(set) lazy var sidebarController = FolderSidebarViewController(session: session)
  private var needsUpdateFocus = false

  /// A bookmark to the folder, saved with the window so it can be found again after relaunching.
  var folderBookmark: Data?
  /// The folder, while this window holds security-scoped access to it (folders outside the home folder).
  var securityScopedURL: URL?
  /// Where the open file was last seen scrolled to.
  var scrollAnchor: FolderScrollAnchor?
  var scrollTimer: Timer?
  /// The view mode to show files in: the Markdown View Modes button's segment, by icon name. See FolderViewMode.
  var savedViewMode: String?
  /// Reading the view mode of a file, while it runs. Putting a mode on the next file waits for it.
  var viewModeCapture: Task<Void, Never>?
  /// The editor the window last put its view mode on, whose mode it may read back.
  weak var viewModeEditor: EditorViewController?
  /// Reopening the window's file, folders, history and scroll position after a relaunch, while it runs.
  var restoreTask: Task<Void, Never>?
  /// The line and column each editor last reported, for the status bar.
  let lineColumns = NSMapTable<EditorViewController, FolderLineColumn>.weakToStrongObjects()
  /// Counting the open file's words, while it waits or runs.
  var wordCountTask: Task<Void, Never>?
  /// The editor the toolbar's MarkEdit and extension buttons act on.
  weak var toolbarEditor: EditorViewController?

  /// The chrome colors for the current theme.
  private(set) var palette = FolderPalette.current
  let splitView: FolderSplitView = {
    let splitView = FolderSplitView()
    splitView.isVertical = true
    splitView.dividerStyle = .thin
    return splitView
  }()

  /// Shows the Open dialog for choosing a folder, then opens it.
  static func chooseFolder() async {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.prompt = FolderStrings.openPanelPrompt

    guard await panel.begin() == .OK, let url = panel.url else {
      return
    }

    rememberAccess(to: url)
    open(folder: url)
  }

  /// A folder outside the home folder goes into MarkEdit's saved folder access, so it stays reachable after relaunching.
  static func rememberAccess(to url: URL) {
    guard FolderWindowState.isOutsideHomeFolder(url) else {
      return
    }

    do {
      try BookmarkStore.shared.add([url])
    } catch {
      Logger.log(.error, "Couldn't save access to \(url.lastPathComponent): \(error.localizedDescription)")
    }
  }

  /// Brings the folder's window forward if it's already open, otherwise opens a new one.
  @discardableResult
  static func open(folder url: URL) -> FolderWindowController {
    let folderURL = url.standardizedFileURL.resolvingSymlinksInPath()
    if let existing = (openControllers.first { $0.session.rootURL == folderURL }) {
      existing.showWindow(nil)
      return existing
    }

    let controller = make(folder: folderURL)
    controller.folderBookmark = FolderWindowState.makeBookmark(for: folderURL)
    controller.showWindow(nil)

    Task {
      await controller.session.reload()
    }

    return controller
  }

  /// A window for the folder, kept open and watching the folder, but not yet shown.
  static func make(folder url: URL) -> FolderWindowController {
    let controller = FolderWindowController(session: FolderSession(rootURL: url))
    openControllers.append(controller)
    controller.startWatching()
    controller.observeRestorableState()
    return controller
  }

  /// Opens `url` in a folder window if it's a folder (not a package such as a .textbundle). Returns whether it did.
  @discardableResult
  static func openIfFolder(_ url: URL) -> Bool {
    guard url.isFileURL,
          let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
          values.isDirectory == true, values.isPackage != true else {
      return false
    }

    rememberAccess(to: url)
    open(folder: url)
    return true
  }

  init(session: FolderSession) {
    self.session = session

    let window = FolderWindow(
      contentRect: CGRect(origin: .zero, size: Layout.windowSize),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered,
      defer: false
    )

    window.minSize = Layout.minimumWindowSize
    window.tabbingMode = .disallowed // Keep file windows from joining as tabs
    window.isReleasedWhenClosed = false
    window.toolbarStyle = .unified

    super.init(window: window)

    host.delegate = self
    host.windowController = self
    host.rootURL = session.rootURL

    window.delegate = self
    window.contentViewController = makeSplitViewController()
    window.setContentSize(Layout.windowSize)
    window.center()

    window.toolbar = FolderToolbar.make(delegate: self)

    configureRestoration()
    applyTheme(.current, force: true)

    updateStatusBar()
    updateTitle()
  }

  /// Paints the sidebar, title-bar strip, status bar and borders in `theme`'s colors.
  func applyTheme(_ theme: AppTheme, force: Bool = false) {
    let palette = FolderPalette(theme: theme)
    window?.appearance = theme.resolvedAppearance
    window?.backgroundColor = palette.chromeColor
    // Quick Open follows while it's open, as MarkEdit's Quick Search does; editors only reach it when a file is open
    quickOpenPanel.window?.appearance = theme.resolvedAppearance
    contentController.statusBar.update(themeName: theme.displayName, isDark: theme.isDark)

    guard force || palette != self.palette else {
      return
    }

    self.palette = palette
    sidebarController.palette = palette
    contentController.palette = palette
    splitView.dividerColorOverride = palette.borderColor
    splitView.needsDisplay = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override var document: AnyObject? {
    didSet {
      // Moving to a file's document makes AppKit treat the window as that document's; it stays a folder window
      configureRestoration()
    }
  }

  /// The editor on screen, if a file is open.
  var currentEditor: EditorViewController? {
    contentController.editor
  }

  /// Keystrokes held while a switch runs, for tests.
  var contentHeldKeyCount: Int {
    contentController.heldKeyCount
  }

  /// Opens a file from the folder in this window. With `focusEditor`, the cursor goes into the editor.
  func openFile(_ url: URL, focusEditor: Bool) {
    host.open(.init(url: url, move: .open, focusEditor: focusEditor))
  }

  override func windowTitle(forDocumentDisplayName displayName: String) -> String {
    host.current?.document.fileURL?.lastPathComponent ?? session.folderName
  }

  override func synchronizeWindowTitleWithDocumentName() {
    super.synchronizeWindowTitleWithDocumentName()
    updateTitle()

    // The file on screen was renamed, moved or deleted: catch up now rather than wait for the folder scan
    if let current = host.current, current.document.fileURL.map(FolderPaths.normalized) != current.url || !host.isInFolder(current.url) {
      Task {
        await refreshFromDisk()
      }
    }
  }

  /// Scans the folder again and follows held files that moved, such as after a change in Finder.
  func refreshFromDisk() async {
    await session.reload()
    await host.reconcile()
    updateTitle()
  }

  /// ⌘P: a panel for opening any file in the folder by typing part of its name.
  @objc func quickOpen(_ sender: Any?) {
    guard let window else {
      return
    }

    // Recently opened files first, newest first
    let recent = host.history.backList.reversed() + [host.current?.url].compactMap { $0 }
    quickOpenPanel.present(session: session, recent: Array(recent), over: window) { [weak self] url in
      self?.window?.makeKeyAndOrderFront(nil)
      self?.openFile(url, focusEditor: true)
    }
  }

  @objc func focusSidebarFilter(_ sender: Any?) {
    if let sidebarItem = splitViewController?.splitViewItems.first, sidebarItem.isCollapsed {
      sidebarItem.isCollapsed = false
    }

    sidebarController.focusFilter()
  }

  /// The sidebar's width, whether or not it's showing.
  var sidebarWidth: Double {
    get {
      sidebarController.view.frame.width
    }
    set {
      let width = FolderPreferences.clampedSidebarWidth(newValue)
      if let item = splitViewController?.splitViewItems.first, item.isCollapsed {
        sidebarController.view.frame.size.width = width
      } else {
        splitView.setPosition(width, ofDividerAt: 0)
      }
    }
  }

  var isSidebarCollapsed: Bool {
    get {
      splitViewController?.splitViewItems.first?.isCollapsed ?? false
    }
    set {
      splitViewController?.splitViewItems.first?.isCollapsed = newValue
    }
  }

  /// A width the user dragged becomes the default for new windows; window resizes don't change it.
  func sidebarDidResize(byUser: Bool) {
    guard byUser, !isSidebarCollapsed else {
      return
    }

    FolderPreferences.sidebarWidth = sidebarWidth
  }

  @objc func goBackInFolder(_ sender: Any?) {
    host.goBack()
  }

  @objc func goForwardInFolder(_ sender: Any?) {
    host.goForward()
  }
}

// MARK: - Finding Folder Windows

extension FolderWindowController {
  /// True when a folder window holds `document`, whether or not it's on screen.
  static func isHolding(_ document: NSDocument) -> Bool {
    openControllers.contains { $0.host.holds(document) }
  }

  /// Shows `document` in the folder window that holds it. Returns false if none does.
  static func show(_ document: NSDocument) -> Bool {
    guard let controller = (openControllers.first { $0.host.holds(document) }),
          let entry = controller.host.entry(for: document) else {
      return false
    }

    controller.showWindow(nil)
    if entry !== controller.host.current {
      controller.host.open(.init(url: entry.url, move: .open, focusEditor: true))
    }

    return true
  }

  /// Every editor folder windows hold, on screen or not, so theme and setting changes reach them.
  static var allEditors: [EditorViewController] {
    openControllers.flatMap(\.host.editors)
  }

  /// The title-bar strip color for an editor in `window`, or nil if it isn't a folder window.
  /// Editors paint the strip behind the toolbar; in a folder window it takes the folder palette's color.
  static func chromeColor(in window: NSWindow?, theme: AppTheme) -> NSColor? {
    guard window is FolderWindow, let controller = (openControllers.first { $0.window === window }) else {
      return nil
    }

    controller.applyTheme(theme)
    return controller.palette.chromeColor
  }

  /// Repaints every folder window after the theme or the light/dark appearance changes.
  static func themeDidChange(_ theme: AppTheme) {
    openControllers.forEach {
      $0.applyTheme(theme)
      $0.updateAppearanceItem()
    }
  }

  /// An editor registered or dropped extension buttons. Places them if it's the editor on screen in a folder window.
  static func editorDidUpdateToolbarItems(_ editor: EditorViewController) {
    guard let controller = (openControllers.first { $0.currentEditor === editor }) else {
      return
    }

    controller.updateExtensionToolbarItems()
    Task {
      // The extension registers its button as a file loads, which can be after the file is on screen
      await controller.applyViewMode()
    }
  }

  /// The editor on screen in `window`, if it's a folder window.
  static func currentEditor(in window: NSWindow?) -> EditorViewController? {
    guard let window = window as? FolderWindow else {
      return nil
    }

    return openControllers.first { $0.window === window }?.currentEditor
  }
}

// MARK: - FolderEditorHostDelegate

extension FolderWindowController: FolderEditorHostDelegate {
  func folderEditorHost(_ host: FolderEditorHost, willSwitchTakingFocus takeFocus: Bool) {
    Task {
      await captureScrollPosition()
    }

    captureViewMode(from: currentEditor)

    // Keys typed into the editor during a switch must not land in the file being left
    contentController.beginBlockingInput(takeFocus: takeFocus || contentController.editorHasFocus)
  }

  func folderEditorHost(_ host: FolderEditorHost, didShow entry: FolderEditorHost.Entry?) {
    contentController.show(entry?.editor)
    session.showCurrentFile(entry?.url)
    if entry?.editor !== toolbarEditor {
      rebindEditorToolbarItems()
    }

    updateStatusBar()

    Task {
      await applyViewMode()
    }

    updateTitle()
    noteRestorableStateChanged()
  }

  func folderEditorHost(_ host: FolderEditorHost, didFinishSwitchingFocusingEditor focusEditor: Bool) {
    if contentController.isBlockingInput {
      contentController.endBlockingInput(focusEditor: focusEditor)
    } else if focusEditor {
      contentController.focusEditor()
    }
  }

  func folderEditorHost(_ host: FolderEditorHost, didNotSwitchTo url: URL, error: Error?) {
    session.restoreSelection()

    guard let error, (error as? CocoaError)?.code != .userCancelled else {
      return
    }

    Logger.log(.error, "Folder window couldn't switch to \(url.lastPathComponent): \(error.localizedDescription)")
    if let window, window.attachedSheet == nil {
      window.presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil)
    }
  }
}

// MARK: - FolderSidebarDelegate

extension FolderWindowController: FolderSidebarDelegate {
  func sidebar(_ sidebar: FolderSidebarViewController, openFile url: URL, focusEditor: Bool) {
    openFile(url, focusEditor: focusEditor)
  }

  func sidebar(_ sidebar: FolderSidebarViewController, menuItemsFor url: URL?) -> [NSMenuItem] {
    sidebarMenuItems(for: url)
  }

  func sidebar(_ sidebar: FolderSidebarViewController, didRename url: URL, to name: String?) {
    sidebarDidRename(url, to: name)
  }
}

// MARK: - NSWindowDelegate

extension FolderWindowController: NSWindowDelegate {
  /// The sidebar's name field edits with a text view in the theme's colors; other fields use the window's own.
  func windowWillReturnFieldEditor(_ sender: NSWindow, to client: Any?) -> Any? {
    guard let field = client as? NSTextField, field === sidebarController.renameField else {
      return nil
    }

    return sidebarController.renameFieldEditor
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard !host.isClosed, !host.openFiles.isEmpty || host.isSwitching else {
      return true
    }

    // Save every file first; the window closes only if they all saved
    Task {
      if await host.closeAll() {
        sender.close()
      }
    }

    return false
  }

  func windowWillClose(_ notification: Notification) {
    wordCountTask?.cancel()
    window?.toolbar = nil // Leaves the toolbars other folder windows keep in step with
    watcher?.stop()
    watcher = nil
    stopScrollTracking()
    securityScopedURL?.stopAccessingSecurityScopedResource()
    securityScopedURL = nil
    Self.openControllers.removeAll { $0 === self }
  }

  func windowDidBecomeKey(_ notification: Notification) {
    splitView.hideEditorTitlebarBackground()
    startScrollTracking()
    let editor = currentEditor
    if needsUpdateFocus {
      editor?.refreshEditFocus()
      needsUpdateFocus = false
    }

    // The shared field editor tends to hold focus; let go of it in other windows' find panels
    for other in EditorPreloader.shared.viewControllers() where other !== editor {
      other.resignFindPanelFocus()
    }

    // The main menu is shared, so it needs the active editor's items
    editor?.resetUserDefinedMenuItems()
    NSApp.appDelegate?.reconfigureMainWindowMenu(window: window)
  }

  func windowDidResignKey(_ notification: Notification) {
    splitView.hideEditorTitlebarBackground() // AppKit restyles the title bar for inactive windows
    stopScrollTracking()
    captureViewMode(from: currentEditor)
    Task {
      await captureScrollPosition()
    }

    needsUpdateFocus = currentEditor?.webView.isFirstResponder == true
    currentEditor?.cancelCompletion()
    currentEditor?.bridge.core.handleFocusLost()
  }

  func windowDidResize(_ notification: Notification) {
    currentEditor?.cancelCompletion()
  }
}

// MARK: - NSMenuItemValidation

extension FolderWindowController: NSMenuItemValidation {
  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    switch menuItem.action {
    case #selector(goBackInFolder(_:)):
      return host.history.backTarget(exists: FolderPaths.fileExists) != nil
    case #selector(goForwardInFolder(_:)):
      return host.history.forwardTarget(exists: FolderPaths.fileExists) != nil
    case #selector(focusSidebarFilter(_:)):
      return true
    case #selector(quickOpen(_:)):
      return !session.allFiles.isEmpty
    default:
      return true
    }
  }
}

// MARK: - Private

private extension FolderWindowController {
  /// The file's name as the title and its place in the folder as the subtitle, or the folder name with no file open.
  func updateTitle() {
    guard let window else {
      return
    }

    if let fileURL = host.current?.document.fileURL {
      window.title = fileURL.lastPathComponent
      window.subtitle = subtitle(for: fileURL)
      window.representedURL = fileURL
    } else {
      window.title = session.folderName
      window.subtitle = ""
      window.representedURL = session.rootURL // Folder icon in the title bar; ⌘-click shows the path
    }
  }

  /// Where the file is: its place in the folder, or where it went if it left the folder.
  func subtitle(for fileURL: URL) -> String {
    guard FolderPaths.fileExists(fileURL) else {
      return FolderStrings.deletedSubtitle
    }

    guard FolderPaths.isWithin(fileURL, folder: session.rootURL) else {
      if fileURL.pathComponents.contains(".Trash") {
        return FolderStrings.movedToTrashSubtitle
      }

      let folder = fileURL.deletingLastPathComponent().path(percentEncoded: false)
      return FolderStrings.movedSubtitle(to: FileManager.default.displayName(atPath: folder))
    }

    return session.locationDescription(of: fileURL)
  }

  var splitViewController: NSSplitViewController? {
    contentViewController as? NSSplitViewController
  }

  /// Saves the window's state again whenever the sidebar's open folders change.
  func observeRestorableState() {
    withObservationTracking {
      _ = session.expandedFolders
    } onChange: { [weak self] in
      Task { @MainActor in
        self?.noteRestorableStateChanged()
        self?.observeRestorableState()
      }
    }
  }

  func startWatching() {
    watcher = FolderWatcher(url: session.rootURL) { [weak self] in
      guard let self else {
        return
      }

      Task {
        await self.refreshFromDisk()
      }
    }
  }

  func makeSplitViewController() -> NSSplitViewController {
    sidebarController.delegate = self
    sidebarController.view.frame.size.width = FolderPreferences.sidebarWidth

    let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarController)
    sidebarItem.minimumThickness = FolderPreferences.minimumSidebarWidth
    sidebarItem.maximumThickness = FolderPreferences.maximumSidebarWidth
    sidebarItem.canCollapse = true

    let contentItem = NSSplitViewItem(viewController: contentController)
    contentItem.minimumThickness = 300

    let splitController = FolderSplitViewController()
    splitController.splitView = splitView
    splitController.splitView.autosaveName = nil // Each window keeps its own width; see FolderPreferences
    splitController.onResize = { [weak self] byUser in
      self?.sidebarDidResize(byUser: byUser)
      self?.noteRestorableStateChanged()
    }
    splitController.addSplitViewItem(sidebarItem)
    splitController.addSplitViewItem(contentItem)
    splitController.view.frame.size = Layout.windowSize

    return splitController
  }
}

/// The folder window's split view, with its divider in the theme's border color.
final class FolderSplitView: NSSplitView {
  var dividerColorOverride: NSColor?

  override var dividerColor: NSColor {
    dividerColorOverride ?? super.dividerColor
  }

  override func layout() {
    super.layout()
    hideEditorTitlebarBackground()
  }

  /// macOS's own title-bar backgrounds over the editor side, with its scroll edge effect, which takes the color
  /// of what's under it, such as the empty editor area, rather than the strip. Single-file windows hide theirs
  /// too (`EditorWindow`), leaving the strip in the theme's color. The sidebar side keeps its own.
  var editorTitlebarBackgrounds: [NSView] {
    let sidebarEdge = arrangedSubviews.first.map { isSubviewCollapsed($0) ? 0 : $0.frame.maxX } ?? 0
    return subviews.filter { $0.className == "NSTitlebarBackgroundView" && $0.frame.minX >= sidebarEdge - 1 }
  }

  func hideEditorTitlebarBackground() {
    for view in editorTitlebarBackgrounds where !view.isHidden {
      view.isHidden = true
    }
  }
}

/// Reports sidebar resizes, telling divider drags apart from window resizes.
private final class FolderSplitViewController: NSSplitViewController {
  var onResize: ((_ byUser: Bool) -> Void)?

  override func splitViewDidResizeSubviews(_ notification: Notification) {
    super.splitViewDidResizeSubviews(notification)

    let isDividerDrag = NSApp.currentEvent?.type == .leftMouseDragged && view.window?.inLiveResize == false
    onResize?(isDividerDrag)
  }
}
