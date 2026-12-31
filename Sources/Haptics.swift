import AppKit

enum Haptics {
  static func pageFlip(enabled: Bool) {
    guard enabled else { return }
    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
  }

  static func alignCenter(enabled: Bool) {
    guard enabled else { return }
    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
  }

  static func dockSnap(enabled: Bool) {
    guard enabled else { return }
    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
  }
}
