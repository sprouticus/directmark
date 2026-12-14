//
//  FolderToolbar.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import AppKitExtensions
import MarkEditKit

/**
 The folder window's toolbar: the sidebar button, Back and Forward before the title, then the
 Markdown View Modes extension's button when it's installed, MarkEdit's own buttons,
 the light/dark button, the Theme menu and New File.

 MarkEdit's buttons and extension buttons belong to one editor: their actions go to it.
 So every switch to another file's editor rebuilds them for that editor, and none ever acts on a file that isn't on screen.
 With no file open they show, disabled.

 Customizable, and saved apart from single-file windows' toolbar.
 */
enum FolderToolbar {
  static let identifier = NSToolbar.Identifier("FolderWindowToolbar")

  /// Items the folder window makes itself, the same whichever file is open.
  static let folderItems: [NSToolbarItem.Identifier] = [
    .folderBack,
    .folderForward,
    .folderAppearance,
    .folderTheme,
    .folderNewFile,
  ]

  static let systemItems: [NSToolbarItem.Identifier] = [
    .toggleSidebar,
    .sidebarTrackingSeparator,
    .flexibleSpace,
    .space,
  ]

  static var defaultItems: [NSToolbarItem.Identifier] {
    [.toggleSidebar, .sidebarTrackingSeparator, .folderBack, .folderForward, .flexibleSpace]
    + NSToolbarItem.Identifier.defaultItems
    + [.space, .folderAppearance, .folderTheme, .folderNewFile]
  }

  /// Items whose actions go to the editor on screen, which are rebuilt on every switch.
  static func isEditorItem(_ identifier: NSToolbarItem.Identifier) -> Bool {
    !folderItems.contains(identifier) && !systemItems.contains(identifier)
  }

  static func make(delegate: NSToolbarDelegate) -> NSToolbar {
    let toolbar = NSToolbar(identifier: identifier)
    toolbar.delegate = delegate
    toolbar.displayMode = .iconOnly
    toolbar.allowsUserCustomization = true
    toolbar.autosavesConfiguration = !ApplicationEnvironment.isRunningTests
    return toolbar
  }

  /// A disabled stand-in for an editor's button while no file is open.
  @MainActor
  static func placeholder(for identifier: NSToolbarItem.Identifier) -> NSToolbarItem? {
    if let custom = (AppRuntimeConfig.customToolbarItems.first { $0.identifier.rawValue == identifier.rawValue }) {
      // User-defined buttons run main menu items, which don't depend on the file
      return .with(identifier: identifier, customItem: custom)
    }

    if ExtensionToolbarController.id(for: identifier) != nil {
      let iconSource = EditorPreloader.shared.viewControllers().first
      return iconSource.flatMap {
        ExtensionToolbarController.makeCachedToolbarItem(identifier: identifier, editor: $0)
      } ?? ExtensionToolbarController.makePlaceholder(identifier: identifier)
    }

    guard NSToolbarItem.Identifier.allItems.contains(identifier) else {
      return nil
    }

    // MarkEdit's own factories give the button its label, icon and kind; the empty actions never run
    let item: NSToolbarItem
    if identifier == .shareDocument {
      item = NSSharingServicePickerToolbarItem(itemIdentifier: identifier)
      item.label = Localized.Toolbar.shareDocument
      item.image = NSImage(systemSymbolName: Icons.squareAndArrowUp, accessibilityDescription: item.label)
    } else if menuItems.contains(identifier) {
      item = NSToolbarItem.with(identifier: identifier, menu: NSMenu())
    } else {
      item = NSToolbarItem.with(identifier: identifier) {}
    }

    item.toolTip = item.label
    item.isBordered = true
    disable(item)
    return item
  }

  /// MarkEdit's buttons that open a menu.
  private static let menuItems: [NSToolbarItem.Identifier] = [
    .tableOfContents, .formatHeaders, .toggleList, .insertCode, .textFormat, .copyPandocCommand,
  ]

  static func disable(_ item: NSToolbarItem) {
    item.autovalidates = false
    item.isEnabled = false
    (item as? NSToolbarItemGroup)?.subitems.forEach { $0.isEnabled = false }
  }

