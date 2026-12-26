import CoreGraphics
import Foundation

enum IconBucket: Equatable, Hashable {
  case alwaysVisible
  case page(Int)
  case alwaysHidden
}

struct MenuPage: Identifiable, Equatable, Codable {
  let id: String
  var name: String
  var apps: [String]
}

struct LayoutSnapshot: Codable, Equatable {
  var alwaysVisible: [String]
  var pages: [MenuPage]
  var alwaysHidden: [String]
}

struct Layout: Equatable {
  static let own = "org.foldbar.FoldBar"

  private(set) var alwaysVisible: [String] = []
  private(set) var pages: [MenuPage] = [
    MenuPage(id: "page-1", name: "第 1 页", apps: []),
    MenuPage(id: "page-2", name: "第 2 页", apps: []),
  ]
  private(set) var alwaysHidden: [String] = []

  // Compatibility view: apps placed in secondary pages (Page 2+).
  var order: [String] {
    pages.dropFirst().flatMap(\.apps)
  }

  var snapshot: LayoutSnapshot {
    LayoutSnapshot(alwaysVisible: alwaysVisible, pages: pages, alwaysHidden: alwaysHidden)
  }

  init(_ legacyOrder: [String]) {
    var seen = Set<String>()
    let migrated = legacyOrder.filter { Self.eligible($0) && seen.insert($0).inserted }
    alwaysVisible = []
    pages = [
      MenuPage(id: "page-1", name: "第 1 页", apps: []),
      MenuPage(id: "page-2", name: "第 2 页", apps: migrated),
    ]
    alwaysHidden = []
  }

  init(snapshot: LayoutSnapshot) {
    var seen = Set<String>()
    func clean(_ ids: [String]) -> [String] {
      ids.filter { Self.eligible($0) && seen.insert($0).inserted }
    }
    alwaysVisible = clean(snapshot.alwaysVisible)
    var builtPages: [MenuPage] = snapshot.pages.enumerated().map { idx, page in
      let trimmed = page.name.trimmingCharacters(in: .whitespacesAndNewlines)
      let name = trimmed.isEmpty ? "第 \(idx + 1) 页" : trimmed
      let id = page.id.isEmpty ? "page-\(idx + 1)" : page.id
      return MenuPage(id: id, name: name, apps: clean(page.apps))
    }
    while builtPages.count < 2 {
      let next = builtPages.count + 1
      builtPages.append(MenuPage(id: "page-\(next)", name: "第 \(next) 页", apps: []))
    }
    pages = builtPages
    alwaysHidden = clean(snapshot.alwaysHidden)
  }

  static func eligible(_ id: String) -> Bool {
    !id.isEmpty && id != own && !id.lowercased().hasPrefix("com.apple.")
  }

  func bucket(of id: String) -> IconBucket {
    if alwaysVisible.contains(id) { return .alwaysVisible }
    if alwaysHidden.contains(id) { return .alwaysHidden }
    for (idx, page) in pages.enumerated() where page.apps.contains(id) {
      return .page(idx)
    }
    return .page(0)
  }

  func isExplicitlyAssigned(_ id: String) -> Bool {
    alwaysVisible.contains(id)
      || alwaysHidden.contains(id)
      || pages.contains { $0.apps.contains(id) }
  }

  func allExplicitIDs() -> Set<String> {
    var set = Set(alwaysVisible)
    set.formUnion(alwaysHidden)
    for page in pages {
      set.formUnion(page.apps)
    }
    return set
  }

  func apps(in bucket: IconBucket) -> [String] {
    switch bucket {
    case .alwaysVisible:
      return alwaysVisible
    case .page(let idx):
      guard pages.indices.contains(idx) else { return [] }
      return pages[idx].apps
    case .alwaysHidden:
      return alwaysHidden
    }
  }

