import AppKit
import CoreGraphics

enum MenuBarReorderer {
  static func safeMinX(for screen: NSScreen? = NSScreen.main) -> CGFloat {
    let target = screen ?? NSScreen.screens.first
    if let rightArea = target?.auxiliaryTopRightArea {
      return rightArea.minX
    }
    return target?.frame.midX ?? 0
  }

  static func currentCursorLocation() -> CGPoint? {
    CGEvent(source: nil)?.location
  }

  static func restoreCursor(_ point: CGPoint?) {
    guard let point else { return }
    CGWarpMouseCursorPosition(point)
  }

  static func performCommandDrag(from: CGPoint, to: CGPoint) async {
    guard MenuAccess.trusted(), let source = CGEventSource(stateID: .hidSystemState) else { return }

    if let move = CGEvent(
      mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: from, mouseButton: .left
    ) {
      move.post(tap: .cghidEventTap)
    }
    try? await Task.sleep(nanoseconds: 25_000_000)

    if let down = CGEvent(
      mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: from,
      mouseButton: .left
    ) {
      down.flags = .maskCommand
      down.post(tap: .cghidEventTap)
    }
    try? await Task.sleep(nanoseconds: 65_000_000)

    let steps = 10
    for step in 1...steps {
      let t = CGFloat(step) / CGFloat(steps)
      let p = CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
      if let drag = CGEvent(
        mouseEventSource: source, mouseType: .leftMouseDragged, mouseCursorPosition: p,
        mouseButton: .left
      ) {
        drag.flags = .maskCommand
        drag.post(tap: .cghidEventTap)
      }
      try? await Task.sleep(nanoseconds: 14_000_000)
    }

    try? await Task.sleep(nanoseconds: 50_000_000)
    if let up = CGEvent(
      mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: to, mouseButton: .left
    ) {
      up.flags = .maskCommand
      up.post(tap: .cghidEventTap)
    }
    try? await Task.sleep(nanoseconds: 240_000_000)
  }
}
