//
//  FolderFileOperations.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import Foundation

/**
 Making, renaming and trashing files and folders for the sidebar's right-click menu.

 Moves and trashing go through file coordination, so open documents (here or in other apps) hear about them
 and follow the file. Coordination runs off the main thread, because a document may need the main thread
 to let go of its file.
 */
enum FolderFileOperations {
  /// What a typed name means for a rename.
  enum RenameCheck: Equatable {
    /// Nothing to do: the name is blank or unchanged.
    case unchanged

    /// The name can't be used; the message says why.
    case invalid(String)

    /// A file's extension changes to a non-markdown one, so it would leave the sidebar: ask first.
    case confirmExtension(typedName: String, keptName: String, newExtension: String, oldExtension: String)

    /// Ready to rename to this name.
    case ready(String)
  }

  static let untitledFileName = "Untitled"
  static let untitledFolderName = "untitled folder"

  /// `base.ext` in `folder`, or `base 2.ext`, `base 3.ext` and so on, whichever is free first.
  static func uniqueURL(base: String, pathExtension: String?, in folder: URL) -> URL {
    for number in 1... {
      let stem = number == 1 ? base : "\(base) \(number)"
      let name = pathExtension.map { "\(stem).\($0)" } ?? stem
      let url = folder.appending(path: name, directoryHint: pathExtension == nil ? .isDirectory : .notDirectory)
      if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
        return url
      }
    }

    fatalError("Ran out of numbers for a new name")
  }

  /// Makes an empty markdown file named Untitled (or Untitled 2…) in `folder`.
  static func createFile(in folder: URL, pathExtension: String) throws -> URL {
    let url = uniqueURL(base: untitledFileName, pathExtension: pathExtension, in: folder)
    try Data().write(to: url, options: .withoutOverwriting)
    return url
  }

  /// Makes a folder named "untitled folder" (or "untitled folder 2"…) in `folder`.
  static func createFolder(in folder: URL) throws -> URL {
    let url = uniqueURL(base: untitledFolderName, pathExtension: nil, in: folder)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    return url
  }

  /// Works out what renaming `url` to `typed` should do, before touching the disk.
  static func checkRename(of url: URL, isFolder: Bool, to typed: String) -> RenameCheck {
    let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name != url.lastPathComponent else {
      return .unchanged
    }

    guard !name.contains("/"), !name.contains(":") else {
      return .invalid(FolderStrings.renameInvalidCharacters)
    }

    guard !name.hasPrefix(".") else {
      return .invalid(FolderStrings.renameHiddenName)
    }

    guard !isFolder else {
      return .ready(name)
    }

    let oldExtension = url.pathExtension
    let newExtension = (name as NSString).pathExtension

    // A name typed without an extension keeps the old one
    if newExtension.isEmpty {
      let kept = oldExtension.isEmpty ? name : "\(name).\(oldExtension)"
      return kept == url.lastPathComponent ? .unchanged : .ready(kept)
    }

    if FolderScanner.isMarkdownFile(name: name) {
      return .ready(name)
    }

    let stem = (name as NSString).deletingPathExtension
    let kept = oldExtension.isEmpty ? stem : "\(stem).\(oldExtension)"
    return .confirmExtension(typedName: name, keptName: kept, newExtension: newExtension, oldExtension: oldExtension)
  }

  /**
   Moves or renames an item with file coordination, so open documents follow it.

   Fails if something else already has the new name, except when only the letter case changes.
   */
  static func move(_ source: URL, to destination: URL) async throws {
    if FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)), !isSameItem(source, destination) {
      throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: destination.path(percentEncoded: false)])
    }

    try await Task.detached(priority: .userInitiated) {
      let coordinator = NSFileCoordinator()
      var coordinationError: NSError?
      var moveError: Error?

      coordinator.coordinate(
        writingItemAt: source,
        options: .forMoving,
        writingItemAt: destination,
        options: .forReplacing,
        error: &coordinationError
      ) { from, to in
        do {
          coordinator.item(at: from, willMoveTo: to)
          try FileManager.default.moveItem(at: from, to: to)
          coordinator.item(at: from, didMoveTo: to)
        } catch {
          moveError = error
        }
      }

      if let error = coordinationError ?? moveError {
        throw error
      }
    }.value
  }

  /// Moves an item to the Trash with file coordination. Returns where it ended up in the Trash.
  @discardableResult
  static func trash(_ url: URL) async throws -> URL? {
    try await Task.detached(priority: .userInitiated) {
      let coordinator = NSFileCoordinator()
      var coordinationError: NSError?
      var trashError: Error?
      var trashedURL: URL?

      coordinator.coordinate(writingItemAt: url, options: .forMoving, error: &coordinationError) { from in
        do {
          var resulting: NSURL?
          try FileManager.default.trashItem(at: from, resultingItemURL: &resulting)
          trashedURL = resulting as URL?

          if let trashedURL {
            coordinator.item(at: from, didMoveTo: trashedURL)
          }
        } catch {
          trashError = error
        }
      }

      if let error = coordinationError ?? trashError {
        throw error
      }

      return trashedURL
    }.value
  }

  /// Everything inside a folder, hidden items such as .DS_Store included. Zero only for a folder with nothing at all in it.
  static func itemCount(in folder: URL) -> Int {
    let enumerator = FileManager.default.enumerator(
      at: folder,
      includingPropertiesForKeys: nil,
      options: [.skipsPackageDescendants]
    )

    var count = 0
    while enumerator?.nextObject() != nil {
      count += 1
    }

    return count
  }

  /// True when both URLs name the same item on disk, such as "notes.md" and "Notes.md" on a case-insensitive disk.
  static func isSameItem(_ lhs: URL, _ rhs: URL) -> Bool {
    let key: Set<URLResourceKey> = [.fileResourceIdentifierKey]
    guard let left = try? lhs.resourceValues(forKeys: key).fileResourceIdentifier,
          let right = try? rhs.resourceValues(forKeys: key).fileResourceIdentifier else {
      return false
    }

    return left.isEqual(right)
  }
}