  /// Gives `item`, already in the toolbar, the actions of `fresh`, built the same way for another editor.
  @MainActor
  static func adopt(_ fresh: NSToolbarItem, into item: NSToolbarItem, editor: EditorViewController?) {
    // The toolbar holds its target weakly; the fresh item owns the closure the target runs
    objc_setAssociatedObject(item, &AssociatedObjects.adoptedItem, fresh, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)

    item.target = fresh.target
    item.action = fresh.action
    item.autovalidates = fresh.autovalidates
    item.isEnabled = fresh.isEnabled

    if let menuItem = item as? NSMenuToolbarItem, let freshMenu = (fresh as? NSMenuToolbarItem)?.menu {
      menuItem.menu = freshMenu
    }

    if let picker = item as? NSSharingServicePickerToolbarItem {
      picker.delegate = editor
    }
  }

  private enum AssociatedObjects {
    @MainActor static var adoptedItem: UInt8 = 0
  }
}

extension NSToolbarItem.Identifier {
  static let folderBack = Self("folder.back")
  static let folderForward = Self("folder.forward")
  static let folderAppearance = Self("folder.appearance")
  static let folderTheme = Self("folder.theme")
  static let folderNewFile = Self("folder.newFile")
}

// MARK: - Toolbar Items

extension FolderWindowController {
  func makeFolderToolbarItem(_ identifier: NSToolbarItem.Identifier) -> NSToolbarItem? {
    switch identifier {
    case .folderBack:
      return navigationItem(identifier, FolderStrings.backMenuTitle, "chevron.left", #selector(goBackInFolder(_:)))
    case .folderForward:
      return navigationItem(identifier, FolderStrings.forwardMenuTitle, "chevron.right", #selector(goForwardInFolder(_:)))
    case .folderAppearance:
      let item = NSToolbarItem(itemIdentifier: identifier)
      item.label = FolderStrings.appearanceToolbarLabel
      item.paletteLabel = FolderStrings.appearanceToolbarLabel
      item.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: item.label)
      item.target = self
      item.action = #selector(toggleFolderAppearance(_:))
      item.isBordered = true
      updateAppearanceItem(item)
      return item
    case .folderTheme:
      let menu = NSMenu()
      menu.delegate = self
      menu.identifier = Self.themeMenuIdentifier

      let item = NSMenuToolbarItem(itemIdentifier: identifier)
      item.label = FolderStrings.themeToolbarLabel
      item.paletteLabel = FolderStrings.themeToolbarLabel
      item.toolTip = FolderStrings.themeToolbarLabel
      item.image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: item.label)
      item.menu = menu
      item.isBordered = true
      return item
    case .folderNewFile:
      let item = NSToolbarItem(itemIdentifier: identifier)
      item.label = FolderStrings.newFileMenuTitle
      item.paletteLabel = FolderStrings.newFileMenuTitle
      item.toolTip = FolderStrings.newFileMenuTitle
      item.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: item.label)
      item.target = self
      item.action = #selector(newFileFromToolbar(_:))
      item.isBordered = true
      return item
    default:
      return nil
    }
  }

  /**
   Points MarkEdit's buttons and extension buttons at the editor on screen, or disables them with no file open.

   The buttons stay in place and only their actions change. Taking buttons out and putting them back would
   reach every folder window, since windows that share a toolbar identifier mirror each other's buttons.
   */
  func rebindEditorToolbarItems() {
    guard let toolbar = window?.toolbar else {
      return
    }

    let editor = currentEditor
    toolbarEditor = editor

    for item in toolbar.items where FolderToolbar.isEditorItem(item.itemIdentifier) {
      if ExtensionToolbarController.id(for: item.itemIdentifier) != nil {
        if let editor, let spec = editor.extensionItem(with: item.itemIdentifier),
           ExtensionToolbarController.matches(item, spec: spec) {
          ExtensionToolbarController.configure(item, spec: spec, editor: editor)
        } else {
          // Until the editor registers it, the button must not reach the last editor
          FolderToolbar.disable(item)
        }

        continue
      }

      let fresh = editor.flatMap {
        $0.toolbar(toolbar, itemForItemIdentifier: item.itemIdentifier, willBeInsertedIntoToolbar: true)
      } ?? FolderToolbar.placeholder(for: item.itemIdentifier)

      if let fresh {
        FolderToolbar.adopt(fresh, into: item, editor: editor)
      } else {
        FolderToolbar.disable(item)
      }
    }

    updateExtensionToolbarItems()
  }

  /**
   Places the extension buttons the editor on screen registered, the first time each one is seen, before MarkEdit's buttons.
   Takes out buttons of extensions that are gone, once the editor has finished loading its extensions.
   */
  func updateExtensionToolbarItems() {
    guard let toolbar = window?.toolbar, let editor = currentEditor else {
      return
    }

    let registered = editor.userDefinedToolbarItems
    if editor.hasFinishedLoading {
      for (index, item) in toolbar.items.enumerated().reversed() {
        guard let id = ExtensionToolbarController.id(for: item.itemIdentifier),
              !(registered.contains { $0.id == id }) else {
          continue
        }

        toolbar.removeItem(at: index)
      }
    }

    var introduced = FolderPreferences.introducedToolbarItemIDs
    let previous = introduced

    for spec in registered {
      let identifier = ExtensionToolbarController.identifier(for: spec.id)
      if let index = (toolbar.items.firstIndex { $0.itemIdentifier == identifier }) {
        let item = toolbar.items[index]
        if !ExtensionToolbarController.matches(item, spec: spec) {
          // A stand-in from before the editor registered the button
          toolbar.removeItem(at: index)
          toolbar.insertItem(withItemIdentifier: identifier, at: index)
        } else if item.extensionToolbarController == nil {
          ExtensionToolbarController.configure(item, spec: spec, editor: editor)
        }
      } else if !introduced.contains(spec.id), spec.initialPlacement == .toolbar {
        toolbar.insertItem(withItemIdentifier: identifier, at: extensionInsertionIndex(in: toolbar))
      }

      if spec.initialPlacement == .customization || (toolbar.items.contains { $0.itemIdentifier == identifier }) {
        introduced.insert(spec.id)
      }
    }

    if introduced != previous {
      FolderPreferences.introducedToolbarItemIDs = introduced
    }
  }

  /// Keeps the light/dark button's tooltip saying what it switches to.
  func updateAppearanceItem(_ item: NSToolbarItem? = nil) {
    let item = item ?? window?.toolbar?.items.first { $0.itemIdentifier == .folderAppearance }
    let isDark = window?.effectiveAppearance.isDarkMode ?? NSApp.isDarkMode
    item?.toolTip = isDark ? FolderStrings.switchToLightHelp : FolderStrings.switchToDarkHelp
  }

  func updateThemeMenu(_ menu: NSMenu) {
    let themes = AppTheme.allCases + AppTheme.installedCssThemes()
    let current = AppTheme.current.selectionName

    menu.removeAllItems()
    for (title, isDark) in [(Localized.Settings.lightThemes, false), (Localized.Settings.darkThemes, true)] {
      if !menu.items.isEmpty {
        menu.addItem(.separator())
      }

      menu.addItem(.sectionHeader(title: title))
      for theme in themes where theme.isDark == isDark {
        let item = NSMenuItem(title: theme.displayName, action: #selector(selectFolderTheme(_:)), keyEquivalent: "")
        item.target = self
        item.image = theme.patternImage
        item.representedObject = theme.selectionName
        item.state = theme.selectionName == current ? .on : .off
        menu.addItem(item)
      }
    }

    menu.addItem(.separator())
    let more = NSMenuItem(title: Localized.Settings.getMoreThemes, action: #selector(getMoreThemes(_:)), keyEquivalent: "")
    more.target = self
    menu.addItem(more)
  }

  static let themeMenuIdentifier = NSUserInterfaceItemIdentifier("folderThemeMenu")
}

// MARK: - Toolbar Actions

extension Notification.Name {
  /// The light/dark button or the Theme menu changed a setting that Settings also shows.
  /// Settings is built once per launch, so its menus read the setting again when this is posted;
  /// otherwise picking the value they still show, such as System, would change nothing.
  static let folderToolbarDidChangeSettings = Notification.Name("FolderToolbarDidChangeSettings")
}

extension FolderWindowController {
  /// Switches MarkEdit's appearance setting to whichever of light and dark isn't showing, as Settings › General does.
  @objc func toggleFolderAppearance(_ sender: Any?) {
    let isDark = window?.effectiveAppearance.isDarkMode ?? NSApp.isDarkMode
    let appearance: Appearance = isDark ? .light : .dark
    NSApp.appearance = appearance.resolved()
    AppPreferences.General.appearance = appearance
    NotificationCenter.default.post(name: .folderToolbarDidChangeSettings, object: self)
  }

  /// Sets the theme for the appearance showing now, as Settings › Editor does.
  @objc func selectFolderTheme(_ sender: NSMenuItem) {
    guard let name = sender.representedObject as? String else {
      return
    }

    if NSApp.isDarkMode {
      AppPreferences.Editor.darkTheme = name
    } else {
      AppPreferences.Editor.lightTheme = name
    }

    NotificationCenter.default.post(name: .folderToolbarDidChangeSettings, object: self)
  }

  @objc func getMoreThemes(_ sender: Any?) {
    ExtensionsWindowController.shared.present(mode: .themes)
  }

  /// The right-click New File, for the selected row: beside a selected file, inside a selected folder, or at the top.
  @objc func newFileFromToolbar(_ sender: Any?) {
    let target = session.selection.flatMap { session.node(for: $0)?.url } ?? session.rootURL
    Task {
      await createFile(near: target)
    }
  }
}

// MARK: - NSMenuDelegate

extension FolderWindowController: NSMenuDelegate {
  func menuNeedsUpdate(_ menu: NSMenu) {
    if menu.identifier == Self.themeMenuIdentifier {
      updateThemeMenu(menu)
    }
  }
}

// MARK: - NSToolbarItemValidation

extension FolderWindowController: NSToolbarItemValidation {
  func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
    switch item.itemIdentifier {
    case .folderBack:
      return host.history.backTarget(exists: FolderPaths.fileExists) != nil
    case .folderForward:
      return host.history.forwardTarget(exists: FolderPaths.fileExists) != nil
    default:
      return true
    }
  }
}

