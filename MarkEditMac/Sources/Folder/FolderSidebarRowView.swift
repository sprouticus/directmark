//
//  FolderSidebarRowView.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit

/// A sidebar row whose selection is the theme's accent, whether or not the sidebar has the keyboard focus.
final class FolderSidebarRowView: NSTableRowView {
  static let identifier = NSUserInterfaceItemIdentifier("FolderSidebarRowView")

  var palette: FolderPalette? {
    didSet {
      if palette != oldValue {
        needsDisplay = true
      }
    }
  }

  override var isEmphasized: Bool {
    get { true }
    set { super.isEmphasized = newValue }
  }

  override var interiorBackgroundStyle: NSView.BackgroundStyle {
    isSelected ? .emphasized : .normal
  }

  override func drawSelection(in dirtyRect: NSRect) {
    guard let palette else {
      return super.drawSelection(in: dirtyRect)
    }

    let rect = bounds.insetBy(dx: 10, dy: 0)
    palette.selectionColor.setFill()
    NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
  }
}

/// A rounded, theme-colored field holding the sidebar's filter field, as in the mockup.
final class FolderFieldContainer: NSView {
  let field: NSSearchField

  init(field: NSSearchField) {
    self.field = field
    super.init(frame: .zero)

    // Without the system border, the field needs its own room for the magnifying glass and clear button
    let cell = FolderSearchFieldCell(textCell: "")
    cell.isEditable = true
    cell.isSelectable = true
    cell.isScrollable = true
    cell.wraps = false
    cell.usesSingleLineMode = true
    field.cell = cell
    field.isBordered = false
    field.isBezeled = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.translatesAutoresizingMaskIntoConstraints = false
    addSubview(field)

    NSLayoutConstraint.activate([
      heightAnchor.constraint(equalToConstant: 28),
      field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
      field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
      field.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override var allowsVibrancy: Bool {
    false
  }

  private(set) var fillColor: NSColor?
  private var strokeColor: NSColor?

  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
    fillColor?.setFill()
    path.fill()
    strokeColor?.setStroke()
    path.lineWidth = 1
    path.stroke()
  }

  func apply(_ palette: FolderPalette, placeholder: String) {
    fillColor = palette.fieldColor
    strokeColor = palette.borderColor
    needsDisplay = true
    field.textColor = palette.textColor
    field.placeholderAttributedString = NSAttributedString(
      string: placeholder,
      attributes: [
        .foregroundColor: palette.placeholderTextColor,
        .font: field.font ?? .systemFont(ofSize: NSFont.systemFontSize),
      ]
    )
  }
}

/// A view that keeps its subviews out of the sidebar's vibrancy, so theme colors draw exactly.
final class FolderSolidBackgroundView: NSView {
  var color: NSColor? {
    didSet {
      needsDisplay = true
    }
  }

  override var isOpaque: Bool {
    color?.alphaComponent == 1
  }

  override func draw(_ dirtyRect: NSRect) {
    color?.setFill()
    dirtyRect.fill()
  }

  override var allowsVibrancy: Bool {
    false
  }
}

/// A borderless search field cell that keeps the magnifying glass and clear button clear of the text.
private final class FolderSearchFieldCell: NSSearchFieldCell {
  private static let buttonWidth: Double = 22

  override func searchButtonRect(forBounds rect: NSRect) -> NSRect {
    NSRect(x: rect.minX + 2, y: rect.minY, width: Self.buttonWidth, height: rect.height)
  }

  override func cancelButtonRect(forBounds rect: NSRect) -> NSRect {
    NSRect(x: rect.maxX - Self.buttonWidth - 2, y: rect.minY, width: Self.buttonWidth, height: rect.height)
  }

  override func searchTextRect(forBounds rect: NSRect) -> NSRect {
    let inset = Self.buttonWidth + 4
    return NSRect(x: rect.minX + inset, y: rect.minY, width: max(0, rect.width - inset * 2), height: rect.height)
  }

  // Without a bezel, the cell hands the field editor the whole field, so typing would run under the magnifying glass
  override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
    super.edit(withFrame: searchTextRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
  }

  override func select(
    withFrame rect: NSRect,
    in controlView: NSView,
    editor textObj: NSText,
    delegate: Any?,
    start selStart: Int,
    length selLength: Int
  ) {
    super.select(
      withFrame: searchTextRect(forBounds: rect),
      in: controlView,
      editor: textObj,
      delegate: delegate,
      start: selStart,
      length: selLength
    )
  }
}
