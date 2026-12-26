import CoreGraphics
import Foundation

enum MenuBarIcon: String, CaseIterable, Equatable {
  case chevron
  case dots
  case fold
  case grid
  case ice
  case arrowLeft

  var title: String {
    switch self {
    case .chevron: "下箭头"
    case .dots: "三点"
    case .fold: "折叠线"
    case .grid: "四宫格"
    case .ice: "冰晶"
    case .arrowLeft: "左箭头"
    }
  }

  func symbolName(isOpen: Bool, isActive: Bool) -> String {
    switch self {
    case .chevron:
      if isOpen { return "chevron.up" }
      return isActive ? "chevron.down.circle.fill" : "chevron.down"
    case .dots:
      if isOpen || isActive { return "ellipsis.circle.fill" }
      return "ellipsis.circle"
    case .fold:
      if isOpen || isActive { return "line.3.horizontal.decrease.circle.fill" }
      return "line.3.horizontal.decrease"
    case .grid:
      if isOpen || isActive { return "square.grid.2x2.fill" }
      return "square.grid.2x2"
    case .ice:
      if isOpen { return "snowflake.circle.fill" }
      return isActive ? "snowflake" : "sparkle"
    case .arrowLeft:
      if isOpen { return "chevron.right" }
      return isActive ? "chevron.left.circle.fill" : "chevron.left"
    }
  }
}

enum AutoReturnDelay: Int, CaseIterable, Equatable {
  case off = 0
  case sec3 = 3
  case sec5 = 5
  case sec10 = 10
  case sec15 = 15

  var title: String {
    switch self {
    case .off: "关闭"
    case .sec3: "3 秒"
    case .sec5: "5 秒"
    case .sec10: "10 秒"
    case .sec15: "15 秒"
    }
  }

  static func clamp(_ raw: Int) -> AutoReturnDelay {
    AutoReturnDelay(rawValue: raw) ?? .sec5
  }
}

struct AppearanceConfig: Equatable {
  var menuBarIcon: MenuBarIcon = .chevron
  var showCountBadge: Bool = false
  var animateTransitions: Bool = true
  var captureLiveIcons: Bool = true
  var showFocusProxy: Bool = true
  var hideMenuBarIcon: Bool = false

  func statusItemTitle(
    active: Bool, hiddenCount: Int, activePageIndex: Int = 0, pageCount: Int = 2
  ) -> String {
    guard showCountBadge else { return "" }
    if activePageIndex > 0 {
      return pageCount > 2 ? " \(activePageIndex + 1)" : ""
    }
    return (active && hiddenCount > 0) ? " \(hiddenCount)" : ""
  }

  func statusItemTooltip(
    enabled: Bool, active: Bool, hiddenCount: Int, activePageIndex: Int = 0,
    activePageName: String = ""
  ) -> String {
    if activePageIndex > 0 {
      let label = activePageName.isEmpty ? "第 \(activePageIndex + 1) 页" : activePageName
      return "FoldBar · 当前：\(label)（滚动或点击翻页，右键管理）"
    }
    if active && hiddenCount > 0 {
      return "FoldBar · 已收纳 \(hiddenCount) 个图标（滚动或点击翻页，右键管理）"
    }
    if enabled {
      return "FoldBar · 等待收纳就绪（点击打开设置，右键管理）"
    }
    return "FoldBar · 未开启收纳（点击打开设置，右键管理）"
  }
}

enum MenuBarCrop {
  static func isValidMenuBarFrame(
    _ frame: CGRect, displayFrame: CGRect, maxBarHeight: CGFloat = 64
  ) -> Bool {
    guard frame.minX.isFinite, frame.minY.isFinite, frame.width.isFinite, frame.height.isFinite,
      displayFrame.minX.isFinite, displayFrame.minY.isFinite,
      displayFrame.width.isFinite, displayFrame.height.isFinite
    else { return false }
    guard frame.width >= 8, frame.height >= 8, frame.width <= 360, frame.height <= maxBarHeight
    else { return false }
    guard displayFrame.intersects(frame) else { return false }
    return frame.minY >= displayFrame.minY - 4 && frame.maxY <= displayFrame.minY + maxBarHeight + 8
  }

  static func pixelCropRect(
    itemFrame: CGRect,
    displayFrame: CGRect,
    stripWidthPx: Int,
    stripHeightPx: Int,
    scale: CGFloat
  ) -> CGRect? {
    guard scale.isFinite, scale > 0, stripWidthPx > 0, stripHeightPx > 0 else { return nil }
    guard isValidMenuBarFrame(itemFrame, displayFrame: displayFrame) else { return nil }
    let localX = itemFrame.minX - displayFrame.minX
    let localY = itemFrame.minY - displayFrame.minY
    let raw = CGRect(
      x: floor(localX * scale),
      y: floor(localY * scale),
      width: ceil(itemFrame.width * scale),
      height: ceil(itemFrame.height * scale)
    )
    let bounds = CGRect(x: 0, y: 0, width: CGFloat(stripWidthPx), height: CGFloat(stripHeightPx))
    let clamped = raw.intersection(bounds)
    guard !clamped.isNull, clamped.width >= 4, clamped.height >= 4 else { return nil }
    return clamped
  }
}

enum SettingsSection: String, CaseIterable, Identifiable, Equatable {
  case general
  case icons
  case appearance
  case permissions

  var id: String { rawValue }

  var title: String {
    switch self {
    case .general: "通用与模式"
    case .icons: "菜单栏布局"
    case .appearance: "外观与菜单栏"
    case .permissions: "权限与诊断"
    }
  }

  var symbolName: String {
    switch self {
    case .general: "gearshape.fill"
    case .icons: "menubar.rectangle"
    case .appearance: "paintbrush.fill"
    case .permissions: "checkmark.shield.fill"
    }
  }
}

enum IconFilter {
  static func matches(name: String, bundle: String, query: String) -> Bool {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return true }
    let needle = trimmed.lowercased()
    return name.lowercased().contains(needle) || bundle.lowercased().contains(needle)
  }
}
