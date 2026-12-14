//
//  FolderScanner.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import Foundation

struct FolderScanResult: Sendable {
  let root: FolderNode
  let fileCount: Int

  /// True when the scan stopped at the file limit, so some files aren't listed.
  let isTruncated: Bool
}

/**
 Builds the sidebar tree for a folder: every markdown file inside it, recursively.

 The walk visits folders in display order (folders first, then files, sorted like Finder),
 so when the file limit is reached, the files left out are the ones at the bottom of the list.

 Safe to call off the main thread.
 */
enum FolderScanner {
  static let markdownExtensions: Set<String> = ["md", "markdown", "mdown"]
  static let skippedFolderNames: Set<String> = ["node_modules"]
  static let defaultFileLimit = 5_000

  /// Throws only when the folder itself can't be read. Unreadable subfolders are left out.
  ///
  /// Folders with no markdown files are left out, except those in `keptFolders`, such as folders just made in the window.
  static func scan(_ rootURL: URL, fileLimit: Int = defaultFileLimit, keptFolders: Set<URL> = []) throws -> FolderScanResult {
    var budget = fileLimit
    var isTruncated = false
    let keptPaths = Set(keptFolders.map(FolderPaths.comparablePath))

    let rootEntries = try entries(in: rootURL)
    let children = walk(rootEntries, keptPaths: keptPaths, budget: &budget, isTruncated: &isTruncated)
    let root = FolderNode(url: rootURL, name: rootURL.lastPathComponent, kind: .folder, children: children)

    return FolderScanResult(root: root, fileCount: fileLimit - budget, isTruncated: isTruncated)
  }

  static func isMarkdownFile(name: String) -> Bool {
    markdownExtensions.contains((name as NSString).pathExtension.lowercased())
  }
}

// MARK: - Private

private extension FolderScanner {
  struct Entry {
    let url: URL
    let name: String
    let isFolder: Bool
  }

  static let resourceKeys: [URLResourceKey] = [
    .isDirectoryKey,
    .isRegularFileKey,
    .isSymbolicLinkKey,
    .isPackageKey,
  ]

  static func entries(in folderURL: URL) throws -> [Entry] {
    let urls = try FileManager.default.contentsOfDirectory(
      at: folderURL,
      includingPropertiesForKeys: resourceKeys,
      options: [.skipsHiddenFiles, .skipsPackageDescendants]
    )

    return urls.compactMap { url in
      guard let values = try? url.resourceValues(forKeys: Set(resourceKeys)) else {
        return nil
      }

      let name = url.lastPathComponent
      if values.isDirectory == true {
        // Packages (such as .textbundle) look like single files in Finder,
        // and symbolic links to folders could loop forever, so neither is entered
        guard values.isPackage != true, values.isSymbolicLink != true else {
          return nil
        }

        guard !skippedFolderNames.contains(name.lowercased()) else {
          return nil
        }

        return Entry(url: url, name: name, isFolder: true)
      }

      guard values.isRegularFile == true || values.isSymbolicLink == true, isMarkdownFile(name: name) else {
        return nil
      }

      // A symbolic link must point at a real file to be listed
      if values.isSymbolicLink == true {
        let target = url.resolvingSymlinksInPath()
        guard (try? target.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else {
          return nil
        }
      }

      return Entry(url: url, name: name, isFolder: false)
    }
  }

  static func walk(_ entries: [Entry], keptPaths: Set<String>, budget: inout Int, isTruncated: inout Bool) -> [FolderNode] {
    let folders = entries.filter { $0.isFolder }.sorted(by: finderOrder)
    let files = entries.filter { !$0.isFolder }.sorted(by: finderOrder)
    var nodes: [FolderNode] = []

    for folder in folders {
      guard budget > 0 else {
        isTruncated = true
        break
      }

      // An unreadable subfolder is left out rather than failing the whole scan
      guard let subEntries = try? self.entries(in: folder.url) else {
        continue
      }

      let children = walk(subEntries, keptPaths: keptPaths, budget: &budget, isTruncated: &isTruncated)
      if !children.isEmpty || keptPaths.contains(FolderPaths.comparablePath(folder.url)) {
        nodes.append(FolderNode(url: folder.url, name: folder.name, kind: .folder, children: children))
      }
    }

    for file in files {
      guard budget > 0 else {
        isTruncated = true
        break
      }

      budget -= 1
      nodes.append(FolderNode(url: file.url, name: file.name, kind: .file, children: []))
    }

    return nodes
  }

  /// Finder's order: ignores case and accents, and sorts numbers by value ("note 2" before "note 10").
  static func finderOrder(_ lhs: Entry, _ rhs: Entry) -> Bool {
    lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
  }
}
