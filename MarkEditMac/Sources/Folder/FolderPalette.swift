//
//  FolderPalette.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit

/**
 The folder window's chrome colors, worked out from a theme's `colorPattern`
 (`[background, text, accent, keyword, string, comment]`), following handoff/design/README.md.

 Every color is a mix between the theme's background and text, plus the accent. Where the README's
 starting values fall short of 4.5:1, secondary text moves closer to the text color and the accent
 is darkened (or lightened) until they pass, so every theme stays readable.
 */
struct FolderPalette: Equatable {
  /// An sRGB color with 0–255 channels.
  struct RGB: Equatable, CustomStringConvertible {
    let red: Double
    let green: Double
    let blue: Double

    init(red: Double, green: Double, blue: Double) {
      self.red = red
      self.green = green
      self.blue = blue
    }

    /// From "#rrggbb"; nil for anything else.
    init?(hex: String) {
      let digits = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
      guard digits.count == 6, let value = UInt32(digits, radix: 16) else {
        return nil
      }

      red = Double((value >> 16) & 0xff)
      green = Double((value >> 8) & 0xff)
      blue = Double(value & 0xff)
    }

    static let black = Self(red: 0, green: 0, blue: 0)
    static let white = Self(red: 255, green: 255, blue: 255)

    var description: String {
      String(format: "#%02x%02x%02x", Int(red.rounded()), Int(green.rounded()), Int(blue.rounded()))
    }

    var nsColor: NSColor {
      NSColor(srgbRed: red.rounded() / 255, green: green.rounded() / 255, blue: blue.rounded() / 255, alpha: 1)
    }

    /// `fraction` of the way from this color to `other`, rounded to whole channels as a hex color would be.
    func mixed(with other: Self, _ fraction: Double) -> Self {
      Self(
        red: (red + (other.red - red) * fraction).rounded(),
        green: (green + (other.green - green) * fraction).rounded(),
        blue: (blue + (other.blue - blue) * fraction).rounded()
      )
    }

    /// WCAG relative luminance.
    var luminance: Double {
      func linear(_ channel: Double) -> Double {
        let value = channel / 255
        return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
      }

      return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG contrast ratio, from 1 to 21.
    func contrast(with other: Self) -> Double {
      let lighter = max(luminance, other.luminance)
      let darker = min(luminance, other.luminance)
      return (lighter + 0.05) / (darker + 0.05)
    }
  }

  /// One piece of text and what it sits on, for contrast checks.
  struct TextPair {
    let name: String
    let foreground: RGB
    let background: RGB
    /// 4.5 for text, 3 for icons.
    let minimumContrast: Double

    var contrast: Double {
      foreground.contrast(with: background)
    }
  }

  static let minimumTextContrast = 4.5
  static let minimumIconContrast = 3.0

  /// The steps secondary text takes toward the text color until it passes.
  static let secondaryTextSteps = [0.62, 0.75, 0.85, 0.9, 0.95, 1.0]

  let isDark: Bool

  /// The editor's own background.
  let background: RGB
  /// Body text: file names, the folder name, field text.
  let text: RGB
  /// The title-bar strip and the status bar.
  let chrome: RGB
  let sidebar: RGB
  /// Dividers between sidebar, editor, toolbar and status bar, and the filter field's outline.
  let border: RGB
  /// The filter field's fill.
  let field: RGB
  /// Placeholders, the empty states' messages, the status bar.
  let secondaryText: RGB
  /// The filter field's placeholder: secondary text, moved closer to the text color if the field needs it.
  let placeholderText: RGB
  /// How far `secondaryText` is from the background toward the text color.
  let secondaryFraction: Double
  /// The selected row's fill: the theme's accent, adjusted if needed to keep its text readable.
  let selection: RGB
  /// Text and icons on the selected row: the theme's background or text color, whichever contrasts more.
  let selectionText: RGB
  /// Folder icons: the same adjusted accent.
  let folderIcon: RGB

