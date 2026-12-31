import AppIntents
import SwiftUI
import WidgetKit

// The three widgets of the Android app: the yogi with BapDada's teaching, the yogi alone, and the Murli point.

struct Point: Decodable {
  let id: String
  let hi: String
  let en, kn, ta, te: String?
  func text(_ lang: String) -> String {
    let t = ["en": en, "kn": kn, "ta": ta, "te": te][lang] ?? nil
    return t?.isEmpty == false ? t! : hi
  }
}

enum Points {
  private struct File: Decodable { let points: [Point] }
  static let all: [Point] = {
    guard let url = Bundle.main.url(forResource: "drill_points_hi", withExtension: "json"), let d = try? Data(contentsOf: url) else { return [] }
    return (try? JSONDecoder().decode(File.self, from: d).points) ?? []
  }()
  /// Number of [seconds]-long slots since 1970, on this phone's clock.
  static func slot(_ date: Date, _ seconds: Double) -> Int { Int((date.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: date))) / seconds) }
  static func pick(_ date: Date, _ seconds: Double, _ lang: String, longest: Int, offset: Int = 0) -> Point? {
    let fit = all.filter { $0.text(lang).count <= longest }
    let list = fit.isEmpty ? all : fit
    return list.isEmpty ? nil : list[(slot(date, seconds) + offset) % list.count]
  }
}

struct Entry: TimelineEntry {
  let date: Date
  let mood: WidgetData.Moment?
  let lang: String
  let labels: [String: String]
  let teaching, murli: Point?
}

struct Provider: TimelineProvider {
  private func entry(_ date: Date, _ data: WidgetData?) -> Entry {
    let lang = data?.lang ?? (["hi", "kn", "ta", "te"].first { Locale.preferredLanguages.first?.hasPrefix($0) == true } ?? "hi")
    let ms = date.timeIntervalSince1970 * 1000
    return Entry(date: date, mood: data?.moments.last { $0.at <= ms } ?? data?.moments.first, lang: lang, labels: data?.labels ?? [:],
      teaching: Points.pick(date, 3600, lang, longest: 90),
      murli: Points.pick(date, 1800, lang, longest: 150, offset: UserDefaults.standard.integer(forKey: "murliTaps")))
  }
  func placeholder(in context: Context) -> Entry { entry(.now, nil) }
  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(entry(.now, SharedStore.load())) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    let data = SharedStore.load(), now = Date.now, end = now.addingTimeInterval(24 * 3600)
    // Every half hour (a new Murli point), and whenever the yogi's mood changes.
    var times: Set<Date> = [now]
    var half = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 1800).rounded(.up) * 1800)
    while half < end { times.insert(half); half += 1800 }
    for m in data?.moments ?? [] {
      let d = Date(timeIntervalSince1970: m.at / 1000)
      if d > now, d < end { times.insert(d) }
    }
    completion(Timeline(entries: times.sorted().map { entry($0, data) }, policy: .atEnd))
  }
}

struct NextPoint: AppIntent {
  static var title: LocalizedStringResource = "Next Murli point"
  func perform() async throws -> some IntentResult {
    UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "murliTaps") + 1, forKey: "murliTaps")
    return .result()
  }
}

extension Color {
  init(_ hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}
func mukta(_ size: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "Mukta-SemiBold" : "Mukta-Medium", size: size) }

struct Yogi: View {
  let e: Entry
  let size: CGFloat
  var body: some View {
    ZStack(alignment: .bottom) {
      if let path = Bundle.main.path(forResource: e.mood?.mood ?? "peaceful", ofType: "webp"), let img = UIImage(contentsOfFile: path) {
        Image(uiImage: img).resizable().scaledToFill()
      }
      Text(e.mood?.status ?? "ओम शान्ति").font(mukta(size)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 3)
        .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 6).padding(.bottom, 6)
    }
  }
}

func start(_ e: Entry) -> URL { URL(string: e.mood.map { $0.target.isEmpty ? "smriti://route/today" : "smriti://drill/\($0.target)" } ?? "smriti://route/today")! }

