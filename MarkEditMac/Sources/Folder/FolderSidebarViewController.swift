//
//  FolderSidebarViewController.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import Carbon.HIToolbox
import Observation
import SwiftUI

@MainActor
protocol FolderSidebarDelegate: AnyObject {
  /// Opens a file in the editor; with `focusEditor`, the cursor goes into the editor.
  func sidebar(_ sidebar: FolderSidebarViewController, openFile url: URL, focusEditor: Bool)

  /// The right-click menu's items for a row, or for the empty space below the rows when `url` is nil.
  func sidebar(_ sidebar: FolderSidebarViewController, menuItemsFor url: URL?) -> [NSMenuItem]

  /// Renaming ended: `name` is what was typed, or nil when it was cancelled.
  func sidebar(_ sidebar: FolderSidebarViewController, didRename url: URL, to name: String?)
}

/**
 The folder window's sidebar: a filter field, then the folder's file tree in a standard source list.

 A click on a file opens it and puts the cursor in the editor, even when the row is already selected.
 ↑ and ↓ open each file as the selection moves, with the keyboard focus staying in the sidebar.
 Return on a file puts the cursor in the editor; on a folder, it opens or closes the folder.

 The sidebar shows `FolderSession`'s state and writes the user's changes back to it.
 */
@MainActor
final class FolderSidebarViewController: NSViewController {
  weak var delegate: FolderSidebarDelegate?

  let session: FolderSession
  let outlineView = FolderOutlineView()
  let filterField = NSSearchField()

  private(set) lazy var filterContainer = FolderFieldContainer(field: filterField)
  private let scrollView = NSScrollView()
  let statusView = NSHostingView(rootView: FolderSidebarStatusView(status: .loading))
  private let truncatedLabel = NSTextField(labelWithString: "")

  private let header = FolderSidebarItem.header()
  private var topItems: [FolderSidebarItem] = []
  private var itemsByPath: [String: FolderSidebarItem] = [:]

  private var shownGeneration = -1
  private var shownFilter: String?
  private var shownReveal: URL?
  private var isApplyingSession = false
  private var needsSyncAfterRename = false

  /// The row being renamed, while its name is being edited.
  private(set) var renamingURL: URL?

  /// The text view that edits a row's name (New File, New Folder, Rename), in the theme's colors.
  /// Its own, so the window's shared field editor, used by the filter field, keeps the system's colors.
  let renameFieldEditor: NSTextView = {
    let editor = NSTextView()
    editor.isFieldEditor = true
    return editor
  }()

  /// The name field of the row being renamed, if any.
  var renameField: NSTextField? {
    renamingURL.flatMap(row(for:)).flatMap { (outlineView.view(atColumn: 0, row: $0, makeIfNecessary: false) as? FolderSidebarCell)?.textField }
  }
  private var renameCancelled = false

  /// The theme's colors for the sidebar.
  var palette: FolderPalette = .current {
    didSet {
      if palette != oldValue {
        applyPalette()
      }
    }
  }

