import CoreGraphics
import Foundation

enum IconBucket: Equatable, Hashable {
  case alwaysVisible
  case page(Int)
  case alwaysHidden
}

enum ItemKey {
  static func isGenericIdentifier(_ identifier: String) -> Bool {
    let lower = identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard lower.hasPrefix("item-") else { return false }
    let suffix = lower.dropFirst("item-".count)
    return !suffix.isEmpty && suffix.allSatisfy(\.isNumber)
  }

  static func make(
    bundle: String,
    identifier: String,
    title: String,
    index: Int,
    siblingCount: Int,
    duplicateIdentifiers: Set<String> = [],
    duplicateTitles: Set<String> = []
  ) -> String {
    guard siblingCount > 1 else { return bundle }
    let cleanID = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    if !cleanID.isEmpty && !duplicateIdentifiers.contains(cleanID) {
      return "\(bundle)::id:\(cleanID)"
    }
    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !cleanTitle.isEmpty && !duplicateTitles.contains(cleanTitle) {
      return "\(bundle)::title:\(cleanTitle)"
    }
    return "\(bundle)::idx:\(index)"
  }

  static func bundle(from key: String) -> String {
    guard let range = key.range(of: "::") else { return key }
    return String(key[..<range.lowerBound])
  }

  static func fallbackSubLabel(from key: String) -> String {
    if let range = key.range(of: "::id:") {
      return String(key[range.upperBound...])
    }
    if let range = key.range(of: "::title:") {
      return String(key[range.upperBound...])
    }
    if let range = key.range(of: "::idx:"),
      let n = Int(key[range.upperBound...])
    {
      return L10n.tr("item.numbered", n + 1)
    }
    return ""
  }

  static func subLabel(
    identifier: String,
    title: String,
    index: Int,
    siblingCount: Int
  ) -> String {
    guard siblingCount > 1 else { return "" }
    let cleanID = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !cleanID.isEmpty && !isGenericIdentifier(cleanID) {
      return cleanID
    }
    if !cleanTitle.isEmpty {
      return cleanTitle
    }
    if !cleanID.isEmpty {
      return cleanID
    }
    return L10n.tr("item.numbered", index + 1)
  }
}

enum SystemItemInfo {
  static func isSystemOrOwn(bundle: String) -> Bool {
    let lower = bundle.lowercased()
    return bundle == Layout.own
      || bundle == Layout.batteryWidget
      || (lower.hasPrefix("com.apple.") && !Layout.manageableAppleBundles.contains(lower))
  }

  static func isSystemOrOwn(key: String) -> Bool {
    isSystemOrOwn(bundle: ItemKey.bundle(from: key))
  }

  static func isTransientKey(_ key: String) -> Bool {
    let lower = key.lowercased()
    return lower.contains("menu-bar-overflow-indicator")
      || lower.contains("overflow-indicator")
      || lower.contains("live-activity-pill")
  }

  static func isImmovableAnchor(bundle: String, identifier: String, title: String) -> Bool {
    guard bundle == "com.apple.MenuBarAgent"
      || bundle == "com.apple.controlcenter"
      || bundle == "com.apple.systemuiserver"
    else {
      return false
    }
    let combined = "\(identifier) \(title)".lowercased()
    let anchors = [
      "menuextra.controlcenter", "bentobox", "control center", "控制中心",
      "menuextra.clock", "clock", "时钟",
      "focus", "专注", "勿扰", "donotdisturb", "dnd",
      "menu-bar-overflow-indicator", "overflow-indicator", "live-activity-pill",
    ]
    return anchors.contains(where: { combined.contains($0) })
  }

  static func displayMetadata(
    bundle: String, identifier: String, title: String
  ) -> (name: String, symbol: String) {
    if bundle == Layout.own {
      return ("FlipBar", "chevron.down")
    }
    if bundle == Layout.batteryWidget {
      return (L10n.tr("battery.layout.name"), "battery.100")
    }
    if bundle == "com.apple.TextInputMenuAgent" {
      return (L10n.tr("sys.textInput"), "character.textbox")
    }
    let combined = "\(identifier) \(title)".lowercased()
    if combined.contains("wifi") || combined.contains("wi-fi") || combined.contains("wi\u{2011}fi")
      || combined.contains("无线局域网")
    {
      return ("Wi-Fi", "wifi")
    }
    if combined.contains("bluetooth") || combined.contains("蓝牙") {
      return (L10n.tr("sys.bluetooth"), "antenna.radiowaves.left.and.right")
    }
    if combined.contains("battery") || combined.contains("电池") {
      return (L10n.tr("sys.battery"), "battery.100")
    }
    if combined.contains("sound") || combined.contains("volume") || combined.contains("声音")
      || combined.contains("音量")
    {
      return (L10n.tr("sys.sound"), "speaker.wave.2.fill")
    }
    if combined.contains("display") || combined.contains("显示器") {
      return (L10n.tr("sys.display"), "sun.max.fill")
    }
    if combined.contains("airdrop") || combined.contains("隔空投送") {
      return (L10n.tr("sys.airdrop"), "dot.radiowaves.up.forward")
    }
    if combined.contains("nowplaying") || combined.contains("播放") {
      return (L10n.tr("sys.nowPlaying"), "play.circle")
    }
    if combined.contains("screenmirroring") || combined.contains("隔空播放")
      || combined.contains("屏幕镜像")
    {
      return (L10n.tr("sys.screenMirroring"), "rectangle.on.rectangle")
    }
    if combined.contains("siri") {
      return ("Siri", "sparkles")
    }
    if combined.contains("timemachine") || combined.contains("时间机器") {
      return (L10n.tr("sys.timeMachine"), "clock.arrow.circlepath")
    }
    if combined.contains("vpn") {
      return ("VPN", "lock.shield")
    }
    if combined.contains("spotlight") || combined.contains("聚焦") {
      return (L10n.tr("sys.spotlight"), "magnifyingglass")
    }
    if combined.contains("keyboardbrightness") || combined.contains("键盘亮度") {
      return (L10n.tr("sys.keyboardBrightness"), "light.max")
    }
    if combined.contains("accessibility") || combined.contains("辅助功能") {
      return (L10n.tr("sys.accessibility"), "accessibility")
    }
    if combined.contains("hearing") || combined.contains("听觉") {
      return (L10n.tr("sys.hearing"), "ear")
    }
    if combined.contains("fastuserswitching") || combined.contains("user") || combined.contains("用户")
    {
      return (L10n.tr("sys.user"), "person.crop.circle")
    }
    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanID = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    return (!cleanTitle.isEmpty ? cleanTitle : (!cleanID.isEmpty ? cleanID : bundle), "macwindow")
  }
}

struct ItemDescriptor: Equatable {
  let key: String
  let bundle: String
  let name: String
  let subLabel: String
  let frame: CGRect?
  let isSystem: Bool
  let symbolName: String?

  init(
    key: String,
    bundle: String,
    name: String,
    subLabel: String,
    frame: CGRect?,
    isSystem: Bool = false,
    symbolName: String? = nil
  ) {
    self.key = key
    self.bundle = bundle
    self.name = name
    self.subLabel = subLabel
    self.frame = frame
    self.isSystem = isSystem
    self.symbolName = symbolName
  }

  var displayName: String {
    subLabel.isEmpty ? name : "\(name) · \(subLabel)"
  }
}

struct MenuPage: Identifiable, Equatable, Codable {
  let id: String
  var name: String
  var apps: [String]
  var itemOrder: [String]

  init(id: String, name: String, apps: [String], itemOrder: [String] = []) {
    self.id = id
    self.name = name
    self.apps = apps
    self.itemOrder = itemOrder
  }

  private enum CodingKeys: String, CodingKey {
    case id, name, apps, itemOrder
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    name = try container.decode(String.self, forKey: .name)
    apps = try container.decodeIfPresent([String].self, forKey: .apps) ?? []
    itemOrder = try container.decodeIfPresent([String].self, forKey: .itemOrder) ?? []
  }

  static func defaultPageNumber(for name: String) -> Int? {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.hasPrefix("第"), trimmed.hasSuffix("页") {
      let inner = trimmed.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)
      if let n = Int(inner), n > 0 { return n }
    }
    if trimmed.lowercased().hasPrefix("page ") {
      let inner = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
      if let n = Int(inner), n > 0 { return n }
    }
    return nil
  }

  var localizedDisplayName: String {
    if let n = Self.defaultPageNumber(for: name) {
      return L10n.tr("page.numbered", n)
    }
    return name
  }
}

struct LayoutSnapshot: Codable, Equatable {
  var alwaysVisible: [String]
  var pages: [MenuPage]
  var alwaysHidden: [String]
  var alwaysVisibleItemOrder: [String]
  var ownIconPlacement: OwnIconPlacement = .alwaysVisible
  var ownIconHiddenIndex: Int?
  var batteryWidgetPlacement: OwnIconPlacement = .alwaysVisible
  var batteryWidgetHiddenIndex: Int?

  init(
    alwaysVisible: [String],
    pages: [MenuPage],
    alwaysHidden: [String],
    alwaysVisibleItemOrder: [String] = [],
    ownIconPlacement: OwnIconPlacement = .alwaysVisible,
    ownIconHiddenIndex: Int? = nil,
    batteryWidgetPlacement: OwnIconPlacement = .alwaysVisible,
    batteryWidgetHiddenIndex: Int? = nil
  ) {
    self.alwaysVisible = alwaysVisible
    self.pages = pages
    self.alwaysHidden = alwaysHidden
    self.alwaysVisibleItemOrder = alwaysVisibleItemOrder
    self.ownIconPlacement = ownIconPlacement
    self.ownIconHiddenIndex = ownIconHiddenIndex
    self.batteryWidgetPlacement = batteryWidgetPlacement
    self.batteryWidgetHiddenIndex = batteryWidgetHiddenIndex
  }

