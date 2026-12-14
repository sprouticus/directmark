//
//  FolderSidebarStatusView.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import SwiftUI

/// What the sidebar shows in place of the file list: while loading, on an error, or when there's nothing to list.
struct FolderSidebarStatusView: View {
  enum Status: Equatable {
    case loading
    case failed(String)
    case noFiles
    case noMatches
  }

  let status: Status
  var palette: FolderPalette?

  var body: some View {
    switch status {
    case .loading:
      FolderLoadingView(palette: palette)
    case .failed(let message):
      FolderEmptyStateView(symbol: "exclamationmark.triangle", title: FolderStrings.cannotOpenTitle, message: message, palette: palette)
    case .noFiles:
      FolderEmptyStateView(symbol: "doc.text", title: FolderStrings.noFilesTitle, message: FolderStrings.noFilesMessage, palette: palette)
    case .noMatches:
      FolderEmptyStateView(symbol: "magnifyingglass", title: FolderStrings.noMatchesTitle, message: FolderStrings.noMatchesMessage, palette: palette)
    }
  }
}

/// Shows a spinner only if scanning takes long enough to notice, so fast scans don't flicker.
private struct FolderLoadingView: View {
  let palette: FolderPalette?
  @State private var isVisible = false

  var body: some View {
    VStack(spacing: 8) {
      if isVisible {
        ProgressView()
          .controlSize(.small)
        Text(FolderStrings.loading)
          .foregroundStyle(palette.map { Color(nsColor: $0.secondaryTextColor) } ?? .secondary)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task {
      try? await Task.sleep(for: .milliseconds(250))
      isVisible = true
    }
  }
}
