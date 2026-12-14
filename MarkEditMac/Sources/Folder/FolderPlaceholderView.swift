//
//  FolderPlaceholderView.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import SwiftUI

/// The right side of a folder window until milestone 3 puts the editor there.
struct FolderPlaceholderView: View {
  var body: some View {
    ContentUnavailableView {
      Label(FolderStrings.placeholderTitle, systemImage: "sidebar.left")
    } description: {
      Text(FolderStrings.placeholderMessage)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