  private enum CodingKeys: String, CodingKey {
    case alwaysVisible, pages, alwaysHidden, alwaysVisibleItemOrder, ownIconPlacement, ownIconHiddenIndex
    case batteryWidgetPlacement, batteryWidgetHiddenIndex
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    alwaysVisible = try container.decodeIfPresent([String].self, forKey: .alwaysVisible) ?? []
    pages = try container.decodeIfPresent([MenuPage].self, forKey: .pages) ?? []
    alwaysHidden = try container.decodeIfPresent([String].self, forKey: .alwaysHidden) ?? []
    alwaysVisibleItemOrder =
      try container.decodeIfPresent([String].self, forKey: .alwaysVisibleItemOrder) ?? []
    ownIconPlacement =
      try container.decodeIfPresent(OwnIconPlacement.self, forKey: .ownIconPlacement) ?? .alwaysVisible
    ownIconHiddenIndex = try container.decodeIfPresent(Int.self, forKey: .ownIconHiddenIndex)
    batteryWidgetPlacement =
      try container.decodeIfPresent(OwnIconPlacement.self, forKey: .batteryWidgetPlacement) ?? .alwaysVisible
    batteryWidgetHiddenIndex = try container.decodeIfPresent(Int.self, forKey: .batteryWidgetHiddenIndex)
  }
}

struct Layout: Equatable {
  static let own = "org.flipbar.FlipBar"
  static let batteryWidget = "org.flipbar.FlipBar.battery"
  static let manageableAppleBundles: Set<String> = ["com.apple.weather.menu"]

  private(set) var alwaysVisible: [String] = []
  private(set) var alwaysVisibleItemOrder: [String] = []
  private(set) var pages: [MenuPage] = [
    MenuPage(id: "page-1", name: L10n.tr("page.numbered", 1), apps: []),
    MenuPage(id: "page-2", name: L10n.tr("page.numbered", 2), apps: []),
  ]
  private(set) var ownIconPlacement: OwnIconPlacement = .alwaysVisible
  private(set) var batteryWidgetPlacement: OwnIconPlacement = .alwaysVisible
  // The hidden strip is ordered by bundle. Keep FlipBar out of the visibility policy's app lists.
  private var hiddenOrder: [String] = []
  var alwaysHidden: [String] { hiddenOrder.filter { $0 != Self.own && $0 != Self.batteryWidget } }

  // Compatibility view: apps placed in secondary pages (Page 2+).
  var order: [String] {
    pages.dropFirst().flatMap(\.apps)
  }

  var configuredHiddenCount: Int {
    order.count + alwaysHidden.count
  }

  var hasConfiguredHiddenApps: Bool {
    configuredHiddenCount > 0
  }

  var snapshot: LayoutSnapshot {
    LayoutSnapshot(
      alwaysVisible: alwaysVisible,
      pages: pages,
      alwaysHidden: alwaysHidden,
      alwaysVisibleItemOrder: alwaysVisibleItemOrder,
      ownIconPlacement: ownIconPlacement,
      ownIconHiddenIndex: hiddenOrder.firstIndex(of: Self.own),
      batteryWidgetPlacement: batteryWidgetPlacement,
      batteryWidgetHiddenIndex: hiddenOrder.firstIndex(of: Self.batteryWidget)
    )
  }

  init(_ legacyOrder: [String]) {
    var seen = Set<String>()
    let migrated = legacyOrder.filter { Self.eligible($0) && seen.insert($0).inserted }
    alwaysVisible = []
    alwaysVisibleItemOrder = []
    pages = [
      MenuPage(id: "page-1", name: L10n.tr("page.numbered", 1), apps: []),
      MenuPage(id: "page-2", name: L10n.tr("page.numbered", 2), apps: migrated),
    ]
  }

  init(snapshot: LayoutSnapshot) {
    var seen = Set<String>()
    func clean(_ ids: [String]) -> [String] {
      ids.filter { Self.eligible($0) && seen.insert($0).inserted }
    }
    func cleanKeys(_ keys: [String], allowedBundles: Set<String>, allowSystem: Bool = false)
      -> [String]
    {
      var seenKeys = Set<String>()
      return keys.filter { key in
        guard !SystemItemInfo.isTransientKey(key) else { return false }
        let b = ItemKey.bundle(from: key)
        let ok = allowedBundles.contains(b) || (allowSystem && SystemItemInfo.isSystemOrOwn(bundle: b))
        return ok && seenKeys.insert(key).inserted
      }
    }
    alwaysVisible = clean(snapshot.alwaysVisible)
    alwaysVisibleItemOrder = cleanKeys(
      snapshot.alwaysVisibleItemOrder, allowedBundles: Set(alwaysVisible), allowSystem: true)
    var builtPages: [MenuPage] = snapshot.pages.enumerated().map { idx, page in
      let trimmed = page.name.trimmingCharacters(in: .whitespacesAndNewlines)
      let name = trimmed.isEmpty ? L10n.tr("page.numbered", idx + 1) : trimmed
      let id = page.id.isEmpty ? "page-\(idx + 1)" : page.id
      let cleanedApps = clean(page.apps)
      let cleanedOrder = cleanKeys(
        page.itemOrder, allowedBundles: Set(cleanedApps).union(alwaysVisible), allowSystem: true)
      return MenuPage(id: id, name: name, apps: cleanedApps, itemOrder: cleanedOrder)
    }
    while builtPages.count < 2 {
      let next = builtPages.count + 1
      builtPages.append(MenuPage(id: "page-\(next)", name: L10n.tr("page.numbered", next), apps: []))
    }
    pages = builtPages
    hiddenOrder = clean(snapshot.alwaysHidden)
    if snapshot.ownIconPlacement == .alwaysHidden, let index = snapshot.ownIconHiddenIndex,
      hiddenOrder.indices.contains(index)
    {
      hiddenOrder.insert(Self.own, at: index)
    }
    setOwnIconPlacement(snapshot.ownIconPlacement)
    if snapshot.batteryWidgetPlacement == .alwaysHidden, let index = snapshot.batteryWidgetHiddenIndex,
      hiddenOrder.indices.contains(index)
    {
      hiddenOrder.insert(Self.batteryWidget, at: index)
    }
    setBatteryWidgetPlacement(snapshot.batteryWidgetPlacement)
  }

  static func eligible(_ id: String) -> Bool {
    !id.isEmpty && !SystemItemInfo.isSystemOrOwn(bundle: id)
  }

  func ownIconBucket() -> IconBucket {
    switch ownIconPlacement {
    case .alwaysVisible: return .alwaysVisible
    case .alwaysHidden: return .alwaysHidden
    case .page(let id):
      guard let index = pages.firstIndex(where: { $0.id == id }) else { return .alwaysVisible }
      return .page(index)
    }
  }

  func ownIconPlacement(for bucket: IconBucket) -> OwnIconPlacement {
    switch bucket {
    case .alwaysVisible: return .alwaysVisible
    case .alwaysHidden: return .alwaysHidden
    case .page(let index):
      return pages.indices.contains(index) ? .page(pages[index].id) : .alwaysVisible
    }
  }

  mutating func setOwnIconPlacement(_ placement: OwnIconPlacement) {
    if case .page(let id) = placement, !pages.contains(where: { $0.id == id }) {
      ownIconPlacement = .alwaysVisible
    } else {
      ownIconPlacement = placement
    }
    if ownIconPlacement != .alwaysVisible {
      alwaysVisibleItemOrder.removeAll { $0 == Self.own }
      for i in pages.indices where ownIconPlacement != .page(pages[i].id) {
        pages[i].itemOrder.removeAll { $0 == Self.own }
      }
    }
    if ownIconPlacement != .alwaysHidden {
      hiddenOrder.removeAll { $0 == Self.own }
    } else if !hiddenOrder.contains(Self.own) {
      hiddenOrder.append(Self.own)
    }
  }

  func batteryWidgetBucket() -> IconBucket {
    switch batteryWidgetPlacement {
    case .alwaysVisible: return .alwaysVisible
    case .alwaysHidden: return .alwaysHidden
    case .page(let id):
      guard let index = pages.firstIndex(where: { $0.id == id }) else { return .alwaysVisible }
      return .page(index)
    }
  }

  mutating func setBatteryWidgetPlacement(_ placement: OwnIconPlacement) {
    if case .page(let id) = placement, !pages.contains(where: { $0.id == id }) {
      batteryWidgetPlacement = .alwaysVisible
    } else {
      batteryWidgetPlacement = placement
    }
    if batteryWidgetPlacement != .alwaysVisible {
      alwaysVisibleItemOrder.removeAll { $0 == Self.batteryWidget }
      for i in pages.indices where batteryWidgetPlacement != .page(pages[i].id) {
        pages[i].itemOrder.removeAll { $0 == Self.batteryWidget }
      }
    }
    if batteryWidgetPlacement != .alwaysHidden {
      hiddenOrder.removeAll { $0 == Self.batteryWidget }
    } else if !hiddenOrder.contains(Self.batteryWidget) {
      hiddenOrder.append(Self.batteryWidget)
    }
  }

