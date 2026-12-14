//
//  FolderStatusBar.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import MarkEditKit

/**
 The bar across the bottom of a folder window's editor pane.

 On the left: whether the file is saved, its words and lines, and MarkEdit's line-and-column label,
 which opens Go to Line when clicked. On the right: the theme and whether it's light or dark.
 With no file open, only the theme shows. Colors come from the folder palette: the title-bar strip's fill,
 a border on top, and the secondary text color.
 */
final class FolderStatusBar: NSView {
  static let height: Double = 28

  var palette: FolderPalette = .current {
    didSet {
      applyPalette()
    }
  }

  /// Runs when the line-and-column label is clicked.
  var onGotoLine: (() -> Void)?

  private(set) var saveText = ""
  private(set) var countText = ""
  private(set) var lineColumnText = ""
  private(set) var themeText = ""

  private let saveDot = FolderStatusDot()
  private let saveLabel = FolderStatusBar.makeLabel()
  private let wordsLabel = FolderStatusBar.makeLabel()
  private let linesLabel = FolderStatusBar.makeLabel()
  private let lineColumnButton = NSButton(title: "", target: nil, action: nil)
  private let themeLabel = FolderStatusBar.makeLabel()
  private lazy var fileItems = NSStackView(views: [saveGroup, wordsLabel, linesLabel, lineColumnButton])
  private lazy var saveGroup = NSStackView(views: [saveDot, saveLabel])

  private enum Layout {
    static let inset: Double = 16
    static let spacing: Double = 16
    static let dotSize: Double = 7
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
  }

  override init(frame frameRect: CGRect) {
    super.init(frame: frameRect)
    setUp()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override var isOpaque: Bool {
    true
  }

  override var allowsVibrancy: Bool {
    false
  }

  override func draw(_ dirtyRect: CGRect) {
    palette.chromeColor.setFill()
    bounds.fill()

    palette.borderColor.setFill()
    CGRect(x: 0, y: isFlipped ? 0 : bounds.maxY - 1, width: bounds.width, height: 1).fill()
  }

  /// Saved or Edited, with a green or orange dot.
  func update(isEdited: Bool) {
    saveText = isEdited ? FolderStrings.editedStatus : FolderStrings.savedStatus
    saveLabel.stringValue = saveText
    saveDot.color = isEdited ? .systemOrange : .systemGreen
  }

  func update(words: Int, lines: Int) {
    wordsLabel.stringValue = FolderStrings.wordCount(words)
    linesLabel.stringValue = FolderStrings.lineCount(lines)
    countText = "\(wordsLabel.stringValue) · \(linesLabel.stringValue)"
  }

  /// MarkEdit's label: "Ln 3, Col 7", with the selection's length when text is selected. Nil hides it.
  func update(lineColumn info: LineColumnInfo?) {
    lineColumnText = info.map(Self.lineColumnTitle) ?? ""
    lineColumnButton.isHidden = info == nil
    lineColumnButton.attributedTitle = NSAttributedString(string: lineColumnText, attributes: [
      .font: Layout.font,
      .foregroundColor: palette.secondaryTextColor,
    ])
  }

  func update(themeName: String, isDark: Bool) {
    themeText = "\(themeName) · \(isDark ? FolderStrings.darkMode : FolderStrings.lightMode)"
    themeLabel.stringValue = themeText
  }

  /// The colors the bar's words are drawn in, for contrast checks.
  var textColors: [NSColor] {
    let buttonColor = lineColumnButton.attributedTitle.length > 0
      ? lineColumnButton.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
      : palette.secondaryTextColor
    return [saveLabel, wordsLabel, linesLabel, themeLabel].compactMap(\.textColor) + [buttonColor].compactMap { $0 }
  }

  var isShowingFileItems: Bool {
    !fileItems.isHidden
  }

  var isShowingLineColumn: Bool {
    !lineColumnButton.isHidden
  }

  /// With no file open, only the theme shows.
  func showFileItems(_ shown: Bool) {
    fileItems.isHidden = !shown
  }

  /// The words in the same form as MarkEdit's label, which isn't localized.
  static func lineColumnTitle(_ info: LineColumnInfo) -> String {
    let lineColumn = "Ln \(info.lineNumber), Col \(info.columnText.count + 1)"
    return info.selectionText.isEmpty ? lineColumn : "\(lineColumn) (\(info.selectionText.count))"
  }
}

// MARK: - Accessibility

extension FolderStatusBar {
  override func isAccessibilityElement() -> Bool {
    false
  }

  override func accessibilityRole() -> NSAccessibility.Role? {
    .group
  }

  override func accessibilityLabel() -> String? {
    FolderStrings.statusBarAccessibilityLabel
  }
}

// MARK: - Private

private extension FolderStatusBar {
  static func makeLabel() -> NSTextField {
    let label = NSTextField(labelWithString: "")
    label.font = Layout.font
    label.lineBreakMode = .byTruncatingTail
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return label
  }

  func setUp() {
    saveDot.translatesAutoresizingMaskIntoConstraints = false
    saveDot.setAccessibilityElement(false)
    NSLayoutConstraint.activate([
      saveDot.widthAnchor.constraint(equalToConstant: Layout.dotSize),
      saveDot.heightAnchor.constraint(equalToConstant: Layout.dotSize),
    ])

    saveGroup.orientation = .horizontal
    saveGroup.spacing = 6
    saveGroup.alignment = .centerY

    lineColumnButton.isBordered = false
    lineColumnButton.target = self
    lineColumnButton.action = #selector(gotoLine(_:))
    lineColumnButton.toolTip = Localized.Document.gotoLineLabel
    lineColumnButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    fileItems.orientation = .horizontal
    fileItems.spacing = Layout.spacing
    fileItems.alignment = .centerY
    fileItems.setHuggingPriority(.defaultHigh, for: .horizontal)

    themeLabel.alignment = .right
    themeLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

    for view in [fileItems, themeLabel] {
      view.translatesAutoresizingMaskIntoConstraints = false
      addSubview(view)
    }

    NSLayoutConstraint.activate([
      fileItems.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.inset),
      fileItems.centerYAnchor.constraint(equalTo: centerYAnchor),
      themeLabel.leadingAnchor.constraint(greaterThanOrEqualTo: fileItems.trailingAnchor, constant: Layout.spacing),
      themeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.inset),
      themeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])

    update(isEdited: false)
    update(words: 0, lines: 1)
    update(lineColumn: nil)
    applyPalette()
  }

  func applyPalette() {
    for label in [saveLabel, wordsLabel, linesLabel, themeLabel] {
      label.textColor = palette.secondaryTextColor
    }

    lineColumnButton.attributedTitle = NSAttributedString(string: lineColumnText, attributes: [
      .font: Layout.font,
      .foregroundColor: palette.secondaryTextColor,
    ])

    needsDisplay = true
  }

  @objc func gotoLine(_ sender: Any?) {
    onGotoLine?()
  }
}

/// The save-state dot, drawn rather than layered so it shows in off-screen renders too.
private final class FolderStatusDot: NSView {
  var color: NSColor = .systemGreen {
    didSet {
      needsDisplay = true
    }
  }

  override func draw(_ dirtyRect: CGRect) {
    color.setFill()
    NSBezierPath(ovalIn: bounds).fill()
  }
}
