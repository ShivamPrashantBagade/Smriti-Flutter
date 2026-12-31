import BackgroundTasks
import UIKit
import UserNotifications
import WidgetKit

/// Hands the reminder plan made in Dart (lib/data/plan.dart) to iOS. iOS keeps at most 64 waiting notifications, so the
/// nearest ones are set, and set again whenever the app opens, a notification button is used, or iOS grants a moment in
/// the background.
final class Reminders: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Reminders()
  private static let task = "app.smriti.flutter.topup"
  private let center = UNUserNotificationCenter.current()
  private let defaults = UserDefaults.standard
  private let work = DispatchQueue(label: "smriti.reminders")

  /// A drill reminder or a running drill is on screen: other notifications stay quiet.
  var ringing = false

  struct Note: Codable {
    var id: String
    var at: Double
    let kind, title, body, drill, sound: String
    let rings: Int
    let actions: [String]
  }
  private struct Plan: Codable {
    var notes: [Note]
    let gap: Int
    let labels: [String: String]
  }

  private var planFile: URL { Files.support.appendingPathComponent("plan.json") }
  private func load() -> Plan? { (try? Data(contentsOf: planFile)).flatMap { try? JSONDecoder().decode(Plan.self, from: $0) } }

  func start() {
    center.delegate = self
    BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.task, using: nil) { [weak self] t in
      self?.log("background top-up")
      self?.work.async { self?.schedule(); self?.askForMoment(); t.setTaskCompleted(success: true) }
    }
    NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.askForMoment() }
    NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.clearShownBells() }
  }

  private func askForMoment() {
    let r = BGAppRefreshTaskRequest(identifier: Self.task)
    r.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 3600)
    try? BGTaskScheduler.shared.submit(r)
  }

  func setPlan(_ json: String) {
    work.async { [self] in
      let data = Data(json.utf8)
      try? data.write(to: planFile, options: .atomic)
      if let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let w = o["widget"], let d = try? JSONSerialization.data(withJSONObject: w) {
        SharedStore.save(d)
        DispatchQueue.main.async { WidgetCenter.shared.reloadAllTimelines() }
      }
      schedule()
    }
  }

  /// Which notes to set now: all Master Off messages and three days of drills first, then everything else in time order.
  static func choose(_ all: [Note], now: Double, limit: Int = 63) -> (set: [Note], firstLeft: Note?) {
    let due = all.filter { $0.at > now + 500 }.sorted { $0.at < $1.at }
    let near = now + 3 * 86_400_000
    var picked = Set(due.filter { $0.kind == "off" || ($0.kind == "drill" && $0.at < near) }.prefix(limit).map(\.id))
    for n in due where picked.count < limit { picked.insert(n.id) }
    return (due.filter { picked.contains($0.id) }, due.first { !picked.contains($0.id) })
  }

  private func schedule() {
    guard let plan = load() else { return }
    let (notes, left) = Self.choose(plan.notes, now: Date().timeIntervalSince1970 * 1000)
    var categories: Set<UNNotificationCategory> = []
    for a in Set(plan.notes.map(\.actions)) where !a.isEmpty { categories.insert(category(a, plan.labels)) }
    center.setNotificationCategories(categories)
    center.removeAllPendingNotificationRequests()
    var used: Set<String> = []
    for n in notes {
      if n.kind == "bell" { used.insert(BellFile.name(n.sound, n.rings, plan.gap)) }
      add(n, gap: plan.gap)
    }
    if let left {
      add(Note(id: "more", at: left.at, kind: "more", title: plan.labels["moreTitle"] ?? "Open Smriti", body: plan.labels["moreBody"] ?? "", drill: "", sound: "", rings: 1, actions: []), gap: 1)
    }
    if !used.isEmpty { BellFile.keepOnly(used) }
  }

  private func category(_ actions: [String], _ labels: [String: String]) -> UNNotificationCategory {
    let quiet: Set = ["snooze", "cancel", "keepOff"]
    let buttons = actions.filter { $0 != "office" }.map {
      UNNotificationAction(identifier: $0, title: labels[$0] ?? $0, options: quiet.contains($0) ? [] : [.foreground])
    }
    return UNNotificationCategory(identifier: actions.joined(separator: "-"), actions: buttons, intentIdentifiers: [])
  }

  private func add(_ n: Note, gap: Int) {
    let c = UNMutableNotificationContent()
    c.title = n.title
    c.body = n.body
    c.categoryIdentifier = n.actions.joined(separator: "-")
    c.threadIdentifier = n.kind
    c.userInfo = ["kind": n.kind, "drill": n.drill, "at": n.at, "office": n.actions.contains("office")]
    if n.kind == "bell" {
      if BellFile.make(n.sound, n.rings, gap) { c.sound = UNNotificationSound(named: .init(BellFile.name(n.sound, n.rings, gap))) }
    } else if !n.sound.isEmpty {
      c.sound = UNNotificationSound(named: .init("\(n.sound).wav"))
    }
    let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date(timeIntervalSince1970: n.at / 1000))
    center.add(UNNotificationRequest(identifier: n.id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
  }

  func test(title: String, body: String, drill: String, done: @escaping (Bool, String) -> Void) {
    center.getNotificationSettings { [self] s in
      guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return done(false, "notifications are off for Smriti") }
      let c = UNMutableNotificationContent()
      c.title = title
      c.body = body
      c.userInfo = ["kind": "test", "drill": drill]
      if let n = load()?.notes.first(where: { $0.kind == "drill" }), !n.sound.isEmpty { c.sound = UNNotificationSound(named: .init("\(n.sound).wav")) }
      log("test notification")
      center.add(UNNotificationRequest(identifier: "test", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))) { e in done(e == nil, e?.localizedDescription ?? "") }
    }
  }

  private func clearShownBells() {
    center.getDeliveredNotifications { [center] l in
      center.removeDeliveredNotifications(withIdentifiers: l.map(\.request.identifier).filter { $0.hasPrefix("bell|") || $0 == "more" })
    }
  }
  /// The drill has begun or was answered: its notifications are cleared.
  func clear(drill: String) {
    center.getDeliveredNotifications { [center] l in
      center.removeDeliveredNotifications(withIdentifiers: l.filter { $0.request.content.userInfo["drill"] as? String == drill }.map(\.request.identifier))
    }
  }

  // ---- when a notification arrives while the app is open, and when one is tapped ----

  func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
    let i = n.request.content.userInfo, kind = i["kind"] as? String ?? ""
    if kind != "bell" { log("\(kind) at its time, app open: \(n.request.content.title)") }
    switch kind {
    case "bell": done(ringing ? [] : [.sound])
    case "drill" where ringing: done([.banner, .list])
    case "drill" where i["office"] as? Bool != true:
      // Home mode: the drill fills the screen by itself, with its own soft chime.
      Bridge.shared.send("drill", ["id": i["drill"] ?? "", "stage": 0, "office": false, "direct": true])
      done([])
    default: done([.banner, .list, .sound])
    }
  }

  func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
    let i = r.notification.request.content.userInfo, kind = i["kind"] as? String ?? "", drill = i["drill"] as? String ?? "", office = i["office"] as? Bool ?? false
    log("\(kind) answered (\(r.actionIdentifier.components(separatedBy: ".").last ?? "")): \(r.notification.request.content.title)")
    let now = Date().timeIntervalSince1970 * 1000
    switch (r.actionIdentifier, kind) {
    case ("snooze", _):
      pend(["action": "snooze", "drill": drill, "at": now])
      work.async { [self] in
        guard var plan = load(), var n = plan.notes.first(where: { $0.drill == drill && $0.kind == "drill" }) else { return }
        n.id = "snooze|now|\(drill)"
        n.at = now + 600_000
        plan.notes.append(n)
        if let d = try? JSONEncoder().encode(plan) { try? d.write(to: planFile, options: .atomic) }
        add(n, gap: plan.gap)
      }
    case ("cancel", _): pend(["action": "cancel", "drill": drill, "at": now])
    case ("begin", _), (UNNotificationDefaultActionIdentifier, "drill"), (UNNotificationDefaultActionIdentifier, "test"):
      Bridge.shared.send("drill", ["id": drill, "stage": r.actionIdentifier == "begin" ? 1 : 0, "office": office, "direct": false])
    case ("turnOn", _), ("cancelOff", _): pend(["action": r.actionIdentifier, "at": now])
    case ("change", _): Bridge.shared.send("route", "masteroff")
    case ("keepOff", _): break
    default: Bridge.shared.send("route", "today")
    }
    done()
  }

  // ---- buttons pressed while the app was closed, for Dart to act on ----

  private func pend(_ a: [String: Any]) {
    defaults.set((defaults.array(forKey: "pending") ?? []) + [a], forKey: "pending")
    Bridge.shared.send("pendingActions", nil)
  }
  func takePending() -> [Any] {
    defer { defaults.removeObject(forKey: "pending") }
    return defaults.array(forKey: "pending") ?? []
  }

  // ---- Settings › Reminder check ----

  func log(_ s: String) {
    let f = DateFormatter()
    f.dateFormat = "d MMM, HH:mm:ss"
    let lines = (defaults.stringArray(forKey: "log") ?? []) + ["\(f.string(from: Date())) \(s)"]
    defaults.set(Array(lines.suffix(200)), forKey: "log")
  }
  var logText: String { (defaults.stringArray(forKey: "log") ?? []).joined(separator: "\n") }

  func health(_ done: @escaping (String) -> Void) {
    center.getNotificationSettings { [self] s in
      center.getPendingNotificationRequests { l in
        func on(_ v: UNNotificationSetting) -> String { v == .enabled ? "on" : "OFF" }
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        let last = l.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.max()
        done("""
          Notifications: \(s.authorizationStatus == .authorized ? "allowed" : "OFF") · sound \(on(s.soundSetting)) · banners \(on(s.alertSetting)) · lock screen \(on(s.lockScreenSetting))
          Waiting now: \(l.count) of 64\(last.map { ", up to \(f.string(from: $0))" } ?? "")
          Background refresh: \(UIApplication.shared.backgroundRefreshStatus == .available ? "on" : "off")
          iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)
          """)
      }
    }
  }
}

enum Files {
  static let support: URL = {
    let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
  }()
}
