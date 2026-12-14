//
//  FolderWindowState.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import Foundation

/**
 What a folder window saves so it comes back as it was after quitting and reopening the app.

 Files and folders are stored relative to the window's folder, so a folder that was renamed or moved
 while the app was closed (found again through its bookmark) still finds its files.
 */
struct FolderWindowState: Codable, Equatable {
  static let currentVersion = 1

  var version = Self.currentVersion

  /// A bookmark to the folder: security-scoped where possible, so access lasts across launches.
  var folderBookmark: Data?
  /// The folder's path when saved, in case the bookmark can't be read.
  var folderPath: String

  /// Open folders in the sidebar, relative to the folder.
  var expandedFolders: [String] = []
  /// The file in the editor, relative to the folder.
  var currentFile: String?
  /// Back and Forward, relative to the folder: older files oldest first, newer files next one first.
  var backList: [String] = []
  var forwardList: [String] = []
  /// Where the first visible line of the open file starts, as a character offset.
  var scrollPosition: Int?
  /// The cursor, or the selection, in the open file as character offsets. Kept apart from the scroll position,
  /// so a cursor that was off screen comes back off screen.
  var selection: FolderSelection?

  var sidebarWidth: Double = FolderPreferences.defaultSidebarWidth
  var isSidebarCollapsed = false

  /// The view mode from the Markdown View Modes extension: its button segment's icon name, the same in every language.
  var viewMode: String?

  /// The state's paths turned back into files and folders that still exist.
  struct Resolved: Equatable {
    var expandedFolders: [URL]
    var currentFile: URL?
    var history: FolderHistory
  }

  /// Turns the saved paths into URLs inside `root`, dropping any that no longer exist.
  func resolved(in root: URL, exists: (URL) -> Bool = FolderPaths.fileExists) -> Resolved {
    let toURL: (String) -> URL? = { path in
      guard let url = Self.url(for: path, in: root), exists(url) else {
        return nil
      }

      return url
    }

    let current = currentFile.flatMap(toURL)
    return Resolved(
      expandedFolders: expandedFolders.compactMap(toURL),
      currentFile: current,
      history: FolderHistory(
        backList: backList.compactMap(toURL),
        current: current,
        forwardList: forwardList.compactMap(toURL)
      )
    )
  }

  /// `url`'s path inside `root`, such as "projects/plan.md", or nil if it isn't inside.
  static func relativePath(of url: URL, in root: URL) -> String? {
    let path = FolderPaths.comparablePath(url)
    let rootPath = FolderPaths.comparablePath(root)
    let prefix = rootPath == "/" ? "/" : rootPath + "/"
    guard path.hasPrefix(prefix), path.count > prefix.count else {
      return nil
    }

    return String(path.dropFirst(prefix.count))
  }

  /// The file or folder at `path` inside `root`. Paths that would leave the folder are refused.
  static func url(for path: String, in root: URL) -> URL? {
    let components = path.split(separator: "/")
    guard !path.hasPrefix("/"), !components.isEmpty, !components.contains(where: { $0 == ".." || $0 == "." }) else {
      return nil
    }

    return FolderPaths.normalized(root.appending(path: path))
  }

  func encoded() -> Data? {
    try? JSONEncoder().encode(self)
  }

  static func decode(_ data: Data) -> Self? {
    guard let state = try? JSONDecoder().decode(Self.self, from: data), state.version <= currentVersion else {
      return nil
    }

    return state
  }
}

// MARK: - Bookmarks

extension FolderWindowState {
  /// A bookmark for `url`: security-scoped if the sandbox allows, otherwise a plain one that still follows moves.
  static func makeBookmark(for url: URL) -> Data? {
    if let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
      return data
    }

    return try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
  }

  /// The saved folder as it is now: found through the bookmark (which follows renames and moves on
  /// the same disk), else at the saved path. Nil when the folder is gone, in the Trash, or its disk isn't connected.
  func resolveFolder(fileExists: (URL) -> Bool = FolderPaths.fileExists) -> (url: URL, isSecurityScoped: Bool)? {
    if let folderBookmark {
      bookmarkLoop: for options: URL.BookmarkResolutionOptions in [[.withSecurityScope, .withoutUI, .withoutMounting], [.withoutUI, .withoutMounting]] {
        var isStale = false
        if let url = try? URL(resolvingBookmarkData: folderBookmark, options: options, relativeTo: nil, bookmarkDataIsStale: &isStale),
           fileExists(url) {
          // A bookmark follows a folder into the Trash; a trashed folder counts as gone,
          // so only a folder at the saved path (such as a new one with the same name) reopens
          guard !FolderPaths.isInTrash(url) else {
            break bookmarkLoop
          }

          return (FolderPaths.normalized(url), options.contains(.withSecurityScope))
        }
      }
    }

    let url = URL(filePath: folderPath, directoryHint: .isDirectory)
    return fileExists(url) ? (FolderPaths.normalized(url), false) : nil
  }

  /// True when `url` is outside the user's home folder, where the sandbox needs a bookmark to reach it.
  static func isOutsideHomeFolder(_ url: URL) -> Bool {
    guard let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir else {
      return false
    }

    return !FolderPaths.isWithin(url, folder: URL(filePath: String(cString: home), directoryHint: .isDirectory))
  }
}

/// A cursor or selection: where it started and where it ends, as character offsets. Equal for a plain cursor.
struct FolderSelection: Codable, Equatable {
  var anchor: Int
  var head: Int
}
