import CoreAudio
import Foundation
import QuartzCore

// How far behind the player the sound is. Over a cable that is a few milliseconds, but wireless
// headphones and AirPlay hold on to it for a moment, and words that don't wait come too early.
enum Speaker {
  private static var last = 0.0, asked = -9.0
  // Seconds, or 0 for anything wired.
  static func delay(_ now: Double) -> Double {
    if now - asked > 2 {
      asked = now
      last = measure()
    }
    return last
  }
  private static func number<T>(
    _ object: AudioObjectID, _ what: AudioObjectPropertySelector, _ none: T,
    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeOutput
  ) -> T {
    var at = AudioObjectPropertyAddress(mSelector: what, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    var value = none
    var size = UInt32(MemoryLayout<T>.size)
    let ok = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &at, 0, nil, &size, $0) }
    return ok == noErr ? value : none
  }
  static func wireless(_ transport: UInt32) -> Bool {
    [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeAirPlay]
      .contains(transport)
  }
  private static func measure() -> Double {
    let any = kAudioObjectPropertyScopeGlobal
    let device = number(
      AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0), any)
    guard device != 0, wireless(number(device, kAudioDevicePropertyTransportType, UInt32(0), any)) else { return 0 }
    let rate = number(device, kAudioDevicePropertyNominalSampleRate, 0.0, any)
    guard rate > 0 else { return 0 }
    var frames = number(device, kAudioDevicePropertyLatency, UInt32(0))
    frames += number(device, kAudioDevicePropertySafetyOffset, UInt32(0))
    frames += number(device, kAudioDevicePropertyBufferFrameSize, UInt32(0), any)
    frames += number(number(device, kAudioDevicePropertyStreams, AudioObjectID(0)), kAudioStreamPropertyLatency, UInt32(0), any)
    return clamp(Double(frames) / rate, 0, 2.5)
  }
}
extension Model {
  // How much later than the player says the words should come: the sound's own delay, and whatever
  // was set by hand for this song.
  var wait: Double {
    guard let track else { return 0 }
    let player = ["Spotify", "Music"].contains(track.source) && light.wireless != false
    return (player ? Speaker.delay(CACurrentMediaTime()) : 0) + nudge
  }
  // Remembered for each song. Files from different people start a little early or late.
  var nudge: Double {
    get { track.flatMap { light.nudges?[$0.id] } ?? 0 }
    set {
      guard let id = track?.id else { return }
      var all = light.nudges ?? [:]
      all[id] = abs(newValue) < 0.025 ? nil : newValue
      if all.count > 400, let old = all.keys.first(where: { $0 != id }) { all[old] = nil }
      light.nudges = all.isEmpty ? nil : all
    }
  }
}
