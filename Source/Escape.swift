import AppKit
import Carbon

// One shortcut turns lyrics on and off from anywhere. No keyboard monitoring or Accessibility access.
final class EscapeKey {
  static let shared = EscapeKey()
  private var hotKey: EventHotKeyRef?
  private var escape: EventHotKeyRef?
  private var handler: EventHandlerRef?
  private init() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var id = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr, id.signature == 0x4C59_5241
        else { return OSStatus(eventNotHandledErr) }
        let leave = id.id == 2
        DispatchQueue.main.async { if leave { Model.shared.show(0) } else { Model.shared.power() } }
        return noErr
      }, 1, &spec, nil, &handler)
  }
  static let label = "⌃⌥⌘V"  // Lyra has the same with an L
  func arm() -> Bool {
    if hotKey != nil { return true }
    guard handler != nil else { return false }
    return RegisterEventHotKey(
      UInt32(kVK_ANSI_V), UInt32(controlKey | optionKey | cmdKey),
      EventHotKeyID(signature: 0x4C59_5241, id: 1), GetApplicationEventTarget(), 0, &hotKey)
      == noErr
  }
  // Esc belongs to Vega only while Cinema covers the screen, so it works even if focus is lost.
  func watchEscape(_ on: Bool) {
    if on, escape == nil {
      RegisterEventHotKey(
        UInt32(kVK_Escape), 0, EventHotKeyID(signature: 0x4C59_5241, id: 2),
        GetApplicationEventTarget(), 0, &escape)
    } else if !on, let k = escape {
      UnregisterEventHotKey(k)
      escape = nil
    }
  }
  func release() {
    if let k = hotKey {
      UnregisterEventHotKey(k)
      hotKey = nil
    }
  }
}