// MARK: - NSToolbarDelegate

extension FolderWindowController: NSToolbarDelegate {
  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    FolderToolbar.defaultItems
  }

  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    // MarkEdit's buttons, user-defined buttons and the extension buttons the editor registered
    let editorItems = currentEditor?.toolbarAllowedItemIdentifiers(toolbar)
      ?? NSToolbarItem.Identifier.allItems + AppRuntimeConfig.customToolbarItems.map(\.identifier)

    let extensionItems = toolbar.items.map(\.itemIdentifier).filter {
      ExtensionToolbarController.id(for: $0) != nil && !editorItems.contains($0)
    }

    return FolderToolbar.systemItems + FolderToolbar.folderItems + editorItems + extensionItems
  }

  func toolbar(
    _ toolbar: NSToolbar,
    itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    if FolderToolbar.systemItems.contains(itemIdentifier) {
      return nil // The system makes these
    }

    if let item = makeFolderToolbarItem(itemIdentifier) {
      return item
    }

    if let editor = currentEditor {
      return editor.toolbar(toolbar, itemForItemIdentifier: itemIdentifier, willBeInsertedIntoToolbar: flag)
    }

    return FolderToolbar.placeholder(for: itemIdentifier)
  }

  func toolbarWillAddItem(_ notification: Notification) {
    // Extension buttons get their controller from the editor they act on
    currentEditor?.toolbarWillAddItem(notification)
  }
}

// MARK: - Private

private extension FolderWindowController {
  func navigationItem(
    _ identifier: NSToolbarItem.Identifier,
    _ label: String,
    _ symbol: String,
    _ action: Selector
  ) -> NSToolbarItem {
    let item = NSToolbarItem(itemIdentifier: identifier)
    item.label = label
    item.paletteLabel = label
    item.toolTip = label
    item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
    item.target = self
    item.action = action
    item.isBordered = true
    item.isNavigational = true // Before the title, as in Finder
    return item
  }

  /// Before the first of MarkEdit's buttons, or after the flexible space.
  func extensionInsertionIndex(in toolbar: NSToolbar) -> Int {
    let items = toolbar.items
    if let index = (items.firstIndex { NSToolbarItem.Identifier.allItems.contains($0.itemIdentifier) }) {
      return index
    }

    if let index = (items.firstIndex { $0.itemIdentifier == .flexibleSpace }) {
      return index + 1
    }

    return items.count
  }
}