  func bucket(of id: String) -> IconBucket {
    if id == Self.own { return ownIconBucket() }
    if id == Self.batteryWidget { return batteryWidgetBucket() }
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

  private func storedItemOrder(for bucket: IconBucket) -> [String] {
    switch bucket {
    case .alwaysVisible:
      return alwaysVisibleItemOrder
    case .page(let idx):
      guard pages.indices.contains(idx) else { return [] }
      return pages[idx].itemOrder
    case .alwaysHidden:
      return []
    }
  }

  func isPinnedKey(_ key: String) -> Bool {
    let b = ItemKey.bundle(from: key)
    if b == Self.own { return ownIconPlacement == .alwaysVisible }
    if b == Self.batteryWidget { return batteryWidgetPlacement == .alwaysVisible }
    return alwaysVisible.contains(b) || SystemItemInfo.isSystemOrOwn(bundle: b)
  }

  private static func applyPinnedSubsequence(
    _ orderedPinned: [String], to target: inout [String]
  ) {
    let presentSet = Set(orderedPinned)
    let slots = target.indices.filter { presentSet.contains(target[$0]) }
    guard slots.count >= 2 else { return }
    let targetPinnedSet = Set(slots.map { target[$0] })
    let replacement = orderedPinned.filter { targetPinnedSet.contains($0) }
    guard replacement.count == slots.count else { return }
    for (slotIdx, key) in zip(slots, replacement) {
      target[slotIdx] = key
    }
  }

  private mutating func syncPinnedRelativeOrder(
    from orderedKeys: [String], excludingPage: Int? = nil
  ) {
    let pinnedSeq = orderedKeys.filter { isPinnedKey($0) }
    guard pinnedSeq.count >= 2 else { return }
    if alwaysVisibleItemOrder.isEmpty {
      alwaysVisibleItemOrder = pinnedSeq
    } else {
      for key in pinnedSeq where !alwaysVisibleItemOrder.contains(key) {
        alwaysVisibleItemOrder.append(key)
      }
      Self.applyPinnedSubsequence(pinnedSeq, to: &alwaysVisibleItemOrder)
    }
    for i in pages.indices where i != excludingPage {
      Self.applyPinnedSubsequence(pinnedSeq, to: &pages[i].itemOrder)
    }
  }

  mutating func setItemOrder(_ keys: [String], for bucket: IconBucket) {
    if case .page(let idx) = bucket, !pages.indices.contains(idx) { return }
    // Reordering a pinned copy within a page keeps it pinned.
    if keys.contains(Self.own), bucket != ownIconBucket(),
      ownIconPlacement != .alwaysVisible || bucket == .alwaysHidden
    {
      setOwnIconPlacement(ownIconPlacement(for: bucket))
    }
    if keys.contains(Self.batteryWidget), bucket != batteryWidgetBucket(),
      batteryWidgetPlacement != .alwaysVisible || bucket == .alwaysHidden
    {
      setBatteryWidgetPlacement(ownIconPlacement(for: bucket))
    }
    var seen = Set<String>()
    switch bucket {
    case .alwaysVisible:
      let allowed = Set(alwaysVisible)
      let cleaned = keys.filter {
        let b = ItemKey.bundle(from: $0)
        let ok = allowed.contains(b) || SystemItemInfo.isSystemOrOwn(bundle: b)
        return ok && seen.insert($0).inserted
      }
      alwaysVisibleItemOrder = cleaned
      for i in pages.indices {
        Self.applyPinnedSubsequence(cleaned, to: &pages[i].itemOrder)
      }
    case .page(let idx):
      let allowed = Set(pages[idx].apps).union(alwaysVisible)
      let cleaned = keys.filter {
        let b = ItemKey.bundle(from: $0)
        let ok = allowed.contains(b) || SystemItemInfo.isSystemOrOwn(bundle: b)
        return ok && seen.insert($0).inserted
      }
      pages[idx].itemOrder = cleaned
      syncPinnedRelativeOrder(from: cleaned, excludingPage: idx)
    case .alwaysHidden:
      syncAppsOrder(to: keys, in: bucket)
    }
  }

  mutating func assign(_ id: String, to bucket: IconBucket) {
    guard Self.eligible(id) else { return }
    alwaysVisible.removeAll { $0 == id }
    alwaysVisibleItemOrder.removeAll { ItemKey.bundle(from: $0) == id }
    hiddenOrder.removeAll { $0 == id }
    for i in pages.indices {
      pages[i].apps.removeAll { $0 == id }
      pages[i].itemOrder.removeAll { ItemKey.bundle(from: $0) == id }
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
      hiddenOrder.append(id)
    }
  }

  mutating func toggle(_ id: String) {
    guard Self.eligible(id) else { return }
    if case .page(let idx) = bucket(of: id), idx > 0 {
      assign(id, to: .page(0))
      pages[0].apps.removeAll { $0 == id }
      pages[0].itemOrder.removeAll { ItemKey.bundle(from: $0) == id }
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
      guard let i = hiddenOrder.firstIndex(of: id), hiddenOrder.indices.contains(i + step)
      else { return }
      hiddenOrder.swapAt(i, i + step)
    }
  }

  mutating func move(_ id: String, _ step: Int) {
    move(id, in: bucket(of: id), by: step)
  }

  func resolvedItemOrder(for bucket: IconBucket, liveItems: [ItemDescriptor]) -> [String] {
    var frameByKey: [String: CGRect] = [:]
    for item in liveItems {
      if let f = item.frame {
        frameByKey[item.key] = f
      }
    }

    switch bucket {
    case .alwaysVisible:
      let bucketApps = alwaysVisible
      let liveSystemItems = liveItems.filter {
        if $0.bundle == Self.own { return ownIconPlacement == .alwaysVisible }
        if $0.bundle == Self.batteryWidget { return batteryWidgetPlacement == .alwaysVisible }
        return $0.isSystem || SystemItemInfo.isSystemOrOwn(key: $0.key)
      }
      let bucketAppSet = Set(bucketApps)
      var liveByBundle: [String: [ItemDescriptor]] = [:]
      var liveKeySet = Set(liveSystemItems.map(\.key))
      if ownIconPlacement == .alwaysVisible { liveKeySet.insert(Self.own) }
      if batteryWidgetPlacement == .alwaysVisible
        && liveItems.contains(where: { $0.bundle == Self.batteryWidget })
      {
        liveKeySet.insert(Self.batteryWidget)
      }
      for item in liveItems where bucketAppSet.contains(item.bundle) {
        liveByBundle[item.bundle, default: []].append(item)
        liveKeySet.insert(item.key)
      }

      var result: [String] = []
      var seen = Set<String>()

      // 1. Keep valid stored order keys (pinned third-party apps + live system/own items).
      for key in alwaysVisibleItemOrder {
        let bundle = ItemKey.bundle(from: key)
        let isSys = SystemItemInfo.isSystemOrOwn(bundle: bundle)
        guard (bucketAppSet.contains(bundle) || isSys), !seen.contains(key) else { continue }
        if isSys {
          if liveKeySet.contains(key) {
            result.append(key)
            seen.insert(key)
          }
        } else {
          let isLiveBundle = liveByBundle[bundle] != nil
          if !isLiveBundle || liveKeySet.contains(key) {
            result.append(key)
            seen.insert(key)
          }
        }
      }

      // 2. Append any live third-party items not yet present in stored order.
      for bundle in bucketApps {
        if let liveForApp = liveByBundle[bundle] {
          for item in liveForApp where !seen.contains(item.key) {
            result.append(item.key)
            seen.insert(item.key)
          }
        } else {
          let hasAnyKey = result.contains { ItemKey.bundle(from: $0) == bundle }
          if !hasAnyKey && !seen.contains(bundle) {
            result.append(bundle)
            seen.insert(bundle)
          }
        }
      }

      // 3. Insert any movable system/own items not yet stored according to their live frame.midX.
      let sortedSys = liveSystemItems.sorted {
        ($0.frame?.midX ?? 0) < ($1.frame?.midX ?? 0)
      }
      for item in sortedSys where !seen.contains(item.key) {
        if let itemFrame = item.frame,
          let insertIdx = result.firstIndex(where: { existingKey in
            guard let existingFrame = frameByKey[existingKey] else { return false }
            return existingFrame.midX > itemFrame.midX
          })
        {
          result.insert(item.key, at: insertIdx)
        } else {
          result.append(item.key)
        }
        seen.insert(item.key)
      }

      if ownIconPlacement == .alwaysVisible && !seen.contains(Self.own) {
        result.append(Self.own)
      }
      return result

    case .alwaysHidden:
      let hiddenSet = Set(hiddenOrder)
      var liveByBundle: [String: [ItemDescriptor]] = [:]
      for item in liveItems where hiddenSet.contains(item.bundle) {
        liveByBundle[item.bundle, default: []].append(item)
      }
      var result: [String] = []
      var seen = Set<String>()
      for bundle in hiddenOrder {
        if let liveForApp = liveByBundle[bundle] {
          for item in liveForApp where !seen.contains(item.key) {
            result.append(item.key)
            seen.insert(item.key)
          }
        } else if !seen.contains(bundle) {
          result.append(bundle)
          seen.insert(bundle)
        }
      }
      return result

    case .page(let idx):
      guard pages.indices.contains(idx) else { return [] }
      let pinnedOrder = resolvedItemOrder(for: .alwaysVisible, liveItems: liveItems)
      let pinnedKeySet = Set(pinnedOrder)
      var pageApps = pages[idx].apps
      if ownIconPlacement == .page(pages[idx].id) { pageApps.append(Self.own) }
      if batteryWidgetPlacement == .page(pages[idx].id) { pageApps.append(Self.batteryWidget) }
      let pageAppSet = Set(pageApps)
      if pageApps.isEmpty && pinnedOrder.isEmpty { return [] }

      var liveByBundle: [String: [ItemDescriptor]] = [:]
      var liveKeySet = Set<String>()
      for item in liveItems where pageAppSet.contains(item.bundle) || pinnedKeySet.contains(item.key) {
        liveByBundle[item.bundle, default: []].append(item)
        liveKeySet.insert(item.key)
      }

      var result: [String] = []
      var seen = Set<String>()

      // Pass 1: keep valid keys from pages[idx].itemOrder (page apps + pinned items).
      for key in pages[idx].itemOrder where !seen.contains(key) {
        let bundle = ItemKey.bundle(from: key)
        if pinnedKeySet.contains(key) {
          result.append(key)
          seen.insert(key)
        } else if pageAppSet.contains(bundle) {
          let isLiveBundle = liveByBundle[bundle] != nil
          if !isLiveBundle || liveKeySet.contains(key) {
            result.append(key)
            seen.insert(key)
          }
        }
      }

      // Pass 2: ensure pinned keys already in result obey pinnedOrder's exact relative order.
      let pinnedSlots = result.indices.filter { pinnedKeySet.contains(result[$0]) }
      if pinnedSlots.count >= 2 {
        let presentPinned = Set(pinnedSlots.map { result[$0] })
        let ordered = pinnedOrder.filter { presentPinned.contains($0) }
        if ordered.count == pinnedSlots.count {
          for (slotIdx, key) in zip(pinnedSlots, ordered) {
            result[slotIdx] = key
          }
        }
      }

      // Pass 3: insert any missing page-exclusive app keys.
      var missingPageKeys: [String] = []
      for bundle in pageApps {
        if let liveForApp = liveByBundle[bundle] {
          for item in liveForApp where !seen.contains(item.key) {
            missingPageKeys.append(item.key)
            seen.insert(item.key)
          }
        } else {
          let hasAnyKey = result.contains { ItemKey.bundle(from: $0) == bundle }
          if !hasAnyKey && !seen.contains(bundle) {
            missingPageKeys.append(bundle)
            seen.insert(bundle)
          }
        }
      }
      for key in missingPageKeys {
        if let newFrame = frameByKey[key],
          let insertIdx = result.firstIndex(where: { existingKey in
            guard let existingFrame = frameByKey[existingKey] else { return false }
            return existingFrame.midX > newFrame.midX
          })
        {
          result.insert(key, at: insertIdx)
        } else if let firstPinnedIdx = result.firstIndex(where: { pinnedKeySet.contains($0) }) {
          result.insert(key, at: firstPinnedIdx)
        } else {
          result.append(key)
        }
      }

      // Pass 4: insert any missing pinned keys respecting pinnedOrder bounds and live frame.midX.
      for (pIdx, pKey) in pinnedOrder.enumerated() where !seen.contains(pKey) {
        var lowerBound = 0
        if pIdx > 0 {
          for prevIdx in stride(from: pIdx - 1, through: 0, by: -1) {
            if let pos = result.firstIndex(of: pinnedOrder[prevIdx]) {
              lowerBound = pos + 1
              break
            }
          }
        }
        var upperBound = result.count
        if pIdx + 1 < pinnedOrder.count {
          for nextIdx in (pIdx + 1)..<pinnedOrder.count {
            if let pos = result.firstIndex(of: pinnedOrder[nextIdx]) {
              upperBound = pos
              break
            }
          }
        }
        upperBound = max(upperBound, lowerBound)
        var insertIdx = upperBound
        if let newFrame = frameByKey[pKey] {
          for candidate in lowerBound..<upperBound {
            if let existingFrame = frameByKey[result[candidate]],
              existingFrame.midX > newFrame.midX
            {
              insertIdx = candidate
              break
            }
          }
        }
        result.insert(pKey, at: insertIdx)
        seen.insert(pKey)
      }

      return result
    }
  }

  mutating func moveItem(
    _ key: String, in bucket: IconBucket, liveItems: [ItemDescriptor], by step: Int
  ) {
    if bucket == .page(0) { includeUnassignedApps(liveItems) }
    var current = resolvedItemOrder(for: bucket, liveItems: liveItems)
    guard let i = current.firstIndex(of: key), current.indices.contains(i + step) else { return }
    current.swapAt(i, i + step)
    setItemOrder(current, for: bucket)
  }

  private mutating func syncAppsOrder(to itemOrder: [String], in bucket: IconBucket) {
    let existing = bucket == .alwaysHidden ? hiddenOrder : apps(in: bucket)
    let existingSet = Set(existing)
    var seen = Set<String>()
    let orderedBundles = itemOrder.compactMap { key -> String? in
      let b = ItemKey.bundle(from: key)
      guard existingSet.contains(b), seen.insert(b).inserted else { return nil }
      return b
    }
    let remaining = existing.filter { !seen.contains($0) }
    let merged = orderedBundles + remaining
    switch bucket {
    case .alwaysVisible:
      alwaysVisible = merged
    case .page(let idx):
      guard pages.indices.contains(idx) else { return }
      pages[idx].apps = merged
    case .alwaysHidden:
      hiddenOrder = merged
    }
  }

  private mutating func includeUnassignedApps(_ liveItems: [ItemDescriptor]) {
    var explicit = allExplicitIDs()
    for item in liveItems where Self.eligible(item.bundle) && explicit.insert(item.bundle).inserted {
      pages[0].apps.append(item.bundle)
    }
  }

  func canDrop(_ key: String, from source: IconBucket?, into target: IconBucket) -> Bool {
    if case .page(let index) = target, !pages.indices.contains(index) { return false }
    if key == Self.own || key == Self.batteryWidget { return true }
    if SystemItemInfo.isSystemOrOwn(key: key) {
      return target != .alwaysHidden && (source ?? .alwaysVisible) == target
    }
    let bundle = ItemKey.bundle(from: key)
    if alwaysVisible.contains(bundle), case .page = source {
      return source == target || target == .alwaysHidden
    }
    return Self.eligible(bundle)
  }

  mutating func dropItem(
    _ draggedKey: String,
    from sourceStrip: IconBucket? = nil,
    into targetBucket: IconBucket,
    before targetKey: String?,
    liveItems: [ItemDescriptor]
  ) {
    guard canDrop(draggedKey, from: sourceStrip, into: targetBucket) else { return }
    let draggedBundle = ItemKey.bundle(from: draggedKey)
    let sourceBucket = bucket(of: draggedBundle)
    let isSystem =
      draggedKey != Self.own
      && draggedKey != Self.batteryWidget
      && SystemItemInfo.isSystemOrOwn(key: draggedKey)
    if targetBucket == .page(0) || (!isSystem && sourceBucket == .page(0)) {
      includeUnassignedApps(liveItems)
    }

    // Reordering a pinned copy inside a page does not change its placement.
    let sameStrip = sourceStrip == targetBucket || sourceBucket == targetBucket
    if targetBucket != .alwaysHidden && (isSystem || sameStrip) {
      var order = resolvedItemOrder(for: targetBucket, liveItems: liveItems)
      let srcIdx = order.firstIndex(of: draggedKey)
        ?? order.firstIndex(where: { !isSystem && ItemKey.bundle(from: $0) == draggedBundle })
      guard let srcIdx else { return }
      let movingKey = order.remove(at: srcIdx)
      if let targetKey, targetKey != movingKey, let dstIdx = order.firstIndex(of: targetKey) {
        order.insert(movingKey, at: dstIdx)
      } else {
        order.append(movingKey)
      }
      setItemOrder(order, for: targetBucket)
      if !isSystem && sourceBucket == targetBucket {
        syncAppsOrder(to: order, in: targetBucket)
      }
      return
    }

    // Cross-bucket drop: macOS 27 hides/shows by Bundle ID, so sibling sub-items move together.
    let sourceOrder = resolvedItemOrder(for: sourceBucket, liveItems: liveItems)
    let foundMovingKeys = sourceOrder.filter { ItemKey.bundle(from: $0) == draggedBundle }
    let movingKeys = foundMovingKeys.isEmpty ? [draggedKey] : foundMovingKeys

    if draggedKey == Self.own {
      setOwnIconPlacement(ownIconPlacement(for: targetBucket))
    } else if draggedKey == Self.batteryWidget {
      setBatteryWidgetPlacement(ownIconPlacement(for: targetBucket))
    } else if sourceBucket != targetBucket {
      assign(draggedBundle, to: targetBucket)
    }

    if targetBucket == .alwaysHidden {
      hiddenOrder.removeAll { $0 == draggedBundle }
      let target = targetKey.flatMap { hiddenOrder.firstIndex(of: ItemKey.bundle(from: $0)) }
      hiddenOrder.insert(draggedBundle, at: target ?? hiddenOrder.endIndex)
      return
    }

    var targetOrder = resolvedItemOrder(for: targetBucket, liveItems: liveItems)
    targetOrder.removeAll { ItemKey.bundle(from: $0) == draggedBundle }
    if let targetKey, let dstIdx = targetOrder.firstIndex(of: targetKey) {
      targetOrder.insert(contentsOf: movingKeys, at: dstIdx)
    } else {
      targetOrder.append(contentsOf: movingKeys)
    }
    setItemOrder(targetOrder, for: targetBucket)
    syncAppsOrder(to: targetOrder, in: targetBucket)
  }

  @discardableResult
  mutating func addPage(name: String? = nil) -> Int {
    let nextNumber = pages.count + 1
    let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let title = trimmed.isEmpty ? L10n.tr("page.numbered", nextNumber) : trimmed
    pages.append(MenuPage(id: UUID().uuidString, name: title, apps: []))
    return pages.count - 1
  }

  mutating func removePage(at index: Int) {
    guard pages.count > 2, pages.indices.contains(index) else { return }
    let orphaned = pages[index].apps
    let orphanedOrder = pages[index].itemOrder
    let fallbackIndex = index == 0 ? 1 : 0
    if ownIconPlacement == .page(pages[index].id) {
      setOwnIconPlacement(.page(pages[fallbackIndex].id))
    }
    if batteryWidgetPlacement == .page(pages[index].id) {
      setBatteryWidgetPlacement(.page(pages[fallbackIndex].id))
    }
    for id in orphaned where !pages[fallbackIndex].apps.contains(id) {
      pages[fallbackIndex].apps.append(id)
    }
    let fallbackBundles = Set(pages[fallbackIndex].apps)
    for key in orphanedOrder
    where !isPinnedKey(key)
      && fallbackBundles.contains(ItemKey.bundle(from: key))
      && !pages[fallbackIndex].itemOrder.contains(key)
    {
      pages[fallbackIndex].itemOrder.append(key)
    }
    pages.remove(at: index)
  }

  mutating func renamePage(at index: Int, to name: String) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, pages.indices.contains(index) else { return }
    pages[index].name = trimmed
  }