  mutating func assign(_ id: String, to bucket: IconBucket) {
    guard Self.eligible(id) else { return }
    alwaysVisible.removeAll { $0 == id }
    alwaysHidden.removeAll { $0 == id }
    for i in pages.indices {
      pages[i].apps.removeAll { $0 == id }
    }
    switch bucket {
    case .alwaysVisible:
      alwaysVisible.append(id)
    case .page(let idx):
      if pages.indices.contains(idx) {
        pages[idx].apps.append(id)
      } else {
        pages[0].apps.append(id)
      }
    case .alwaysHidden:
      alwaysHidden.append(id)
    }
  }

  mutating func toggle(_ id: String) {
    guard Self.eligible(id) else { return }
    if case .page(let idx) = bucket(of: id), idx > 0 {
      assign(id, to: .page(0))
      pages[0].apps.removeAll { $0 == id }
    } else {
      assign(id, to: .page(1))
    }
  }

  mutating func move(_ id: String, in bucket: IconBucket, by step: Int) {
    switch bucket {
    case .alwaysVisible:
      guard let i = alwaysVisible.firstIndex(of: id), alwaysVisible.indices.contains(i + step)
      else { return }
      alwaysVisible.swapAt(i, i + step)
    case .page(let idx):
      guard pages.indices.contains(idx),
        let i = pages[idx].apps.firstIndex(of: id),
        pages[idx].apps.indices.contains(i + step)
      else { return }
      pages[idx].apps.swapAt(i, i + step)
    case .alwaysHidden:
      guard let i = alwaysHidden.firstIndex(of: id), alwaysHidden.indices.contains(i + step)
      else { return }
      alwaysHidden.swapAt(i, i + step)
    }
  }

  mutating func move(_ id: String, _ step: Int) {
    move(id, in: bucket(of: id), by: step)
  }

  @discardableResult
  mutating func addPage(name: String? = nil) -> Int {
    let nextNumber = pages.count + 1
    let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let title = trimmed.isEmpty ? "第 \(nextNumber) 页" : trimmed
    pages.append(MenuPage(id: UUID().uuidString, name: title, apps: []))
    return pages.count - 1
  }

  mutating func removePage(at index: Int) {
    guard pages.count > 2, pages.indices.contains(index) else { return }
    let orphaned = pages[index].apps
    let fallbackIndex = index == 0 ? 1 : 0
    for id in orphaned where !pages[fallbackIndex].apps.contains(id) {
      pages[fallbackIndex].apps.append(id)
    }
    pages.remove(at: index)
  }

