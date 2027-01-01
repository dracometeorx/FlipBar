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
    // Even when macOS 27 overflow hides AXExtrasMenuBar (detected: []), running tucked apps still enable hiding
    check(l.hasAnyHiddenApps(running: ["one"], detected: []))
    let overflowAllow = l.allowList(
      running: ["one"], detected: [], enabled: true, trusted: true, conflict: false,
      installed: true)
    check(overflowAllow != nil && overflowAllow?.contains("one") == false)
    check(!l.hasAnyHiddenApps(running: ["other"], detected: ["other"]))
    check(
      l.allowList(
        running: ["other"], detected: ["other"], enabled: true, trusted: true, conflict: false,
        installed: true) == nil)

    // Sticky allowlist tests (Issue 1: avoid unnecessary assertion churn when unrelated apps quit)
    let firstAllow = l.allowList(
      running: ["one", "other", "transient"], detected: ["one"], enabled: true, trusted: true,
      conflict: false, installed: true)!
    let afterQuitAllow = l.allowList(
      running: ["one", "other"], detected: ["one"], enabled: true, trusted: true,
      conflict: false, installed: true, stickyAllowed: Set(firstAllow))!
    check(afterQuitAllow == firstAllow)
    var l2 = l
    l2.toggle("other")
    let afterHideOther = l2.allowList(
      running: ["one", "other"], detected: ["one", "other"], enabled: true, trusted: true,
      conflict: false, installed: true, stickyAllowed: Set(firstAllow))!
    check(!afterHideOther.contains("other"))
    check(afterHideOther.contains("transient"))

    // Page swap tests
    let swapAllow = l.allowList(
      running: ["one", "other", "extra", "com.apple.foo"], detected: ["one"], enabled: true,
      trusted: true, conflict: false, installed: true, stickyAllowed: Set(firstAllow),
      pageIndex: 1)!
    check(swapAllow.contains("one"))
    check(swapAllow.contains(Layout.own))
    check(swapAllow.contains("com.apple.foo"))
    check(!swapAllow.contains("other"))
    check(!swapAllow.contains("extra"))
    check(!swapAllow.contains("transient"))
    check(
      l.allowList(
        running: ["one", "com.apple.foo", Layout.own], detected: ["one"], enabled: true,
        trusted: true, conflict: false, installed: true, pageIndex: 1) == nil)

    // Secondary-page last-app exit normalization (never leave Page 1 hidden on an empty secondary page)
    let normLayout = Layout(["p2a"])
    check(
      normLayout.normalizedActivePageIndex(1, running: ["p1a", "p2a"], detected: []) == 1)
    check(
      normLayout.normalizedActivePageIndex(1, running: ["p1a"], detected: []) == 0)
    check(
      normLayout.allowList(
        running: ["p1a", "com.apple.foo", Layout.own], detected: [], enabled: true,
        trusted: true, conflict: false, installed: true, pageIndex: 1) == nil)
    var norm3 = Layout(["p2a"])
    _ = norm3.addPage(name: "Page 3")
    norm3.assign("p3a", to: .page(2))
    check(norm3.normalizedActivePageIndex(1, running: ["p1a", "p3a"], detected: []) == 0)
    let fallbackPage0 = norm3.allowList(
      running: ["p1a", "p3a", "com.apple.foo", Layout.own], detected: [], enabled: true,
      trusted: true, conflict: false, installed: true, pageIndex: 1)!
    check(fallbackPage0.contains("p1a") && !fallbackPage0.contains("p3a"))

    // AutoReturnTracker strict leave-time countdown & re-entry guard
    var tracker = AutoReturnTracker()
    tracker.reset(inMenuBar: true, now: 0)
    check(!tracker.shouldTrigger(inMenuBar: true, now: 20, delay: 5))
    check(!tracker.shouldTrigger(inMenuBar: false, now: 20, delay: 5))
    check(!tracker.shouldTrigger(inMenuBar: false, now: 20.5, delay: 5))
    check(!tracker.shouldTrigger(inMenuBar: false, now: 24.9, delay: 5))
    // Re-entering menu bar before deadline resets countdown
    tracker.updatePointer(inMenuBar: true, now: 24.95)
    check(!tracker.shouldTrigger(inMenuBar: false, now: 26.0, delay: 5))
    check(!tracker.shouldTrigger(inMenuBar: false, now: 30.9, delay: 5))
    // Triggers exactly after 5s outside menu bar, then blocks re-entry until reset/cancelInFlight
    check(tracker.shouldTrigger(inMenuBar: false, now: 31.0, delay: 5))
    check(!tracker.shouldTrigger(inMenuBar: false, now: 31.5, delay: 5))
    check(!tracker.shouldTrigger(inMenuBar: false, now: 40.0, delay: 5))
    tracker.cancelInFlight(inMenuBar: false, now: 40.0)
    check(!tracker.shouldTrigger(inMenuBar: false, now: 44.9, delay: 5))
    check(tracker.shouldTrigger(inMenuBar: false, now: 45.0, delay: 5))

    // Multi-page & 4-tier classification tests
    var ml = Layout(["p2a", "p2b"])
    check(ml.pages.count == 2)
    check(ml.pages[1].apps == ["p2a", "p2b"])
    check(ml.alwaysVisible.isEmpty && ml.alwaysHidden.isEmpty)
    let p3Idx = ml.addPage(name: "工作页")
    check(p3Idx == 2 && ml.pages.count == 3 && ml.pages[2].name == "工作页")
    ml.assign("pin1", to: .alwaysVisible)
    ml.assign("p1a", to: .page(0))
    ml.assign("p3a", to: .page(2))
    ml.assign("ghost", to: .alwaysHidden)
    // Moving app across buckets keeps uniqueness
    ml.assign("p2b", to: .page(2))
    check(!ml.pages[1].apps.contains("p2b") && ml.pages[2].apps.contains("p2b"))
    check(ml.bucket(of: "pin1") == .alwaysVisible)
    check(ml.bucket(of: "ghost") == .alwaysHidden)
    check(ml.bucket(of: "unassigned") == .page(0))
    check(!ml.isExplicitlyAssigned("unassigned"))
    // Desired order anchors alwaysVisible on the right
    check(ml.desiredOrder(forPage: 2) == ["p3a", "p2b", "pin1"])
    // Allowlist across 3 pages
    let runAll: Set<String> = ["pin1", "p1a", "unassigned", "p2a", "p3a", "p2b", "ghost", "com.apple.foo"]
    let detAll = runAll.subtracting(["com.apple.foo"])
    let page0 = ml.allowList(
      running: runAll, detected: detAll, enabled: true, trusted: true, conflict: false,
      installed: true, pageIndex: 0)!
    check(page0.contains("pin1") && page0.contains("p1a") && page0.contains("unassigned"))
    check(!page0.contains("p2a") && !page0.contains("p3a") && !page0.contains("ghost"))
    let page1 = ml.allowList(
      running: runAll, detected: detAll, enabled: true, trusted: true, conflict: false,
      installed: true, pageIndex: 1)!
    check(page1.contains("pin1") && page1.contains("p2a") && page1.contains("com.apple.foo"))
    check(!page1.contains("p1a") && !page1.contains("unassigned") && !page1.contains("p3a") && !page1.contains("ghost"))
    let page2 = ml.allowList(
      running: runAll, detected: detAll, enabled: true, trusted: true, conflict: false,
      installed: true, pageIndex: 2)!
    check(page2.contains("pin1") && page2.contains("p3a") && page2.contains("p2b"))
    check(!page2.contains("p1a") && !page2.contains("p2a") && !page2.contains("ghost"))
    // Always hidden only shows when enabled == false (allowList == nil)
    check(
      ml.allowList(
        running: runAll, detected: detAll, enabled: false, trusted: true, conflict: false,
        installed: true, pageIndex: 0) == nil)
    // Page cycling skips empty/offline secondary pages
    check(ml.nextActivePageIndex(from: 0, running: runAll, detected: detAll) == 1)
    check(ml.nextActivePageIndex(from: 1, running: runAll, detected: detAll) == 2)
    check(ml.nextActivePageIndex(from: 2, running: runAll, detected: detAll) == 0)
    check(ml.nextActivePageIndex(from: 0, running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == 2)
    // Overflowed running Page 2/3 apps remain navigable even when detected is empty
    check(ml.navigablePageIndices(running: ["p2a", "p1a"], detected: []) == [0, 1])
    check(ml.nextActivePageIndex(from: 0, running: ["p2a", "p1a"], detected: []) == 1)
    // Transient macOS 27 MenuBarAgent indicators are filtered out as anchors and stripped from snapshots
    check(
      SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent",
        identifier: "menu-bar-overflow-indicator",
        title: "Show more"))
    check(
      SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent",
        identifier: "live-activity-pill-com.apple.accessibility.AXVisualSupportAgent",
        title: ""))
    let pollutedSnap = LayoutSnapshot(
      alwaysVisible: ["eu.exelban.Stats"],
      pages: [
        MenuPage(
          id: "page-1", name: "第 1 页", apps: ["p1a"],
          itemOrder: [
            "com.apple.MenuBarAgent::id:live-activity-pill-com.apple.accessibility.AXVisualSupportAgent",
            "com.apple.MenuBarAgent::id:menu-bar-overflow-indicator",
            "p1a",
            "eu.exelban.Stats",
          ]),
        MenuPage(id: "page-2", name: "第 2 页", apps: ["p2a"], itemOrder: ["p2a"]),
      ],
      alwaysHidden: [],
      alwaysVisibleItemOrder: [
        "com.apple.MenuBarAgent::id:menu-bar-overflow-indicator",
        "eu.exelban.Stats",
      ]
    )
    let cleanedLayout = Layout(snapshot: pollutedSnap)
    check(cleanedLayout.alwaysVisibleItemOrder == ["eu.exelban.Stats"])
    check(cleanedLayout.pages[0].itemOrder == ["p1a", "eu.exelban.Stats"])
    // Directional clamped paging (scroll down -> next, clamped at last; scroll up -> prev, clamped at 0)
    check(ml.navigablePageIndices(running: runAll, detected: detAll) == [0, 1, 2])
    check(ml.stepActivePageIndex(from: 0, by: -1, running: runAll, detected: detAll) == 0)
    check(ml.stepActivePageIndex(from: 0, by: 1, running: runAll, detected: detAll) == 1)
    check(ml.stepActivePageIndex(from: 1, by: 1, running: runAll, detected: detAll) == 2)
    check(ml.stepActivePageIndex(from: 2, by: 1, running: runAll, detected: detAll) == 2)
    check(ml.stepActivePageIndex(from: 2, by: -1, running: runAll, detected: detAll) == 1)
    check(ml.stepActivePageIndex(from: 1, by: -1, running: runAll, detected: detAll) == 0)
    // Skips empty/offline page 1 while clamping at both ends
    check(ml.navigablePageIndices(running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == [0, 2])
    check(ml.stepActivePageIndex(from: 0, by: 1, running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == 2)
    check(ml.stepActivePageIndex(from: 2, by: 1, running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == 2)
    check(ml.stepActivePageIndex(from: 2, by: -1, running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == 0)
    // Directional wrap-around cycling (scroll up/down always flips on all pages)
    check(ml.cycledActivePageIndex(from: 0, by: -1, running: runAll, detected: detAll) == 2)
    check(ml.cycledActivePageIndex(from: 0, by: 1, running: runAll, detected: detAll) == 1)
    check(ml.cycledActivePageIndex(from: 1, by: -1, running: runAll, detected: detAll) == 0)
    check(ml.cycledActivePageIndex(from: 1, by: 1, running: runAll, detected: detAll) == 2)
    check(ml.cycledActivePageIndex(from: 2, by: 1, running: runAll, detected: detAll) == 0)
    check(ml.cycledActivePageIndex(from: 2, by: -1, running: runAll, detected: detAll) == 1)
    check(ml.cycledActivePageIndex(from: 0, by: -1, running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == 2)
    check(ml.cycledActivePageIndex(from: 0, by: 1, running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == 2)
    check(ml.cycledActivePageIndex(from: 2, by: -1, running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == 0)
    check(ml.cycledActivePageIndex(from: 2, by: 1, running: ["p3a", "p1a"], detected: ["p3a", "p1a"]) == 0)
    // Rename & remove page moves orphaned apps back to Page 1 and keeps >= 2 pages
    ml.renamePage(at: 2, to: "开发页")
    check(ml.pages[2].name == "开发页")
    ml.removePage(at: 2)
    check(ml.pages.count == 2)
    check(ml.pages[0].apps.contains("p3a") && ml.pages[0].apps.contains("p2b"))
    ml.removePage(at: 1)
    check(ml.pages.count == 2)

    // MenuBarReorderPlanner tests
    let already = [
      VisibleBarItem(bundle: "A", frame: CGRect(x: 900, y: 4, width: 28, height: 24)),
      VisibleBarItem(bundle: "B", frame: CGRect(x: 940, y: 4, width: 28, height: 24)),
      VisibleBarItem(bundle: "Pin", frame: CGRect(x: 980, y: 4, width: 28, height: 24)),
    ]
    check(MenuBarReorderPlanner.nextMove(visibleItems: already, desiredOrder: ["A", "B", "Pin"], safeMinX: 825) == nil)
    let reversed = [
      VisibleBarItem(bundle: "Pin", frame: CGRect(x: 900, y: 4, width: 28, height: 24)),
      VisibleBarItem(bundle: "B", frame: CGRect(x: 940, y: 4, width: 28, height: 24)),
      VisibleBarItem(bundle: "A", frame: CGRect(x: 980, y: 4, width: 28, height: 24)),
    ]
    let firstMove = MenuBarReorderPlanner.nextMove(
      visibleItems: reversed, desiredOrder: ["A", "B", "Pin"], safeMinX: 825)!
    check(firstMove.bundle == "A")
    check(firstMove.from.x > firstMove.to.x)
    // Simulate step-by-step convergence
    let notchClipped = [
      VisibleBarItem(bundle: "A", frame: CGRect(x: 700, y: 4, width: 28, height: 24)),
      VisibleBarItem(bundle: "B", frame: CGRect(x: 900, y: 4, width: 28, height: 24)),
      VisibleBarItem(bundle: "Pin", frame: CGRect(x: 940, y: 4, width: 28, height: 24)),
    ]
    check(
      MenuBarReorderPlanner.nextMove(
        visibleItems: notchClipped, desiredOrder: ["A", "B", "Pin"], safeMinX: 825) == nil)
    let notchWrongOrder = [
      VisibleBarItem(bundle: "A", frame: CGRect(x: 700, y: 4, width: 28, height: 24)),
      VisibleBarItem(bundle: "Pin", frame: CGRect(x: 900, y: 4, width: 28, height: 24)),
      VisibleBarItem(bundle: "B", frame: CGRect(x: 940, y: 4, width: 28, height: 24)),
    ]
    let safeMove = MenuBarReorderPlanner.nextMove(
      visibleItems: notchWrongOrder, desiredOrder: ["A", "B", "Pin"], safeMinX: 825)!
    check(safeMove.bundle == "B" && safeMove.to.x >= 825)

    // ItemKey & multi-icon sub-item ordering tests
    check(
      ItemKey.make(bundle: "app.one", identifier: "Item-0", title: "One", index: 0, siblingCount: 1)
        == "app.one")
    check(
      ItemKey.make(
        bundle: "eu.exelban.Stats", identifier: "Network", title: "12 KB/s", index: 0,
        siblingCount: 3) == "eu.exelban.Stats::id:Network")
    check(
      ItemKey.make(
        bundle: "app.dup", identifier: "Item-0", title: "CPU", index: 0, siblingCount: 2,
        duplicateIdentifiers: ["Item-0"]) == "app.dup::title:CPU")
    check(
      ItemKey.make(
        bundle: "app.dup", identifier: "Item-0", title: "Same", index: 1, siblingCount: 2,
        duplicateIdentifiers: ["Item-0"], duplicateTitles: ["Same"]) == "app.dup::idx:1")
    check(ItemKey.bundle(from: "eu.exelban.Stats::id:Network") == "eu.exelban.Stats")
    check(ItemKey.bundle(from: "com.follow.clash") == "com.follow.clash")
    check(
      ItemKey.subLabel(identifier: "Item-0", title: "Battery", index: 0, siblingCount: 2)
        == "Battery")
    check(
      ItemKey.subLabel(identifier: "Disk", title: "42%", index: 1, siblingCount: 2) == "Disk")
    check(
      ItemKey.subLabel(identifier: "Item-0", title: "", index: 2, siblingCount: 3) == "Item-0")

    // Backward-compatible LayoutSnapshot JSON decode (missing itemOrder & alwaysVisibleItemOrder)
    let legacyJSON = """
      {"alwaysVisible":["pin"],"pages":[{"id":"p1","name":"第 1 页","apps":["a"]},{"id":"p2","name":"第 2 页","apps":["b"]}],"alwaysHidden":["h"]}
      """.data(using: .utf8)!
    let decodedSnap = try! JSONDecoder().decode(LayoutSnapshot.self, from: legacyJSON)
    check(decodedSnap.alwaysVisibleItemOrder.isEmpty)
    check(decodedSnap.pages[0].itemOrder.isEmpty)
    check(decodedSnap.ownIconPlacement == .alwaysVisible)
    let decodedLayout = Layout(snapshot: decodedSnap)
    check(decodedLayout.alwaysVisible == ["pin"] && decodedLayout.pages[1].apps == ["b"])

    // The standalone Weather login item follows the same rules as a managed app.
    let weather = "com.apple.weather.menu"
    for id in [weather, weather.uppercased()] {
      check(Layout.eligible(id))
      check(!SystemItemInfo.isSystemOrOwn(bundle: id))
      check(!SystemItemInfo.isSystemOrOwn(key: "\(id)::id:Temperature"))
    }
    for id in [
      Layout.own, "com.apple.clock", "com.apple.extra", "com.apple.MenuBarAgent",
      "com.apple.controlcenter", "com.apple.TextInputMenuAgent", "com.apple.systemuiserver",
      "com.apple.weather", "com.apple.weather.menu.helper", "COM.APPLE.CLOCK",
    ] {
      check(!Layout.eligible(id))
      check(SystemItemInfo.isSystemOrOwn(bundle: id))
    }
    let weatherItem = ItemDescriptor(
      key: weather, bundle: weather, name: "Weather", subLabel: "", frame: nil)
    var weatherLayout = Layout(["secondary"])
    let third = weatherLayout.addPage()
    weatherLayout.assign("third", to: .page(third))
    func weatherAllowed(_ page: Int) -> Bool {
      let allowed = weatherLayout.allowList(
        running: [weather, "primary", "secondary", "third", "com.apple.clock"],
        detected: [], enabled: true, trusted: true, conflict: false, installed: true,
        stickyAllowed: [weather], pageIndex: page)!
      check(allowed.contains("com.apple.clock") && allowed.contains(Layout.own))
      return allowed.contains(weather)
    }
    check(weatherLayout.bucket(of: weather) == .page(0))
    check(!weatherLayout.isExplicitlyAssigned(weather) && !weatherLayout.isPinnedKey(weather))
    check(weatherLayout.changingBundles(fromPage: 0, toPage: 1).contains(weather))
    check(weatherAllowed(0) && !weatherAllowed(1) && !weatherAllowed(third))
    weatherLayout.dropItem(
      weather, from: .page(0), into: .page(1), before: "secondary", liveItems: [weatherItem])
    check(weatherLayout.resolvedItemOrder(for: .page(1), liveItems: []).first == weather)
    check(!weatherAllowed(0) && weatherAllowed(1) && !weatherAllowed(third))
    weatherLayout.assign(weather, to: .page(third))
    check(!weatherAllowed(0) && !weatherAllowed(1) && weatherAllowed(third))
    check(weatherLayout.changingBundles(fromPage: 1, toPage: third).contains(weather))
    weatherLayout.dropItem(weather, into: .alwaysVisible, before: nil, liveItems: [weatherItem])
    check(weatherLayout.isPinnedKey(weather))
    check(weatherAllowed(0) && weatherAllowed(1) && weatherAllowed(third))
    weatherLayout.dropItem(
      weather, from: .alwaysVisible, into: .alwaysHidden, before: nil, liveItems: [weatherItem])
    check(!weatherAllowed(0) && !weatherAllowed(1) && !weatherAllowed(third))
    check(Layout(snapshot: weatherLayout.snapshot).bucket(of: weather) == .alwaysHidden)

    // Placement is independent of whether the NSStatusItem currently has a frame.
    let own = Layout.own
    var ownLayout = Layout([])
    func ownOrder(_ bucket: IconBucket) -> [String] {
      ownLayout.resolvedItemOrder(for: bucket, liveItems: [])
    }
    func roundTrip(_ layout: Layout) -> Layout {
      let data = try! JSONEncoder().encode(layout.snapshot)
      return Layout(snapshot: try! JSONDecoder().decode(LayoutSnapshot.self, from: data))
    }
    check(ownLayout.ownIconBucket() == .alwaysVisible && ownLayout.isPinnedKey(own))
    let systemKey = "com.apple.controlcenter::id:WiFi"
    let buckets: [IconBucket] = [.alwaysVisible, .page(0), .page(1), .alwaysHidden]
    for source in buckets {
      for target in buckets {
        check(ownLayout.canDrop(own, from: source, into: target))
        check(ownLayout.canDrop(systemKey, from: source, into: target)
          == (source == target && source != .alwaysHidden))
      }
    }
    check(!ownLayout.canDrop(own, from: .alwaysVisible, into: .page(99)))
    check(ownOrder(.alwaysVisible) == [own] && ownOrder(.alwaysHidden).isEmpty)
    check(ownOrder(.page(0)) == [own] && ownOrder(.page(1)) == [own])
    check(roundTrip(ownLayout) == ownLayout)
    ownLayout.setItemOrder([own], for: .alwaysVisible)
    ownLayout.setItemOrder([own], for: .page(0))
    ownLayout.setItemOrder([own], for: .page(1))
    ownLayout.setOwnIconPlacement(.page("page-2"))
    check(ownLayout.ownIconBucket() == .page(1) && !ownLayout.isPinnedKey(own))
    check(ownLayout.isPinnedKey("com.apple.controlcenter::id:WiFi"))
    check(ownLayout.alwaysVisibleItemOrder.isEmpty && ownLayout.pages[0].itemOrder.isEmpty)
    check(ownOrder(.alwaysVisible).isEmpty && ownOrder(.alwaysHidden).isEmpty)
    check(ownOrder(.page(0)).isEmpty && ownOrder(.page(1)) == [own])
    check(roundTrip(ownLayout) == ownLayout)
    check(ownLayout.hasAnyHiddenApps(running: [], detected: []))
    check(ownLayout.navigablePageIndices(running: [], detected: []) == [0, 1])
    check(ownLayout.nextActivePageIndex(from: 0, running: [], detected: []) == 1)
    check(ownLayout.normalizedActivePageIndex(1, running: [], detected: []) == 1)
    ownLayout.setOwnIconPlacement(.alwaysHidden)
    check(!ownLayout.isPinnedKey(own) && ownLayout.ownIconBucket() == .alwaysHidden)
    check(ownOrder(.alwaysVisible).isEmpty && ownOrder(.alwaysHidden) == [own])
    check(ownOrder(.page(0)).isEmpty && ownOrder(.page(1)).isEmpty)
    check(ownLayout.pages[1].itemOrder.isEmpty && roundTrip(ownLayout) == ownLayout)
    ownLayout.setOwnIconPlacement(.page("missing"))
    check(ownLayout.ownIconPlacement == .alwaysVisible)
    ownLayout.setItemOrder([own], for: .alwaysHidden)
    check(ownLayout.ownIconPlacement == .alwaysHidden)
    ownLayout.setItemOrder([own], for: .page(1))
    check(ownLayout.ownIconPlacement == .page("page-2"))
    ownLayout.setItemOrder([own], for: .alwaysVisible)
    check(ownLayout.ownIconPlacement == .alwaysVisible)

    ownLayout.assign("p", to: .alwaysVisible)
    ownLayout.assign("a", to: .page(0))
    ownLayout.assign("b", to: .page(1))
    ownLayout.assign("h", to: .alwaysHidden)
    ownLayout.dropItem(own, from: .alwaysVisible, into: .page(1), before: "b", liveItems: [])
    check(ownOrder(.page(1)) == [own, "b", "p"] && ownOrder(.alwaysVisible) == ["p"])
    ownLayout.moveItem(own, in: .page(1), liveItems: [], by: 1)
    check(ownOrder(.page(1)) == ["b", own, "p"])
    ownLayout.dropItem(own, from: .page(1), into: .page(0), before: "p", liveItems: [])
    check(ownOrder(.page(0)) == ["a", own, "p"] && ownOrder(.page(1)) == ["b", "p"])
    ownLayout.dropItem(own, from: .page(0), into: .alwaysHidden, before: "h", liveItems: [])
    check(ownOrder(.alwaysHidden) == [own, "h"] && roundTrip(ownLayout) == ownLayout)
    ownLayout.moveItem(own, in: .alwaysHidden, liveItems: [], by: 1)
    check(ownOrder(.alwaysHidden) == ["h", own])
    ownLayout.dropItem(own, from: .alwaysHidden, into: .alwaysVisible, before: "p", liveItems: [])
    check(ownOrder(.alwaysVisible) == [own, "p"] && ownOrder(.alwaysHidden) == ["h"])
    ownLayout.dropItem(own, from: .page(0), into: .page(0), before: "a", liveItems: [])
    check(ownLayout.isPinnedKey(own) && ownOrder(.page(0)).first == own)
    ownLayout.dropItem(own, from: .page(0), into: .page(1), before: "b", liveItems: [])
    check(ownLayout.ownIconPlacement == .page("page-2") && ownOrder(.page(1)).first == own)
    check(!ownLayout.allExplicitIDs().contains(own))
    for placement in [OwnIconPlacement.alwaysVisible, .page("page-2"), .alwaysHidden] {
      ownLayout.setOwnIconPlacement(placement)
      for page in [0, 1] {
        let ids = ownLayout.allowList(
          running: ["a", "b", "h"], detected: [], enabled: true, trusted: true,
          conflict: false, installed: true, pageIndex: page)
        check(ids?.contains(own) == true)
      }
    }
    let customPage = ownLayout.addPage()
    let customID = ownLayout.pages[customPage].id
    ownLayout.setOwnIconPlacement(.page(customID))
    ownLayout.renamePage(at: customPage, to: "Work")
    ownLayout.removePage(at: 1)
    check(ownLayout.ownIconPlacement == .page(customID) && ownLayout.ownIconBucket() == .page(1))
    ownLayout.addPage()
    ownLayout.removePage(at: 1)
    check(ownLayout.ownIconPlacement == .page("page-1"))
    ownLayout.addPage()
    let fallbackID = ownLayout.pages[1].id
    ownLayout.removePage(at: 0)
    check(ownLayout.ownIconPlacement == .page(fallbackID) && ownLayout.ownIconBucket() == .page(0))

    // Interleaved multi-icon ordering & cleanup
    var il = Layout(["eu.exelban.Stats", "com.follow.clash"])
    let statsNet = ItemDescriptor(
      key: "eu.exelban.Stats::id:Network", bundle: "eu.exelban.Stats", name: "Stats",
      subLabel: "Network", frame: CGRect(x: 900, y: 4, width: 40, height: 24))
    let statsDisk = ItemDescriptor(
      key: "eu.exelban.Stats::id:Disk", bundle: "eu.exelban.Stats", name: "Stats",
      subLabel: "Disk", frame: CGRect(x: 945, y: 4, width: 28, height: 24))
    let statsBat = ItemDescriptor(
      key: "eu.exelban.Stats::id:Battery", bundle: "eu.exelban.Stats", name: "Stats",
      subLabel: "Battery", frame: CGRect(x: 980, y: 4, width: 28, height: 24))
    let clashItem = ItemDescriptor(
      key: "com.follow.clash", bundle: "com.follow.clash", name: "FlClash",
      subLabel: "", frame: CGRect(x: 1015, y: 4, width: 28, height: 24))
    let liveAll = [statsNet, statsDisk, statsBat, clashItem]

    il.moveItem(clashItem.key, in: .page(1), liveItems: liveAll, by: -1)
    il.moveItem(clashItem.key, in: .page(1), liveItems: liveAll, by: -1)
    check(
      il.resolvedItemOrder(for: .page(1), liveItems: liveAll) == [
        statsNet.key, clashItem.key, statsDisk.key, statsBat.key, own,
      ])
    // Assign pinned app and verify desiredItemOrder puts alwaysVisible on the right
    il.assign("pin.app", to: .alwaysVisible)
    let pinDesc = ItemDescriptor(
      key: "pin.app", bundle: "pin.app", name: "Pin", subLabel: "",
      frame: CGRect(x: 1050, y: 4, width: 24, height: 24))
    let desiredInterleaved = il.desiredItemOrder(forPage: 1, liveItems: liveAll + [pinDesc])
    check(
      desiredInterleaved == [
        statsNet.key, clashItem.key, statsDisk.key, statsBat.key, pinDesc.key, own,
      ])
    // Re-assigning Stats clears its sub-item keys from page(1)
    il.assign("eu.exelban.Stats", to: .page(0))
    check(il.pages[1].itemOrder == [clashItem.key, own])

    // Multi-icon planner convergence simulation
    var sim = [
      VisibleBarItem(key: statsDisk.key, bundle: statsDisk.bundle, frame: CGRect(x: 900, y: 4, width: 28, height: 24)),
      VisibleBarItem(key: statsBat.key, bundle: statsBat.bundle, frame: CGRect(x: 940, y: 4, width: 28, height: 24)),
      VisibleBarItem(key: clashItem.key, bundle: clashItem.bundle, frame: CGRect(x: 980, y: 4, width: 28, height: 24)),
      VisibleBarItem(key: statsNet.key, bundle: statsNet.bundle, frame: CGRect(x: 1020, y: 4, width: 40, height: 24)),
    ]
    let targetInterleaved = [statsNet.key, clashItem.key, statsDisk.key, statsBat.key]
    var simSteps = 0
    while let mv = MenuBarReorderPlanner.nextMove(
      visibleItems: sim, desiredOrder: targetInterleaved, safeMinX: 825), simSteps < 10
    {
      let srcIdx = sim.firstIndex { $0.key == mv.key }!
      let moved = sim.remove(at: srcIdx)
      let insertIdx = sim.firstIndex { mv.to.x < $0.frame.midX } ?? sim.count
      sim.insert(moved, at: insertIdx)
      for idx in sim.indices {
        sim[idx] = VisibleBarItem(
          key: sim[idx].key,
          bundle: sim[idx].bundle,
          frame: CGRect(x: 900 + CGFloat(idx) * 40, y: 4, width: 28, height: 24))
      }
      simSteps += 1
    }
    check(sim.map(\.key) == targetInterleaved)
    check(simSteps > 0 && simSteps <= 4)

    // Layout.dropItem tests (Ice-style drag-and-drop strips)
    var dl = Layout([])
    dl.assign("app.a", to: .page(1))
    dl.assign("app.b", to: .page(1))
    dl.assign("app.c", to: .page(1))
    let dA = ItemDescriptor(key: "app.a", bundle: "app.a", name: "A", subLabel: "", frame: nil)
    let dB = ItemDescriptor(key: "app.b", bundle: "app.b", name: "B", subLabel: "", frame: nil)
    let dC = ItemDescriptor(key: "app.c", bundle: "app.c", name: "C", subLabel: "", frame: nil)
    let dU1 = ItemDescriptor(key: "app.u1", bundle: "app.u1", name: "U1", subLabel: "", frame: nil)
    let dU2 = ItemDescriptor(key: "app.u2", bundle: "app.u2", name: "U2", subLabel: "", frame: nil)
    let dropLive = [dA, dB, dC, dU1, dU2, statsNet, statsDisk, statsBat]

    // Intra-strip reorder: move C before A -> [C, A, B]
    dl.dropItem("app.c", into: .page(1), before: "app.a", liveItems: dropLive)
    check(dl.resolvedItemOrder(for: .page(1), liveItems: dropLive) == ["app.c", "app.a", "app.b", own])
    // Intra-strip reorder: move C to trailing end (before: nil) -> [A, B, C]
    dl.dropItem("app.c", into: .page(1), before: nil, liveItems: dropLive)
    check(dl.resolvedItemOrder(for: .page(1), liveItems: dropLive) == ["app.a", "app.b", own, "app.c"])
    // Intra-strip reorder on implicit Page 1 apps
    dl.dropItem("app.u2", into: .page(0), before: "app.u1", liveItems: dropLive)
    check(dl.pages[0].apps.prefix(2) == ["app.u2", "app.u1"])
    // Cross-strip drop: drag U1 from Page 1 into Page 2 before B
    dl.dropItem("app.u1", into: .page(1), before: "app.b", liveItems: dropLive)
    check(dl.bucket(of: "app.u1") == .page(1))
    check(
      dl.resolvedItemOrder(for: .page(1), liveItems: dropLive) == [
        "app.a", "app.u1", "app.b", own, "app.c",
      ])
    // Cross-strip drop of a multi-icon Stats sub-item migrates all sibling sub-items together
    dl.dropItem(statsDisk.key, into: .page(1), before: "app.b", liveItems: dropLive)
    check(dl.bucket(of: "eu.exelban.Stats") == .page(1))
    check(
      dl.resolvedItemOrder(for: .page(1), liveItems: dropLive) == [
        "app.a", "app.u1", statsNet.key, statsDisk.key, statsBat.key, "app.b", own, "app.c",
      ])
    // Intra-strip drop of a single Stats sub-item interleaves ONLY that sub-item
    dl.dropItem(statsNet.key, into: .page(1), before: "app.c", liveItems: dropLive)
    check(
      dl.resolvedItemOrder(for: .page(1), liveItems: dropLive) == [
        "app.a", "app.u1", statsDisk.key, statsBat.key, "app.b", own, statsNet.key, "app.c",
      ])
    // Cross-strip drop into alwaysVisible & alwaysHidden
    dl.dropItem("app.a", into: .alwaysVisible, before: nil, liveItems: dropLive)
    check(dl.bucket(of: "app.a") == .alwaysVisible)
    dl.dropItem("app.c", into: .alwaysHidden, before: nil, liveItems: dropLive)
    check(dl.bucket(of: "app.c") == .alwaysHidden)

    // SystemItemInfo & movable system icons in alwaysVisible tests
    check(SystemItemInfo.isSystemOrOwn(bundle: Layout.own))
    check(SystemItemInfo.isSystemOrOwn(bundle: "com.apple.controlcenter"))
    check(SystemItemInfo.isSystemOrOwn(key: "com.apple.controlcenter::id:Battery"))
    check(!SystemItemInfo.isSystemOrOwn(bundle: "eu.exelban.Stats"))
    check(
      SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.controlcenter", identifier: "BentoBox-0", title: "Control Center"))
    check(
      SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.controlcenter", identifier: "Clock", title: "16:10"))
    check(
      SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.controlcenter", identifier: "FocusModes", title: "Focus"))
    check(
      !SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.controlcenter", identifier: "Battery", title: "100%"))
    check(
      !SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.controlcenter", identifier: "WiFi", title: "Wi-Fi"))
    check(
      SystemItemInfo.displayMetadata(
        bundle: "com.apple.controlcenter", identifier: "Battery", title: "100%"
      ).name == "电池")
    check(
      SystemItemInfo.displayMetadata(
        bundle: "com.apple.TextInputMenuAgent", identifier: "Item-0", title: ""
      ).name == "输入法")

    // macOS 27 MenuBarAgent system items tests
    check(SystemItemInfo.isSystemOrOwn(bundle: "com.apple.MenuBarAgent"))
    check(SystemItemInfo.isSystemOrOwn(key: "com.apple.MenuBarAgent::id:com.apple.menuextra.wifi"))
    check(
      SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.controlcenter", title: ""))
    check(
      SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.clock", title: ""))
    check(
      SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.focus", title: ""))
    check(
      !SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.battery", title: "Battery"))
    check(
      !SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.wifi",
        title: "Wi\u{2011}Fi, connected, 3 bars"))
    check(
      !SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.bluetooth", title: "Bluetooth"))
    check(
      !SystemItemInfo.isImmovableAnchor(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.sound", title: "Sound"))
    check(
      SystemItemInfo.displayMetadata(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.battery", title: "Battery"
      ) == ("电池", "battery.100"))
    check(
      SystemItemInfo.displayMetadata(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.wifi",
        title: "Wi\u{2011}Fi, connected, 3 bars"
      ) == ("Wi-Fi", "wifi"))
    check(
      SystemItemInfo.displayMetadata(
        bundle: "com.apple.MenuBarAgent", identifier: "", title: "Wi\u{2011}Fi, connected, 3 bars"
      ) == ("Wi-Fi", "wifi"))
    check(
      SystemItemInfo.displayMetadata(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.bluetooth",
        title: "Bluetooth"
      ) == ("蓝牙", "antenna.radiowaves.left.and.right"))
    check(
      SystemItemInfo.displayMetadata(
        bundle: "com.apple.MenuBarAgent", identifier: "com.apple.menuextra.spotlight", title: ""
      ) == ("聚焦", "magnifyingglass"))

    // Newly discovered movable system items insert at their real live frame.midX position
    var mbaLayout = Layout([])
    mbaLayout.assign("eu.exelban.Stats", to: .alwaysVisible)
    mbaLayout.setItemOrder(
      [Layout.own, "eu.exelban.Stats::title:Disk", "eu.exelban.Stats::title:Battery", "com.apple.TextInputMenuAgent"],
      for: .alwaysVisible)
    let mbaFlipBar = ItemDescriptor(
      key: Layout.own, bundle: Layout.own, name: "FlipBar", subLabel: "",
      frame: CGRect(x: 986, y: 4, width: 24, height: 24), isSystem: true, symbolName: nil)
    let mbaDisk = ItemDescriptor(
      key: "eu.exelban.Stats::title:Disk", bundle: "eu.exelban.Stats", name: "Stats", subLabel: "Disk",
      frame: CGRect(x: 1024, y: 4, width: 64, height: 24))
    let mbaSysBattery = ItemDescriptor(
      key: "com.apple.MenuBarAgent::id:com.apple.menuextra.battery",
      bundle: "com.apple.MenuBarAgent", name: "电池", subLabel: "",
      frame: CGRect(x: 1103, y: 5, width: 26, height: 22), isSystem: true,
      symbolName: "battery.100")
    let mbaStatsBat = ItemDescriptor(
      key: "eu.exelban.Stats::title:Battery", bundle: "eu.exelban.Stats", name: "Stats",
      subLabel: "Battery", frame: CGRect(x: 1144, y: 4, width: 27, height: 24))
    let mbaInput = ItemDescriptor(
      key: "com.apple.TextInputMenuAgent", bundle: "com.apple.TextInputMenuAgent", name: "输入法",
      subLabel: "", frame: CGRect(x: 1177, y: 4, width: 46, height: 24), isSystem: true,
      symbolName: "character.textbox")
    let mbaSysWiFi = ItemDescriptor(
      key: "com.apple.MenuBarAgent::id:com.apple.menuextra.wifi",
      bundle: "com.apple.MenuBarAgent", name: "Wi-Fi", subLabel: "",
      frame: CGRect(x: 1262, y: 5, width: 22, height: 22), isSystem: true, symbolName: "wifi")
    let mbaLive = [mbaFlipBar, mbaDisk, mbaSysBattery, mbaStatsBat, mbaInput, mbaSysWiFi]
    check(
      mbaLayout.resolvedItemOrder(for: .alwaysVisible, liveItems: mbaLive) == [
        mbaFlipBar.key, mbaDisk.key, mbaSysBattery.key, mbaStatsBat.key, mbaInput.key, mbaSysWiFi.key,
      ])

    var sl = Layout([])
    sl.assign("eu.exelban.Stats", to: .alwaysVisible)
    let sysInput = ItemDescriptor(
      key: "com.apple.TextInputMenuAgent", bundle: "com.apple.TextInputMenuAgent", name: "输入法",
      subLabel: "", frame: CGRect(x: 1100, y: 4, width: 24, height: 24), isSystem: true,
      symbolName: "character.textbox")
    let sysBattery = ItemDescriptor(
      key: "com.apple.controlcenter::id:Battery", bundle: "com.apple.controlcenter", name: "电池",
      subLabel: "", frame: CGRect(x: 1140, y: 4, width: 40, height: 24), isSystem: true,
      symbolName: "battery.100")
    let sysWiFi = ItemDescriptor(
      key: "com.apple.controlcenter::id:WiFi", bundle: "com.apple.controlcenter", name: "Wi-Fi",
      subLabel: "", frame: CGRect(x: 1190, y: 4, width: 24, height: 24), isSystem: true,
      symbolName: "wifi")
    let sysFlipBar = ItemDescriptor(
      key: Layout.own, bundle: Layout.own, name: "FlipBar", subLabel: "",
      frame: CGRect(x: 1060, y: 4, width: 24, height: 24), isSystem: true, symbolName: nil)
    let pinnedStats = ItemDescriptor(
      key: "eu.exelban.Stats", bundle: "eu.exelban.Stats", name: "Stats", subLabel: "",
      frame: CGRect(x: 1020, y: 4, width: 32, height: 24))
    let sysLive = [pinnedStats, sysFlipBar, sysInput, sysBattery, sysWiFi]

    // Default alwaysVisible includes pinned third-party apps + movable system items sorted by X
    let defaultPinned = sl.resolvedItemOrder(for: .alwaysVisible, liveItems: sysLive)
    check(
      defaultPinned == [
        pinnedStats.key, sysFlipBar.key, sysInput.key, sysBattery.key, sysWiFi.key,
      ])
    // Drag Stats to the RIGHT of Battery (before Wi-Fi)
    sl.dropItem(pinnedStats.key, into: .alwaysVisible, before: sysWiFi.key, liveItems: sysLive)
    check(
      sl.resolvedItemOrder(for: .alwaysVisible, liveItems: sysLive) == [
        sysFlipBar.key, sysInput.key, sysBattery.key, pinnedStats.key, sysWiFi.key,
      ])
    // Only FlipBar can leave the pinned strip among system descriptors.
    sl.dropItem(sysBattery.key, into: .page(1), before: nil, liveItems: sysLive)
    sl.dropItem(sysBattery.key, from: .alwaysVisible, into: .alwaysHidden, before: nil, liveItems: sysLive)
    check(sl.resolvedItemOrder(for: .alwaysHidden, liveItems: sysLive).isEmpty)
    sl.dropItem(sysFlipBar.key, into: .alwaysHidden, before: nil, liveItems: sysLive)
    check(sl.resolvedItemOrder(for: .alwaysHidden, liveItems: sysLive) == [own])
    check(
      sl.resolvedItemOrder(for: .alwaysVisible, liveItems: sysLive) == [
        sysInput.key, sysBattery.key, pinnedStats.key, sysWiFi.key,
      ])
    // Planner moves Stats to the right of Battery when Stats is currently left of Battery
    let curSys = [
      VisibleBarItem(key: sysFlipBar.key, bundle: sysFlipBar.bundle, frame: sysFlipBar.frame!),
      VisibleBarItem(key: pinnedStats.key, bundle: pinnedStats.bundle, frame: CGRect(x: 1090, y: 4, width: 32, height: 24)),
      VisibleBarItem(key: sysBattery.key, bundle: sysBattery.bundle, frame: CGRect(x: 1140, y: 4, width: 40, height: 24)),
      VisibleBarItem(key: sysWiFi.key, bundle: sysWiFi.bundle, frame: CGRect(x: 1190, y: 4, width: 24, height: 24)),
    ]
    let desiredSys = [sysFlipBar.key, sysBattery.key, pinnedStats.key, sysWiFi.key]
    let sysMove = MenuBarReorderPlanner.nextMove(
      visibleItems: curSys, desiredOrder: desiredSys, safeMinX: 825)!
    check(sysMove.key == sysBattery.key)

    // Plan A: Interleaved pinned & page ordering + cross-page pinned relative order sync
    var pa = Layout([])
    pa.assign("eu.exelban.Stats", to: .alwaysVisible)
    pa.assign("com.microsoft.OneDrive-mac", to: .page(0))
    pa.assign("com.follow.clash", to: .page(1))
    let paFlipBar = ItemDescriptor(
      key: Layout.own, bundle: Layout.own, name: "FlipBar", subLabel: "",
      frame: CGRect(x: 900, y: 4, width: 24, height: 24), isSystem: true, symbolName: nil)
    let paOneDrive = ItemDescriptor(
      key: "com.microsoft.OneDrive-mac", bundle: "com.microsoft.OneDrive-mac", name: "OneDrive",
      subLabel: "", frame: CGRect(x: 940, y: 4, width: 26, height: 24))
    let paClash = ItemDescriptor(
      key: "com.follow.clash", bundle: "com.follow.clash", name: "FlClash",
      subLabel: "", frame: CGRect(x: 940, y: 4, width: 26, height: 24))
    let paStatsDisk = ItemDescriptor(
      key: "eu.exelban.Stats::title:Disk", bundle: "eu.exelban.Stats", name: "Stats",
      subLabel: "Disk", frame: CGRect(x: 1020, y: 4, width: 60, height: 24))
    let paBattery = ItemDescriptor(
      key: "com.apple.MenuBarAgent::id:com.apple.menuextra.battery",
      bundle: "com.apple.MenuBarAgent", name: "电池", subLabel: "",
      frame: CGRect(x: 1100, y: 5, width: 26, height: 22), isSystem: true, symbolName: "battery.100")
    let paStatsBat = ItemDescriptor(
      key: "eu.exelban.Stats::title:Battery", bundle: "eu.exelban.Stats", name: "Stats",
      subLabel: "Battery", frame: CGRect(x: 1140, y: 4, width: 27, height: 24))
    let paInput = ItemDescriptor(
      key: "com.apple.TextInputMenuAgent", bundle: "com.apple.TextInputMenuAgent", name: "输入法",
      subLabel: "", frame: CGRect(x: 1180, y: 4, width: 40, height: 24), isSystem: true,
      symbolName: "character.textbox")
    let paWiFi = ItemDescriptor(
      key: "com.apple.MenuBarAgent::id:com.apple.menuextra.wifi",
      bundle: "com.apple.MenuBarAgent", name: "Wi-Fi", subLabel: "",
      frame: CGRect(x: 1240, y: 5, width: 22, height: 22), isSystem: true, symbolName: "wifi")
    let paLive = [paFlipBar, paOneDrive, paClash, paStatsDisk, paBattery, paStatsBat, paInput, paWiFi]

    // 1. Interleaved order on Page 1 matches live positions (OneDrive between FlipBar and Stats Disk)
    let paPage0 = pa.resolvedItemOrder(for: .page(0), liveItems: paLive)
    check(
      paPage0 == [
        paFlipBar.key, paOneDrive.key, paStatsDisk.key, paBattery.key, paStatsBat.key, paInput.key,
        paWiFi.key,
      ])
    check(pa.desiredItemOrder(forPage: 0, liveItems: paLive) == paPage0)

    // Save interleaved order explicitly on both pages
    pa.setItemOrder(paPage0, for: .page(0))
    let paPage1Initial = [
      paFlipBar.key, paClash.key, paStatsDisk.key, paBattery.key, paStatsBat.key, paInput.key,
      paWiFi.key,
    ]
    pa.setItemOrder(paPage1Initial, for: .page(1))

    // 2. Drag Wi-Fi before Battery inside Page 2 -> syncs pinned order across alwaysVisible & Page 1
    pa.dropItem(paWiFi.key, from: .page(1), into: .page(1), before: paBattery.key, liveItems: paLive)
    check(
      pa.resolvedItemOrder(for: .page(1), liveItems: paLive) == [
        paFlipBar.key, paClash.key, paStatsDisk.key, paWiFi.key, paBattery.key, paStatsBat.key,
        paInput.key,
      ])
    check(
      pa.resolvedItemOrder(for: .page(0), liveItems: paLive) == [
        paFlipBar.key, paOneDrive.key, paStatsDisk.key, paWiFi.key, paBattery.key, paStatsBat.key,
        paInput.key,
      ])
    let avOrder = pa.resolvedItemOrder(for: .alwaysVisible, liveItems: paLive)
    check(avOrder.firstIndex(of: paWiFi.key)! < avOrder.firstIndex(of: paBattery.key)!)

    // 3. Drag pinned Stats Disk within Page 1 before OneDrive -> reorders & stays pinned, never leaks into pages[0].apps
    pa.dropItem(paStatsDisk.key, from: .page(0), into: .page(0), before: paOneDrive.key, liveItems: paLive)
    check(pa.bucket(of: "eu.exelban.Stats") == .alwaysVisible)
    check(!pa.pages[0].apps.contains("eu.exelban.Stats"))
    check(
      pa.resolvedItemOrder(for: .page(0), liveItems: paLive) == [
        paFlipBar.key, paStatsDisk.key, paOneDrive.key, paWiFi.key, paBattery.key, paStatsBat.key,
        paInput.key,
      ])

    // 4. Snapshot round-trip preserves interleaved page itemOrder with system & pinned keys
    let paSnapData = try! JSONEncoder().encode(pa.snapshot)
    let paRestored = Layout(snapshot: try! JSONDecoder().decode(LayoutSnapshot.self, from: paSnapData))
    check(
      paRestored.resolvedItemOrder(for: .page(0), liveItems: paLive) == [
        paFlipBar.key, paStatsDisk.key, paOneDrive.key, paWiFi.key, paBattery.key, paStatsBat.key,
        paInput.key,
      ])

    // 5. Drag pinned Stats Disk from Page 1 into Page 2 -> refused (stays pinned)
    pa.dropItem(paStatsDisk.key, from: .page(0), into: .page(1), before: paClash.key, liveItems: paLive)
    check(pa.bucket(of: "eu.exelban.Stats") == .alwaysVisible)

    // 6. Drag pinned Stats Disk from alwaysVisible into Page 2 -> unpins & moves all sibling sub-items to Page 2
    pa.dropItem(paStatsDisk.key, from: .alwaysVisible, into: .page(1), before: paClash.key, liveItems: paLive)
    check(pa.bucket(of: "eu.exelban.Stats") == .page(1))
    let paAfterUnpin = pa.resolvedItemOrder(for: .page(1), liveItems: paLive)
    check(paAfterUnpin.firstIndex(of: paStatsDisk.key)! < paAfterUnpin.firstIndex(of: paClash.key)!)
    check(paAfterUnpin.firstIndex(of: paStatsBat.key)! < paAfterUnpin.firstIndex(of: paClash.key)!)

    // mergeVisibleAndOfflineKeys keeps offline page apps with page apps (never past Wi-Fi)
    var mergeLayout = Layout([])
    mergeLayout.assign("com.google.GeminiMacOS.launcher", to: .page(1))
    mergeLayout.assign("com.follow.clash", to: .page(1))
    mergeLayout.assign("com.TickTick.task.mac", to: .page(1))
    mergeLayout.assign("com.openai.codex", to: .page(1))
    let mFlipBar = ItemDescriptor(
      key: Layout.own, bundle: Layout.own, name: "FlipBar", subLabel: "",
      frame: CGRect(x: 900, y: 4, width: 24, height: 24), isSystem: true, symbolName: nil)
    let mGemini = ItemDescriptor(
      key: "com.google.GeminiMacOS.launcher", bundle: "com.google.GeminiMacOS.launcher",
      name: "Gemini", subLabel: "", frame: CGRect(x: 930, y: 4, width: 28, height: 24))
    let mClash = ItemDescriptor(
      key: "com.follow.clash", bundle: "com.follow.clash", name: "FlClash", subLabel: "",
      frame: CGRect(x: 970, y: 4, width: 28, height: 24))
    let mTickTick = ItemDescriptor(
      key: "com.TickTick.task.mac", bundle: "com.TickTick.task.mac", name: "TickTick",
      subLabel: "", frame: CGRect(x: 1010, y: 4, width: 32, height: 24))
    let mCodexOffline = ItemDescriptor(
      key: "com.openai.codex", bundle: "com.openai.codex", name: "Codex", subLabel: "", frame: nil)
    let mBattery = ItemDescriptor(
      key: "com.apple.MenuBarAgent::id:com.apple.menuextra.battery",
      bundle: "com.apple.MenuBarAgent", name: "电池", subLabel: "",
      frame: CGRect(x: 1100, y: 5, width: 26, height: 22), isSystem: true, symbolName: "battery.100")
    let mWiFi = ItemDescriptor(
      key: "com.apple.MenuBarAgent::id:com.apple.menuextra.wifi",
      bundle: "com.apple.MenuBarAgent", name: "Wi-Fi", subLabel: "",
      frame: CGRect(x: 1240, y: 5, width: 22, height: 22), isSystem: true, symbolName: "wifi")
    let mergedP2 = mergeLayout.mergeVisibleAndOfflineKeys(
      items: [mFlipBar, mGemini, mClash, mTickTick, mCodexOffline, mBattery, mWiFi], for: .page(1))
    check(
      mergedP2 == [
        mFlipBar.key, mGemini.key, mClash.key, mTickTick.key, mCodexOffline.key, mBattery.key,
        mWiFi.key,
      ])
    let mergedOnlyPinned = mergeLayout.mergeVisibleAndOfflineKeys(
      items: [mFlipBar, mBattery, mWiFi, mCodexOffline], for: .page(1))
    check(mergedOnlyPinned == [mCodexOffline.key, mFlipBar.key, mBattery.key, mWiFi.key])

    // changingRightEdgeX keeps trailing stationary pinned items outside the flip animation
    var edgeLayout = Layout([])
    edgeLayout.assign("eu.exelban.Stats", to: .alwaysVisible)
    edgeLayout.assign("com.microsoft.OneDrive-mac", to: .page(0))
    edgeLayout.assign("com.TickTick.task.mac", to: .page(0))
    edgeLayout.assign("com.openai.codex", to: .page(1))
    edgeLayout.assign("com.follow.clash", to: .page(1))
    let eOneDrive = ItemDescriptor(
      key: "com.microsoft.OneDrive-mac", bundle: "com.microsoft.OneDrive-mac", name: "OneDrive",
      subLabel: "", frame: CGRect(x: 920, y: 4, width: 26, height: 24))
    let eTickTick = ItemDescriptor(
      key: "com.TickTick.task.mac", bundle: "com.TickTick.task.mac", name: "TickTick",
      subLabel: "", frame: CGRect(x: 960, y: 4, width: 40, height: 24))
    let eCodex = ItemDescriptor(
      key: "com.openai.codex", bundle: "com.openai.codex", name: "Codex",
      subLabel: "", frame: CGRect(x: 920, y: 4, width: 26, height: 24))
    let eClash = ItemDescriptor(
      key: "com.follow.clash", bundle: "com.follow.clash", name: "FlClash",
      subLabel: "", frame: CGRect(x: 960, y: 4, width: 32, height: 24))
    let eStats = ItemDescriptor(
      key: "eu.exelban.Stats::title:Disk", bundle: "eu.exelban.Stats", name: "Stats",
      subLabel: "Disk", frame: CGRect(x: 1060, y: 4, width: 40, height: 24))
    let eBat = ItemDescriptor(
      key: "com.apple.MenuBarAgent::id:com.apple.menuextra.battery",
      bundle: "com.apple.MenuBarAgent", name: "电池", subLabel: "",
      frame: CGRect(x: 1103, y: 5, width: 26, height: 22), isSystem: true, symbolName: "battery.100")
    let eWiFi = ItemDescriptor(
      key: "com.apple.MenuBarAgent::id:com.apple.menuextra.wifi",
      bundle: "com.apple.MenuBarAgent", name: "Wi-Fi", subLabel: "",
      frame: CGRect(x: 1262, y: 5, width: 22, height: 22), isSystem: true, symbolName: "wifi")
    let eLive = [eOneDrive, eTickTick, eCodex, eClash, eStats, eBat, eWiFi]
    check(edgeLayout.changingRightEdgeX(fromPage: 0, toPage: 1, liveItems: eLive) == 1060)
    // When a page-only app sits between Battery and Wi-Fi, only Wi-Fi stays stationary
    let eClashRight = ItemDescriptor(
      key: "com.follow.clash", bundle: "com.follow.clash", name: "FlClash",
      subLabel: "", frame: CGRect(x: 1150, y: 4, width: 32, height: 24))
    check(
      edgeLayout.changingRightEdgeX(
        fromPage: 0, toPage: 1,
        liveItems: [eOneDrive, eTickTick, eCodex, eClashRight, eStats, eBat, eWiFi]
      ) == 1262)
    // When no stationary trailing pinned items exist, returns nil (full width fallback)
    var noPinLayout = Layout([])
    noPinLayout.assign("com.microsoft.OneDrive-mac", to: .page(0))
    noPinLayout.assign("com.follow.clash", to: .page(1))
    check(
      noPinLayout.changingRightEdgeX(
        fromPage: 0, toPage: 1, liveItems: [eOneDrive, eClash]
      ) == nil)

    // A page-only FlipBar must never be cropped out by a stale pinned boundary.
    var ownEdge = Layout([])
    ownEdge.setOwnIconPlacement(.page("page-2"))
    ownEdge.setItemOrder([own, eBat.key, eWiFi.key], for: .page(1))
    let ownRight = ItemDescriptor(
      key: own, bundle: own, name: "FlipBar", subLabel: "",
      frame: CGRect(x: 1150, y: 4, width: 26, height: 24), isSystem: true)
    for (old, new) in [(0, 1), (1, 0)] {
      check(ownEdge.changingBundles(fromPage: old, toPage: new).contains(own))
      check(ownEdge.changingRightEdgeX(
        fromPage: old, toPage: new, liveItems: [eBat, eWiFi, ownRight]) == nil)
      check(ownEdge.changingRightEdgeX(
        fromPage: old, toPage: new, liveItems: [eBat, eWiFi, sysFlipBar]) == 1103)
    }
    ownEdge.setOwnIconPlacement(.alwaysHidden)
    check(!ownEdge.changingBundles(fromPage: 0, toPage: 1).contains(own))
    check(ownEdge.changingRightEdgeX(
      fromPage: 0, toPage: 1, liveItems: [eBat, eWiFi, ownRight]) == 1103)

    // Wheel gate tests
    var wheel = WheelGate()
    check(!wheel.accept(time: 0, delta: 1, onBar: false, momentum: false))
    check(wheel.accept(time: 0, delta: 1, onBar: true, momentum: false))
    check(!wheel.accept(time: 0.2, delta: 1, onBar: true, momentum: false))
    check(!wheel.accept(time: 1, delta: 1, onBar: true, momentum: true))
    check(wheel.accept(time: 1, delta: 1, onBar: true, momentum: false))

    // FocusClassifier tests (Issue 5)
    check(
      !FocusClassifier.classify(
        identifier: "WiFi", description: "Wi-Fi", title: "", value: nil,
        alwaysShownInMenuBar: true
      ).isActive)
    check(
      !FocusClassifier.classify(
        identifier: "Battery", description: "Battery", title: "100%", value: nil,
        alwaysShownInMenuBar: true
      ).isActive)
    check(
      !FocusClassifier.classify(
        identifier: "Clock", description: "Clock", title: "22:00", value: nil,
        alwaysShownInMenuBar: true
      ).isActive)
    check(
      !FocusClassifier.classify(
        identifier: "BentoBox-0", description: "Control Center", title: "", value: nil,
        alwaysShownInMenuBar: true
      ).isActive)

    let dndEn = FocusClassifier.classify(
      identifier: "FocusModes", description: "Focus, Do Not Disturb", title: "", value: nil,
      alwaysShownInMenuBar: true)
    check(dndEn.isActive && dndEn.modeName == "Do Not Disturb" && dndEn.symbolName == "moon.fill")

    let dndZh = FocusClassifier.classify(
      identifier: "FocusModes", description: "专注模式，勿扰模式", title: "", value: nil,
      alwaysShownInMenuBar: true)
    check(dndZh.isActive && dndZh.modeName == "勿扰模式" && dndZh.symbolName == "moon.fill")

    let sleepEn = FocusClassifier.classify(
      identifier: "FocusModes", description: "Focus, Sleep", title: "", value: nil,
      alwaysShownInMenuBar: true)
    check(sleepEn.isActive && sleepEn.modeName == "Sleep" && sleepEn.symbolName == "bed.double.fill")

    let workZh = FocusClassifier.classify(
      identifier: "FocusModes", description: "专注模式，工作", title: "", value: nil,
      alwaysShownInMenuBar: true)
    check(workZh.isActive && workZh.modeName == "工作" && workZh.symbolName == "briefcase.fill")

    let drivingEn = FocusClassifier.classify(
      identifier: "FocusModes", description: "Focus, Driving", title: "", value: nil,
      alwaysShownInMenuBar: true)
    check(drivingEn.isActive && drivingEn.modeName == "Driving" && drivingEn.symbolName == "car.fill")

    let readingEn = FocusClassifier.classify(
      identifier: "FocusModes", description: "Focus, Reading", title: "", value: nil,
      alwaysShownInMenuBar: true)
    check(readingEn.isActive && readingEn.modeName == "Reading" && readingEn.symbolName == "book.fill")

    check(
      !FocusClassifier.classify(
        identifier: "FocusModes", description: "Focus", title: "", value: nil,
        alwaysShownInMenuBar: true
      ).isActive)
    check(
      !FocusClassifier.classify(
        identifier: "FocusModes", description: "专注模式", title: "", value: "0",
        alwaysShownInMenuBar: true
      ).isActive)
    check(
      FocusClassifier.classify(
        identifier: "FocusModes", description: "Focus", title: "", value: nil,
        alwaysShownInMenuBar: false
      ).isActive)
    check(
      FocusClassifier.classify(
        identifier: "FocusModes", description: "Focus", title: "", value: "1",
        alwaysShownInMenuBar: true
      ).isActive)

    // Appearance tests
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

    var cfg = AppearanceConfig()

    cfg.showCountBadge = false
    check(cfg.statusItemTitle(active: true, hiddenCount: 3).isEmpty)
    cfg.showCountBadge = true
    check(cfg.statusItemTitle(active: false, hiddenCount: 3).isEmpty)
    check(cfg.statusItemTitle(active: true, hiddenCount: 0).isEmpty)
    check(cfg.statusItemTitle(active: true, hiddenCount: 5) == " 5")

    check(cfg.statusItemTooltip(enabled: true, active: true, hiddenCount: 3).contains("已收纳 3"))
    check(cfg.statusItemTooltip(enabled: true, active: false, hiddenCount: 3).contains("等待收纳就绪"))
    check(cfg.statusItemTooltip(enabled: false, active: false, hiddenCount: 0).contains("未开启收纳"))
    cfg.showCountBadge = false
    check(cfg.statusItemTitle(active: true, hiddenCount: 3, activePageIndex: 1, pageCount: 3).isEmpty)
    check(AutoReturnDelay.clamp(0) == .off)
    check(AutoReturnDelay.clamp(3) == .sec3)
    check(AutoReturnDelay.clamp(5) == .sec5)
    check(AutoReturnDelay.clamp(10) == .sec10)
    check(AutoReturnDelay.clamp(15) == .sec15)
    check(AutoReturnDelay.clamp(99) == .sec5)
    cfg.showCountBadge = true
    check(cfg.statusItemTitle(active: true, hiddenCount: 3, activePageIndex: 1, pageCount: 2).isEmpty)
    check(
      cfg.statusItemTitle(active: true, hiddenCount: 3, activePageIndex: 1, pageCount: 3) == " 2")
    check(
      cfg.statusItemTitle(active: true, hiddenCount: 3, activePageIndex: 2, pageCount: 3) == " 3")
    check(
      cfg.statusItemTooltip(
        enabled: true, active: true, hiddenCount: 3, activePageIndex: 1, activePageName: "工作页"
      ).contains("工作页"))

    // SettingsSection & IconFilter tests
    check(SettingsSection.allCases.count == 4)
    for sec in SettingsSection.allCases {
      check(!sec.title.isEmpty && !sec.symbolName.isEmpty && !sec.id.isEmpty)
    }
    check(IconFilter.matches(name: "FlClash", bundle: "com.follow.clash", query: ""))
    check(IconFilter.matches(name: "FlClash", bundle: "com.follow.clash", query: "   "))
    check(IconFilter.matches(name: "FlClash", bundle: "com.follow.clash", query: "clash"))
    check(IconFilter.matches(name: "滴答清单", bundle: "com.TickTick.task.mac", query: "ticktick"))
    check(!IconFilter.matches(name: "WeChat", bundle: "com.tencent.xinWeChat", query: "stats"))

    // MenuBarMatting tests
    let darkBg: [UInt8] = [
      45, 55, 85, 255,
      45, 55, 85, 255,
      45, 55, 85, 255,
      45, 55, 85, 255,
    ]
    let darkComp: [UInt8] = [
      45, 55, 85, 255,      // matches background -> pure transparent
      255, 255, 255, 255,   // solid white glyph
      150, 155, 170, 255,   // anti-aliased white edge
      200, 120, 60, 255,    // colored icon pixel
    ]
    check(MenuBarMatting.backgroundMatchesComposite(composite: darkComp, background: darkBg, pixelCount: 4))
    let opaqueMismatch: [UInt8] = [
      240, 240, 240, 255,
      240, 240, 240, 255,
      240, 240, 240, 255,
      240, 240, 240, 255,
    ]
    check(!MenuBarMatting.backgroundMatchesComposite(composite: opaqueMismatch, background: darkBg, pixelCount: 4))

    let darkExtracted = MenuBarMatting.extractPremultipliedForeground(
      composite: darkComp, background: darkBg, pixelCount: 4)
    check(darkExtracted[0] == 0 && darkExtracted[1] == 0 && darkExtracted[2] == 0 && darkExtracted[3] == 0)
    for px in 0..<4 {
      let o = px * 4
      let a = darkExtracted[o + 3]
      check(darkExtracted[o] <= a && darkExtracted[o + 1] <= a && darkExtracted[o + 2] <= a)
      let af = Double(a) / 255.0
      let rr = Double(darkExtracted[o]) + (1.0 - af) * Double(darkBg[o])
      let rg = Double(darkExtracted[o + 1]) + (1.0 - af) * Double(darkBg[o + 1])
      let rb = Double(darkExtracted[o + 2]) + (1.0 - af) * Double(darkBg[o + 2])
      check(
        abs(rr - Double(darkComp[o])) <= 1.0
          && abs(rg - Double(darkComp[o + 1])) <= 1.0
          && abs(rb - Double(darkComp[o + 2])) <= 1.0)
    }

    // Dark glyph over light sky background
    let lightBg: [UInt8] = [230, 235, 240, 255, 230, 235, 240, 255]
    let lightComp: [UInt8] = [230, 235, 240, 255, 30, 35, 40, 255]
    let lightExtracted = MenuBarMatting.extractPremultipliedForeground(
      composite: lightComp, background: lightBg, pixelCount: 2)
    check(lightExtracted[3] == 0)
    let la = Double(lightExtracted[7]) / 255.0
    check(
      lightExtracted[4] <= lightExtracted[7]
        && lightExtracted[5] <= lightExtracted[7]
        && lightExtracted[6] <= lightExtracted[7])
    check(
      abs(Double(lightExtracted[4]) + (1.0 - la) * 230.0 - 30.0) <= 1.0
        && abs(Double(lightExtracted[5]) + (1.0 - la) * 235.0 - 35.0) <= 1.0
        && abs(Double(lightExtracted[6]) + (1.0 - la) * 240.0 - 40.0) <= 1.0)

    // Pixel stability helpers
    let base10 = [UInt8](repeating: 100, count: 10 * 4)
    var noise10 = base10
    noise10[0] = 103
    noise10[5] = 97
    check(MenuBarMatting.changedPixelCount(first: base10, second: base10, pixelCount: 10) == 0)
    check(MenuBarMatting.imagesAreStable(first: base10, second: base10, pixelCount: 10))
    check(MenuBarMatting.changedPixelCount(first: base10, second: noise10, pixelCount: 10) == 0)
    check(MenuBarMatting.imagesAreStable(first: base10, second: noise10, pixelCount: 10))
    var diff1 = base10
    diff1[0] = 140
    check(MenuBarMatting.changedPixelCount(first: base10, second: diff1, pixelCount: 10) == 1)
    check(MenuBarMatting.imagesAreStable(first: base10, second: diff1, pixelCount: 10))
    var diff8 = base10
    for px in 0..<8 {
      diff8[px * 4] = 140
    }
    check(MenuBarMatting.changedPixelCount(first: base10, second: diff8, pixelCount: 10) == 8)
    check(!MenuBarMatting.imagesAreStable(first: base10, second: diff8, pixelCount: 10))

    // MenuBarMatting.applyRealBackgroundShadow tests
    do {
      let w = 10
      let h = 4
      let count = w * h
      func makeSolid(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> [UInt8] {
        var arr = [UInt8](repeating: 255, count: count * 4)
        for i in 0..<count {
          let o = i * 4
          arr[o] = r
          arr[o + 1] = g
          arr[o + 2] = b
          arr[o + 3] = 255
        }
        return arr
      }
      func setPx(_ arr: inout [UInt8], _ x: Int, _ y: Int, _ r: Int, _ g: Int, _ b: Int) {
        let o = (y * w + x) * 4
        arr[o] = UInt8(min(255, max(0, r)))
        arr[o + 1] = UInt8(min(255, max(0, g)))
        arr[o + 2] = UInt8(min(255, max(0, b)))
        arr[o + 3] = 255
      }
      func px(_ arr: [UInt8], _ x: Int, _ y: Int) -> (Int, Int, Int, Int) {
        let o = (y * w + x) * 4
        return (Int(arr[o]), Int(arr[o + 1]), Int(arr[o + 2]), Int(arr[o + 3]))
      }

      // 1. Blank desktop no-op: realComposite == sckComposite -> equals sckBackground byte-for-byte
      var sckBg = makeSolid(235, 235, 235)
      var sckComp = sckBg
      setPx(&sckComp, 4, 1, 30, 30, 30)
      let realSame = sckComp
      let noopOut = MenuBarMatting.applyRealBackgroundShadow(
        sckBackground: sckBg, sckComposite: sckComp, realComposite: realSame, width: w, height: h)
      check(noopOut == sckBg)

      // 2. Upward window shadow gradient + icon glyph interpolation (x=4..5 on row y=3)
      sckBg = makeSolid(235, 235, 235)
      sckComp = sckBg
      var realComp = sckBg
      for y in 0..<h {
        let rowDelta = y == 3 ? -30 : (y == 2 ? -10 : 0)
        for x in 0..<w {
          let trueDelta = y == 3 ? (rowDelta - x * 2) : rowDelta  // y=3: -30..-48 across x=0..9
          setPx(&realComp, x, y, 235 + trueDelta, 235 + trueDelta, 235 + trueDelta)
        }
      }
      // Put a dark icon at x=4..5 on row y=3 (real is darkened even further to 20)
      setPx(&sckComp, 4, 3, 30, 30, 30)
      setPx(&sckComp, 5, 3, 30, 30, 30)
      setPx(&realComp, 4, 3, 20, 20, 20)
      setPx(&realComp, 5, 3, 20, 20, 20)
      let shadowed = MenuBarMatting.applyRealBackgroundShadow(
        sckBackground: sckBg, sckComposite: sckComp, realComposite: realComp, width: w, height: h)
      // Non-icon pixels retain exact real shadow
      check(px(shadowed, 0, 3) == (205, 205, 205, 255))
      check(px(shadowed, 9, 3) == (187, 187, 187, 255))
      // Icon pixels interpolated smoothly between x=2 (-34) and x=7 (-44) (due to 1px dilation)
      let p4 = px(shadowed, 4, 3)
      let p5 = px(shadowed, 5, 3)
      check(abs(p4.0 - (235 - 38)) <= 1 && p4.0 == p4.1 && p4.1 == p4.2 && p4.3 == 255)
      check(abs(p5.0 - (235 - 40)) <= 1 && p5.0 == p5.1 && p5.1 == p5.2 && p5.3 == 255)

      // 3. Outlier rejection: bright positive delta and high channel spread are interpolated over
      var realOutlier = makeSolid(195, 195, 195)
      setPx(&realOutlier, 3, 1, 255, 255, 255)  // +20 positive delta vs 235
      setPx(&realOutlier, 6, 1, 235, 190, 190)  // spread = 45 > 24
      let outlierOut = MenuBarMatting.applyRealBackgroundShadow(
        sckBackground: sckBg, sckComposite: sckBg, realComposite: realOutlier, width: w, height: h)
      check(px(outlierOut, 3, 1) == (195, 195, 195, 255))
      check(px(outlierOut, 6, 1) == (195, 195, 195, 255))

      // 4. All-icon row fallback borrows shadow delta from nearest valid row
      var sckAllIcon = sckBg
      var realAllIcon = makeSolid(235, 235, 235)
      for x in 0..<w {
        setPx(&realAllIcon, x, 0, 235, 235, 235)
        setPx(&realAllIcon, x, 1, 235, 235, 235)
        setPx(&realAllIcon, x, 2, 195, 195, 195)
        setPx(&sckAllIcon, x, 3, 30, 30, 30)
        setPx(&realAllIcon, x, 3, 20, 20, 20)
      }
      let fallbackRowOut = MenuBarMatting.applyRealBackgroundShadow(
        sckBackground: sckBg, sckComposite: sckAllIcon, realComposite: realAllIcon, width: w,
        height: h)
      check(px(fallbackRowOut, 0, 3) == (195, 195, 195, 255))
      check(px(fallbackRowOut, 5, 3) == (195, 195, 195, 255))
      check(px(fallbackRowOut, 9, 3) == (195, 195, 195, 255))
    }

    // FocusDatabaseParser tests
    let sampleConfigsJSON = """
    {
      "data": [{
        "modeConfigurations": {
          "com.apple.focus.work": {
            "mode": { "name": "工作", "symbolImageName": "briefcase.fill" },
            "triggers": [{
              "enabledSetting": 2,
              "timePeriodStartTimeHour": 9,
              "timePeriodStartTimeMinute": 0,
              "timePeriodEndTimeHour": 18,
              "timePeriodEndTimeMinute": 0,
              "timePeriodWeekdays": 62
            }]
          },
          "custom-coding-uuid": {
            "mode": { "name": "深度写代码", "symbolImageName": "laptopcomputer" },
            "triggers": []
          },
          "com.apple.sleep.sleep-mode": {
            "mode": { "name": "睡眠", "symbolImageName": "bed.double.fill" },
            "triggers": [{
              "enabledSetting": 2,
              "timePeriodStartTimeHour": 23,
              "timePeriodStartTimeMinute": 0,
              "timePeriodEndTimeHour": 7,
              "timePeriodEndTimeMinute": 0
            }]
          }
        }
      }]
    }
    """.data(using: .utf8)!

    let workAssertionJSON = """
    {
      "data": [{
        "storeAssertionRecords": [{
          "assertionStartDateTimestamp": 100.0,
          "assertionDetails": { "assertionDetailsModeIdentifier": "com.apple.focus.work" }
        }]
      }]
    }
    """.data(using: .utf8)!
    let parsedWork = FocusDatabaseParser.parse(
      assertionsData: workAssertionJSON, configurationsData: sampleConfigsJSON)
    check(parsedWork.isActive && parsedWork.modeName == "工作" && parsedWork.symbolName == "briefcase.fill")

    let customAssertionJSON = """
    {
      "data": [{
        "storeAssertionRecords": [{
          "assertionStartDateTimestamp": 200.0,
          "assertionDetails": { "assertionDetailsModeIdentifier": "custom-coding-uuid" }
        }]
      }]
    }
    """.data(using: .utf8)!
    let parsedCustom = FocusDatabaseParser.parse(
      assertionsData: customAssertionJSON, configurationsData: sampleConfigsJSON)
    check(
      parsedCustom.isActive && parsedCustom.modeName == "深度写代码"
        && parsedCustom.symbolName == "laptopcomputer")

    let multiAssertionJSON = """
    {
      "data": [{
        "storeAssertionRecords": [
          {
            "assertionStartDateTimestamp": 100.0,
            "assertionDetails": { "assertionDetailsModeIdentifier": "com.apple.focus.work" }
          },
          {
            "assertionStartDateTimestamp": 300.0,
            "assertionDetails": { "assertionDetailsModeIdentifier": "custom-coding-uuid" }
          }
        ]
      }]
    }
    """.data(using: .utf8)!
    let parsedLatest = FocusDatabaseParser.parse(
      assertionsData: multiAssertionJSON, configurationsData: sampleConfigsJSON)
    check(parsedLatest.modeName == "深度写代码" && parsedLatest.symbolName == "laptopcomputer")

    let emptyAssertionJSON = """
    { "data": [{ "storeAssertionRecords": [] }] }
    """.data(using: .utf8)!
    check(
      !FocusDatabaseParser.parse(
        assertionsData: emptyAssertionJSON, configurationsData: sampleConfigsJSON,
        fallbackIsFocused: false
      ).isActive)

    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    // Monday 2026-12-28 10:30 UTC (weekday = 2, bit 1 -> mask 62 = Mon..Fri)
    let workTime = cal.date(
      from: DateComponents(year: 2026, month: 12, day: 28, hour: 10, minute: 30))!
    let scheduledWork = FocusDatabaseParser.parse(
      assertionsData: emptyAssertionJSON, configurationsData: sampleConfigsJSON,
      fallbackIsFocused: true, now: workTime, calendar: cal)
    check(scheduledWork.isActive && scheduledWork.modeName == "工作" && scheduledWork.symbolName == "briefcase.fill")

    // Overnight sleep trigger 23:00-07:00 checked at 02:15 UTC
    let sleepTime = cal.date(
      from: DateComponents(year: 2026, month: 12, day: 28, hour: 2, minute: 15))!
    let scheduledSleep = FocusDatabaseParser.parse(
      assertionsData: emptyAssertionJSON, configurationsData: sampleConfigsJSON,
      fallbackIsFocused: true, now: sleepTime, calendar: cal)
    check(
      scheduledSleep.isActive && scheduledSleep.modeName == "睡眠"
        && scheduledSleep.symbolName == "bed.double.fill")

    // Saturday 2026-12-26 14:00 UTC -> no matching schedule -> generic fallback
    let weekendTime = cal.date(
      from: DateComponents(year: 2026, month: 12, day: 26, hour: 14, minute: 0))!
    let fallbackNoMatch = FocusDatabaseParser.parse(
      assertionsData: emptyAssertionJSON, configurationsData: sampleConfigsJSON,
      fallbackIsFocused: true, now: weekendTime, calendar: cal)
    check(
      fallbackNoMatch.isActive && fallbackNoMatch.modeName == "专注模式"
        && fallbackNoMatch.symbolName == "moon.fill")

    let fallbackNil = FocusDatabaseParser.parse(
      assertionsData: nil, configurationsData: nil, fallbackIsFocused: true)
    check(
      fallbackNil.isActive && fallbackNil.modeName == "专注模式"
        && fallbackNil.symbolName == "moon.fill")
    check(
      FocusClassifier.publicFallbackSymbol(for: "person.lanyardcard.fill", modeName: "工作")
        == "lanyardcard.fill")
    check(
      FocusClassifier.publicFallbackSymbol(for: "apple.mindfulness", modeName: "正念")
        == "figure.mind.and.body")
    check(
      FocusClassifier.publicFallbackSymbol(for: "unknown.private.glyph", modeName: "睡眠")
        == "bed.double.fill")
    check(
      FocusClassifier.publicFallbackSymbol(for: "_gm", modeName: "Reduce Interruptions")
        == "apple.intelligence")
    check(
      FocusClassifier.focusDetailsActionName(
        in: ["AXPress", "Name:show details\nTarget:0x0\nSelector:(null)"]
      ) == "Name:show details\nTarget:0x0\nSelector:(null)")
    check(
      FocusClassifier.focusDetailsActionName(
        in: ["AXPress", "Name:显示详细信息\nTarget:0x0\nSelector:(null)"]
      ) == "Name:显示详细信息\nTarget:0x0\nSelector:(null)")
    check(FocusClassifier.focusDetailsActionName(in: ["AXPress", "AXShowMenu"]) == nil)

    // Reduce Interruptions stores "_gm" in symbolDescriptor.imageName with legacy moon.fill in symbolImageName
    let riAssertionJSON = """
    {
      "data": [{
        "storeAssertionRecords": [{
          "assertionStartDateTimestamp": 400.0,
          "assertionDetails": { "assertionDetailsModeIdentifier": "com.apple.focus.reduce-interruptions" }
        }]
      }]
    }
    """.data(using: .utf8)!
    let riDescConfigJSON = """
    {
      "data": [{
        "modeConfigurations": {
          "com.apple.focus.reduce-interruptions": {
            "mode": {
              "name": "Reduce Interruptions",
              "symbolImageName": "moon.fill",
              "symbolDescriptor": { "imageName": "_gm" }
            }
          }
        }
      }]
    }
    """.data(using: .utf8)!
    let riDesc = FocusDatabaseParser.parse(
      assertionsData: riAssertionJSON, configurationsData: riDescConfigJSON)
    check(riDesc.isActive && riDesc.modeName == "Reduce Interruptions" && riDesc.symbolName == "_gm")

    let riLegacyConfigJSON = """
    {
      "data": [{
        "modeConfigurations": {
          "com.apple.focus.reduce-interruptions": {
            "mode": {
              "name": "Reduce Interruptions",
              "symbolImageName": "moon.fill"
            }
          }
        }
      }]
    }
    """.data(using: .utf8)!
    let riLegacy = FocusDatabaseParser.parse(
      assertionsData: riAssertionJSON, configurationsData: riLegacyConfigJSON)
    check(
      riLegacy.isActive && riLegacy.modeName == "Reduce Interruptions"
        && riLegacy.symbolName == "apple.intelligence")

    // NewAppPolicy & Layout.ingestDiscoveredBundles tests
    check(NewAppPolicy.keepOnPage1.targetBucket == .page(0))
    check(NewAppPolicy.putOnPage2.targetBucket == .page(1))
    check(NewAppPolicy.alwaysHidden.targetBucket == .alwaysHidden)
    check(Layout.isAutoManagedNewApp("com.example.tool"))
    check(!Layout.isAutoManagedNewApp("com.apple.weather.menu"))
    check(!Layout.isAutoManagedNewApp("com.apple.controlcenter"))
    check(!Layout.isAutoManagedNewApp(Layout.own))

    var ingestLayout = Layout(["existing.p2"])
    ingestLayout.assign("existing.pinned", to: .alwaysVisible)
    var known: Set<String> = ["existing.known"]

    // keepOnPage1 records known bundles without assigning them to page 2 / hidden
    let addedP1 = ingestLayout.ingestDiscoveredBundles(
      ["existing.known", "existing.p2", "existing.pinned", "new.p1", "com.apple.weather.menu"],
      knownBundles: &known,
      policy: .keepOnPage1
    )
    check(addedP1.isEmpty)
    check(known.contains("new.p1"))
    check(known.contains("existing.p2"))
    check(known.contains("existing.pinned"))
    check(!known.contains("com.apple.weather.menu"))
    check(!ingestLayout.isExplicitlyAssigned("new.p1"))

    // putOnPage2 assigns truly new apps to page 2, never touching known/explicit/Apple apps
    let addedP2 = ingestLayout.ingestDiscoveredBundles(
      ["existing.known", "new.p1", "new.p2", "new.p2", "com.apple.weather.menu"],
      knownBundles: &known,
      policy: .putOnPage2
    )
    check(addedP2 == ["new.p2"])
    check(ingestLayout.bucket(of: "new.p2") == .page(1))
    check(ingestLayout.bucket(of: "existing.pinned") == .alwaysVisible)
    check(ingestLayout.bucket(of: "existing.p2") == .page(1))
    check(!ingestLayout.isExplicitlyAssigned("new.p1"))

    // alwaysHidden assigns truly new apps to alwaysHidden bucket
    let addedHidden = ingestLayout.ingestDiscoveredBundles(
      ["new.hidden", "new.p2"],
      knownBundles: &known,
      policy: .alwaysHidden
    )
    check(addedHidden == ["new.hidden"])
    check(ingestLayout.bucket(of: "new.hidden") == .alwaysHidden)
    check(ingestLayout.bucket(of: "new.p2") == .page(1))

    // HUD styles & math tests
    check(HUDTheme.allCases.count == 5)
    check(HUDTintColor.allCases.count == 6)
    check(HUDIndicatorStyle.allCases.count == 3)
    check(HUDTintColor.accent.rgb == nil)
    check(HUDTintColor.violet.rgb != nil)
    check(HUDStyleMath.clampedTint(-0.5) == 0.0)
    check(HUDStyleMath.clampedTint(0.42) == 0.42)
    check(HUDStyleMath.clampedTint(1.8) == 1.0)
    check(HUDStyleMath.needsReadabilityWarning(theme: .liquidGlass, tint: 0.05))
    check(!HUDStyleMath.needsReadabilityWarning(theme: .liquidGlass, tint: 0.20))
    check(!HUDStyleMath.needsReadabilityWarning(theme: .graphite, tint: 0.0))

    // Display placement & snapping math tests
    let primaryScreen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let hudSize = CGSize(width: 120, height: 26)
    let usable = HUDPlacementMath.usableBounds(
      screenFrame: primaryScreen, menuBarHeight: 24, hudSize: hudSize)
    check(usable.minX == 12 && usable.maxX == 1308)
    check(usable.minY == 12 && usable.maxY == 844)

    let defOrig = HUDPlacementMath.defaultOrigin(
      screenFrame: primaryScreen, menuBarHeight: 24, auxTopRightMidX: 1200, hudSize: hudSize)
    check(defOrig.x == 1140 && defOrig.y == 844)

    // Clamping outside screen
    let clampedLow = HUDPlacementMath.evaluateDrag(
      rawOrigin: CGPoint(x: -100, y: -50),
      screenFrame: primaryScreen,
      menuBarHeight: 24,
      hudSize: hudSize
    )
    check(clampedLow.origin.x == usable.minX && clampedLow.origin.y == usable.minY)
    check(clampedLow.dockedEdge == .bottom || clampedLow.dockedEdge == .left)

    // Center X/Y snap
    let centered = HUDPlacementMath.evaluateDrag(
      rawOrigin: CGPoint(x: usable.midX + 6, y: usable.midY - 8),
      screenFrame: primaryScreen,
      menuBarHeight: 24,
      hudSize: hudSize
    )
    check(centered.alignedCenterX && centered.alignedCenterY)
    check(centered.dockedEdge == .none)
    check(centered.origin.x == usable.midX.rounded() && centered.origin.y == usable.midY.rounded())

    // Edge dock snaps (top / bottom / left / right)
    let snapTop = HUDPlacementMath.evaluateDrag(
      rawOrigin: CGPoint(x: 500, y: usable.maxY - 12),
      screenFrame: primaryScreen,
      menuBarHeight: 24,
      hudSize: hudSize
    )
    check(snapTop.dockedEdge == .top && snapTop.origin.y == usable.maxY)

    let snapBottom = HUDPlacementMath.evaluateDrag(
      rawOrigin: CGPoint(x: 500, y: usable.minY + 10),
      screenFrame: primaryScreen,
      menuBarHeight: 24,
      hudSize: hudSize
    )
    check(snapBottom.dockedEdge == .bottom && snapBottom.origin.y == usable.minY)

    let snapLeft = HUDPlacementMath.evaluateDrag(
      rawOrigin: CGPoint(x: usable.minX + 10, y: 400),
      screenFrame: primaryScreen,
      menuBarHeight: 24,
      hudSize: hudSize
    )
    check(snapLeft.dockedEdge == .left && snapLeft.origin.x == usable.minX)

    let snapRight = HUDPlacementMath.evaluateDrag(
      rawOrigin: CGPoint(x: usable.maxX - 10, y: 400),
      screenFrame: primaryScreen,
      menuBarHeight: 24,
      hudSize: hudSize
    )
    check(snapRight.dockedEdge == .right && snapRight.origin.x == usable.maxX)

    // Secondary display with negative X coordinates
    let secondaryScreen = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    let secUsable = HUDPlacementMath.usableBounds(
      screenFrame: secondaryScreen, menuBarHeight: 24, hudSize: hudSize)
    let resolvedSec = HUDPlacementMath.resolvedOrigin(
      placement: DisplayHUDPlacement(normalizedX: 0.0, normalizedY: 1.0, dockEdge: .left),
      screenFrame: secondaryScreen,
      menuBarHeight: 24,
      auxTopRightMidX: nil,
      hudSize: hudSize
    )
    check(resolvedSec.x == secUsable.minX && resolvedSec.y == secUsable.maxY)

    // Codable roundtrip for per-display dictionary
    let encodedPlacements = try! JSONEncoder().encode([
      "disp-1": snapTop.placement,
      "disp-2": snapLeft.placement,
    ])
    let decodedPlacements = try! JSONDecoder().decode(
      [String: DisplayHUDPlacement].self, from: encodedPlacements)
    check(decodedPlacements["disp-1"] == snapTop.placement)
    check(decodedPlacements["disp-2"] == snapLeft.placement)

    // Slide offset direction per dock edge
    check(HUDPlacementMath.slideOffset(for: .top).y > 0)
    check(HUDPlacementMath.slideOffset(for: .bottom).y < 0)
    check(HUDPlacementMath.slideOffset(for: .left).x < 0)
    check(HUDPlacementMath.slideOffset(for: .right).x > 0)

    // Localization resolution, parity & hot-switching tests
    check(L10n.resolve(.zhHans, preferredLanguages: ["en-US"]) == .zhHans)
    check(L10n.resolve(.en, preferredLanguages: ["zh-Hans-CN"]) == .en)
    check(L10n.resolve(.system, preferredLanguages: ["zh-Hans-CN", "en-US"]) == .zhHans)
    check(L10n.resolve(.system, preferredLanguages: ["zh-Hant-TW"]) == .zhHans)
    check(L10n.resolve(.system, preferredLanguages: ["en-US"]) == .en)
    check(L10n.resolve(.system, preferredLanguages: ["fr-FR"]) == .en)
    check(Set(L10n.zhStrings.keys) == Set(L10n.enStrings.keys))
    check(L10n.zhStrings.values.allSatisfy { !$0.isEmpty })
    check(L10n.enStrings.values.allSatisfy { !$0.isEmpty })

    let prevLang = L10n.current
    L10n.current = .zhHans
    check(SettingsSection.general.title == "通用与模式")
    check(HUDTheme.liquidGlass.title == "液态玻璃")
    check(NewAppPolicy.putOnPage2.title == "收纳到第 2 页")
    L10n.current = .en
    check(SettingsSection.general.title == "General & Mode")
    check(HUDTheme.liquidGlass.title == "Liquid Glass")
    check(NewAppPolicy.putOnPage2.title == "Move to Page 2")
    check(L10n.tr("store.reorder.stuck", "Page 2", 3).contains("3 times"))
    L10n.current = prevLang

    // PermissionGuideKind & PermissionGuideMath tests
    check(PermissionGuideKind.allCases.count == 3)
    check(PermissionGuideKind.accessibility.settingsURLString.contains("Privacy_Accessibility"))
    check(PermissionGuideKind.screenRecording.settingsURLString.contains("Privacy_ScreenCapture"))
    check(PermissionGuideKind.fullDiskAccess.settingsURLString.contains("Privacy_AllFiles"))
    check(!PermissionGuideKind.accessibility.mayRequireRelaunch)
    check(PermissionGuideKind.screenRecording.mayRequireRelaunch)
    check(PermissionGuideKind.fullDiskAccess.mayRequireRelaunch)
    check(PermissionGuideKind.accessibility.supportsAutoRegistration)
    check(PermissionGuideKind.screenRecording.supportsAutoRegistration)
    check(!PermissionGuideKind.fullDiskAccess.supportsAutoRegistration)

    let akRect = PermissionGuideMath.quartzToAppKit(
      CGRect(x: 200, y: 100, width: 700, height: 500),
      primaryScreenHeight: 900
    )
    check(akRect == CGRect(x: 200, y: 300, width: 700, height: 500))

    let visible = CGRect(x: 0, y: 40, width: 1440, height: 836)
    let guideSize = CGSize(width: 392, height: 260)

    // Enough room below -> dock centered below target
    let below = PermissionGuideMath.dockedPlacement(
      targetWindowFrame: CGRect(x: 370, y: 360, width: 700, height: 480),
      panelSize: guideSize,
      visibleScreenFrame: visible
    )
    check(below.edge == .below)
    check(below.origin.x == 524 && below.origin.y == 88)

    // Near bottom edge -> flip above
    let above = PermissionGuideMath.dockedPlacement(
      targetWindowFrame: CGRect(x: 370, y: 60, width: 700, height: 480),
      panelSize: guideSize,
      visibleScreenFrame: visible
    )
    check(above.edge == .above)
    check(above.origin.x == 524 && above.origin.y == 552)

    // Tall window leaving only horizontal room on right -> dock right
    let right = PermissionGuideMath.dockedPlacement(
      targetWindowFrame: CGRect(x: 100, y: 50, width: 700, height: 810),
      panelSize: guideSize,
      visibleScreenFrame: visible
    )
    check(right.edge == .right)
    check(right.origin.x == 812)

    // Tall window pushed to right edge -> dock left
    let left = PermissionGuideMath.dockedPlacement(
      targetWindowFrame: CGRect(x: 680, y: 50, width: 700, height: 810),
      panelSize: guideSize,
      visibleScreenFrame: visible
    )
    check(left.edge == .left)
    check(left.origin.x == 276)

    // No System Settings window yet -> fallback centered near bottom
    let fallback = PermissionGuideMath.dockedPlacement(
      targetWindowFrame: nil,
      panelSize: guideSize,
      visibleScreenFrame: visible
    )
    check(fallback.edge == .fallback)
    check(fallback.origin.x == 524)
    check(fallback.origin.y >= visible.minY + 10)

    // M4: Multi-display target screen selection prioritizes pointer, then intersection, then lastIndex
    let mainDisp = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let rightDisp = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
    let displays = [mainDisp, rightDisp]
    // Pointer inside rightDisp even though HUD midpoint overshoots past rightDisp's right edge
    check(
      HUDPlacementMath.selectTargetScreenIndex(
        pointer: CGPoint(x: 3340, y: 500),
        hudFrame: CGRect(x: 3320, y: 490, width: 140, height: 26),
        screenFrames: displays,
        lastIndex: 0
      ) == 1
    )
    // Pointer in dead gap above mainDisp -> pick screen with largest intersection area (rightDisp)
    check(
      HUDPlacementMath.selectTargetScreenIndex(
        pointer: CGPoint(x: 1400, y: 1200),
        hudFrame: CGRect(x: 1400, y: 500, width: 160, height: 26),
        screenFrames: displays,
        lastIndex: 0
      ) == 1
    )
    // Completely off-screen with valid lastIndex -> keep lastIndex
    check(
      HUDPlacementMath.selectTargetScreenIndex(
        pointer: CGPoint(x: 5000, y: 5000),
        hudFrame: CGRect(x: 5000, y: 5000, width: 120, height: 26),
        screenFrames: displays,
        lastIndex: 1
      ) == 1
    )

    // M5: All 4 sides blocked -> pick minimum overlap area instead of burying 90% under Settings
    let tightSettings = CGRect(x: 370, y: 80, width: 700, height: 730)
    let tightGuideSize = CGSize(width: 392, height: 300)
    let minOverlap = PermissionGuideMath.dockedPlacement(
      targetWindowFrame: tightSettings,
      panelSize: tightGuideSize,
      visibleScreenFrame: visible
    )
    let placedRect = CGRect(origin: minOverlap.origin, size: tightGuideSize)
    let overlapRect = placedRect.intersection(tightSettings)
    let overlapArea = (overlapRect.isNull || overlapRect.isEmpty) ? 0 : (overlapRect.width * overlapRect.height)
    let naiveBelowRect = CGRect(x: 524, y: 50, width: 392, height: 300)
    let naiveBelowOverlap = naiveBelowRect.intersection(tightSettings)
    let naiveBelowArea = naiveBelowOverlap.width * naiveBelowOverlap.height
    check(overlapArea < naiveBelowArea)

    // M7: MenuPage dynamic default page names switch cleanly across languages without touching custom names
    check(MenuPage.defaultPageNumber(for: "第 1 页") == 1)
    check(MenuPage.defaultPageNumber(for: "Page 2") == 2)
    check(MenuPage.defaultPageNumber(for: "  page 10 ") == 10)
    check(MenuPage.defaultPageNumber(for: "Work Tools") == nil)
    check(MenuPage.defaultPageNumber(for: "工作区") == nil)
    let pZh = MenuPage(id: "p1", name: "第 1 页", apps: [])
    let pEn = MenuPage(id: "p2", name: "Page 2", apps: [])
    let pCustom = MenuPage(id: "p3", name: "工作", apps: [])
    let savedL = L10n.current
    L10n.current = .en
    check(pZh.localizedDisplayName == "Page 1")
    check(pEn.localizedDisplayName == "Page 2")
    check(pCustom.localizedDisplayName == "工作")
    L10n.current = .zhHans
    check(pZh.localizedDisplayName == "第 1 页")
    check(pEn.localizedDisplayName == "第 2 页")
    check(pCustom.localizedDisplayName == "工作")
    L10n.current = savedL

    // L3: Layout.hasConfiguredHiddenApps & configuredHiddenCount include alwaysHidden
    var hiddenOnlyLayout = Layout([])
    check(!hiddenOnlyLayout.hasConfiguredHiddenApps)
    check(hiddenOnlyLayout.configuredHiddenCount == 0)
    hiddenOnlyLayout.assign("only.hidden", to: .alwaysHidden)
    check(hiddenOnlyLayout.order.isEmpty)
    check(hiddenOnlyLayout.hasConfiguredHiddenApps)
    check(hiddenOnlyLayout.configuredHiddenCount == 1)

    // BatteryDisplayMath unit tests
    check(
      BatteryDisplayMath.visualState(
        percentage: 85, isPluggedIn: false, isCharging: false, isFullyCharged: false, isLowPowerMode: false)
        == .discharging
    )
    check(
      BatteryDisplayMath.visualState(
        percentage: 15, isPluggedIn: false, isCharging: false, isFullyCharged: false, isLowPowerMode: false)
        == .discharging
    )
    check(
      BatteryDisplayMath.visualState(
        percentage: 42, isPluggedIn: true, isCharging: true, isFullyCharged: false, isLowPowerMode: false)
        == .charging
    )
    check(
      BatteryDisplayMath.visualState(
        percentage: 100, isPluggedIn: true, isCharging: false, isFullyCharged: true, isLowPowerMode: false)
        == .charged
    )
    check(
      BatteryDisplayMath.visualState(
        percentage: 80, isPluggedIn: true, isCharging: false, isFullyCharged: false, isLowPowerMode: false)
        == .pluggedNotCharging
    )
    check(
      BatteryDisplayMath.visualState(
        percentage: 42, isPluggedIn: true, isCharging: true, isFullyCharged: false, isLowPowerMode: true)
        == .lowPower
    )
    check(
      BatteryDisplayMath.visualState(
        percentage: 10, isPluggedIn: false, isCharging: false, isFullyCharged: false, isLowPowerMode: true)
        == .lowPower
    )
    check(BatteryDisplayMath.iconOverlay(isPluggedIn: true, isCharging: true) == .bolt)
    check(BatteryDisplayMath.iconOverlay(isPluggedIn: true, isCharging: false) == .plug)
    check(BatteryDisplayMath.iconOverlay(isPluggedIn: false, isCharging: false) == .none)

    check(BatteryDisplayMath.formatTimeRemaining(minutes: 42) == "0:42")
    check(BatteryDisplayMath.formatTimeRemaining(minutes: 318) == "5:18")
    check(BatteryDisplayMath.formatTimeRemaining(minutes: 0) == nil)
    check(BatteryDisplayMath.formatTimeRemaining(minutes: -1) == nil)
    check(BatteryDisplayMath.formatTimeRemaining(minutes: 65535) == nil)

    check(
      BatteryDisplayMath.menuBarSubtitle(
        percentage: 100, isPluggedIn: true, isCharging: false, isFullyCharged: true,
        timeToEmpty: 120, timeToFull: 30) == nil
    )
    check(
      BatteryDisplayMath.menuBarSubtitle(
        percentage: 76, isPluggedIn: true, isCharging: true, isFullyCharged: false,
        timeToEmpty: nil, timeToFull: 42) == "0:42"
    )
    check(
      BatteryDisplayMath.menuBarSubtitle(
        percentage: 84, isPluggedIn: false, isCharging: false, isFullyCharged: false,
        timeToEmpty: 318, timeToFull: nil) == "5:18"
    )
    check(
      BatteryDisplayMath.menuBarSubtitle(
        percentage: 84, isPluggedIn: false, isCharging: false, isFullyCharged: false,
        timeToEmpty: -1, timeToFull: nil) == nil
    )

    check(BatteryDisplayMath.healthPercent(maxCapacityMah: 4658, designCapacityMah: 4629) == 100)
    check(BatteryDisplayMath.healthPercent(maxCapacityMah: 4166, designCapacityMah: 4629) == 90)
    check(BatteryDisplayMath.healthPercent(maxCapacityMah: nil, designCapacityMah: 4629) == nil)

    let pwFromLoad = BatteryDisplayMath.powerWatts(
      systemLoadMilliwatts: 7610, voltageMV: 13240, amperageMA: -82)
    check(pwFromLoad != nil && abs(pwFromLoad! - 7.61) < 0.001)
    let pwFromVI = BatteryDisplayMath.powerWatts(
      systemLoadMilliwatts: nil, voltageMV: 12000, amperageMA: -500)
    check(pwFromVI != nil && abs(pwFromVI! - 6.0) < 0.001)

    let t1 = BatteryDisplayMath.temperatureCelsius(raw: 3300)
    check(t1 != nil && abs(t1! - 33.0) < 0.01)
    let t2 = BatteryDisplayMath.temperatureCelsius(raw: 30615)
    check(t2 != nil && abs(t2! - 33.0) < 0.01)
    check(BatteryDisplayMath.temperatureCelsius(raw: -5) == nil)

    var hist: [BatteryHistorySample] = []
    let s1 = BatteryHistorySample(timestamp: 1000, level: 80, isCharging: false, isLowPower: false)
    let s2 = BatteryHistorySample(timestamp: 1030, level: 80, isCharging: false, isLowPower: false)
    let s3 = BatteryHistorySample(timestamp: 1030, level: 79, isCharging: false, isLowPower: false)
    hist = BatteryDisplayMath.appendHistory(hist, sample: s1, maxCount: 3, minInterval: 120)
    hist = BatteryDisplayMath.appendHistory(hist, sample: s2, maxCount: 3, minInterval: 120)
    check(hist.count == 1)
    hist = BatteryDisplayMath.appendHistory(hist, sample: s3, maxCount: 3, minInterval: 120)
    check(hist.count == 2)
    hist = BatteryDisplayMath.appendHistory(
      hist, sample: BatteryHistorySample(timestamp: 1200, level: 78, isCharging: false, isLowPower: false),
      maxCount: 3, minInterval: 120)
    hist = BatteryDisplayMath.appendHistory(
      hist, sample: BatteryHistorySample(timestamp: 1400, level: 77, isCharging: false, isLowPower: false),
      maxCount: 3, minInterval: 120)
    check(hist.count == 3 && hist.first?.level == 79 && hist.last?.level == 77)

    // BatteryPopoverGeometry tests
    let mbpVisible = CGRect(x: 0, y: 0, width: 1512, height: 945)
    let mbpAnchor = CGRect(x: 898, y: 945, width: 68, height: 37)
    let popFrame = BatteryPopoverGeometry.panelFrame(
      anchorFrame: mbpAnchor,
      visibleFrame: mbpVisible,
      contentSize: CGSize(width: 286, height: 580)
    )
    check(popFrame.maxY == 939)
    check(popFrame.maxY <= mbpVisible.maxY - 6)
    check(popFrame.minY >= mbpVisible.minY + 8)
    check(abs(popFrame.midX - mbpAnchor.midX) <= 1.0)
    check(popFrame.width == 286 && popFrame.height == 580)

    // Right-edge clamping
    let rightAnchor = CGRect(x: 1460, y: 945, width: 48, height: 37)
    let rightFrame = BatteryPopoverGeometry.panelFrame(
      anchorFrame: rightAnchor,
      visibleFrame: mbpVisible,
      contentSize: CGSize(width: 286, height: 580)
    )
    check(rightFrame.maxX <= mbpVisible.maxX - 8)
    check(rightFrame.maxY == 939)

    // Left-edge clamping
    let leftAnchor = CGRect(x: 4, y: 945, width: 48, height: 37)
    let leftFrame = BatteryPopoverGeometry.panelFrame(
      anchorFrame: leftAnchor,
      visibleFrame: mbpVisible,
      contentSize: CGSize(width: 286, height: 580)
    )
    check(leftFrame.minX >= mbpVisible.minX + 8)
    check(leftFrame.maxY == 939)

    // Short screen height clamping (never pushed above menu bar)
    let shortVisible = CGRect(x: 0, y: 40, width: 1280, height: 420)
    let shortAnchor = CGRect(x: 600, y: 460, width: 68, height: 24)
    let shortFrame = BatteryPopoverGeometry.panelFrame(
      anchorFrame: shortAnchor,
      visibleFrame: shortVisible,
      contentSize: CGSize(width: 286, height: 600)
    )
    check(shortFrame.maxY <= shortVisible.maxY - 6)
    check(shortFrame.minY >= shortVisible.minY + 8)
    check(shortFrame.height == 406)

    // Multi-monitor negative/non-zero origin
    let extVisible = CGRect(x: -1920, y: 120, width: 1920, height: 1056)
    let extAnchor = CGRect(x: -300, y: 1176, width: 68, height: 24)
    let extFrame = BatteryPopoverGeometry.panelFrame(
      anchorFrame: extAnchor,
      visibleFrame: extVisible,
      contentSize: CGSize(width: 286, height: 580)
    )
    check(extFrame.maxY == extVisible.maxY - 6)
    check(extFrame.minY >= extVisible.minY + 8)
    check(extFrame.minX >= extVisible.minX + 8 && extFrame.maxX <= extVisible.maxX - 8)

    // Layout.batteryWidget tests
    let batID = Layout.batteryWidget
    check(SystemItemInfo.isSystemOrOwn(bundle: batID))
    check(!Layout.eligible(batID))

    var batLayout = Layout([])
    check(batLayout.batteryWidgetPlacement == .alwaysVisible)
    check(batLayout.batteryWidgetBucket() == .alwaysVisible)
    check(batLayout.isPinnedKey(batID))

    let itemsWithoutBat: [ItemDescriptor] = [
      ItemDescriptor(key: Layout.own, bundle: Layout.own, name: "FlipBar", subLabel: "", frame: CGRect(x: 100, y: 0, width: 24, height: 24), isSystem: true),
      ItemDescriptor(key: "com.apple.clock", bundle: "com.apple.clock", name: "Clock", subLabel: "", frame: CGRect(x: 200, y: 0, width: 40, height: 24), isSystem: true),
    ]
    check(!batLayout.resolvedItemOrder(for: .alwaysVisible, liveItems: itemsWithoutBat).contains(batID))

    let itemsWithBat = itemsWithoutBat + [
      ItemDescriptor(key: batID, bundle: batID, name: "Battery", subLabel: "", frame: CGRect(x: 150, y: 0, width: 58, height: 24), isSystem: true, symbolName: "battery.100"),
    ]
    let pinnedInitial = batLayout.resolvedItemOrder(for: .alwaysVisible, liveItems: itemsWithBat)
    check(pinnedInitial == [Layout.own, batID, "com.apple.clock"])

    // Reorder within alwaysVisible
    batLayout.dropItem(batID, from: .alwaysVisible, into: .alwaysVisible, before: Layout.own, liveItems: itemsWithBat)
    check(batLayout.resolvedItemOrder(for: .alwaysVisible, liveItems: itemsWithBat) == [batID, Layout.own, "com.apple.clock"])

    // Reorder within page 0 (stays pinned)
    batLayout.dropItem(batID, from: .page(0), into: .page(0), before: "com.apple.clock", liveItems: itemsWithBat)
    check(batLayout.batteryWidgetPlacement == .alwaysVisible)

    // Cross-bucket drag to page 1
    batLayout.dropItem(batID, from: .alwaysVisible, into: .page(1), before: nil, liveItems: itemsWithBat)
    check(batLayout.batteryWidgetPlacement == .page("page-2"))
    check(batLayout.batteryWidgetBucket() == .page(1))
    check(!batLayout.isPinnedKey(batID))
    check(batLayout.resolvedItemOrder(for: .page(1), liveItems: itemsWithBat).contains(batID))
    check(!batLayout.resolvedItemOrder(for: .alwaysVisible, liveItems: itemsWithBat).contains(batID))

    // Cross-bucket drag to alwaysHidden
    batLayout.dropItem(batID, from: .page(1), into: .alwaysHidden, before: nil, liveItems: itemsWithBat)
    check(batLayout.batteryWidgetPlacement == .alwaysHidden)
    check(batLayout.batteryWidgetBucket() == .alwaysHidden)
    check(!batLayout.alwaysHidden.contains(batID))
    check(batLayout.resolvedItemOrder(for: .alwaysHidden, liveItems: itemsWithBat).contains(batID))

    // LayoutSnapshot JSON round-trip with batteryWidgetPlacement & hiddenIndex
    let encodedBatSnap = try! JSONEncoder().encode(batLayout.snapshot)
    let decodedBatSnap = try! JSONDecoder().decode(LayoutSnapshot.self, from: encodedBatSnap)
    check(decodedBatSnap.batteryWidgetPlacement == .alwaysHidden)
    check(decodedBatSnap.batteryWidgetHiddenIndex == 0)
    let restoredBatLayout = Layout(snapshot: decodedBatSnap)
    check(restoredBatLayout.batteryWidgetPlacement == .alwaysHidden)
    check(restoredBatLayout.resolvedItemOrder(for: .alwaysHidden, liveItems: itemsWithBat).contains(batID))

    // Legacy snapshot JSON without batteryWidgetPlacement defaults to .alwaysVisible
    let legacyBatJSON = #"{"alwaysVisible":[],"pages":[{"id":"page-1","name":"Page 1","apps":[]},{"id":"page-2","name":"Page 2","apps":[]}],"alwaysHidden":[]}"#.data(using: .utf8)!
    let legacyBatSnap = try! JSONDecoder().decode(LayoutSnapshot.self, from: legacyBatJSON)
    check(legacyBatSnap.batteryWidgetPlacement == .alwaysVisible)
    check(legacyBatSnap.batteryWidgetHiddenIndex == nil)

    // removePage fallback when batteryWidgetPlacement references deleted page
    let extraIdx = batLayout.addPage(name: "Extra")
    let extraID = batLayout.pages[extraIdx].id
    batLayout.setBatteryWidgetPlacement(.page(extraID))
    check(batLayout.batteryWidgetBucket() == .page(extraIdx))
    batLayout.removePage(at: extraIdx)
    check(batLayout.batteryWidgetPlacement == .page("page-1"))
    check(batLayout.batteryWidgetBucket() == .page(0))

    // WheelGate.pageDirection tests (physical swipe/wheel direction independent of macOS natural scrolling)
    // Natural scrolling ON (isDirectionInvertedFromDevice = true):
    check(WheelGate.pageDirection(scrollingDeltaY: 5.0, isDirectionInvertedFromDevice: true) == 1)
    check(WheelGate.pageDirection(scrollingDeltaY: -5.0, isDirectionInvertedFromDevice: true) == -1)
    // Natural scrolling OFF (isDirectionInvertedFromDevice = false):
    check(WheelGate.pageDirection(scrollingDeltaY: -5.0, isDirectionInvertedFromDevice: false) == 1)
    check(WheelGate.pageDirection(scrollingDeltaY: 5.0, isDirectionInvertedFromDevice: false) == -1)
    // User invert toggle reverses both:
    check(
      WheelGate.pageDirection(
        scrollingDeltaY: 5.0, isDirectionInvertedFromDevice: true, invertScroll: true) == -1
    )
    check(
      WheelGate.pageDirection(
        scrollingDeltaY: -5.0, isDirectionInvertedFromDevice: true, invertScroll: true) == 1
    )
    check(
      WheelGate.pageDirection(
        scrollingDeltaY: -5.0, isDirectionInvertedFromDevice: false, invertScroll: true) == -1
    )
    check(
      WheelGate.pageDirection(
        scrollingDeltaY: 5.0, isDirectionInvertedFromDevice: false, invertScroll: true) == 1
    )

    // Page strip cache & matting helpers
    // isDarkBackground
    let darkBytes = [UInt8](repeating: 30, count: 16 * 4)
    let lightBytes = [UInt8](repeating: 220, count: 16 * 4)
    check(MenuBarMatting.isDarkBackground(bgBytes: darkBytes, pixelCount: 16))
    check(!MenuBarMatting.isDarkBackground(bgBytes: lightBytes, pixelCount: 16))
    check(!MenuBarMatting.isDarkBackground(bgBytes: [], pixelCount: 0))
    check(!MenuBarMatting.isDarkBackground(bgBytes: [0, 0], pixelCount: 4))

    // rightAlignedOffset
    check(MenuBarMatting.rightAlignedOffset(cachedWidth: 200, currentWidth: 200) == 0)
    check(MenuBarMatting.rightAlignedOffset(cachedWidth: 200, currentWidth: 206) == 6)
    check(MenuBarMatting.rightAlignedOffset(cachedWidth: 200, currentWidth: 188) == -12)
    check(MenuBarMatting.rightAlignedOffset(cachedWidth: 200, currentWidth: 220) == nil)
    check(MenuBarMatting.rightAlignedOffset(cachedWidth: 0, currentWidth: 200) == nil)
    check(MenuBarMatting.rightAlignedOffset(cachedWidth: 200, currentWidth: 0) == nil)

    // cacheMatches
    let sigA = ["app:com.example.a", "@page:page-1"]
    let sigB = ["app:com.example.b", "@page:page-1"]
    check(
      MenuBarMatting.cacheMatches(
        cachedSignature: sigA,
        expectedSignature: sigA,
        cachedScaleMilli: 2000,
        currentScaleMilli: 2000,
        cachedBarHeightPx: 48,
        currentBarHeightPx: 48,
        cachedIsDark: true,
        currentIsDark: true,
        cachedWidth: 240,
        currentWidth: 248
      ) == 8
    )
    check(
      MenuBarMatting.cacheMatches(
        cachedSignature: sigA,
        expectedSignature: sigB,
        cachedScaleMilli: 2000,
        currentScaleMilli: 2000,
        cachedBarHeightPx: 48,
        currentBarHeightPx: 48,
        cachedIsDark: true,
        currentIsDark: true,
        cachedWidth: 240,
        currentWidth: 240
      ) == nil
    )
    check(
      MenuBarMatting.cacheMatches(
        cachedSignature: sigA,
        expectedSignature: sigA,
        cachedScaleMilli: 2000,
        currentScaleMilli: 1000,
        cachedBarHeightPx: 48,
        currentBarHeightPx: 48,
        cachedIsDark: true,
        currentIsDark: true,
        cachedWidth: 240,
        currentWidth: 240
      ) == nil
    )
    check(
      MenuBarMatting.cacheMatches(
        cachedSignature: sigA,
        expectedSignature: sigA,
        cachedScaleMilli: 2000,
        currentScaleMilli: 2000,
        cachedBarHeightPx: 48,
        currentBarHeightPx: 64,
        cachedIsDark: true,
        currentIsDark: true,
        cachedWidth: 240,
        currentWidth: 240
      ) == nil
    )
    check(
      MenuBarMatting.cacheMatches(
        cachedSignature: sigA,
        expectedSignature: sigA,
        cachedScaleMilli: 2000,
        currentScaleMilli: 2000,
        cachedBarHeightPx: 48,
        currentBarHeightPx: 48,
        cachedIsDark: true,
        currentIsDark: false,
        cachedWidth: 240,
        currentWidth: 240
      ) == nil
    )
    check(
      MenuBarMatting.cacheMatches(
        cachedSignature: sigA,
        expectedSignature: sigA,
        cachedScaleMilli: 2000,
        currentScaleMilli: 2000,
        cachedBarHeightPx: 48,
        currentBarHeightPx: 48,
        cachedIsDark: true,
        currentIsDark: true,
        cachedWidth: 240,
        currentWidth: 260
      ) == nil
    )

    // iconsMatchClosely
    let pxCount = 100
    let imgBase = [UInt8](repeating: 100, count: pxCount * 4)
    var imgNoisy = imgBase
    imgNoisy[0] = 108  // within tolerance 10
    imgNoisy[3] = 92   // alpha within tolerance 10
    var imgDiff = imgBase
    for i in 0..<12 {
      imgDiff[i * 4] = 200
    }
    check(MenuBarMatting.iconsMatchClosely(first: imgBase, second: imgBase, pixelCount: pxCount))
    check(MenuBarMatting.iconsMatchClosely(first: imgBase, second: imgNoisy, pixelCount: pxCount))
    check(!MenuBarMatting.iconsMatchClosely(first: imgBase, second: imgDiff, pixelCount: pxCount))

    // Layout.pageVisualSignature
    var sigLayout = Layout([])
    sigLayout.assign("com.example.p1", to: .page(0))
    sigLayout.assign("com.example.p2", to: .page(1))
    let sigP0Base = sigLayout.pageVisualSignature(
      forPage: 0,
      running: ["com.example.p1", "com.example.p2"],
      detected: ["com.example.p1", "com.example.p2"],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    let sigP0OwnHidden = sigLayout.pageVisualSignature(
      forPage: 0,
      running: ["com.example.p1", "com.example.p2"],
      detected: ["com.example.p1", "com.example.p2"],
      ownIconVisible: false,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    let sigP0BatteryHidden = sigLayout.pageVisualSignature(
      forPage: 0,
      running: ["com.example.p1", "com.example.p2"],
      detected: ["com.example.p1", "com.example.p2"],
      ownIconVisible: true,
      batteryWidgetVisible: false,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    let sigP0StyleChanged = sigLayout.pageVisualSignature(
      forPage: 0,
      running: ["com.example.p1", "com.example.p2"],
      detected: ["com.example.p1", "com.example.p2"],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "dots:1:1"
    )
    let sigP0P2Launched = sigLayout.pageVisualSignature(
      forPage: 0,
      running: ["com.example.p1", "com.example.p2", "com.example.p2b"],
      detected: ["com.example.p1", "com.example.p2", "com.example.p2b"],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    sigLayout.assign("com.example.p2b", to: .page(1))
    let sigP0UnrelatedP2 = sigLayout.pageVisualSignature(
      forPage: 0,
      running: ["com.example.p1", "com.example.p2", "com.example.p2b"],
      detected: ["com.example.p1", "com.example.p2", "com.example.p2b"],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    let sigP0P1Quit = sigLayout.pageVisualSignature(
      forPage: 0,
      running: ["com.example.p2"],
      detected: ["com.example.p2"],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    sigLayout.setItemOrder(["com.example.p1"], for: .page(0))
    let sigP0Reordered = sigLayout.pageVisualSignature(
      forPage: 0,
      running: ["com.example.p1", "com.example.p2"],
      detected: ["com.example.p1", "com.example.p2"],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    check(sigP0Base != sigP0OwnHidden)
    check(sigP0Base != sigP0BatteryHidden)
    check(sigP0Base != sigP0StyleChanged)
    check(sigP0Base != sigP0P1Quit)
    check(sigP0Base != sigP0P2Launched)
    check(sigP0Base == sigP0UnrelatedP2)
    check(sigP0Base != sigP0Reordered)

    // Codex review regression checks
    // 1. canReuseHandoffBoundary
    check(MenuBarMatting.canReuseHandoffBoundary(inheritedMaxX: 1060, requiredMaxX: 1060))
    check(MenuBarMatting.canReuseHandoffBoundary(inheritedMaxX: 1060, requiredMaxX: 1061))
    check(MenuBarMatting.canReuseHandoffBoundary(inheritedMaxX: 1262, requiredMaxX: 1060))
    check(!MenuBarMatting.canReuseHandoffBoundary(inheritedMaxX: 1060, requiredMaxX: 1262))

    // 2. canCacheCapturedSource
    check(MenuBarMatting.canCacheCapturedSource(now: 10.0, lastSwapAt: nil))
    check(!MenuBarMatting.canCacheCapturedSource(now: 10.15, lastSwapAt: 10.0))
    check(!MenuBarMatting.canCacheCapturedSource(now: 10.89, lastSwapAt: 10.0))
    check(MenuBarMatting.canCacheCapturedSource(now: 10.90, lastSwapAt: 10.0))
    check(MenuBarMatting.canCacheCapturedSource(now: 12.0, lastSwapAt: 10.0))

    // 3. pageVisualSignature detectedItemKeys (multi-item app modules)
    var multiLayout = Layout([])
    multiLayout.assign("eu.exelban.Stats", to: .page(0))
    multiLayout.assign("com.example.otherP2", to: .page(1))
    let statsBoth = multiLayout.pageVisualSignature(
      forPage: 0,
      running: ["eu.exelban.Stats", "com.example.otherP2"],
      detected: ["eu.exelban.Stats", "com.example.otherP2"],
      detectedItemKeys: ["eu.exelban.Stats::id:Disk", "eu.exelban.Stats::id:Network"],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    let statsNetworkOnly = multiLayout.pageVisualSignature(
      forPage: 0,
      running: ["eu.exelban.Stats", "com.example.otherP2"],
      detected: ["eu.exelban.Stats", "com.example.otherP2"],
      detectedItemKeys: ["eu.exelban.Stats::id:Network"],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    let statsBothWithP2Item = multiLayout.pageVisualSignature(
      forPage: 0,
      running: ["eu.exelban.Stats", "com.example.otherP2"],
      detected: ["eu.exelban.Stats", "com.example.otherP2"],
      detectedItemKeys: [
        "eu.exelban.Stats::id:Network",
        "eu.exelban.Stats::id:Disk",
        "eu.exelban.Stats::id:Disk",
        "com.example.otherP2::id:Tray",
      ],
      ownIconVisible: true,
      batteryWidgetVisible: true,
      focusProxyVisible: false,
      iconStyleToken: "chevron:0:1"
    )
    check(statsBoth != statsNetworkOnly)
    check(statsBoth == statsBothWithP2Item)

    // Desktop 2 / Space switch filter cache invalidation & polarity-separated slot keys
    check(
      MenuBarMatting.shouldRefreshFilterCache(
        cachedMenubarWindowID: nil, currentMenubarWindowID: 13010)
    )
    check(
      !MenuBarMatting.shouldRefreshFilterCache(
        cachedMenubarWindowID: 13010, currentMenubarWindowID: 13010)
    )
    check(
      MenuBarMatting.shouldRefreshFilterCache(
        cachedMenubarWindowID: 13010, currentMenubarWindowID: 13634)
    )
    check(
      !MenuBarMatting.shouldRefreshFilterCache(
        cachedMenubarWindowID: 13010, currentMenubarWindowID: nil)
    )
    let lightSlot = PageStripSlotKey(pageID: "page-1", displayID: 1, isDarkBackground: false)
    let darkSlot = PageStripSlotKey(pageID: "page-1", displayID: 1, isDarkBackground: true)
    check(lightSlot != darkSlot)

    print(
      "\(n) checks passed. MenuBarClientCore configuration only (no activation): \(FBVisibility.checkConfiguration())"
    )
  }
}
