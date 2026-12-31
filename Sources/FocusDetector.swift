import AppKit
import Foundation

struct FocusProbeResult: Equatable {
  let info: FocusInfo
  let fullDiskAccessGranted: Bool
  let activeTier: String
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
          activeTier: L10n.tr("focus.tier.fda")
        )
      }
      let axInfo = MenuAccess.scanFocus()
      if axInfo.isActive {
        return FocusProbeResult(
          info: axInfo,
          fullDiskAccessGranted: true,
          activeTier: L10n.tr("focus.tier.ax")
        )
      }
      return FocusProbeResult(
        info: .inactive,
        fullDiskAccessGranted: true,
        activeTier: L10n.tr("focus.tier.fda")
      )
    }

    let axInfo = MenuAccess.scanFocus()
    if axInfo.isActive {
      return FocusProbeResult(
        info: axInfo,
        fullDiskAccessGranted: false,
        activeTier: L10n.tr("focus.tier.ax")
      )
    }
    return FocusProbeResult(
      info: .inactive,
      fullDiskAccessGranted: false,
      activeTier: L10n.tr("focus.tier.none")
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