  mutating func renamePage(at index: Int, to name: String) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, pages.indices.contains(index) else { return }
    pages[index].name = trimmed
  }

  // Left-to-right target order for a page; alwaysVisible items are always anchored on the right.
  func desiredOrder(forPage pageIndex: Int, runningDetected: Set<String> = []) -> [String] {
    let idx = pages.indices.contains(pageIndex) ? pageIndex : 0
    let combined = pages[idx].apps + alwaysVisible
    if runningDetected.isEmpty {
      return combined
    }
    return combined.filter { runningDetected.contains($0) }
  }

  func hasAnyHiddenApps(running: Set<String>, detected: Set<String>) -> Bool {
    let live = running.intersection(detected)
    let tucked = Set(pages.dropFirst().flatMap(\.apps)).union(alwaysHidden)
    return !live.intersection(tucked).isEmpty
  }

  func nextActivePageIndex(from current: Int, running: Set<String>, detected: Set<String>) -> Int {
    guard !pages.isEmpty else { return 0 }
    let live = running.intersection(detected)
    let start = pages.indices.contains(current) ? current : 0
    for offset in 1...pages.count {
      let candidate = (start + offset) % pages.count
      if candidate == 0 {
        return 0
      }
      if !live.intersection(pages[candidate].apps).isEmpty {
        return candidate
      }
    }
    return start
  }

  // nil means no restriction at all. Never restrict while nothing would be hidden.
  func allowList(
    running: Set<String>, detected: Set<String>, enabled: Bool,
    trusted: Bool, conflict: Bool, installed: Bool,
    stickyAllowed: Set<String> = [],
    pageIndex: Int = 0
  ) -> [String]? {
    guard enabled, trusted, !conflict, installed else { return nil }
    let idx = pages.indices.contains(pageIndex) ? pageIndex : 0
    let essentials: Set<String> = [
      Self.own, "com.apple.controlcenter",
      "com.apple.systemuiserver", "com.apple.TextInputMenuAgent",
    ]
    let systemRunning = running.filter { !Self.eligible($0) }
    let pinned = running.intersection(alwaysVisible)

    if idx == 0 {
      let otherPages = Set(pages.dropFirst().flatMap(\.apps))
      let hiddenCandidates = otherPages.union(alwaysHidden)
      let hiddenLive = running.intersection(detected).intersection(hiddenCandidates)
      guard !hiddenLive.isEmpty else { return nil }
      return running.union(stickyAllowed).subtracting(hiddenCandidates).union(pinned)
        .union(essentials).sorted()
    } else {
      let pageApps = Set(pages[idx].apps)
      let allowedThirdParty = pinned.union(running.intersection(pageApps))
      let allRunningThirdParty = running.filter { Self.eligible($0) }
      let hiddenOnThisPage = allRunningThirdParty.subtracting(allowedThirdParty)
      guard !hiddenOnThisPage.isEmpty else { return nil }
      return systemRunning.union(allowedThirdParty).union(essentials).sorted()
    }
  }
}

struct VisibleBarItem: Equatable {
  let bundle: String
  let frame: CGRect
}

struct DragMove: Equatable {
  let bundle: String
  let from: CGPoint
  let to: CGPoint
}

enum MenuBarReorderPlanner {
  static func nextMove(
    visibleItems: [VisibleBarItem],
    desiredOrder: [String],
    safeMinX: CGFloat = 0
  ) -> DragMove? {
    guard !desiredOrder.isEmpty else { return nil }
    var rank: [String: Int] = [:]
    for (idx, bundle) in desiredOrder.enumerated() where rank[bundle] == nil {
      rank[bundle] = idx
    }

    let current = visibleItems.filter { item in
      rank[item.bundle] != nil
        && item.frame.minX.isFinite
        && item.frame.minY.isFinite
        && item.frame.width >= 6
        && item.frame.height >= 6
        && item.frame.minX >= safeMinX - 2
    }.sorted { $0.frame.midX < $1.frame.midX }

    guard current.count >= 2 else { return nil }

    let target = current.enumerated().sorted { lhs, rhs in
      let rl = rank[lhs.element.bundle] ?? Int.max
      let rr = rank[rhs.element.bundle] ?? Int.max
      if rl != rr { return rl < rr }
      return lhs.offset < rhs.offset
    }.map(\.element)

    for i in 0..<current.count {
      if current[i].bundle != target[i].bundle {
        let wanted = target[i].bundle
        guard let srcIdx = (i + 1..<current.count).first(where: { current[$0].bundle == wanted })
        else { continue }
        let srcFrame = current[srcIdx].frame
        let dstFrame = current[i].frame
        return DragMove(
          bundle: wanted,
          from: CGPoint(x: srcFrame.midX, y: srcFrame.midY),
          to: CGPoint(x: dstFrame.minX + 3, y: dstFrame.midY)
        )
      }
    }
    return nil
  }
}

struct WheelGate {
  private var last: TimeInterval = -100
  mutating func accept(time: TimeInterval, delta: Double, onBar: Bool, momentum: Bool) -> Bool {
    guard onBar, !momentum, abs(delta) >= 0.8, time - last > 0.6 else { return false }
    last = time
    return true
  }
}

struct FocusInfo: Equatable {
  let isActive: Bool
  let modeName: String
  let symbolName: String