  init(session: FolderSession) {
    self.session = session
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func loadView() {
    let container = FolderSolidBackgroundView(frame: CGRect(x: 0, y: 0, width: 248, height: 600))
    view = container

    _ = filterContainer // Gives the field its cell before the field is set up
    filterField.placeholderString = FolderStrings.filterPlaceholder
    filterField.sendsSearchStringImmediately = true
    filterField.sendsWholeSearchString = false
    filterField.target = self
    filterField.action = #selector(filterChanged(_:))
    filterField.delegate = self
    filterField.controlSize = .regular
    filterField.setAccessibilityLabel(FolderStrings.filterPlaceholder)

    configureOutlineView()
    scrollView.documentView = outlineView
    scrollView.hasVerticalScroller = true
    scrollView.autohidesScrollers = true
    scrollView.drawsBackground = false

    truncatedLabel.font = .preferredFont(forTextStyle: .callout)
    truncatedLabel.alignment = .center
    truncatedLabel.isHidden = true

    for subview in [scrollView, filterContainer, truncatedLabel, statusView] as [NSView] {
      subview.translatesAutoresizingMaskIntoConstraints = false
      container.addSubview(subview)
    }

    NSLayoutConstraint.activate([
      filterContainer.topAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor, constant: 8),
      filterContainer.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
      filterContainer.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),

      scrollView.topAnchor.constraint(equalTo: filterContainer.bottomAnchor, constant: 6),
      scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      scrollView.bottomAnchor.constraint(equalTo: truncatedLabel.topAnchor, constant: -4),

      truncatedLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
      truncatedLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
      truncatedLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8),

      statusView.topAnchor.constraint(equalTo: scrollView.topAnchor),
      statusView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      statusView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      statusView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
    ])

    applyPalette()
    syncWithSession()
    observeSession()
  }

  /// Empties the filter field, showing every file again.
  func clearFilter() {
    filterField.stringValue = ""
    session.filterText = ""
    syncWithSession()
  }

  /// Puts the keyboard focus in the filter field.
  func focusFilter() {
    view.window?.makeFirstResponder(filterField)
  }

  /// Shows the session's state now, rather than on the next turn of the run loop. For callers and tests that need the rows at once.
  func syncWithSession() {
    guard renamingURL == nil else {
      needsSyncAfterRename = true
      return
    }

    isApplyingSession = true
    defer { isApplyingSession = false }

    let filter = FolderFilter.normalizedQuery(session.filterText)
    if shownGeneration != session.treeGeneration || shownFilter != filter {
      shownGeneration = session.treeGeneration
      shownFilter = filter
      rebuildItems()
      outlineView.reloadData()
      outlineView.expandItem(header)
    }

    applyExpansion(topItems)
    applySelection()
    updateStatus()

    if let revealed = session.revealedFile, revealed != shownReveal {
      shownReveal = revealed
      scrollToRow(for: revealed)
    }
  }

  /// The row index showing `url`, if it's visible.
  func row(for url: URL) -> Int? {
    guard let item = itemsByPath[FolderPaths.comparablePath(url)] else {
      return nil
    }

    let row = outlineView.row(forItem: item)
    return row >= 0 ? row : nil
  }

  /// Starts editing a row's name in place. The name without its extension is selected, as in Finder.
  @discardableResult
  func beginRenaming(_ url: URL) -> Bool {
    syncWithSession()

    if let item = itemsByPath[FolderPaths.comparablePath(url)] {
      expandAncestors(of: item)
    }

    guard renamingURL == nil, let row = row(for: url),
          let cell = outlineView.view(atColumn: 0, row: row, makeIfNecessary: true) as? FolderSidebarCell,
          let textField = cell.textField else {
      return false
    }

    outlineView.scrollRowToVisible(row)
    renamingURL = url
    renameCancelled = false

    textField.isEditable = true
    textField.isSelectable = true
    textField.delegate = self
    cell.isRenaming = true
    applyPalette(toRenameEditor: renameFieldEditor)
    view.window?.makeFirstResponder(textField)
    applyPalette(toRenameEditor: renameFieldEditor)

    let name = textField.stringValue as NSString
    let isFolder = itemsByPath[FolderPaths.comparablePath(url)]?.isFolder == true
    let stemLength = isFolder || name.pathExtension.isEmpty ? name.length : name.deletingPathExtension.count
    textField.currentEditor()?.selectedRange = NSRange(location: 0, length: stemLength)
    return true
  }
}

// MARK: - Actions

private extension FolderSidebarViewController {
  @objc func filterChanged(_ sender: NSSearchField) {
    session.filterText = sender.stringValue
    syncWithSession()
  }

  /// A single click: files open with the cursor in the editor; folders open or close.
  @objc func rowClicked(_ sender: Any?) {
    let row = outlineView.clickedRow
    guard row >= 0, let item = outlineView.item(atRow: row) as? FolderSidebarItem, !item.isHeader else {
      return
    }

    if item.isFolder {
      // A click on the disclosure arrow is handled by the outline view itself
      let clickPoint = outlineView.convert(NSApp.currentEvent?.locationInWindow ?? .zero, from: nil)
      if !outlineView.frameOfOutlineCell(atRow: row).contains(clickPoint) {
        toggle(item)
      }
    } else {
      delegate?.sidebar(self, openFile: item.url, focusEditor: true)
    }
  }

