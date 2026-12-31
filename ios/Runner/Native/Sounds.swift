import AVFoundation
import UIKit

/// Makes one sound file of a bell's whole rings with the chosen gap, for use as a notification sound.
enum BellFile {
  private static let folder: URL = {
    let u = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Sounds")
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
  }()
  static func name(_ sound: String, _ rings: Int, _ gap: Int) -> String { "bell-\(sound)-\(rings)-\(rings > 1 ? gap : 0).wav" }

  static func make(_ sound: String, _ rings: Int, _ gap: Int) -> Bool {
    let out = folder.appendingPathComponent(name(sound, rings, gap))
    if FileManager.default.fileExists(atPath: out.path) { return true }
    guard let src = Bundle.main.url(forResource: sound, withExtension: "m4a"), let file = try? AVAudioFile(forReading: src),
      let ring = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)), (try? file.read(into: ring)) != nil
    else { return false }
    let f = file.processingFormat, most = AVAudioFrameCount(29.8 * f.sampleRate)
    let silence = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(Double(gap) * f.sampleRate))
    silence.map { $0.frameLength = $0.frameCapacity }   // new buffers are filled with zeros
    let part = out.deletingPathExtension().appendingPathExtension("part.wav")
    do {
      try? FileManager.default.removeItem(at: part)
      let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: f.sampleRate, AVNumberOfChannelsKey: f.channelCount,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
      var used: AVAudioFrameCount = 0
      try autoreleasepool {
        let w = try AVAudioFile(forWriting: part, settings: settings, commonFormat: f.commonFormat, interleaved: f.isInterleaved)
        for i in 0..<rings {
          ring.frameLength = min(ring.frameLength, most - used)
          if ring.frameLength == 0 { break }
          try w.write(from: ring)
          used += ring.frameLength
          if i < rings - 1, let silence, used + silence.frameLength < most {
            try w.write(from: silence)
            used += silence.frameLength
          }
        }
      }
      try FileManager.default.moveItem(at: part, to: out)
      return true
    } catch { return false }
  }

  static func keepOnly(_ names: Set<String>) {
    for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !names.contains(f.lastPathComponent) {
      try? FileManager.default.removeItem(at: f)
    }
  }
}

/// Everything the screens play or make the phone feel: drill music, previews, test bells, chimes and haptics.
final class Sounds: NSObject, AVAudioPlayerDelegate {
  private let ended: (String) -> Void
  private var music, preview, notif, chime, bell: AVAudioPlayer?
  private var musicWanted = false
  private var bellWork: DispatchWorkItem?
  private static let gain: Float = 0.9

  init(_ ended: @escaping (String) -> Void) {
    self.ended = ended
    super.init()
    // After a phone call the drill's music comes back by itself.
    NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
      guard let self, n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue, self.musicWanted else { return }
      self.session(.playback)
      self.music?.play()
    }
  }

  private func session(_ c: AVAudioSession.Category, mix: Bool = false) {
    let s = AVAudioSession.sharedInstance()
    try? s.setCategory(c, options: mix ? [.mixWithOthers] : [])
    try? s.setActive(true)
  }
  private func quiet() {
    if music == nil, preview == nil, bell == nil, notif == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
  }
  private func player(_ name: String, _ ext: String) -> AVAudioPlayer? {
    guard let u = Bundle.main.url(forResource: name, withExtension: ext), let p = try? AVAudioPlayer(contentsOf: u) else { return nil }
    p.delegate = self
    p.prepareToPlay()
    return p
  }

  // The drill's music loops; its level comes from the drill screen (fades, mute). It plays on silent too, like any music.
  func musicOpen(_ key: String) {
    musicClose()
    session(.playback)
    music = player("music_\(key)", "m4a")
    music?.numberOfLoops = -1
    music?.volume = 0
  }
  func musicPlay(_ on: Bool) {
    musicWanted = on
    if on { session(.playback); music?.play() } else { music?.pause() }
  }
  func musicLevel(_ v: Double) { music?.setVolume(Float(min(1, max(0, v))) * Self.gain, fadeDuration: 0.08) }
  func musicClose() { musicWanted = false; music?.stop(); music = nil; quiet() }

  func previewPlay(_ key: String) {
    previewStop()
    session(.playback)
    preview = player("music_\(key)", "m4a")
    preview?.volume = Self.gain
    preview?.play()
  }
  func previewStop() { preview?.stop(); preview = nil; quiet() }

  /// Test bell: whole rings with the chosen gap.
  func bellPlay(_ sound: String, _ rings: Int, _ gap: Int) {
    bellStop()
    session(.playback)
    ring(sound, rings, gap)
  }
  private func ring(_ sound: String, _ left: Int, _ gap: Int) {
    guard left > 0, let p = player(sound, "m4a") else { bell = nil; quiet(); return ended("bell") }
    bell = p
    p.play()
    let w = DispatchWorkItem { [weak self] in self?.ring(sound, left - 1, gap) }
    bellWork = w
    DispatchQueue.main.asyncAfter(deadline: .now() + p.duration + (left > 1 ? Double(gap) : 0), execute: w)
  }
  func bellStop() { bellWork?.cancel(); bellWork = nil; bell?.stop(); bell = nil; quiet() }

  func notifPlay(_ key: String) {
    notifStop()
    session(.ambient)
    notif = player(key, "wav")
    notif?.play()
  }
  func notifStop() { notif?.stop(); notif = nil; quiet() }

  /// A soft chime: silent when the phone is on silent.
  func chime(_ key: String, volume: Float = 0.5, ext: String = "wav") {
    if music == nil { session(.ambient, mix: true) }
    chime = player(key, ext)
    chime?.volume = volume
    chime?.play()
  }

  func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
    DispatchQueue.main.async { [self] in
      if p === preview { previewStop(); ended("preview") }
      if p === notif { notifStop(); ended("notif") }
    }
  }

  func haptic(_ kind: String) {
    func hit(_ s: UIImpactFeedbackGenerator.FeedbackStyle, _ i: CGFloat = 1, after: Double = 0) {
      DispatchQueue.main.asyncAfter(deadline: .now() + after) { UIImpactFeedbackGenerator(style: s).impactOccurred(intensity: i) }
    }
    switch kind {
    case "tick": hit(.light, 0.6)
    case "click": hit(.medium, 0.8)
    case "heavy": hit(.heavy)
    case "taps": hit(.medium); hit(.medium, after: 0.16)
    case "pulse": hit(.soft)
    case "pulseLong": hit(.soft); hit(.soft, after: 0.15); hit(.soft, 0.7, after: 0.3)
    case "celebrate": hit(.medium, 0.6); hit(.light, 0.5, after: 0.11); hit(.light, 0.4, after: 0.23); hit(.light, 0.25, after: 0.37)
    default: break
    }
  }
}
