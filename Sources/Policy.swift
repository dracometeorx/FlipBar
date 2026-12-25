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
    trusted: Bool, conflict: Bool, installed: Bool
  ) -> [String]? {
    guard enabled, trusted, !conflict, installed else { return nil }
    let hidden = running.intersection(detected).intersection(order)
    guard !hidden.isEmpty else { return nil }
    return running.subtracting(hidden).union([
      Self.own, "com.apple.controlcenter",
      "com.apple.systemuiserver", "com.apple.TextInputMenuAgent",
    ]).sorted()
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