  func returnPressed() {
    let row = outlineView.selectedRow
    guard row >= 0, let item = outlineView.item(atRow: row) as? FolderSidebarItem, !item.isHeader else {
      return
    }

    if item.isFolder {
      toggle(item)
    } else {
      delegate?.sidebar(self, openFile: item.url, focusEditor: true)
    }
  }

  func toggle(_ item: FolderSidebarItem) {
    if outlineView.isItemExpanded(item) {
      outlineView.animator().collapseItem(item)
    } else {
      outlineView.animator().expandItem(item)
    }
  }
}

// MARK: - Session

private extension FolderSidebarViewController {
  /// Typed text, the cursor and selected text in the theme's colors, on the field's color.
  func applyPalette(toRenameEditor editor: NSTextView) {
    editor.textColor = palette.textColor
    editor.backgroundColor = palette.fieldColor
    editor.drawsBackground = true
    editor.insertionPointColor = palette.textColor
    editor.selectedTextAttributes = [
      .backgroundColor: palette.selectionColor,
      .foregroundColor: palette.selectionTextColor,
    ]
  }
}

private extension FolderSidebarViewController {
  /// Watches the session and shows its changes, grouped into one update per turn of the run loop.
  func observeSession() {
    withObservationTracking {
      _ = session.treeGeneration
      _ = session.filterText
      _ = session.selection
      _ = session.expandedFolders
      _ = session.revealedFile
    } onChange: { [weak self] in
      Task { @MainActor in
        guard let self else {
          return
        }

        self.syncWithSession()
        self.observeSession()
      }
    }
  }

  func rebuildItems() {
    itemsByPath.removeAll()

    guard case .loaded(let result) = session.state else {
      topItems = []
      header.children = []
      return
    }

    let nodes = FolderFilter.apply(session.filterText, to: result.root.children)
    topItems = nodes.map(makeItem)
    header.children = topItems
    header.title = session.folderName.uppercased()

    truncatedLabel.stringValue = FolderStrings.truncatedNotice(limit: FolderScanner.defaultFileLimit)
    truncatedLabel.isHidden = !result.isTruncated
  }

  func makeItem(_ node: FolderNode) -> FolderSidebarItem {
    let item = FolderSidebarItem(node: node, children: node.children.map(makeItem))
    itemsByPath[FolderPaths.comparablePath(node.url)] = item
    item.children.forEach { $0.parent = item }
    return item
  }

  /// Opens and closes folders to match the session, or opens every folder while a filter shows matches.
  func applyExpansion(_ items: [FolderSidebarItem]) {
    for item in items where item.isFolder {
      if session.isFiltering || session.isExpanded(item.url) {
        outlineView.expandItem(item)
        applyExpansion(item.children)
      } else if outlineView.isItemExpanded(item) {
        outlineView.collapseItem(item)
      }
    }
  }

  func applySelection() {
    guard let url = session.selection, let row = row(for: url) else {
      outlineView.deselectAll(nil)
      return
    }

    if outlineView.selectedRow != row {
      outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
    }
  }

  func updateStatus() {
    let status: FolderSidebarStatusView.Status? = switch session.state {
    case .loading: .loading
    case .failed(let message): .failed(message)
    case .loaded(let result) where result.root.children.isEmpty: .noFiles
    case .loaded where topItems.isEmpty: .noMatches
    case .loaded: nil
    }

    if let status {
      statusView.rootView = FolderSidebarStatusView(status: status, palette: palette)
    }

    statusView.isHidden = status == nil
  }

  func applyPalette() {
    guard isViewLoaded, let container = view as? FolderSolidBackgroundView else {
      return
    }

    container.color = palette.sidebarColor
    outlineView.backgroundColor = .clear
    outlineView.palette = palette
    filterContainer.apply(palette, placeholder: FolderStrings.filterPlaceholder)
    truncatedLabel.textColor = palette.secondaryTextColor
    applyPalette(toRenameEditor: renameFieldEditor)

    let status = statusView.rootView.status
    statusView.rootView = FolderSidebarStatusView(status: status, palette: palette)

    outlineView.enumerateAvailableRowViews { rowView, _ in
      (rowView as? FolderSidebarRowView)?.palette = palette
      for column in 0..<rowView.numberOfColumns {
        (rowView.view(atColumn: column) as? FolderSidebarPaletteCell)?.palette = palette
      }
    }
  }