  static let inactive = FocusInfo(isActive: false, modeName: "", symbolName: "moon.fill")

  var displayLabel: String {
    modeName.isEmpty ? "专注模式" : modeName
  }
}

enum FocusClassifier {
  private static let knownModes: [(keywords: [String], symbol: String)] = [
    (["sleep", "睡眠"], "bed.double.fill"),
    (["work", "工作"], "briefcase.fill"),
    (["personal", "个人"], "person.fill"),
    (["driving", "驾驶"], "car.fill"),
    (["fitness", "健身"], "figure.run"),
    (["gaming", "游戏"], "gamecontroller.fill"),
    (["reading", "阅读"], "book.fill"),
    (["mindfulness", "正念"], "figure.mind.and.body"),
    (["reduce interruptions", "减少干扰"], "sparkles"),
    (["do not disturb", "勿扰"], "moon.fill"),
  ]

  private static let genericPrefixes = [
    "focus mode", "focus", "专注模式", "专注",
  ]

  private static let excludedIdentifiers = [
    "wifi", "bluetooth", "sound", "volume", "battery", "clock", "bentobox", "nowplaying",
    "display", "airdrop", "keyboardbrightness", "screenmirroring", "stage",
  ]

  static func isFocusItem(identifier: String, description: String, title: String) -> Bool {
    let idLower = identifier.lowercased()
    if idLower.contains("focus") || idLower.contains("donotdisturb") || idLower.contains("dnd") {
      return true
    }
    if excludedIdentifiers.contains(where: { idLower.contains($0) }) {
      return false
    }
    let combined = "\(description) \(title)".lowercased()
    if combined.contains("focus") || combined.contains("do not disturb")
      || combined.contains("专注") || combined.contains("勿扰")
    {
      return true
    }
    return false
  }

  static func classify(
    identifier: String,
    description: String,
    title: String,
    value: String?,
    alwaysShownInMenuBar: Bool
  ) -> FocusInfo {
    guard isFocusItem(identifier: identifier, description: description, title: title) else {
      return .inactive
    }

    let rawPrimary = description.trimmingCharacters(in: .whitespacesAndNewlines)
    let rawTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let candidate = rawPrimary.isEmpty ? rawTitle : rawPrimary
    let parsedMode = extractModeName(from: candidate).isEmpty
      ? extractModeName(from: rawTitle) : extractModeName(from: candidate)

    let normalizedVal = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
    let valueTruthy =
      !normalizedVal.isEmpty
      && normalizedVal != "0"
      && normalizedVal != "false"
      && normalizedVal != "off"

    let isActive = !parsedMode.isEmpty || valueTruthy || !alwaysShownInMenuBar
    guard isActive else { return .inactive }

    let modeName = parsedMode.isEmpty ? "勿扰模式" : parsedMode
    let symbol = symbolName(for: modeName)
    return FocusInfo(isActive: true, modeName: modeName, symbolName: symbol)
  }

  private static func extractModeName(from text: String) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }

    let lower = trimmed.lowercased()
    let separators = CharacterSet(charactersIn: ",，:：-–—")
    for prefix in genericPrefixes {
      if lower.hasPrefix(prefix) {
        let remainderStart = trimmed.index(trimmed.startIndex, offsetBy: prefix.count)
        let remainder = trimmed[remainderStart...]
        let cleaned = remainder.trimmingCharacters(in: separators.union(.whitespacesAndNewlines))
        if !cleaned.isEmpty {
          return cleaned
        }
        return ""
      }
    }

    for entry in knownModes {
      if entry.keywords.contains(where: { lower.contains($0) }) {
        return trimmed
      }
    }
    return ""
  }

  private static func symbolName(for modeName: String) -> String {
    let lower = modeName.lowercased()
    for entry in knownModes {
      if entry.keywords.contains(where: { lower.contains($0) }) {
        return entry.symbol
      }
    }
    return "moon.fill"
  }
}