  // Left-to-right target bundle order for a page; alwaysVisible items are anchored on the right.
  func desiredOrder(forPage pageIndex: Int, runningDetected: Set<String> = []) -> [String] {
    let idx = pages.indices.contains(pageIndex) ? pageIndex : 0
    let combined = pages[idx].apps + alwaysVisible
    if runningDetected.isEmpty {
      return combined
    }
    return combined.filter { runningDetected.contains($0) }
  }

  // Left-to-right target sub-item key order for a page (page apps + pinned items interleaved).
  func desiredItemOrder(forPage pageIndex: Int, liveItems: [ItemDescriptor]) -> [String] {
    let idx = pages.indices.contains(pageIndex) ? pageIndex : 0
    return resolvedItemOrder(for: .page(idx), liveItems: liveItems)
  }

  func mergeVisibleAndOfflineKeys(
    items: [ItemDescriptor],
    for bucket: IconBucket
  ) -> [String] {
    let visibleSorted = items.filter { $0.frame != nil }.sorted {
      ($0.frame?.midX ?? 0) < ($1.frame?.midX ?? 0)
    }
    let offline = items.filter { $0.frame == nil }
    guard !offline.isEmpty else { return visibleSorted.map(\.key) }
    guard case .page = bucket else {
      return (visibleSorted + offline).map(\.key)
    }
    let offlinePage = offline.filter { !isPinnedKey($0.key) }.map(\.key)
    let offlinePinned = offline.filter { isPinnedKey($0.key) }.map(\.key)
    var result = visibleSorted.map(\.key)
    if !offlinePage.isEmpty {
      let insertIdx: Int
      if let lastPageIdx = result.lastIndex(where: { !isPinnedKey($0) }) {
        insertIdx = lastPageIdx + 1
      } else {
        insertIdx = 0
      }
      result.insert(contentsOf: offlinePage, at: insertIdx)
    }
    if !offlinePinned.isEmpty {
      result.append(contentsOf: offlinePinned)
    }
    return result
  }

