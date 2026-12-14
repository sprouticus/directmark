//
//  FolderStrings.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import Foundation

/// Every word folder windows show, in one place. English only for now.
enum FolderStrings {
  static let openFolderMenuTitle = "Open Folder…"
  static let openPanelPrompt = "Open"

  static let loading = "Loading…"
  static let noFilesTitle = "No Markdown Files"
  static let noFilesMessage = "This folder has no .md, .markdown or .mdown files."
  static let cannotOpenTitle = "Can't Open Folder"

  static let noMatchesTitle = "No Matches"
  static let noMatchesMessage = "No file names contain the filter text."
  static let filterPlaceholder = "Filter"
  static let sidebarAccessibilityLabel = "Files"

  static let placeholderTitle = "No File Open"
  static let placeholderMessage = "Choose a file in the sidebar to start editing."

  static let deletedSubtitle = "Deleted from disk"
  static let movedToTrashSubtitle = "Moved to the Trash"

  static let showSidebarMenuTitle = "Show Sidebar"
  static let filterFilesMenuTitle = "Filter Files"

  static let renameInvalidCharacters = "A name can’t contain “/” or “:”."
  static let renameHiddenName = "A name can’t start with “.”, because that hides the item."

  static let newFileMenuTitle = "New File"
  static let newFolderMenuTitle = "New Folder"
  static let renameMenuTitle = "Rename"
  static let revealMenuTitle = "Reveal in Finder"
  static let trashMenuTitle = "Move to Trash"

  static let okButton = "OK"
  static let cancelButton = "Cancel"
  static let trashButton = "Move to Trash"

  static let quickOpenMenuTitle = "Quick Open…"
  static let quickOpenHelp = "Open a file from this folder by typing part of its name"

  static let appearanceToolbarLabel = "Appearance"
  static let switchToLightHelp = "Switch to Light Appearance"
  static let switchToDarkHelp = "Switch to Dark Appearance"
  static let themeToolbarLabel = "Theme"

  static let savedStatus = "Saved"
  static let editedStatus = "Edited"
  static let lightMode = "Light"
  static let darkMode = "Dark"
  static let statusBarAccessibilityLabel = "Status"

  static let goMenuTitle = "Go"
  static let backMenuTitle = "Back"
  static let forwardMenuTitle = "Forward"

  static func fileCount(_ count: Int) -> String {
    count == 1 ? "1 file" : "\(count.formatted()) files"
  }

  static func wordCount(_ count: Int) -> String {
    count == 1 ? "1 word" : "\(count.formatted()) words"
  }

  static func lineCount(_ count: Int) -> String {
    count == 1 ? "1 line" : "\(count.formatted()) lines"
  }

  static func movedSubtitle(to folderName: String) -> String {
    "Moved to \(folderName)"
  }

  static func quickOpenPlaceholder(_ folderName: String) -> String {
    "Open a file in \(folderName)"
  }

  static func trashFolderTitle(_ name: String) -> String {
    "Move “\(name)” to the Trash?"
  }

  /// Nil for an empty folder, which is trashed without asking.
  static func trashFolderMessage(total: Int, hidden: Int) -> String? {
    guard total > 0 else {
      return nil
    }

    let items = total == 1 ? "1 item" : "\(total.formatted()) items"
    guard hidden > 0 else {
      return "It contains \(items)."
    }

    let notShown = hidden == 1 ? "1 that isn’t shown" : "\(hidden.formatted()) that aren’t shown"
    return "It contains \(items), including \(notShown) in the sidebar."
  }

  static func changeExtensionTitle(_ newExtension: String) -> String {
    "Change the extension to “.\(newExtension)”?"
  }

  static func changeExtensionMessage(_ name: String) -> String {
    "“\(name)” won’t appear in the sidebar, because it only lists markdown files."
  }

  static func keepExtensionButton(_ oldExtension: String) -> String {
    "Keep “.\(oldExtension)”"
  }

  static func useExtensionButton(_ newExtension: String) -> String {
    "Use “.\(newExtension)”"
  }

  static func truncatedNotice(limit: Int) -> String {
    "Showing the first \(limit.formatted()) files."
  }
}