  func scrollToRow(for url: URL) {
    if let row = row(for: url) {
      outlineView.scrollRowToVisible(row)
    }
  }

  func expandAncestors(of item: FolderSidebarItem) {
    var ancestors: [FolderSidebarItem] = []
    var parent = item.parent
    while let folder = parent {
      ancestors.insert(folder, at: 0)
      parent = folder.parent
    }

    for folder in ancestors where !outlineView.isItemExpanded(folder) {
      outlineView.expandItem(folder)
    }
  }

  func configureOutlineView() {
    let column = NSTableColumn(identifier: .init("name"))
    column.resizingMask = .autoresizingMask
    outlineView.addTableColumn(column)
    outlineView.outlineTableColumn = column
    outlineView.headerView = nil
    outlineView.style = .sourceList
    outlineView.rowSizeStyle = .default
    outlineView.floatsGroupRows = false
    outlineView.autoresizesOutlineColumn = false
    outlineView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    outlineView.allowsMultipleSelection = false
    outlineView.allowsEmptySelection = true
    outlineView.dataSource = self
    outlineView.delegate = self
    outlineView.target = self
    outlineView.action = #selector(rowClicked(_:))
    outlineView.setAccessibilityLabel(FolderStrings.sidebarAccessibilityLabel)
    outlineView.onReturn = { [weak self] in
      self?.returnPressed()
    }

    let menu = NSMenu()
    menu.delegate = self
    outlineView.menu = menu
  }
}

// MARK: - NSOutlineViewDataSource

extension FolderSidebarViewController: NSOutlineViewDataSource {
  func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
    guard let item = item as? FolderSidebarItem else {
      return topItems.isEmpty ? 0 : 1
    }

    return item.children.count
  }

  func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
    guard let item = item as? FolderSidebarItem else {
      return header
    }

    return item.children[index]
  }

  func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
    (item as? FolderSidebarItem)?.isFolder == true || (item as? FolderSidebarItem)?.isHeader == true
  }
}

// MARK: - NSOutlineViewDelegate

extension FolderSidebarViewController: NSOutlineViewDelegate {
  func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
    (item as? FolderSidebarItem)?.isHeader == true
  }

  func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
    (item as? FolderSidebarItem)?.isHeader != true
  }

  func outlineView(_ outlineView: NSOutlineView, shouldShowOutlineCellForItem item: Any) -> Bool {
    (item as? FolderSidebarItem)?.isHeader != true
  }

  func outlineView(_ outlineView: NSOutlineView, shouldCollapseItem item: Any) -> Bool {
    (item as? FolderSidebarItem)?.isHeader != true
  }

  func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
    guard let item = item as? FolderSidebarItem else {
      return nil
    }

    if item.isHeader {
      let cell = outlineView.makeView(withIdentifier: FolderSidebarHeaderCell.identifier, owner: nil) as? FolderSidebarHeaderCell
        ?? FolderSidebarHeaderCell()
      cell.configure(title: item.title)
      cell.palette = palette
      return cell
    }

    let cell = outlineView.makeView(withIdentifier: FolderSidebarCell.identifier, owner: nil) as? FolderSidebarCell
      ?? FolderSidebarCell()
    cell.configure(name: item.title, isFolder: item.isFolder)
    cell.palette = palette
    return cell
  }

  func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
    let rowView = outlineView.makeView(withIdentifier: FolderSidebarRowView.identifier, owner: nil) as? FolderSidebarRowView
      ?? FolderSidebarRowView()
    rowView.identifier = FolderSidebarRowView.identifier
    rowView.palette = palette
    return rowView
  }

  func outlineViewSelectionDidChange(_ notification: Notification) {
    guard !isApplyingSession else {
      return
    }

    let row = outlineView.selectedRow
    let item = row >= 0 ? outlineView.item(atRow: row) as? FolderSidebarItem : nil
    session.selection = item?.url

    // Clicks open files through `rowClicked`, so only keyboard moves, such as ↑ and ↓, open from here
    guard let item, !item.isFolder, !item.isHeader, item.url != session.currentFile, !Self.isMouseEvent(NSApp.currentEvent) else {
      return
    }

    delegate?.sidebar(self, openFile: item.url, focusEditor: false)
  }

  func outlineViewItemDidExpand(_ notification: Notification) {
    noteExpansion(notification, expanded: true)
  }

  func outlineViewItemDidCollapse(_ notification: Notification) {
    noteExpansion(notification, expanded: false)
  }
}

