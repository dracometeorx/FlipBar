import AppKit
import Foundation

enum FocusDetectionTier: Equatable {
  case fullDiskAccess
  case accessibilityFallback
  case unauthorized

  var localizedTitle: String {
    switch self {
    case .fullDiskAccess: L10n.tr("focus.tier.fda")
    case .accessibilityFallback: L10n.tr("focus.tier.ax")
    case .unauthorized: L10n.tr("focus.tier.none")
    }
  }
}

struct FocusProbeResult: Equatable {
  let info: FocusInfo
  let fullDiskAccessGranted: Bool
  let activeTier: FocusDetectionTier
}

enum FocusDetector {
  private static var dbDirectory: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/DoNotDisturb/DB", isDirectory: true)
  }

  static func openFullDiskAccessSettings() {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
    {
      NSWorkspace.shared.open(url)
    }
  }

  static func probe() -> FocusProbeResult {
    let assertionsURL = dbDirectory.appendingPathComponent("Assertions.json")
    let configurationsURL = dbDirectory.appendingPathComponent("ModeConfigurations.json")
    let assertionsData = try? Data(contentsOf: assertionsURL)
    let configurationsData = try? Data(contentsOf: configurationsURL)
    let fdaGranted = (assertionsData != nil || configurationsData != nil)

    if fdaGranted {
      let parsed = FocusDatabaseParser.parse(
        assertionsData: assertionsData,
        configurationsData: configurationsData
      )
      if parsed.isActive {
        return FocusProbeResult(
          info: parsed,
          fullDiskAccessGranted: true,
          activeTier: .fullDiskAccess
        )
      }
      let axInfo = MenuAccess.scanFocus()
      if axInfo.isActive {
        return FocusProbeResult(
          info: axInfo,
          fullDiskAccessGranted: true,
          activeTier: .accessibilityFallback
        )
      }
      return FocusProbeResult(
        info: .inactive,
        fullDiskAccessGranted: true,
        activeTier: .fullDiskAccess
      )
    }

    let axInfo = MenuAccess.scanFocus()
    if axInfo.isActive {
      return FocusProbeResult(
        info: axInfo,
        fullDiskAccessGranted: false,
        activeTier: .accessibilityFallback
      )
    }
    return FocusProbeResult(
      info: .inactive,
      fullDiskAccessGranted: false,
      activeTier: .unauthorized
    )
  }
}

enum FocusSymbolRenderer {
  private static let privateSymbolSelector = NSSelectorFromString("imageWithPrivateSystemSymbolName:")

  static func image(
    for info: FocusInfo,
    pointSize: CGFloat = 13.5,
    weight: NSFont.Weight = .medium
  ) -> NSImage {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    let label = info.displayLabel
    let resolved =
      loadSymbol(info.symbolName, description: label)
      ?? loadSymbol(
        FocusClassifier.publicFallbackSymbol(for: info.symbolName, modeName: info.modeName),
        description: label)
      ?? NSImage(systemSymbolName: "moon.fill", accessibilityDescription: label)
      ?? NSImage()
    let styled = resolved.withSymbolConfiguration(config) ?? resolved
    styled.accessibilityDescription = label
    styled.isTemplate = true
    return styled
  }

  private static func loadSymbol(_ name: String, description: String) -> NSImage? {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if let pub = NSImage(systemSymbolName: trimmed, accessibilityDescription: description) {
      return pub
    }
    if NSImage.responds(to: privateSymbolSelector),
      let raw = NSImage.perform(privateSymbolSelector, with: trimmed)?.takeUnretainedValue() as? NSImage
    {
      let copy = (raw.copy() as? NSImage) ?? raw
      copy.accessibilityDescription = description
      return copy
    }
    return nil
  }
}