  func hasAnyHiddenApps(running: Set<String>, detected: Set<String>) -> Bool {
    if case .page(let index) = ownIconBucket(), index > 0 { return true }
    if case .page(let index) = batteryWidgetBucket(), index > 0 { return true }
    let tucked = Set(pages.dropFirst().flatMap(\.apps)).union(alwaysHidden)
    return !running.intersection(tucked).isEmpty
  }

  func changingBundles(fromPage oldPage: Int, toPage newPage: Int) -> Set<String> {
    let oldIdx = pages.indices.contains(oldPage) ? oldPage : 0
    let newIdx = pages.indices.contains(newPage) ? newPage : 0
    var bundles = Set(pages[oldIdx].apps).union(pages[newIdx].apps)
    if ownIconPlacement == .page(pages[oldIdx].id) || ownIconPlacement == .page(pages[newIdx].id) {
      bundles.insert(Self.own)
    }
    if batteryWidgetPlacement == .page(pages[oldIdx].id)
      || batteryWidgetPlacement == .page(pages[newIdx].id)
    {
      bundles.insert(Self.batteryWidget)
    }
    if oldIdx == 0 || newIdx == 0 {
      bundles.formUnion(Self.manageableAppleBundles.filter { !isExplicitlyAssigned($0) })
    }
    return bundles
  }

  func trailingStationaryPinnedKeys(
    fromPage oldPage: Int,
    toPage newPage: Int,
    liveItems: [ItemDescriptor]
  ) -> Set<String> {
    let oldOrder = resolvedItemOrder(for: .page(oldPage), liveItems: liveItems)
    let newOrder = resolvedItemOrder(for: .page(newPage), liveItems: liveItems)

    func trailingPinned(in order: [String]) -> Set<String> {
      guard let lastNonPinned = order.lastIndex(where: { !isPinnedKey($0) }) else {
        return Set(order)
      }
      return Set(order.suffix(from: lastNonPinned + 1))
    }

    return trailingPinned(in: oldOrder).intersection(trailingPinned(in: newOrder))
  }

  func changingRightEdgeX(
    fromPage oldPage: Int,
    toPage newPage: Int,
    liveItems: [ItemDescriptor]
  ) -> CGFloat? {
    let stationaryKeys = trailingStationaryPinnedKeys(
      fromPage: oldPage,
      toPage: newPage,
      liveItems: liveItems
    )
    guard !stationaryKeys.isEmpty else { return nil }

    var frameByKey: [String: CGRect] = [:]
    for item in liveItems {
      if let f = item.frame, f.width >= 6 {
        frameByKey[item.key] = f
      }
    }

    guard let minStationaryX = stationaryKeys.compactMap({ frameByKey[$0]?.minX }).min() else {
      return nil
    }

    // Safety check: ensure no non-pinned item on either page extends past minStationaryX.
    let nonPinnedBundles = changingBundles(fromPage: oldPage, toPage: newPage)
    for item in liveItems where nonPinnedBundles.contains(item.bundle) {
      if let f = item.frame, f.width >= 6, f.maxX > minStationaryX + 2 {
        return nil
      }
    }
    return minStationaryX
  }

  private func isNavigable(_ index: Int, running: Set<String>) -> Bool {
    index == 0
      || ownIconPlacement == .page(pages[index].id)
      || batteryWidgetPlacement == .page(pages[index].id)
      || !running.isDisjoint(with: pages[index].apps)
  }

  func navigablePageIndices(running: Set<String>, detected: Set<String>) -> [Int] {
    pages.indices.filter { isNavigable($0, running: running) }
  }

  func stepActivePageIndex(
    from current: Int, by delta: Int, running: Set<String>, detected: Set<String>
  ) -> Int {
    guard !pages.isEmpty, delta != 0 else { return current }
    let start = pages.indices.contains(current) ? current : 0
    if delta > 0 {
      if start + 1 < pages.count {
        for candidate in (start + 1)..<pages.count
        where isNavigable(candidate, running: running) {
          return candidate
        }
      }
      return start
    } else {
      if start > 0 {
        for candidate in stride(from: start - 1, through: 0, by: -1)
        where isNavigable(candidate, running: running) {
          return candidate
        }
      }
      return start
    }
  }

  func nextActivePageIndex(from current: Int, running: Set<String>, detected: Set<String>) -> Int {
    guard !pages.isEmpty else { return 0 }
    let start = pages.indices.contains(current) ? current : 0
    for offset in 1...pages.count {
      let candidate = (start + offset) % pages.count
      if isNavigable(candidate, running: running) {
        return candidate
      }
    }
    return start
  }

  func cycledActivePageIndex(
    from current: Int, by delta: Int, running: Set<String>, detected: Set<String>
  ) -> Int {
    let navigable = navigablePageIndices(running: running, detected: detected)
    guard navigable.count > 1, delta != 0 else { return navigable.first ?? 0 }
    let step = delta > 0 ? 1 : -1
    if let pos = navigable.firstIndex(of: current) {
      let nextPos = (pos + step + navigable.count) % navigable.count
      return navigable[nextPos]
    }
    return step > 0 ? navigable[1] : navigable[navigable.count - 1]
  }

  func normalizedActivePageIndex(
    _ current: Int, running: Set<String>, detected: Set<String>
  ) -> Int {
    guard current > 0, pages.indices.contains(current) else { return 0 }
    return isNavigable(current, running: running) ? current : 0
  }

