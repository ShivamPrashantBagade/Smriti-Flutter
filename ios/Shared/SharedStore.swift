import Foundation

/// What the app and its widgets share, through the app group. Sideloading tools rename the group, so its real name is
/// read from the provisioning profile inside the bundle. With no group at all, the widgets go by the clock alone.
enum SharedStore {
  static let directory: URL? = {
    for name in groups {
      if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name) { return url }
    }
    return nil
  }()

  private static var groups: [String] {
    var out: [String] = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
    if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let data = try? Data(contentsOf: url),
      let from = data.range(of: Data("<?xml".utf8)), let to = data.range(of: Data("</plist>".utf8), in: from.lowerBound..<data.endIndex),
      let plist = try? PropertyListSerialization.propertyList(from: data[from.lowerBound..<to.upperBound], format: nil) as? [String: Any],
      let rights = plist["Entitlements"] as? [String: Any]
    {
      let listed = rights["com.apple.security.application-groups"] as? [String] ?? []
      out += listed.filter { $0.contains("smriti") } + listed.filter { !$0.contains("smriti") }
    }
    return out + ["group.app.smriti.flutter"]
  }

  private static var file: URL? { directory?.appendingPathComponent("widget.json") }
  static func save(_ data: Data) { if let file { try? data.write(to: file, options: .atomic) } }
  static func load() -> WidgetData? { file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(WidgetData.self, from: $0) } }
}

/// The yogi's mood and words from now until the day after tomorrow, worked out by the app (lib/core/store.dart).
struct WidgetData: Codable {
  struct Moment: Codable {
    let at: Double
    let mood, status, chip, target: String
  }
  let lang: String
  let labels: [String: String]
  let moments: [Moment]
}
