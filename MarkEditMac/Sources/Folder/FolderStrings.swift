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

  static let goMenuTitle = "Go"
  static let backMenuTitle = "Back"
  static let forwardMenuTitle = "Forward"

  static func fileCount(_ count: Int) -> String {
    count == 1 ? "1 file" : "\(count.formatted()) files"
  }

  static func movedSubtitle(to folderName: String) -> String {
    "Moved to \(folderName)"
  }

  static func truncatedNotice(limit: Int) -> String {
    "Showing the first \(limit.formatted()) files."
  }
}
