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

  var body: some View {
    switch status {
    case .loading:
      FolderLoadingView()
    case .failed(let message):
      ContentUnavailableView {
        Label(FolderStrings.cannotOpenTitle, systemImage: "exclamationmark.triangle")
      } description: {
        Text(message)
      }
    case .noFiles:
      ContentUnavailableView {
        Label(FolderStrings.noFilesTitle, systemImage: "doc.text")
      } description: {
        Text(FolderStrings.noFilesMessage)
      }
    case .noMatches:
      ContentUnavailableView {
        Label(FolderStrings.noMatchesTitle, systemImage: "magnifyingglass")
      } description: {
        Text(FolderStrings.noMatchesMessage)
      }
    }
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