// MARK: - NSMenuDelegate

extension FolderSidebarViewController: NSMenuDelegate {
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()

    let row = outlineView.clickedRow
    let item = row >= 0 ? outlineView.item(atRow: row) as? FolderSidebarItem : nil
    let url = item?.isHeader == false ? item?.url : nil

    for menuItem in delegate?.sidebar(self, menuItemsFor: url) ?? [] {
      menu.addItem(menuItem)
    }
  }
}

// MARK: - NSSearchFieldDelegate, Renaming

extension FolderSidebarViewController: NSSearchFieldDelegate {
  func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
    if control === filterField, commandSelector == #selector(NSResponder.moveDown(_:)) {
      // ↓ from the filter field moves into the list
      view.window?.makeFirstResponder(outlineView)
      if outlineView.selectedRow < 0, let first = firstFileRow() {
        outlineView.selectRowIndexes(IndexSet(integer: first), byExtendingSelection: false)
      }

      return true
    }

    if control !== filterField, commandSelector == #selector(NSResponder.cancelOperation(_:)) {
      renameCancelled = true
      control.abortEditing()
      finishRenaming()
      return true
    }

    return false
  }

  func controlTextDidEndEditing(_ notification: Notification) {
    guard (notification.object as? NSTextField) !== filterField, renamingURL != nil else {
      return
    }

    finishRenaming()
  }
}

// MARK: - Private

private extension FolderSidebarViewController {
  static func isMouseEvent(_ event: NSEvent?) -> Bool {
    guard let type = event?.type else {
      return false
    }

    return [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .otherMouseDown].contains(type)
  }

  func noteExpansion(_ notification: Notification, expanded: Bool) {
    guard !isApplyingSession, !session.isFiltering,
          let item = notification.userInfo?["NSObject"] as? FolderSidebarItem, item.isFolder else {
      return
    }

    session.setExpanded(item.url, expanded)
  }

  func firstFileRow() -> Int? {
    (0..<outlineView.numberOfRows).first {
      (outlineView.item(atRow: $0) as? FolderSidebarItem)?.isFile == true
    }
  }

  func finishRenaming() {
    guard let url = renamingURL else {
      return
    }

    let row = row(for: url)
    let cell = row.flatMap { outlineView.view(atColumn: 0, row: $0, makeIfNecessary: false) as? FolderSidebarCell }
    let typed = cell?.textField?.stringValue
    let cancelled = renameCancelled

    // Show the old name until the folder is scanned again
    if let textField = cell?.textField, let item = itemsByPath[FolderPaths.comparablePath(url)] {
      textField.isEditable = false
      textField.isSelectable = false
      textField.stringValue = item.title
    }

    cell?.isRenaming = false

    renamingURL = nil
    renameCancelled = false

    if view.window?.firstResponder is NSTextView, view.window?.firstResponder !== filterField.currentEditor() {
      view.window?.makeFirstResponder(outlineView)
    }

    if needsSyncAfterRename {
      needsSyncAfterRename = false
      syncWithSession()
    }

    delegate?.sidebar(self, didRename: url, to: cancelled ? nil : typed)
  }
}

// MARK: - Rows

/// One row of the sidebar. NSOutlineView needs its rows to be objects that stay the same between calls.
final class FolderSidebarItem: NSObject {
  enum Kind {
    case header
    case folder
    case file
  }

  let url: URL
  let kind: Kind
  var title: String
  var children: [FolderSidebarItem]
  weak var parent: FolderSidebarItem?

  var isHeader: Bool {
    kind == .header
  }

  var isFolder: Bool {
    kind == .folder
  }

  var isFile: Bool {
    kind == .file
  }