  init(colorPattern: [String], isDark: Bool) {
    let fallback = isDark ? AppTheme.GitHubDark.colorPattern : AppTheme.GitHubLight.colorPattern
    let colors = colorPattern.prefix(3).compactMap(RGB.init(hex:))
    let parsed = colors.count == 3 ? colors : fallback.prefix(3).compactMap(RGB.init(hex:))

    let background = parsed[0]
    let text = parsed[1]
    let accent = parsed[2]

    self.isDark = isDark
    self.background = background
    self.text = text
    chrome = background.mixed(with: text, isDark ? 0.06 : 0.045)
    sidebar = background.mixed(with: text, isDark ? 0.08 : 0.065)
    border = background.mixed(with: text, isDark ? 0.18 : 0.14)
    field = isDark ? background.mixed(with: text, 0.12) : background

    // Secondary text must pass on every surface it appears on. The filter field is lighter than the
    // sidebar in dark mode, so its placeholder takes its own step rather than graying out everything else.
    let fraction = Self.secondaryFraction(background: background, text: text, on: [sidebar, chrome, background])
    secondaryFraction = fraction
    secondaryText = background.mixed(with: text, fraction)
    placeholderText = background.mixed(with: text, max(fraction, Self.secondaryFraction(background: background, text: text, on: [field])))

    // Selected row: accent fill with whichever of background or text reads better on it
    let onAccent = accent.contrast(with: background) >= accent.contrast(with: text) ? background : text
    let away = onAccent.luminance > accent.luminance ? RGB.black : RGB.white
    var adjusted = accent
    var step = 0
    while adjusted.contrast(with: onAccent) < Self.minimumTextContrast && step < 20 {
      step += 1
      adjusted = accent.mixed(with: away, Double(step) * 0.05)
    }

    selection = adjusted
    selectionText = onAccent
    folderIcon = adjusted
  }

  init(theme: AppTheme) {
    self.init(colorPattern: theme.colorPattern, isDark: theme.isDark)
  }

  @MainActor static var current: Self {
    Self(theme: .current)
  }

  /// Every piece of text the folder window draws in these colors, and what it sits on.
  var textPairs: [TextPair] {
    let text = Self.minimumTextContrast
    let icon = Self.minimumIconContrast
    return [
      TextPair(name: "text on sidebar", foreground: self.text, background: sidebar, minimumContrast: text),
      TextPair(name: "text on title bar", foreground: self.text, background: chrome, minimumContrast: text),
      TextPair(name: "text in filter field", foreground: self.text, background: field, minimumContrast: text),
      TextPair(name: "text on editor background", foreground: self.text, background: background, minimumContrast: text),
      TextPair(name: "secondary on sidebar", foreground: secondaryText, background: sidebar, minimumContrast: text),
      TextPair(name: "secondary on status bar", foreground: secondaryText, background: chrome, minimumContrast: text),
      TextPair(name: "placeholder in filter field", foreground: placeholderText, background: field, minimumContrast: text),
      TextPair(name: "secondary on editor background", foreground: secondaryText, background: background, minimumContrast: text),
      TextPair(name: "selected row", foreground: selectionText, background: selection, minimumContrast: text),
      TextPair(name: "folder icon on sidebar", foreground: folderIcon, background: sidebar, minimumContrast: icon),
    ]
  }

  /// The first step toward the text color at which secondary text passes on all of `surfaces`.
  private static func secondaryFraction(background: RGB, text: RGB, on surfaces: [RGB]) -> Double {
    secondaryTextSteps.first { step in
      let candidate = background.mixed(with: text, step)
      return surfaces.allSatisfy { candidate.contrast(with: $0) >= minimumTextContrast }
    } ?? 1.0
  }

  /// The pair with the lowest contrast relative to its minimum.
  var worstPair: TextPair {
    textPairs.min { $0.contrast / $0.minimumContrast < $1.contrast / $1.minimumContrast } ?? textPairs[0]
  }
}

// MARK: - AppKit Colors

extension FolderPalette {
  var sidebarColor: NSColor { sidebar.nsColor }
  var chromeColor: NSColor { chrome.nsColor }
  var borderColor: NSColor { border.nsColor }
  var fieldColor: NSColor { field.nsColor }
  var textColor: NSColor { text.nsColor }
  var secondaryTextColor: NSColor { secondaryText.nsColor }
  var placeholderTextColor: NSColor { placeholderText.nsColor }
  var selectionColor: NSColor { selection.nsColor }
  var selectionTextColor: NSColor { selectionText.nsColor }
  var folderIconColor: NSColor { folderIcon.nsColor }
  var backgroundColor: NSColor { background.nsColor }
}