  // nil means no restriction at all. Never restrict while nothing would be hidden.
  func allowList(
    running: Set<String>, detected: Set<String>, enabled: Bool,
    trusted: Bool, conflict: Bool, installed: Bool,
    stickyAllowed: Set<String> = [],
    pageIndex: Int = 0
  ) -> [String]? {
    guard enabled, trusted, !conflict, installed else { return nil }
    let idx = normalizedActivePageIndex(pageIndex, running: running, detected: detected)
    let essentials: Set<String> = [
      Self.own, "com.apple.MenuBarAgent", "com.apple.controlcenter",
      "com.apple.systemuiserver", "com.apple.TextInputMenuAgent",
    ]
    let systemRunning = running.filter { !Self.eligible($0) }
    let pinned = running.intersection(alwaysVisible)

    if idx == 0 {
      let otherPages = Set(pages.dropFirst().flatMap(\.apps))
      let hiddenCandidates = otherPages.union(alwaysHidden)
      let hiddenLive = running.intersection(hiddenCandidates)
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
  let key: String
  let bundle: String
  let frame: CGRect

  init(key: String? = nil, bundle: String, frame: CGRect) {
    self.key = key ?? bundle
    self.bundle = bundle
    self.frame = frame
  }
}

struct DragMove: Equatable {
  let key: String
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
    for (idx, token) in desiredOrder.enumerated() where rank[token] == nil {
      rank[token] = idx
    }

    func rankOf(_ item: VisibleBarItem) -> Int? {
      rank[item.key] ?? rank[item.bundle]
    }

    let current = visibleItems.filter { item in
      rankOf(item) != nil
        && item.frame.minX.isFinite
        && item.frame.minY.isFinite
        && item.frame.width >= 6
        && item.frame.height >= 6
        && item.frame.minX >= safeMinX - 2
    }.sorted { $0.frame.midX < $1.frame.midX }

    guard current.count >= 2 else { return nil }

    let target = current.enumerated().sorted { lhs, rhs in
      let rl = rankOf(lhs.element) ?? Int.max
      let rr = rankOf(rhs.element) ?? Int.max
      if rl != rr { return rl < rr }
      return lhs.offset < rhs.offset
    }.map(\.element)

    for i in 0..<current.count {
      guard let curRank = rankOf(current[i]), let tgtRank = rankOf(target[i]) else { continue }
      if curRank != tgtRank || current[i].key != target[i].key {
        let wantedKey = target[i].key
        let wantedBundle = target[i].bundle
        guard
          let srcIdx = (i + 1..<current.count).first(where: {
            current[$0].key == wantedKey || (wantedKey == wantedBundle && current[$0].bundle == wantedBundle)
          })
        else { continue }
        let srcItem = current[srcIdx]
        let dstFrame = current[i].frame
        return DragMove(
          key: srcItem.key,
          bundle: srcItem.bundle,
          from: CGPoint(x: srcItem.frame.midX, y: srcItem.frame.midY),
          to: CGPoint(x: dstFrame.minX + 3, y: dstFrame.midY)
        )
      }
    }
    return nil
  }
}

struct WheelGate {
  private var last: TimeInterval = -100
  static func pageDirection(
    scrollingDeltaY dy: Double,
    isDirectionInvertedFromDevice: Bool,
    invertScroll: Bool = false
  ) -> Int {
    let physicalDeltaY = isDirectionInvertedFromDevice ? -dy : dy
    let base = physicalDeltaY < 0 ? 1 : -1
    return invertScroll ? -base : base
  }
  mutating func accept(time: TimeInterval, delta: Double, onBar: Bool, momentum: Bool) -> Bool {
    guard onBar, !momentum, abs(delta) >= 0.8, time - last > 0.6 else { return false }
    last = time
    return true
  }
}

struct AutoReturnTracker: Equatable {
  private(set) var wasInMenuBar: Bool = true
  private(set) var leftMenuBarAt: TimeInterval?
  private(set) var inFlight: Bool = false

  mutating func reset(inMenuBar: Bool, now: TimeInterval) {
    wasInMenuBar = inMenuBar
    leftMenuBarAt = inMenuBar ? nil : now
    inFlight = false
  }

  mutating func updatePointer(inMenuBar: Bool, now: TimeInterval) {
    if inMenuBar {
      wasInMenuBar = true
      leftMenuBarAt = nil
    } else if wasInMenuBar || leftMenuBarAt == nil {
      wasInMenuBar = false
      leftMenuBarAt = now
    }
  }

  mutating func shouldTrigger(inMenuBar: Bool, now: TimeInterval, delay: TimeInterval) -> Bool {
    guard delay > 0, !inFlight else { return false }
    updatePointer(inMenuBar: inMenuBar, now: now)
    guard !inMenuBar, let leftAt = leftMenuBarAt else { return false }
    if now - leftAt >= delay {
      inFlight = true
      return true
    }
    return false
  }

  mutating func cancelInFlight(inMenuBar: Bool, now: TimeInterval) {
    reset(inMenuBar: inMenuBar, now: now)
  }
}

struct FocusInfo: Equatable {
  let isActive: Bool
  let modeName: String
  let symbolName: String

  static let inactive = FocusInfo(isActive: false, modeName: "", symbolName: "moon.fill")

  var displayLabel: String {
    modeName.isEmpty ? L10n.tr("focus.default") : modeName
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
    (["reduce interruptions", "减少干扰"], "apple.intelligence"),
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

    let modeName = parsedMode.isEmpty ? L10n.tr("focus.dnd") : parsedMode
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

  static func focusDetailsActionName(in actions: [String]) -> String? {
    if let exact = actions.first(where: {
      let lower = $0.lowercased()
      return lower.contains("show details") || lower.contains("显示详细") || lower.contains("显示详情")
    }) {
      return exact
    }
    return actions.first(where: { $0.hasPrefix("Name:") && !$0.lowercased().contains("remove") })
  }

  static func publicFallbackSymbol(for rawSymbol: String, modeName: String) -> String {
    let lower = rawSymbol.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if lower == "_gm" || lower.contains("reduce.interruptions") { return "apple.intelligence" }
    if lower.contains("lanyardcard") { return "lanyardcard.fill" }
    if lower.contains("mindfulness") { return "figure.mind.and.body" }
    return symbolName(for: modeName)
  }

  static func symbolName(for modeName: String) -> String {
    let lower = modeName.lowercased()
    for entry in knownModes {
      if entry.keywords.contains(where: { lower.contains($0) }) {
        return entry.symbol
      }
    }
    return "moon.fill"
  }
}

enum FocusDatabaseParser {
  private struct ModeMeta {
    let name: String
    let symbol: String
    let config: [String: Any]
  }

  static func parse(
    assertionsData: Data?,
    configurationsData: Data?,
    fallbackIsFocused: Bool = false,
    now: Date = Date(),
    calendar: Calendar = .current
  ) -> FocusInfo {
    let modeMap = parseModeConfigurations(configurationsData)

    if let activeModeID = parseLatestAssertionModeID(assertionsData) {
      return resolveFocusInfo(modeID: activeModeID, modeMap: modeMap)
    }

    if fallbackIsFocused {
      if let scheduledModeID = findActiveScheduledModeID(
        modeMap: modeMap, now: now, calendar: calendar)
      {
        return resolveFocusInfo(modeID: scheduledModeID, modeMap: modeMap)
      }
      return FocusInfo(isActive: true, modeName: L10n.tr("focus.default"), symbolName: "moon.fill")
    }

    return .inactive
  }

  private static func parseModeConfigurations(_ data: Data?) -> [String: ModeMeta] {
    guard let data,
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let entries = json["data"] as? [[String: Any]]
    else {
      return [:]
    }
    var map: [String: ModeMeta] = [:]
    for entry in entries {
      guard let configs = entry["modeConfigurations"] as? [String: [String: Any]] else { continue }
      for (modeID, cfg) in configs {
        let modeDict = cfg["mode"] as? [String: Any]
        let rawName = (modeDict?["name"] as? String) ?? (cfg["name"] as? String) ?? ""
        let descriptorDict =
          (modeDict?["symbolDescriptor"] as? [String: Any])
          ?? (cfg["symbolDescriptor"] as? [String: Any])
        let descriptorSymbol =
          ((descriptorDict?["imageName"] as? String)
          ?? (descriptorDict?["symbolImageName"] as? String) ?? "")
          .trimmingCharacters(in: .whitespacesAndNewlines)
        let legacySymbol =
          ((modeDict?["symbolImageName"] as? String) ?? (cfg["symbolImageName"] as? String) ?? "")
          .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSymbol = descriptorSymbol.isEmpty ? legacySymbol : descriptorSymbol
        map[modeID] = ModeMeta(
          name: rawName.trimmingCharacters(in: .whitespacesAndNewlines),
          symbol: resolvedSymbol,
          config: cfg
        )
      }
    }
    return map
  }

  private static func parseLatestAssertionModeID(_ data: Data?) -> String? {
    guard let data,
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let entries = json["data"] as? [[String: Any]]
    else {
      return nil
    }
    var records: [[String: Any]] = []
    for entry in entries {
      if let list = entry["storeAssertionRecords"] as? [[String: Any]] {
        records.append(contentsOf: list)
      }
    }
    records.sort { lhs, rhs in
      let lt = (lhs["assertionStartDateTimestamp"] as? Double) ?? 0
      let rt = (rhs["assertionStartDateTimestamp"] as? Double) ?? 0
      return lt > rt
    }
    for record in records {
      if let details = record["assertionDetails"] as? [String: Any],
        let modeID = details["assertionDetailsModeIdentifier"] as? String
      {
        let trimmed = modeID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
          return trimmed
        }
      }
    }
    return nil
  }

  private static func resolveFocusInfo(modeID: String, modeMap: [String: ModeMeta]) -> FocusInfo {
    let meta = modeMap[modeID]
    let modeName: String
    if let name = meta?.name, !name.isEmpty {
      modeName = name
    } else {
      modeName = defaultModeName(forIdentifier: modeID)
    }
    var symbolName: String
    if let symbol = meta?.symbol, !symbol.isEmpty {
      symbolName = symbol
    } else {
      symbolName = FocusClassifier.symbolName(for: modeName)
    }
    let idLower = modeID.lowercased()
    let nameLower = modeName.lowercased()
    if (idLower.contains("reduce-interruptions")
      || idLower.contains("reduce_interruptions")
      || nameLower.contains("reduce interruptions")
      || modeName.contains("减少干扰"))
      && (symbolName.isEmpty || symbolName == "moon.fill")
    {
      symbolName = "apple.intelligence"
    }
    return FocusInfo(isActive: true, modeName: modeName, symbolName: symbolName)
  }

  private static func defaultModeName(forIdentifier modeID: String) -> String {
    let lower = modeID.lowercased()
    if lower.contains("donotdisturb") || lower.hasSuffix(".default") { return L10n.tr("focus.dnd") }
    if lower.contains("work") { return L10n.tr("focus.work") }
    if lower.contains("sleep") { return L10n.tr("focus.sleep") }
    if lower.contains("personal") { return L10n.tr("focus.personal") }
    if lower.contains("driving") { return L10n.tr("focus.driving") }
    if lower.contains("fitness") { return L10n.tr("focus.fitness") }
    if lower.contains("gaming") { return L10n.tr("focus.gaming") }
    if lower.contains("reading") { return L10n.tr("focus.reading") }
    if lower.contains("mindfulness") { return L10n.tr("focus.mindfulness") }
    if lower.contains("reduce") { return L10n.tr("focus.reduceInterruptions") }
    return L10n.tr("focus.default")
  }

