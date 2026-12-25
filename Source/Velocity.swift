import SwiftUI

// The velocity curves of Curve.swift in the app: which one a look uses, and the graph to bend one by hand.
extension Look {
  // The curve chosen by hand, or nil when the song decides.
  var graph: Curve? {
    velocity == nil ? nil : velocity == Velocity.own ? Curve(curve) ?? Velocity.all[0].curve : Velocity.all.first { $0.name == velocity }?.curve
  }
}
extension Model {
  // The curve words move on now.
  var graph: Curve { (track == nil || preview ? demoScore : score).ramp.curve }
  func pick(velocity: String?) {
    // The own curve starts as whatever was on.
    if velocity == Velocity.own, look.curve == nil { look.curve = graph.numbers }
    look.velocity = velocity
    retime()
    persist()
  }
  func bend(_ c: Curve) {
    look.curve = c.numbers
    look.velocity = Velocity.own
    retime()
  }
  func retime() { for s in [score, demoScore, titleScore, Show.word] { s.retime(look.graph) } }
  var velocityName: String { look.velocity ?? "Auto" }
  var velocityItems: [[Item]] {
    [
      [Item(name: "Auto", on: look.velocity == nil) { self.pick(velocity: nil) }],
      Velocity.all.map { v in Item(name: v.name, on: look.velocity == v.name) { self.pick(velocity: v.name) } },
      level == .pro || look.velocity == Velocity.own
        ? [Item(name: Velocity.own, on: look.velocity == Velocity.own) { self.pick(velocity: Velocity.own) }] : [],
    ]
  }
}

// ---- What it looks like in the window ----

// Where a word is on its way through: -1 before, 0 in the middle, 1 gone. u runs from 0 to 1 from the
// middle of its arrival to the middle of its exit.
private func pass(_ r: Ramp, _ u: Double) -> Double {
  let c = r.curve, move = min(0.5, 0.26 * r.stretch)
  if u < move / 2 { return (1 - c.hang) * (c.value(0.5 + u / move) - 1) }
  let out = u > 1 - move / 2 ? c.value((u - 1 + move / 2) / move) : 0
  return c.hang * Score.creep((u - move / 2) / 1) + (1 - c.hang) * out
}
struct CurveLine: Shape {
  var curve: Curve
  var low = 0.0, high = 1.0
  func path(in r: CGRect) -> Path {
    var p = Path()
    for k in 0...80 {
      let x = Double(k) / 80
      let q = CGPoint(x: r.minX + r.width * x, y: r.maxY - r.height * (curve.value(x) - low) / (high - low))
      k == 0 ? p.move(to: q) : p.addLine(to: q)
    }
    return p
  }
}
// How fast it goes at every moment: the hill of the speed graph.
struct SpeedHill: Shape {
  var curve: Curve
  func path(in r: CGRect) -> Path {
    let n = 80
    let v = (0..<n).map { abs(curve.value(Double($0 + 1) / Double(n)) - curve.value(Double($0) / Double(n))) }
    let top = max(0.03, v.max() ?? 1)
    var p = Path()
    p.move(to: CGPoint(x: r.minX, y: r.maxY))
    for (k, s) in v.enumerated() {
      p.addLine(to: CGPoint(x: r.minX + r.width * (Double(k) + 0.5) / Double(n), y: r.maxY - r.height * s / top))
    }
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
    p.closeSubpath()
    return p
  }
}
// A card face: the graph, and the word that moves on it.
struct SpeedFace: View {
  @ObservedObject var m = Model.shared
  let curve: Curve, over: Bool
  var body: some View {
    let i = m.tone.inks
    ZStack {
      LinearGradient(colors: [Color(m.target[0]), Color(m.target[1]).opacity(0.5)], startPoint: .top, endPoint: .bottom)
      Color.black.opacity(0.35)
      SpeedHill(curve: curve).fill(Color(i.second).opacity(0.28)).padding(.top, 30)
      CurveLine(curve: curve, low: -0.2, high: 1.2).stroke(Color(i.main).opacity(over ? 0.35 : 0.95), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        .padding(.horizontal, 14).padding(.vertical, 6)
      if over {
        TimelineView(.animation) { tl in
          let u = (tl.date.timeIntervalSinceReferenceDate / 1.15).truncatingRemainder(dividingBy: 1)
          let at = pass(Ramp(curve), u)
          Text("Vega").font(Font(displayFace("", 22) as CTFont)).foregroundStyle(Color(i.main))
            .shadow(color: .black.opacity(0.6), radius: 4).offset(x: at * -150)
        }.transition(.opacity)
      }
    }.animation(.easeOut(duration: 0.15), value: over)
  }
}
// The graph editor: pull the two handles.
struct SpeedGraph: View {
  @ObservedObject var m = Model.shared
  let editable: Bool
  private let low = -0.4, high = 1.4
  var body: some View {
    let c = m.graph, i = m.tone.inks
    GeometryReader { g in
      let w = g.size.width, h = g.size.height
      let spot = { (x: Double, y: Double) in CGPoint(x: w * x, y: h * (1 - (y - low) / (high - low))) }
      ZStack {
        Path { p in
          for k in 1..<4 {
            p.move(to: CGPoint(x: w * Double(k) / 4, y: 0))
            p.addLine(to: CGPoint(x: w * Double(k) / 4, y: h))
          }
          for y in [0.0, 1.0] {
            p.move(to: spot(0, y))
            p.addLine(to: spot(1, y))
          }
        }.stroke(Color.white.opacity(0.10), lineWidth: 1)
        SpeedHill(curve: c).fill(Color(i.second).opacity(0.22)).frame(height: h * 0.72).frame(maxHeight: .infinity, alignment: .bottom)
        CurveLine(curve: c, low: low, high: high).stroke(Color(i.main), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        TimelineView(.animation) { tl in
          let u = (tl.date.timeIntervalSinceReferenceDate / 1.6).truncatingRemainder(dividingBy: 1)
          let x = clamp(u * 1.4 - 0.2)
          Circle().fill(.white).frame(width: 9, height: 9).shadow(color: .white.opacity(0.8), radius: 6).position(spot(x, c.value(x)))
        }
        if editable {
          handle(spot(0, 0), spot(c.x1, c.y1)) { p in
            var n = c
            (n.x1, n.y1) = (clamp(p.x / w), clamp(low + (1 - p.y / h) * (high - low), -0.4, 1))
            m.bend(n)
          }.accessibilityLabel("Start handle")
          handle(spot(1, 1), spot(c.x2, c.y2)) { p in
            var n = c
            (n.x2, n.y2) = (clamp(p.x / w), clamp(low + (1 - p.y / h) * (high - low), 0, 1.4))
            m.bend(n)
          }.accessibilityLabel("End handle")
        }
      }.coordinateSpace(name: "graph")
    }.frame(height: 176).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.34)))
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.10)))
  }
  private func handle(_ from: CGPoint, _ to: CGPoint, _ move: @escaping (CGPoint) -> Void) -> some View {
    ZStack {
      Path { p in
        p.move(to: from)
        p.addLine(to: to)
      }.stroke(Skin.paper.opacity(0.7), lineWidth: 1.2)
      Circle().fill(Skin.paper).frame(width: 13, height: 13).overlay(Circle().strokeBorder(.black.opacity(0.4)))
        .contentShape(Circle().inset(by: -9)).position(to)
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("graph")).onChanged { move($0.location) }.onEnded { _ in m.persist() })
    }
  }
}
