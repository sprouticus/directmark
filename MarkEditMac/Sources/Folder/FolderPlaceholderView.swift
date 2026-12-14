//
//  FolderPlaceholderView.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import SwiftUI

/// The right side of a folder window before a file is picked.
struct FolderPlaceholderView: View {
  var palette: FolderPalette?

  var body: some View {
    FolderEmptyStateView(
      symbol: "doc.text",
      title: FolderStrings.placeholderTitle,
      message: FolderStrings.placeholderMessage,
      palette: palette
    )
    .background(palette.map { Color(nsColor: $0.backgroundColor) } ?? .clear)
  }
}

/// An icon, a title and a message, in the theme's colors: the folder window's empty and error states.
/// Laid out like `ContentUnavailableView`, whose system grays don't reach 4.5:1 on every theme's background.
struct FolderEmptyStateView: View {
  let symbol: String
  let title: String
  let message: String
  let palette: FolderPalette?

  var body: some View {
    VStack(spacing: 8) {
      Image(systemName: symbol)
        .font(.system(size: 32, weight: .regular))
        .foregroundStyle(secondaryColor)
        .padding(.bottom, 4)
        .accessibilityHidden(true)
      Text(title)
        .font(.title3.weight(.semibold))
        .foregroundStyle(textColor)
      Text(message)
        .font(.callout)
        .foregroundStyle(secondaryColor)
        .multilineTextAlignment(.center)
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .accessibilityElement(children: .combine)
  }

  private var textColor: Color {
    palette.map { Color(nsColor: $0.textColor) } ?? .primary
  }

  private var secondaryColor: Color {
    palette.map { Color(nsColor: $0.secondaryTextColor) } ?? .secondary
  }
}
