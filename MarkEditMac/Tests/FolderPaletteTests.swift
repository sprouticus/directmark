//
//  FolderPaletteTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import XCTest
@testable import MarkEdit

final class FolderPaletteTests: XCTestCase {
  /// Every built-in theme passes: text 4.5:1, folder icons 3:1. Prints the worst pair per theme and mode.
  func testEveryThemeMeetsContrastMinimums() {
    var rows = ["| Theme | Mode | Worst pair | Contrast | Secondary text | Selected row |", "| --- | --- | --- | --- | --- | --- |"]
    for theme in AppTheme.allCases {
      let palette = FolderPalette(theme: theme)
      for pair in palette.textPairs {
        XCTAssertGreaterThanOrEqual(
          pair.contrast,
          pair.minimumContrast,
          "\(theme.displayName) \(theme.isDark ? "Dark" : "Light"): \(pair.name) is \(String(format: "%.2f", pair.contrast))"
        )
      }

      let worst = palette.worstPair
      rows.append(
        "| \(theme.displayName) | \(theme.isDark ? "Dark" : "Light") | \(worst.name) | \(String(format: "%.2f", worst.contrast)) " +
        "| \(Int((palette.secondaryFraction * 100).rounded()))% \(palette.secondaryText) | \(palette.selection) on \(palette.selectionText) |"
      )
    }

    print("Folder window contrast, worst pair per theme:\n" + rows.joined(separator: "\n"))
  }

  func testStartingValuesMatchTheDesignNotes() {
    let light = FolderPalette(theme: .GitHubLight)
    XCTAssertEqual(light.sidebar.description, "#f0f1f1")
    XCTAssertEqual(light.chrome.description, "#f5f5f5")
    XCTAssertEqual(light.border.description, "#e0e0e1")
    XCTAssertEqual(light.field.description, "#ffffff")
    XCTAssertEqual(light.selection.description, "#0550ae")
    XCTAssertEqual(light.selectionText.description, "#ffffff")

    let dark = FolderPalette(theme: .Dracula)
    XCTAssertEqual(dark.sidebar.description, "#393a45")
    XCTAssertEqual(dark.chrome.description, "#343641")
    XCTAssertEqual(dark.border.description, "#4d4f58")
    XCTAssertEqual(dark.field.description, "#41434d")
    XCTAssertEqual(dark.selection.description, "#bd93f9")
    XCTAssertEqual(dark.selectionText.description, "#282a36")
  }

  func testAccentIsAdjustedOnlyWhereItFails() {
    XCTAssertEqual(FolderPalette(theme: .RosePineDawn).selection.description, "#45767f")
    XCTAssertEqual(FolderPalette(theme: .SolarizedLight).selection.description, "#2076b3")
    XCTAssertEqual(FolderPalette(theme: .SynthWave84).selection.description, "#fa3fb5")
    XCTAssertEqual(FolderPalette(theme: .SolarizedDark).selection.description, "#3c97d7")
    XCTAssertEqual(FolderPalette(theme: .NightOwl).selection.description, "#82b1ff")
  }

  func testSolarizedLightSecondaryTextIsBodyText() {
    let palette = FolderPalette(theme: .SolarizedLight)
    XCTAssertEqual(palette.secondaryText, palette.text)
  }

  func testMalformedPatternFallsBackToGitHub() {
    XCTAssertEqual(FolderPalette(colorPattern: ["red"], isDark: false), FolderPalette(theme: .GitHubLight))
    XCTAssertEqual(FolderPalette(colorPattern: [], isDark: true), FolderPalette(theme: .GitHubDark))
  }
}