  init(node: FolderNode, children: [FolderSidebarItem]) {
    self.url = node.url
    self.kind = node.isFolder ? .folder : .file
    self.title = node.name
    self.children = children
  }

  private init(headerURL: URL) {
    self.url = headerURL
    self.kind = .header
    self.title = ""
    self.children = []
  }

  static func header() -> FolderSidebarItem {
    FolderSidebarItem(headerURL: URL(filePath: "/"))
  }
}

/// The outline view, with Return reported to the sidebar instead of beeping.
final class FolderOutlineView: NSOutlineView {
  var onReturn: (() -> Void)?
  var palette: FolderPalette?

  override func keyDown(with event: NSEvent) {
    let returnKeys = [kVK_Return, kVK_ANSI_KeypadEnter].map { UInt16($0) }
    if returnKeys.contains(event.keyCode), event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]), let onReturn {
      onReturn()
      return
    }

    super.keyDown(with: event)
  }
}

/// A sidebar cell that draws in the theme's colors.
private protocol FolderSidebarPaletteCell: AnyObject {
  var palette: FolderPalette? { get set }
}

private final class FolderSidebarCell: NSTableCellView, FolderSidebarPaletteCell {
  static let identifier = NSUserInterfaceItemIdentifier("FolderSidebarCell")

  private var isFolder = false

  /// While the name is edited, the field draws as a text box in the theme's field colors, as Finder does,
  /// rather than in the selected row's colors.
  var isRenaming = false {
    didSet {
      updateColors()
    }
  }

  var palette: FolderPalette? {
    didSet {
      updateColors()
    }
  }

  override var backgroundStyle: NSView.BackgroundStyle {
    didSet {
      updateColors()
    }
  }

  init() {
    super.init(frame: .zero)
    identifier = Self.identifier

    let icon = NSImageView()
    let label = NSTextField(labelWithString: "")
    label.lineBreakMode = .byTruncatingMiddle
    label.cell?.truncatesLastVisibleLine = true
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    for subview in [icon, label] as [NSView] {
      subview.translatesAutoresizingMaskIntoConstraints = false
      addSubview(subview)
    }

    imageView = icon
    textField = label

    NSLayoutConstraint.activate([
      icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
      icon.centerYAnchor.constraint(equalTo: centerYAnchor),
      icon.widthAnchor.constraint(equalToConstant: 18),
      label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func configure(name: String, isFolder: Bool) {
    textField?.stringValue = name
    textField?.isEditable = false
    textField?.isSelectable = false
    imageView?.image = NSImage(systemSymbolName: isFolder ? "folder" : "doc.text", accessibilityDescription: nil)
    toolTip = name
    self.isFolder = isFolder
    updateColors()
  }

  private func updateColors() {
    guard let palette else {
      return
    }

    let isSelected = backgroundStyle == .emphasized
    let textColor = isSelected ? palette.selectionTextColor : palette.textColor
    textField?.drawsBackground = isRenaming
    textField?.backgroundColor = isRenaming ? palette.fieldColor : .clear
    textField?.textColor = isRenaming ? palette.textColor : textColor
    imageView?.contentTintColor = isSelected ? textColor : (isFolder ? palette.folderIconColor : textColor)
  }
}

private final class FolderSidebarHeaderCell: NSTableCellView, FolderSidebarPaletteCell {
  static let identifier = NSUserInterfaceItemIdentifier("FolderSidebarHeaderCell")

  var palette: FolderPalette? {
    didSet {
      titleField.textColor = palette?.secondaryTextColor ?? .secondaryLabelColor
    }
  }

  /// Not the cell's `textField`: source lists restyle that label in group rows in a lighter gray,
  /// which would undercut the theme's contrast.
  private let titleField = NSTextField(labelWithString: "")

  init() {
    super.init(frame: .zero)
    identifier = Self.identifier

    let title = titleField
    title.lineBreakMode = .byTruncatingMiddle
    title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    title.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
    title.textColor = .secondaryLabelColor

    title.translatesAutoresizingMaskIntoConstraints = false
    addSubview(title)

    NSLayoutConstraint.activate([
      title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
      title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -4),
      title.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func configure(title: String) {
    titleField.stringValue = title
    setAccessibilityLabel(title)
  }
}