  private static func findActiveScheduledModeID(
    modeMap: [String: ModeMeta],
    now: Date,
    calendar: Calendar
  ) -> String? {
    let comps = calendar.dateComponents([.hour, .minute, .weekday], from: now)
    guard let hour = comps.hour, let minute = comps.minute, let weekday = comps.weekday else {
      return nil
    }
    let nowMin = hour * 60 + minute
    let yesterdayWeekday = weekday == 1 ? 7 : weekday - 1

    for modeID in modeMap.keys.sorted() {
      guard let meta = modeMap[modeID],
        let triggers = meta.config["triggers"] as? [[String: Any]]
      else { continue }
      for trigger in triggers {
        guard (trigger["enabledSetting"] as? Int) == 2,
          let startHour = trigger["timePeriodStartTimeHour"] as? Int,
          let startMinute = trigger["timePeriodStartTimeMinute"] as? Int,
          let endHour = trigger["timePeriodEndTimeHour"] as? Int,
          let endMinute = trigger["timePeriodEndTimeMinute"] as? Int
        else { continue }
        let start = startHour * 60 + startMinute
        let end = endHour * 60 + endMinute
        let mask = (trigger["timePeriodWeekdays"] as? Int) ?? 0

        if start <= end {
          guard nowMin >= start && nowMin < end else { continue }
          if mask > 0 && (mask & (1 << (weekday - 1))) == 0 { continue }
          return modeID
        } else {
          if nowMin >= start {
            if mask > 0 && (mask & (1 << (weekday - 1))) == 0 { continue }
            return modeID
          } else if nowMin < end {
            if mask > 0 && (mask & (1 << (yesterdayWeekday - 1))) == 0 { continue }
            return modeID
          }
        }
      }
    }
    return nil
  }
}

enum MenuBarMatting {
  static func backgroundMatchesComposite(
    composite: [UInt8],
    background: [UInt8],
    pixelCount: Int,
    tolerance: Int = 4,
    minMatchingRatio: Double = 0.25
  ) -> Bool {
    guard pixelCount > 0, composite.count >= pixelCount * 4, background.count >= pixelCount * 4
    else {
      return false
    }
    var matching = 0
    for idx in 0..<pixelCount {
      let o = idx * 4
      let dr = abs(Int(composite[o]) - Int(background[o]))
      let dg = abs(Int(composite[o + 1]) - Int(background[o + 1]))
      let db = abs(Int(composite[o + 2]) - Int(background[o + 2]))
      if max(dr, max(dg, db)) <= tolerance {
        matching += 1
      }
    }
    return Double(matching) / Double(pixelCount) >= minMatchingRatio
  }

  static func extractPremultipliedForeground(
    composite: [UInt8],
    background: [UInt8],
    pixelCount: Int,
    noiseThreshold: Int = 2
  ) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: max(0, pixelCount) * 4)
    guard pixelCount > 0, composite.count >= pixelCount * 4, background.count >= pixelCount * 4
    else {
      return out
    }
    for idx in 0..<pixelCount {
      let o = idx * 4
      let cr = Int(composite[o])
      let cg = Int(composite[o + 1])
      let cb = Int(composite[o + 2])
      let br = Int(background[o])
      let bg = Int(background[o + 1])
      let bb = Int(background[o + 2])
      if max(abs(cr - br), max(abs(cg - bg), abs(cb - bb))) <= noiseThreshold {
        continue
      }
      let cR = Double(cr) / 255.0
      let cG = Double(cg) / 255.0
      let cB = Double(cb) / 255.0
      let bR = Double(br) / 255.0
      let bG = Double(bg) / 255.0
      let bB = Double(bb) / 255.0
      var a = 0.0
      if cR > bR, bR < 1.0 {
        a = max(a, (cR - bR) / (1.0 - bR))
      } else if cR < bR, bR > 0.0 {
        a = max(a, (bR - cR) / bR)
      }
      if cG > bG, bG < 1.0 {
        a = max(a, (cG - bG) / (1.0 - bG))
      } else if cG < bG, bG > 0.0 {
        a = max(a, (bG - cG) / bG)
      }
      if cB > bB, bB < 1.0 {
        a = max(a, (cB - bB) / (1.0 - bB))
      } else if cB < bB, bB > 0.0 {
        a = max(a, (bB - cB) / bB)
      }
      a = min(1.0, max(0.0, a))
      let invA = 1.0 - a
      let pR = min(a, max(0.0, cR - invA * bR))
      let pG = min(a, max(0.0, cG - invA * bG))
      let pB = min(a, max(0.0, cB - invA * bB))
      let aByte = min(255, max(0, Int((a * 255.0).rounded())))
      out[o] = UInt8(min(aByte, max(0, Int((pR * 255.0).rounded()))))
      out[o + 1] = UInt8(min(aByte, max(0, Int((pG * 255.0).rounded()))))
      out[o + 2] = UInt8(min(aByte, max(0, Int((pB * 255.0).rounded()))))
      out[o + 3] = UInt8(aByte)
    }
    return out
  }

  static func changedPixelCount(
    first: [UInt8],
    second: [UInt8],
    pixelCount: Int,
    tolerance: Int = 4
  ) -> Int {
    guard pixelCount > 0, first.count >= pixelCount * 4, second.count >= pixelCount * 4 else {
      return max(0, pixelCount)
    }
    var changed = 0
    for idx in 0..<pixelCount {
      let o = idx * 4
      let dr = abs(Int(first[o]) - Int(second[o]))
      let dg = abs(Int(first[o + 1]) - Int(second[o + 1]))
      let db = abs(Int(first[o + 2]) - Int(second[o + 2]))
      if max(dr, max(dg, db)) > tolerance {
        changed += 1
      }
    }
    return changed
  }

  static func imagesAreStable(
    first: [UInt8],
    second: [UInt8],
    pixelCount: Int,
    tolerance: Int = 4
  ) -> Bool {
    guard pixelCount > 0, first.count >= pixelCount * 4, second.count >= pixelCount * 4 else {
      return false
    }
    let maxAllowed = max(6, pixelCount / 2000)
    return changedPixelCount(
      first: first, second: second, pixelCount: pixelCount, tolerance: tolerance) <= maxAllowed
  }

  static func applyRealBackgroundShadow(
    sckBackground: [UInt8],
    sckComposite: [UInt8],
    realComposite: [UInt8],
    width: Int,
    height: Int,
    iconThreshold: Int = 2,
    maxPositiveDelta: Int = 10,
    maxChannelSpread: Int = 24
  ) -> [UInt8] {
    guard width > 0, height > 0 else { return sckBackground }
    let pixelCount = width * height
    let byteCount = pixelCount * 4
    guard sckBackground.count >= byteCount,
      sckComposite.count >= byteCount,
      realComposite.count >= byteCount
    else {
      return sckBackground
    }

    var out = sckBackground
    var rowHasValid = [Bool](repeating: false, count: height)
    var solvedR = [Int](repeating: 0, count: pixelCount)
    var solvedG = [Int](repeating: 0, count: pixelCount)
    var solvedB = [Int](repeating: 0, count: pixelCount)

    var isIcon = [Bool](repeating: false, count: width)
    var valid = [Bool](repeating: false, count: width)
    var rawR = [Int](repeating: 0, count: width)
    var rawG = [Int](repeating: 0, count: width)
    var rawB = [Int](repeating: 0, count: width)
    var prevValid = [Int](repeating: -1, count: width)
    var nextValid = [Int](repeating: -1, count: width)

    var anyValidRow = false
    for y in 0..<height {
      let rowBase = y * width
      for x in 0..<width {
        let o = (rowBase + x) * 4
        let dr = abs(Int(sckComposite[o]) - Int(sckBackground[o]))
        let dg = abs(Int(sckComposite[o + 1]) - Int(sckBackground[o + 1]))
        let db = abs(Int(sckComposite[o + 2]) - Int(sckBackground[o + 2]))
        isIcon[x] = max(dr, max(dg, db)) > iconThreshold
      }

      var hasValid = false
      for x in 0..<width {
        let dilatedIcon =
          isIcon[x] || (x > 0 && isIcon[x - 1]) || (x + 1 < width && isIcon[x + 1])
        if dilatedIcon {
          valid[x] = false
          continue
        }
        let o = (rowBase + x) * 4
        let dr = Int(realComposite[o]) - Int(sckComposite[o])
        let dg = Int(realComposite[o + 1]) - Int(sckComposite[o + 1])
        let db = Int(realComposite[o + 2]) - Int(sckComposite[o + 2])
        let maxD = max(dr, max(dg, db))
        let minD = min(dr, min(dg, db))
        if maxD <= maxPositiveDelta && (maxD - minD) <= maxChannelSpread {
          valid[x] = true
          rawR[x] = dr
          rawG[x] = dg
          rawB[x] = db
          hasValid = true
        } else {
          valid[x] = false
        }
      }

      guard hasValid else { continue }
      rowHasValid[y] = true
      anyValidRow = true

      var last = -1
      for x in 0..<width {
        if valid[x] { last = x }
        prevValid[x] = last
      }
      var next = -1
      for x in stride(from: width - 1, through: 0, by: -1) {
        if valid[x] { next = x }
        nextValid[x] = next
      }

      for x in 0..<width {
        let ir: Int
        let ig: Int
        let ib: Int
        if valid[x] {
          ir = rawR[x]
          ig = rawG[x]
          ib = rawB[x]
        } else {
          let l = prevValid[x]
          let r = nextValid[x]
          if l >= 0 && r >= 0 {
            let t = Double(x - l) / Double(r - l)
            ir = Int((Double(rawR[l]) + t * Double(rawR[r] - rawR[l])).rounded())
            ig = Int((Double(rawG[l]) + t * Double(rawG[r] - rawG[l])).rounded())
            ib = Int((Double(rawB[l]) + t * Double(rawB[r] - rawB[l])).rounded())
          } else if l >= 0 {
            ir = rawR[l]
            ig = rawG[l]
            ib = rawB[l]
          } else {
            ir = rawR[r]
            ig = rawG[r]
            ib = rawB[r]
          }
        }
        let idx = rowBase + x
        solvedR[idx] = ir
        solvedG[idx] = ig
        solvedB[idx] = ib
        let o = idx * 4
        out[o] = UInt8(min(255, max(0, Int(sckBackground[o]) + ir)))
        out[o + 1] = UInt8(min(255, max(0, Int(sckBackground[o + 1]) + ig)))
        out[o + 2] = UInt8(min(255, max(0, Int(sckBackground[o + 2]) + ib)))
        out[o + 3] = 255
      }
    }

    guard anyValidRow else { return sckBackground }

    for y in 0..<height where !rowHasValid[y] {
      var sourceRow: Int?
      for d in 1..<height {
        if y - d >= 0 && rowHasValid[y - d] {
          sourceRow = y - d
          break
        }
        if y + d < height && rowHasValid[y + d] {
          sourceRow = y + d
          break
        }
      }
      guard let srcY = sourceRow else { continue }
      let dstBase = y * width
      let srcBase = srcY * width
      for x in 0..<width {
        let dstIdx = dstBase + x
        let srcIdx = srcBase + x
        let o = dstIdx * 4
        out[o] = UInt8(min(255, max(0, Int(sckBackground[o]) + solvedR[srcIdx])))
        out[o + 1] = UInt8(min(255, max(0, Int(sckBackground[o + 1]) + solvedG[srcIdx])))
        out[o + 2] = UInt8(min(255, max(0, Int(sckBackground[o + 2]) + solvedB[srcIdx])))
        out[o + 3] = 255
      }
    }

    return out
  }

  static func isDarkBackground(bgBytes: [UInt8], pixelCount: Int) -> Bool {
    guard pixelCount > 0, bgBytes.count >= pixelCount * 4 else { return false }
    let step = max(1, pixelCount / 1024)
    var sum = 0.0
    var count = 0
    var idx = 0
    while idx < pixelCount {
      let o = idx * 4
      let r = Double(bgBytes[o])
      let g = Double(bgBytes[o + 1])
      let b = Double(bgBytes[o + 2])
      sum += 0.299 * r + 0.587 * g + 0.114 * b
      count += 1
      idx += step
    }
    guard count > 0 else { return false }
    return (sum / Double(count)) < 128.0
  }

  static func rightAlignedOffset(
    cachedWidth: CGFloat,
    currentWidth: CGFloat,
    maxDelta: CGFloat = 16.0
  ) -> CGFloat? {
    guard cachedWidth > 0, currentWidth > 0, abs(currentWidth - cachedWidth) <= maxDelta else {
      return nil
    }
    return currentWidth - cachedWidth
  }

  static func cacheMatches(
    cachedSignature: [String],
    expectedSignature: [String],
    cachedScaleMilli: Int,
    currentScaleMilli: Int,
    cachedBarHeightPx: Int,
    currentBarHeightPx: Int,
    cachedIsDark: Bool,
    currentIsDark: Bool,
    cachedWidth: CGFloat,
    currentWidth: CGFloat,
    maxWidthDelta: CGFloat = 16.0
  ) -> CGFloat? {
    guard cachedSignature == expectedSignature,
      cachedScaleMilli == currentScaleMilli,
      cachedBarHeightPx == currentBarHeightPx,
      cachedIsDark == currentIsDark
    else {
      return nil
    }
    return rightAlignedOffset(
      cachedWidth: cachedWidth, currentWidth: currentWidth, maxDelta: maxWidthDelta)
  }

  static func iconsMatchClosely(
    first: [UInt8],
    second: [UInt8],
    pixelCount: Int,
    tolerance: Int = 10
  ) -> Bool {
    guard pixelCount > 0, first.count >= pixelCount * 4, second.count >= pixelCount * 4 else {
      return false
    }
    var changed = 0
    for idx in 0..<pixelCount {
      let o = idx * 4
      let dr = abs(Int(first[o]) - Int(second[o]))
      let dg = abs(Int(first[o + 1]) - Int(second[o + 1]))
      let db = abs(Int(first[o + 2]) - Int(second[o + 2]))
      let da = abs(Int(first[o + 3]) - Int(second[o + 3]))
      if max(max(dr, dg), max(db, da)) > tolerance {
        changed += 1
      }
    }
    let maxAllowed = max(8, pixelCount / 1500)
    return changed <= maxAllowed
  }

  static func canReuseHandoffBoundary(
    inheritedMaxX: CGFloat,
    requiredMaxX: CGFloat,
    tolerance: CGFloat = 1.0
  ) -> Bool {
    inheritedMaxX + tolerance >= requiredMaxX
  }

  static func canCacheCapturedSource(
    now: TimeInterval,
    lastSwapAt: TimeInterval?,
    settleWindow: TimeInterval = 0.90
  ) -> Bool {
    lastSwapAt.map { (now - $0) >= settleWindow } ?? true
  }

  static func shouldRefreshFilterCache(
    cachedMenubarWindowID: UInt32?,
    currentMenubarWindowID: UInt32?
  ) -> Bool {
    guard let cachedMenubarWindowID else { return true }
    guard let currentMenubarWindowID else { return false }
    return cachedMenubarWindowID != currentMenubarWindowID
  }
}

