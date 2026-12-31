import Flutter
import UIKit
import UserNotifications

/// The one channel between the screens (Flutter) and the iPhone, with the same calls as the Android app's Bridge.kt.
final class Bridge: NSObject {
  static let shared = Bridge()
  private static let mail = "bkshivam2035@gmail.com"
  private var channel: FlutterMethodChannel?
  private lazy var sounds = Sounds { [weak self] in self?.send("audioEnded", $0) }
  private let defaults = UserDefaults.standard

  /// Dart has asked for its data: from now on events go straight to it. Before that the first one waits here.
  private var ready = false
  private var route: String?
  private var drill: [String: Any]?

  func attach(_ messenger: FlutterBinaryMessenger) {
    ready = false
    channel = FlutterMethodChannel(name: "smriti/native", binaryMessenger: messenger)
    channel?.setMethodCallHandler { [weak self] c, r in self?.handle(c, r) }
  }

  func send(_ event: String, _ args: Any?) {
    DispatchQueue.main.async { [self] in
      if ready { channel?.invokeMethod(event, arguments: args) }
      else if event == "route" { route = args as? String }
      else if event == "drill" { drill = args as? [String: Any] }
    }
  }

  /// smriti://route/today, smriti://route/teaching/<id> or smriti://drill/<id>, from the widgets.
  func open(_ url: URL) {
    guard url.scheme == "smriti" else { return }
    let path = String(url.path.drop { $0 == "/" })
    if url.host == "drill", !path.isEmpty { send("drill", ["id": path, "stage": 1, "office": NSNull(), "direct": false]) } else { send("route", path) }
  }

  private var stateFile: URL { Files.support.appendingPathComponent("smriti.json") }
  private var historyFile: URL { Files.support.appendingPathComponent("history.json") }
  private func text(_ u: URL) -> String? { try? String(contentsOf: u, encoding: .utf8) }
  private func write(_ s: Any?, _ u: URL) { try? Data((s as? String ?? "").utf8).write(to: u, options: .atomic) }