struct MainView: View {
  let e: Entry
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    let dark = scheme == .dark
    HStack(spacing: 12) {
      Link(destination: start(e)) { Yogi(e: e, size: 11).aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 18)) }
      VStack(alignment: .leading, spacing: 4) {
        Link(destination: URL(string: "smriti://route/teaching/\(e.teaching?.id ?? "")")!) {
          VStack(alignment: .leading, spacing: 3) {
            Text(e.labels["teaching"] ?? "बापदादा की शिक्षा").font(mukta(11, bold: true)).foregroundStyle(dark ? Color(0xE7C27C) : Color(0x7F5A12))
            Text(e.teaching?.text(e.lang) ?? "").font(mukta(16)).minimumScaleFactor(0.7).lineLimit(4).foregroundStyle(dark ? Color(0xECE6DC) : Color(0x1F2624))
          }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        Link(destination: start(e)) {
          Text(e.mood?.chip ?? "▶ SMRITI").font(mukta(12, bold: true)).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 12).padding(.vertical, 6)
            .foregroundStyle(dark ? Color(0x00332F) : .white).background(dark ? Color(0x8FD0C8) : Color(0x2C6A66), in: Capsule())
        }
      }
    }.padding(10).containerBackground(dark ? Color(0x171C1E) : Color(0xFFFDF9), for: .widget)
  }
}

struct MurliView: View {
  let e: Entry
  var body: some View {
    let hour = Calendar.current.component(.hour, from: e.date)
    // The looks of the six parts of the day: gradient, veil, words, eyebrow.
    let (key, a, b, veil, ink, eyebrow): (String, UInt32, UInt32, Double, UInt32, UInt32) =
      switch hour {
      case 3...5: ("AMRIT VELA", 0x3A2A1C, 0x120D09, 0, 0xFFF8EC, 0xE7C27C)
      case 6...9: ("MORNING", 0xF6C26B, 0xE2805A, 0, 0x3A1E08, 0x6E3510)
      case 10...13: ("MIDDAY", 0xF3D9D3, 0xF8EFE4, 0, 0x3A2228, 0x8A4B57)
      case 14...17: ("AFTERNOON", 0x9FCFCB, 0x2F6F78, 0.28, 0xFFFFFF, 0xE6FAF7)
      case 18...19: ("EVENING", 0xF4A35F, 0x9C3F1F, 0.22, 0xFFF8EC, 0xFFE7C9)
      default: ("NIGHT", 0x22344A, 0x0C141F, 0, 0xFFF8EC, 0xE7C27C)
      }
    Button(intent: NextPoint()) {
      VStack(alignment: .leading, spacing: 6) {
        Text(e.labels[key] ?? "MURLI POINT · \(key)").font(mukta(11, bold: true)).tracking(1).foregroundStyle(Color(eyebrow))
        Text(e.murli?.text(e.lang) ?? "").font(mukta(20)).minimumScaleFactor(0.6).foregroundStyle(Color(ink)).multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
    }.buttonStyle(.plain).padding(16)
      .containerBackground(for: .widget) {
        ZStack(alignment: .bottomTrailing) {
          LinearGradient(colors: [Color(a), Color(b)], startPoint: .topLeading, endPoint: .bottomTrailing)
          Color.black.opacity(veil)
          ZStack {
            Circle().stroke(Color(eyebrow).opacity(0.25), lineWidth: 1.2).frame(width: 92)
            Circle().stroke(Color(eyebrow).opacity(0.35), lineWidth: 1.2).frame(width: 58)
            Circle().fill(Color(eyebrow).opacity(0.6)).frame(width: 12)
          }.offset(x: 28, y: 28)
        }
      }
  }
}

struct MainWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SmritiMain", provider: Provider()) { MainView(e: $0).widgetURL(URL(string: "smriti://route/today")) }
      .configurationDisplayName("Smriti").description("Your day's drills and BapDada's teaching").supportedFamilies([.systemMedium]).contentMarginsDisabled()
  }
}
struct YogiWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SmritiYogi", provider: Provider()) { e in Yogi(e: e, size: 13).widgetURL(start(e)).containerBackground(.clear, for: .widget) }
      .configurationDisplayName("Yogi").description("His mood shows today's drills. Tap to begin.").supportedFamilies([.systemSmall]).contentMarginsDisabled()
  }
}
struct MurliWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SmritiMurli", provider: Provider()) { MurliView(e: $0) }
      .configurationDisplayName("Murli point").description("A new point every half hour. Tap for the next one.").supportedFamilies([.systemMedium, .systemLarge]).contentMarginsDisabled()
  }
}

@main struct SmritiWidgetBundle: WidgetBundle {
  var body: some Widget {
    MainWidget()
    YogiWidget()
    MurliWidget()
  }
}
