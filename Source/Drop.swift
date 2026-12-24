import AppKit
import SwiftUI

// A drop-down list. SwiftUI's own is part of the view around it: it takes on that view's styles and
// is rebuilt whenever the view changes, even while it is open. This one is a plain macOS menu, made
// at the moment of the click and left alone until something is picked.
struct Item {
  var name: String
  var on = false
  var pick: () -> Void
}
final class DropMenu: NSObject {
  let menu = NSMenu()
  private var picks = [() -> Void]()
  init(_ groups: [[Item]]) {
    super.init()
    menu.autoenablesItems = false
    menu.appearance = NSAppearance(named: .darkAqua)
    for (i, g) in groups.filter({ !$0.isEmpty }).enumerated() {
      if i > 0 { menu.addItem(.separator()) }
      for item in g {
        let row = NSMenuItem(title: item.name, action: #selector(picked), keyEquivalent: "")
        row.target = self
        row.tag = picks.count
        row.state = item.on ? .on : .off
        picks.append(item.pick)
        menu.addItem(row)
      }
    }
  }
  @objc private func picked(_ row: NSMenuItem) { picks[row.tag]() }
  // Opens with the chosen row over the control, like any pop-up button.
  func open(over v: NSView) {
    menu.minimumWidth = v.bounds.width
    let now = menu.items.first { $0.state == .on }
    let y = v.isFlipped ? v.bounds.minY : v.bounds.maxY
    menu.popUp(positioning: now, at: NSPoint(x: 0, y: y), in: v)
  }
}
private struct Anchor: NSViewRepresentable {
  final class Spot { weak var view: NSView? }
  let spot: Spot
  func makeNSView(context: Context) -> NSView {
    let v = NSView()
    spot.view = v
    return v
  }
  func updateNSView(_ v: NSView, context: Context) { spot.view = v }
}
struct Drop<L: View>: View {
  let name: String, value: String
  let items: () -> [[Item]]
  @ViewBuilder let label: () -> L
  @State private var spot = Anchor.Spot()
  var body: some View {
    Button {
      if let v = spot.view { DropMenu(items()).open(over: v) }
    } label: {
      label().contentShape(Rectangle())
    }.buttonStyle(.plain).background(Anchor(spot: spot))
      .accessibilityLabel(name).accessibilityValue(value)
  }
}
// The boxed kind used in the Studio.
struct Field: View {
  let name: String, value: String
  let items: () -> [[Item]]
  var body: some View {
    Drop(name: name, value: value, items: items) {
      HStack(spacing: 7) {
        Text(value).foregroundStyle(Skin.paper).lineLimit(1)
        Spacer(minLength: 8)
        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
          .foregroundStyle(Skin.mute)
      }.font(Skin.ui(12.5)).padding(.horizontal, 11).frame(height: 28).background(
        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.09)))
    }
  }
}
extension Model {
  var fontName: String { look.font.isEmpty ? "Lyra Grotesk" : look.font }
  // The faces on offer: the two mixes, the ten of Wild mix and four more, then every installed one in Pro.
  func fontItems(all: Bool = false) -> [[Item]] {
    func item(_ name: String, _ font: String) -> Item {
      Item(name: name, on: look.font == font) { self.look.font = font }
    }
    var g = [[item(wildMix, wildMix), item(boldMix, boldMix)], [item("Lyra Grotesk", "")] + displayFamilies.map { item($0, $0) }]
    if all {
      g.append(
        NSFontManager.shared.availableFontFamilies.filter { !displayFamilies.contains($0) }.map { item($0, $0) })
    } else if !(["", wildMix, boldMix] + displayFamilies).contains(look.font) {
      g.append([item(look.font, look.font)])
    }
    return g
  }
  var styleItems: [[Item]] {
    [shownStyles.map { i in Item(name: styles[i], on: look.style == i) { self.look.style = i } }]
  }
  var colorItems: [[Item]] {
    let now = customInk ? "custom" : look.theme ?? ""
    return [
      [Item(name: "Album", on: now.isEmpty) { self.wear(nil) }, Item(name: colorMix, on: mixing) { self.wearMix() }],
      shownThemes.map { t in Item(name: t.name, on: now == t.name) { self.wear(t) } },
      customInk ? [Item(name: "Custom", on: true) {}] : [],
    ]
  }
  var sceneItems: [[Item]] {
    [
      [Item(name: "New every song", on: rotating) { self.rotate(true) }],
      shownScenes.map { i in
        Item(name: scenes[i].name, on: !rotating && light.scene == i) { self.choose(i) }
      },
    ]
  }
  var powerItems: [[Item]] {
    [Power.allCases.map { p in Item(name: p.name, on: powerMode == p) { self.powerMode = p } }]
  }
}