struct PageStripSlotKey: Hashable, Equatable {
  let pageID: String
  let displayID: UInt32
  let isDarkBackground: Bool
}

struct PageStripCacheDescriptor: Equatable {
  let pageID: String
  let signature: [String]
}

extension Layout {
  func pageVisualSignature(
    forPage pageIndex: Int,
    running: Set<String>,
    detected: Set<String>,
    detectedItemKeys: [String] = [],
    ownIconVisible: Bool,
    batteryWidgetVisible: Bool,
    focusProxyVisible: Bool,
    iconStyleToken: String
  ) -> [String] {
    guard pages.indices.contains(pageIndex) else { return [] }
    let idx = normalizedActivePageIndex(pageIndex, running: running, detected: detected)
    let pinned = running.intersection(alwaysVisible)
    let allowedThirdParty: Set<String>
    if idx == 0 {
      let otherPages = Set(pages.dropFirst().flatMap(\.apps))
      let hiddenCandidates = otherPages.union(alwaysHidden)
      let eligibleRunning = running.filter { Self.eligible($0) }
      allowedThirdParty = eligibleRunning.subtracting(hiddenCandidates).union(pinned)
    } else {
      let pageApps = Set(pages[idx].apps)
      allowedThirdParty = pinned.union(running.intersection(pageApps))
    }

    var tokens = allowedThirdParty.sorted().map { "app:\($0)" }
    let relevantItemKeys = Set(
      detectedItemKeys.filter {
        allowedThirdParty.contains(ItemKey.bundle(from: $0)) && !SystemItemInfo.isTransientKey($0)
      }
    )
    tokens.append(contentsOf: relevantItemKeys.sorted().map { "item:\($0)" })
    tokens.append("@page:\(pages[idx].id)")
    tokens.append("@own:\(ownIconVisible ? 1 : 0):\(iconStyleToken)")
    tokens.append("@battery:\(batteryWidgetVisible ? 1 : 0)")
    tokens.append("@focus:\(focusProxyVisible ? 1 : 0)")
    tokens.append("@order:\(pages[idx].itemOrder.joined(separator: ","))")
    tokens.append("@pinnedOrder:\(alwaysVisibleItemOrder.joined(separator: ","))")
    return tokens
  }
}

enum NewAppPolicy: String, CaseIterable, Codable, Equatable {
  case keepOnPage1 = "page1"
  case putOnPage2 = "page2"
  case alwaysHidden = "alwaysHidden"

  var title: String {
    switch self {
    case .keepOnPage1: L10n.tr("newApp.page1")
    case .putOnPage2: L10n.tr("newApp.page2")
    case .alwaysHidden: L10n.tr("newApp.alwaysHidden")
    }
  }

  var targetBucket: IconBucket {
    switch self {
    case .keepOnPage1: .page(0)
    case .putOnPage2: .page(1)
    case .alwaysHidden: .alwaysHidden
    }
  }
}

extension Layout {
  static func isAutoManagedNewApp(_ bundle: String) -> Bool {
    eligible(bundle) && !bundle.lowercased().hasPrefix("com.apple.")
  }

  mutating func ingestDiscoveredBundles(
    _ discovered: [String],
    knownBundles: inout Set<String>,
    policy: NewAppPolicy
  ) -> [String] {
    var seen = Set<String>()
    var assigned: [String] = []
    for bundle in discovered where seen.insert(bundle).inserted {
      guard Self.isAutoManagedNewApp(bundle) else { continue }
      if knownBundles.contains(bundle) || isExplicitlyAssigned(bundle) {
        knownBundles.insert(bundle)
        continue
      }
      knownBundles.insert(bundle)
      if policy != .keepOnPage1 {
        assign(bundle, to: policy.targetBucket)
        assigned.append(bundle)
      }
    }
    return assigned
  }
}
