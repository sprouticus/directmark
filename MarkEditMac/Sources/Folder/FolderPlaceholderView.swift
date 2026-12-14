//
//  FolderPlaceholderView.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import SwiftUI

/// The right side of a folder window before a file is picked.
struct FolderPlaceholderView: View {
  var body: some View {
    ContentUnavailableView {
      Label(FolderStrings.placeholderTitle, systemImage: "doc.text")
    } description: {
      Text(FolderStrings.placeholderMessage)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
