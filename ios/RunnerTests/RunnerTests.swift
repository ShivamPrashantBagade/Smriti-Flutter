import AVFoundation
import XCTest

@testable import Runner

final class RunnerTests: XCTestCase {
  private func note(_ kind: String, _ hours: Double, _ id: String) -> Reminders.Note {
    .init(id: id, at: hours * 3_600_000, kind: kind, title: "", body: "", drill: "", sound: "", rings: 1, actions: [])
  }

  func testNearestNotesAreChosenAndDrillsComeFirst() {
    let bells = (1...200).map { note("bell", Double($0) * 0.5, "b\($0)") }
    let drills = (0..<40).map { note("drill", Double($0) * 3 + 1.2, "d\($0)") }
    let off = [note("off", 300, "off")]
    let (set, left) = Reminders.choose(bells + drills + off, now: 0)
    XCTAssertEqual(set.count, 63)
    XCTAssertTrue(set.contains { $0.id == "off" })
    XCTAssertEqual(set.filter { $0.kind == "drill" && $0.at < 72 * 3_600_000 }.count, drills.filter { $0.at < 72 * 3_600_000 }.count)
    XCTAssertEqual(left?.kind, "bell")
    XCTAssertEqual(set.map(\.at), set.map(\.at).sorted())
  }

  func testBellFileHoldsWholeRingsWithinThirtySeconds() throws {
    let folder = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Sounds")
    for (sound, rings, gap, seconds) in [("bell1", 3, 1, 26.0), ("default", 2, 2, 26.3), ("bell9", 1, 1, 13.1)] {
      XCTAssertTrue(BellFile.make(sound, rings, gap))
      let f = try AVAudioFile(forReading: folder.appendingPathComponent(BellFile.name(sound, rings, gap)))
      XCTAssertEqual(Double(f.length) / f.fileFormat.sampleRate, seconds, accuracy: 0.3)
    }
  }

  func testEverySoundIsInTheApp() {
    for n in ["bell1", "bell2", "bell3", "bell4", "bell5", "bell6", "bell7", "bell8", "bell9", "default", "celebrate", "music_light_within", "music_limitless_peace", "music_heavenly_choir_piano", "music_infinite_love", "music_still_water_temple"] {
      XCTAssertNotNil(Bundle.main.url(forResource: n, withExtension: "m4a"), n)
    }
    for n in ["ns1", "ns2", "ns3"] { XCTAssertNotNil(Bundle.main.url(forResource: n, withExtension: "wav"), n) }
  }
}
