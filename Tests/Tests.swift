import CoreGraphics
import Foundation

@main struct Tests {
  static func main() {
    var n = 0
    func check(_ condition: Bool, line: Int = #line) {
      precondition(condition, "Test failed at line \(line)")
      n += 1
    }

    // Policy tests
    var l = Layout(["", "com.apple.clock", "one", "one", "two", Layout.own])
    check(l.order == ["one", "two"])
    l.move("two", -1)
    check(l.order == ["two", "one"])
    l.move("two", -1)
    check(l.order == ["two", "one"])
    l.toggle("two")
    check(l.order == ["one"])
    l.toggle("com.apple.extra")
    check(l.order == ["one"])
    l.toggle("new")
    check(l.order == ["one", "new"])
    for x in 0..<16 {
      let result = l.allowList(
        running: ["one", "other", "com.apple.foo"], detected: ["one", "new"], enabled: x & 1 > 0,
        trusted: x & 2 > 0, conflict: x & 4 > 0, installed: x & 8 > 0)
      check((result != nil) == (x == 11))
      if let allow = result {
        check(
          allow.contains(Layout.own) && !allow.contains("one") && allow.contains("other")
            && allow.contains("com.apple.foo"))
      }
    }
    check(
      l.allowList(
        running: ["one"], detected: [], enabled: true, trusted: true, conflict: false,
        installed: true) == nil)
    var wheel = WheelGate()
    check(!wheel.accept(time: 0, delta: 1, onBar: false, momentum: false))
    check(wheel.accept(time: 0, delta: 1, onBar: true, momentum: false))
    check(!wheel.accept(time: 0.2, delta: 1, onBar: true, momentum: false))
    check(!wheel.accept(time: 1, delta: 1, onBar: true, momentum: true))
    check(wheel.accept(time: 1, delta: 1, onBar: true, momentum: false))

    // Appearance tests
    check(AppearanceConfig.clampColumns(1) == 3)
    check(AppearanceConfig.clampColumns(3) == 3)
    check(AppearanceConfig.clampColumns(4) == 4)
    check(AppearanceConfig.clampColumns(5) == 5)
    check(AppearanceConfig.clampColumns(9) == 5)

    // MenuBarIcon symbol resolution across all states
    for icon in MenuBarIcon.allCases {
      let s00 = icon.symbolName(isOpen: false, isActive: false)
      let s01 = icon.symbolName(isOpen: false, isActive: true)
      let s10 = icon.symbolName(isOpen: true, isActive: false)
      let s11 = icon.symbolName(isOpen: true, isActive: true)
      check(!s00.isEmpty && !s01.isEmpty && !s10.isEmpty && !s11.isEmpty)
    }
    check(MenuBarIcon.chevron.symbolName(isOpen: false, isActive: false) == "chevron.down")
    check(
      MenuBarIcon.chevron.symbolName(isOpen: false, isActive: true) == "chevron.down.circle.fill")
    check(MenuBarIcon.chevron.symbolName(isOpen: true, isActive: false) == "chevron.up")
    check(MenuBarIcon.dots.symbolName(isOpen: false, isActive: false) == "ellipsis.circle")
    check(MenuBarIcon.dots.symbolName(isOpen: false, isActive: true) == "ellipsis.circle.fill")
    check(MenuBarIcon.ice.symbolName(isOpen: false, isActive: false) == "sparkle")
    check(MenuBarIcon.ice.symbolName(isOpen: false, isActive: true) == "snowflake")
    check(MenuBarIcon.ice.symbolName(isOpen: true, isActive: true) == "snowflake.circle.fill")
    check(MenuBarIcon.arrowLeft.symbolName(isOpen: true, isActive: false) == "chevron.right")

    // Grid width & growth with columns / icon sizes
    var cfg = AppearanceConfig()
    let w3 = {
      var c = cfg
      c.gridColumns = 3
      return c.gridPanelWidth()
    }()
    let w4 = {
      var c = cfg
      c.gridColumns = 4
      return c.gridPanelWidth()
    }()
    let w5 = {
      var c = cfg
      c.gridColumns = 5
      return c.gridPanelWidth()
    }()
    check(w3 >= 308)
    check(w4 >= w3 && w5 > w4)
    cfg.iconSize = .compact
    let wCompact = cfg.gridPanelWidth()
    cfg.iconSize = .regular
    let wRegular = cfg.gridPanelWidth()
    cfg.iconSize = .large
    let wLarge = cfg.gridPanelWidth()
    check(wCompact < wRegular && wRegular < wLarge)

    // Grid scroll height (0, 1, partial row, exact multiple, >4 rows cap)
    cfg = AppearanceConfig()
    cfg.gridColumns = 4
    check(cfg.gridScrollHeight(itemCount: 0) == 0)
    let h1 = cfg.gridScrollHeight(itemCount: 1)
    let h3 = cfg.gridScrollHeight(itemCount: 3)
    let h4 = cfg.gridScrollHeight(itemCount: 4)
    let h5 = cfg.gridScrollHeight(itemCount: 5)
    let h16 = cfg.gridScrollHeight(itemCount: 16)
    let h30 = cfg.gridScrollHeight(itemCount: 30)
    check(h1 > 0 && h1 == h3 && h3 == h4)
    check(h5 > h4)
    check(h16 > h5 && h30 == h16)

    // Bar width growth & maxWidth cap
    cfg = AppearanceConfig()
    cfg.panelStyle = .bar
    let bw1 = cfg.barPanelWidth(itemCount: 1, maxWidth: 500)
    let bw4 = cfg.barPanelWidth(itemCount: 4, maxWidth: 500)
    let bw30 = cfg.barPanelWidth(itemCount: 30, maxWidth: 500)
    check(bw1 >= 196)
    check(bw4 > bw1)
    check(bw30 == 500)
    let bwMinCap = cfg.barPanelWidth(itemCount: 30, maxWidth: 100)
    check(bwMinCap == 220)

    // Bar height with labels off vs on
    cfg.barShowLabels = false
    let bhNoLabel = cfg.barPanelHeight()
    cfg.barShowLabels = true
    let bhLabel = cfg.barPanelHeight()
    check(bhLabel > bhNoLabel)

    // Status item badge title formatting
    cfg.showCountBadge = false
    check(cfg.statusItemTitle(active: true, hiddenCount: 3).isEmpty)
    cfg.showCountBadge = true
    check(cfg.statusItemTitle(active: false, hiddenCount: 3).isEmpty)
    check(cfg.statusItemTitle(active: true, hiddenCount: 0).isEmpty)
    check(cfg.statusItemTitle(active: true, hiddenCount: 5) == " 5")

    // Status item tooltip strings
    check(cfg.statusItemTooltip(enabled: true, active: true, hiddenCount: 3).contains("已收纳 3"))
    check(cfg.statusItemTooltip(enabled: true, active: false, hiddenCount: 3).contains("等待收纳就绪"))
    check(cfg.statusItemTooltip(enabled: false, active: false, hiddenCount: 0).contains("仅面板模式"))

    print(
      "\(n) checks passed. MenuBarClientCore configuration only (no activation): \(FBVisibility.checkConfiguration())"
    )
  }
}
