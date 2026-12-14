//
//  FolderSidebarView.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import SwiftUI

/**
 The folder window's sidebar: a header with the folder name and file count, then the file tree.

 A single click on a file calls `openFile`. Arrow keys only move the selection; Return opens the
 selected file, or opens and closes the selected folder.
 */
struct FolderSidebarView: View {
  @Bindable var session: FolderSession
  let openFile: (URL) -> Void

  var body: some View {
    switch session.state {
    case .loading:
      FolderLoadingView()
    case .failed(let message):
      ContentUnavailableView {
        Label(FolderStrings.cannotOpenTitle, systemImage: "exclamationmark.triangle")
      } description: {
        Text(message)
      }
    case .loaded(let result):
      if result.root.children.isEmpty {
        ContentUnavailableView {
          Label(FolderStrings.noFilesTitle, systemImage: "doc.text")
        } description: {
          Text(FolderStrings.noFilesMessage)
        }
      } else {
        treeList(result)
      }
    }
  }
}

// MARK: - Private

private extension FolderSidebarView {
  func treeList(_ result: FolderScanResult) -> some View {
    List(selection: $session.selection) {
      Section {
        FolderTreeRows(nodes: result.root.children, session: session, openFile: openFile)
      } header: {
        HStack {
          Text(session.folderName.uppercased())
            .lineLimit(1)
            .truncationMode(.middle)
          Spacer()
          Text(FolderStrings.fileCount(result.fileCount))
            .fontWeight(.regular)
        }
      }
    }
    .listStyle(.sidebar)
    .contextMenu(forSelectionType: URL.self) { _ in
      // Milestone 4 adds the right-click menu here
    } primaryAction: { urls in
      // Return (and double-click) on the selected row
      guard let url = urls.first, let node = session.node(for: url) else {
        return
      }

      if node.isFolder {
        session.toggleExpanded(url)
      } else {
        openFile(url)
      }
    }
    .safeAreaInset(edge: .bottom) {
      if result.isTruncated {
        Text(FolderStrings.truncatedNotice(limit: FolderScanner.defaultFileLimit))
          .font(.callout)
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity)
          .padding(8)
      }
    }
  }
}

/// The rows for one level of the tree. Folders nest another `FolderTreeRows` inside.
private struct FolderTreeRows: View {
  let nodes: [FolderNode]
  @Bindable var session: FolderSession
  let openFile: (URL) -> Void

  var body: some View {
    ForEach(nodes) { node in
      if node.isFolder {
        DisclosureGroup(isExpanded: expansion(of: node)) {
          Self(nodes: node.children, session: session, openFile: openFile)
        } label: {
          FolderRowLabel(node: node)
            .simultaneousGesture(TapGesture().onEnded {
              session.toggleExpanded(node.url)
            })
        }
        .tag(node.url)
      } else {
        FolderRowLabel(node: node)
          // A tap gesture, unlike a selection change, also fires when the row is already selected
          .simultaneousGesture(TapGesture().onEnded {
            openFile(node.url)
          })
          .tag(node.url)
      }
    }
  }

  func expansion(of node: FolderNode) -> Binding<Bool> {
    Binding {
      session.isExpanded(node.url)
    } set: {
      session.setExpanded(node.url, $0)
    }
  }
}

private struct FolderRowLabel: View {
  let node: FolderNode

  var body: some View {
    Label {
      Text(node.name)
        .lineLimit(1)
        .truncationMode(.middle)
    } icon: {
      Image(systemName: node.isFolder ? "folder" : "doc.text")
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(Rectangle())
    .help(node.name)
  }
}

/// Shows a spinner only if scanning takes long enough to notice, so fast scans don't flicker.
private struct FolderLoadingView: View {
  @State private var isVisible = false

  var body: some View {
    VStack(spacing: 8) {
      if isVisible {
        ProgressView()
          .controlSize(.small)
        Text(FolderStrings.loading)
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task {
      try? await Task.sleep(for: .milliseconds(250))
      isVisible = true
    }
  }
}
