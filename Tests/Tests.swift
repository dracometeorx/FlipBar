import Foundation

@main struct Tests {
  static func main() {
    var n = 0
    func check(_ condition: Bool, line: Int = #line) {
      precondition(condition, "Policy test failed at line \(line)")
      n += 1
    }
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
    print(
      "\(n) checks passed. MenuBarClientCore configuration only (no activation): \(FBVisibility.checkConfiguration())"
    )
  }
}