  private func perms(_ done: @escaping ([String: Any]) -> Void) {
    UNUserNotificationCenter.current().getNotificationSettings { s in
      let on = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
      DispatchQueue.main.async { done(["notifications": on]) }
    }
  }
  private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
  private var topController: UIViewController? {
    var c = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
    while let n = c?.presentedViewController { c = n }
    return c
  }
  private func open(_ s: String, _ done: FlutterResult? = nil) {
    guard let u = URL(string: s) else { done?(false); return }
    UIApplication.shared.open(u) { done?($0) }
  }
  private func email(_ subject: String, _ body: String) {
    var c = URLComponents()
    c.scheme = "mailto"
    c.path = Self.mail
    c.queryItems = [.init(name: "subject", value: subject), .init(name: "body", value: body)]
    guard let u = c.url else { return }
    UIApplication.shared.open(u) { ok in if !ok { UIPasteboard.general.string = "To: \(Self.mail)\n\(subject)\n\n\(body)" } }
  }
  private var device: String { "Smriti \(version) · iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)" }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:], str = call.arguments as? String ?? "", on = call.arguments as? Bool ?? false
    func done() { result(nil) }
    switch call.method {
    case "load":
      if defaults.string(forKey: "installed") == nil {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        defaults.set(f.string(from: Date()), forKey: "installed")
      }
      perms { [self] p in
        ready = true
        result([
          "platform": "ios", "state": text(stateFile) as Any, "history": text(historyFile) as Any, "installed": defaults.string(forKey: "installed") as Any,
          "version": version, "maker": "Apple", "tips": [String](), "perms": p, "route": route as Any, "drill": drill as Any,
          "reducedMotion": UIAccessibility.isReduceMotionEnabled, "crash": CrashNotes.pending != nil, "pending": Reminders.shared.takePending(),
        ])
        route = nil
        drill = nil
      }
    case "setState": write(str, stateFile); done()
    case "history": result(text(historyFile))
    case "saveHistory": write(str, historyFile); done()
    case "plan": Reminders.shared.setPlan(str); done()
    case "pending": result(Reminders.shared.takePending())
    case "kvGet": result(defaults.string(forKey: "kv.\(str)"))
    case "kvSet": defaults.set(args["v"], forKey: "kv.\(args["k"] ?? "")"); done()

    case "perms": perms { result($0) }
    case "askNotifications":
      let c = UNUserNotificationCenter.current()
      c.getNotificationSettings { s in
        if s.authorizationStatus == .denied {
          DispatchQueue.main.async { self.open(UIApplication.openNotificationSettingsURLString); result(false) }
        } else {
          c.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in DispatchQueue.main.async { result(ok) } }
        }
      }
    case "openPerm":
      UNUserNotificationCenter.current().getNotificationSettings { s in
        if s.authorizationStatus == .notDetermined { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in self.perms { self.send("perms", $0) } } }
        else { DispatchQueue.main.async { self.open(UIApplication.openNotificationSettingsURLString) } }
      }
      done()

    case "ringing": Reminders.shared.ringing = on; done()
    case "drillShown": Reminders.shared.clear(drill: str); done()
    case "stopBells": sounds.bellStop(); done()
    case "screenOn": result(true)
    case "keepOn": UIApplication.shared.isIdleTimerDisabled = on; done()
    case "log": Reminders.shared.log(str); done()

    case "musicOpen": sounds.musicOpen(str); done()
    case "musicPlay": sounds.musicPlay(on); done()
    case "musicLevel": sounds.musicLevel((call.arguments as? NSNumber)?.doubleValue ?? 0); done()
    case "musicClose": sounds.musicClose(); done()
    case "previewPlay": sounds.previewPlay(str); done()
    case "previewStop": sounds.previewStop(); done()
    case "bellPlay": sounds.bellPlay(args["sound"] as? String ?? "bell1", args["rings"] as? Int ?? 1, args["gap"] as? Int ?? 1); done()
    case "bellStop": sounds.bellStop(); done()
    case "notifPlay": sounds.notifPlay(str); done()
    case "notifStop": sounds.notifStop(); done()
    case "chime": sounds.chime(str.isEmpty ? "ns1" : str); done()
    case "celebrate": sounds.chime("celebrate", volume: 0.32, ext: "m4a"); done()
    case "haptic": sounds.haptic(str); done()

    case "health": Reminders.shared.health { h in DispatchQueue.main.async { result(h) } }
    case "reminderLog": result(Reminders.shared.logText)
    case "testReminder":
      Reminders.shared.test(title: args["title"] as? String ?? "Smriti", body: args["body"] as? String ?? "", drill: args["id"] as? String ?? "") { ok, why in
        DispatchQueue.main.async { result(["ok": ok, "why": why]) }
      }
    case "emailReminders": email("SMRITI reminder check", "\(str)\n\n\(device)"); done()
    case "feedback": email("SMRITI feedback", "\n\n\(device)"); done()
    case "crashSend": email("SMRITI crash report", "\(CrashNotes.pending ?? "")\n\n\(device)"); CrashNotes.clear(); done()
    case "crashDismiss": CrashNotes.clear(); done()
    case "testCrash": done(); DispatchQueue.main.async { NSException(name: .genericException, reason: "SMRITI test crash (Settings › version tapped 7 times)").raise() }
    case "dartError": CrashNotes.note(str); done()
    case "openUrl": open(str, result)

    case "shareApps": result([String: Any]())
    case "share":
      guard let png = args["png"] as? FlutterStandardTypedData, let img = UIImage(data: png.data), let top = topController else { return result(false) }
      let dir = FileManager.default.temporaryDirectory.appendingPathComponent("smriti-purusharth.jpg")
      try? img.jpegData(compressionQuality: 0.95)?.write(to: dir)
      let sheet = UIActivityViewController(activityItems: [dir, args["text"] as? String ?? ""], applicationActivities: nil)
      sheet.popoverPresentationController?.sourceView = top.view
      sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 40, width: 1, height: 1)
      top.present(sheet, animated: true)
      result(true)
    default: result(FlutterMethodNotImplemented)
    }
  }
}

/// A crash leaves a note, which the next start offers to email. Nothing is ever sent without the user.
enum CrashNotes {
  private static let file = Files.support.appendingPathComponent("crash.txt")
  private static let notes = Files.support.appendingPathComponent("notes.txt")
  static func watch() {
    _ = file
    _ = notes
    NSSetUncaughtExceptionHandler { e in
      let t = "\(Date())\n\(e.name.rawValue): \(e.reason ?? "")\n\(e.callStackSymbols.prefix(30).joined(separator: "\n"))"
      try? Data(t.utf8).write(to: CrashNotes.file)
    }
  }
  static func note(_ s: String) { try? Data("\(Date())\n\(s.prefix(4000))".utf8).write(to: notes) }
  static var pending: String? {
    guard let c = try? String(contentsOf: file, encoding: .utf8) else { return nil }
    return c + "\n\n" + ((try? String(contentsOf: notes, encoding: .utf8)) ?? "")
  }
  static func clear() { try? FileManager.default.removeItem(at: file); try? FileManager.default.removeItem(at: notes) }
}
