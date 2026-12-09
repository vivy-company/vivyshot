import AppKit

protocol SettingsToolbarTool: Identifiable, Equatable {
  var title: String { get }
  var symbolName: String { get }
  var dragRepresentation: String { get }
}

extension SettingsToolbarTool where Self: RawRepresentable {
  var dragRepresentation: String {
    "\(rawValue)"
  }
}

extension AnnotationTool: SettingsToolbarTool {}
extension RecordingTool: SettingsToolbarTool {}

private final class ReorderHandleGlyphView: NSView {
  var isActive = false {
    didSet { needsDisplay = true }
  }

  override init(frame frameRect: NSRect) {
    super.init(frame: CGRect(x: 0, y: 0, width: 18, height: 18))
    translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      widthAnchor.constraint(equalToConstant: 18),
      heightAnchor.constraint(equalToConstant: 18),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    let color = isActive ? NSColor.labelColor : NSColor.tertiaryLabelColor
    color.setFill()
    let lineWidth: CGFloat = 11
    let lineHeight: CGFloat = 1.5
    let spacing: CGFloat = 2
    let totalHeight = 4 * lineHeight + 3 * spacing
    let startX = (bounds.width - lineWidth) * 0.5
    let startY = (bounds.height - totalHeight) * 0.5
    for i in 0..<4 {
      let y = startY + CGFloat(i) * (lineHeight + spacing)
      NSBezierPath(roundedRect: CGRect(x: startX, y: y, width: lineWidth, height: lineHeight), xRadius: 0.75, yRadius: 0.75).fill()
    }
  }
}

/// Pure AppKit drag-and-drop reorderable list for screenshot and video toolbar tools.
@MainActor
final class SettingsToolbarReorderListView<Tool: SettingsToolbarTool>: NSView, NSTableViewDataSource, NSTableViewDelegate {
  private static var dragPasteboardType: NSPasteboard.PasteboardType {
    NSPasteboard.PasteboardType("com.vivyshot.settings.toolbar-tool-row")
  }

  private let displayedTools: [Tool]
  private let currentOrder: [Tool]
  private let isToolVisible: (Tool) -> Bool
  private let setToolVisible: (Tool, Bool) -> Void
  private let onMove: (IndexSet, Int) -> Void
  private let localizer: AppLocalizer

  private let tableView = NSTableView()
  private let rowHeightValue: CGFloat = 30

  init(
    displayedTools: [Tool],
    currentOrder: [Tool],
    localizer: AppLocalizer = AppLocalizer.shared,
    isToolVisible: @escaping (Tool) -> Bool,
    setToolVisible: @escaping (Tool, Bool) -> Void,
    onMove: @escaping (IndexSet, Int) -> Void
  ) {
    self.displayedTools = displayedTools
    self.currentOrder = currentOrder
    self.localizer = localizer
    self.isToolVisible = isToolVisible
    self.setToolVisible = setToolVisible
    self.onMove = onMove
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("tool"))
    column.resizingMask = .autoresizingMask
    tableView.addTableColumn(column)
    tableView.headerView = nil
    tableView.backgroundColor = .clear
    tableView.selectionHighlightStyle = .none
    tableView.intercellSpacing = NSSize(width: 0, height: 1)
    tableView.gridStyleMask = .solidHorizontalGridLineMask
    tableView.gridColor = NSColor(name: nil) { appearance in
      HairlineDividerView.groupedFormSeparatorColor(for: appearance)
    }
    tableView.rowHeight = rowHeightValue
    tableView.style = .plain
    tableView.usesAutomaticRowHeights = false
    tableView.registerForDraggedTypes([Self.dragPasteboardType])
    tableView.setDraggingSourceOperationMask(.move, forLocal: true)
    tableView.dataSource = self
    tableView.delegate = self
    tableView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(tableView)

    let totalHeight = max(rowHeightValue, CGFloat(displayedTools.count) * (rowHeightValue + 1))
    NSLayoutConstraint.activate([
      tableView.leadingAnchor.constraint(equalTo: leadingAnchor),
      tableView.trailingAnchor.constraint(equalTo: trailingAnchor),
      tableView.topAnchor.constraint(equalTo: topAnchor),
      tableView.bottomAnchor.constraint(equalTo: bottomAnchor),
      heightAnchor.constraint(equalToConstant: totalHeight),
    ])
    tableView.reloadData()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  func numberOfRows(in tableView: NSTableView) -> Int {
    displayedTools.count
  }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    guard displayedTools.indices.contains(row) else { return nil }
    let tool = displayedTools[row]

    let cell = NSView()
    let stack = NSStackView()
    stack.orientation = .horizontal
    stack.alignment = .centerY
    stack.spacing = 10
    stack.translatesAutoresizingMaskIntoConstraints = false
    cell.addSubview(stack)

    let icon = AppKitUI.makeSymbolImageView(tool.symbolName, pointSize: 13, weight: .regular, tintColor: .secondaryLabelColor)
    icon.widthAnchor.constraint(equalToConstant: 18).isActive = true

    let label = AppKitUI.makeLabel(tool.title, font: .systemFont(ofSize: 13), color: .labelColor)

    let checkbox = ClosureCheckbox(isOn: isToolVisible(tool)) { [setToolVisible] visible in
      setToolVisible(tool, visible)
    }

    let handle = ReorderHandleGlyphView()
    handle.toolTip = String(localized: "Drag to reorder", bundle: localizer.bundle)

    stack.addArrangedSubview(icon)
    stack.addArrangedSubview(label)
    stack.addArrangedSubview(AppKitUI.makeSpacer())
    stack.addArrangedSubview(checkbox)
    stack.addArrangedSubview(handle)

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
      stack.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
      stack.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
    ])
    return cell
  }

  func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
    let item = NSPasteboardItem()
    item.setString("\(row)", forType: Self.dragPasteboardType)
    return item
  }

  func tableView(
    _ tableView: NSTableView,
    validateDrop info: NSDraggingInfo,
    proposedRow row: Int,
    proposedDropOperation dropOperation: NSTableView.DropOperation
  ) -> NSDragOperation {
    if dropOperation == .on {
      tableView.setDropRow(row, dropOperation: .above)
    }
    return .move
  }

  func tableView(
    _ tableView: NSTableView,
    acceptDrop info: NSDraggingInfo,
    row destinationDisplayedIndex: Int,
    dropOperation: NSTableView.DropOperation
  ) -> Bool {
    guard let string = info.draggingPasteboard.string(forType: Self.dragPasteboardType),
          let sourceDisplayedIndex = Int(string),
          displayedTools.indices.contains(sourceDisplayedIndex)
    else {
      return false
    }

    let movingTool = displayedTools[sourceDisplayedIndex]
    guard let fromOrderIndex = currentOrder.firstIndex(of: movingTool) else {
      return false
    }

    let toOrderIndex: Int
    if destinationDisplayedIndex >= displayedTools.count {
      toOrderIndex = currentOrder.count
    } else {
      let targetTool = displayedTools[destinationDisplayedIndex]
      toOrderIndex = currentOrder.firstIndex(of: targetTool) ?? currentOrder.count
    }

    guard fromOrderIndex != toOrderIndex else {
      return false
    }

    onMove(IndexSet(integer: fromOrderIndex), toOrderIndex)
    return true
  }
}
