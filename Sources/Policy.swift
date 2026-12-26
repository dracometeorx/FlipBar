import Foundation

struct Layout: Equatable {
  static let own = "org.foldbar.FoldBar"
  private(set) var order: [String] = []
  init(_ ids: [String]) {
    var seen = Set<String>()
    order = ids.filter { Self.eligible($0) && seen.insert($0).inserted }
  }
  static func eligible(_ id: String) -> Bool {
    !id.isEmpty && id != own && !id.lowercased().hasPrefix("com.apple.")
  }
  mutating func toggle(_ id: String) {
    guard Self.eligible(id) else { return }
    if let i = order.firstIndex(of: id) { order.remove(at: i) } else { order.append(id) }
  }
  mutating func move(_ id: String, _ step: Int) {
    guard let i = order.firstIndex(of: id), order.indices.contains(i + step) else { return }
    order.swapAt(i, i + step)
  }
  // nil means no restriction at all. Never restrict while no selected item is live.
  func allowList(
    running: Set<String>, detected: Set<String>, enabled: Bool,
    trusted: Bool, conflict: Bool, installed: Bool,
    stickyAllowed: Set<String> = [],
    swapped: Bool = false
  ) -> [String]? {
    guard enabled, trusted, !conflict, installed else { return nil }
    let hidden = running.intersection(detected).intersection(order)
    guard !hidden.isEmpty else { return nil }
    let essentials: Set<String> = [
      Self.own, "com.apple.controlcenter",
      "com.apple.systemuiserver", "com.apple.TextInputMenuAgent",
    ]
    if swapped {
      let otherThirdParty = running.filter { Self.eligible($0) && !order.contains($0) }
      guard !otherThirdParty.isEmpty else { return nil }
      let systemRunning = running.filter { !Self.eligible($0) }
      return systemRunning.union(hidden).union(essentials).sorted()
    }
    return running.union(stickyAllowed).subtracting(hidden).union(essentials).sorted()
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
