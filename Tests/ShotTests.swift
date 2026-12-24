import CoreLocation
import Foundation

@main struct ShotTests {
  static func main() throws {
    let rest: [Frame] = (0..<860).map { i in
      let offset: Int
      switch i % 86 {
      case 5..<11: offset = 300
      case 23..<31: offset = -400
      case 54..<60: offset = 190
      default: offset = 0
      }
      return Frame(peak: (17900 + offset, -70, 17), impact: -74)
    }
    let sig = Signature(rest.prefix(430).map { $0.peak }, floorDB: -82)!
    precondition(abs(sig.similarity(sig) - 1) < 1e-6)
    let silence = Frame(peak: (0, -120, 0), impact: -74)
    let carrier = Frame(peak: (18900, -60, 17), impact: -74)
    let bang = Frame(peak: (0, -90, 2), impact: -35)
    let quiet = Array(repeating: silence, count: 2000)
    func run(_ input: [Frame], _ bag: [String: Signature] = ["SW": sig]) -> [Detection] {
      var engine = ShotEngine(bag)
      return input.compactMap { engine.feed($0) }
    }
    let steady = Array(repeating: carrier, count: 700)
    precondition(run(rest + steady).isEmpty)
    precondition(run(rest + quiet + [bang] + steady).isEmpty)
    precondition(run(rest + [bang] + steady).map { $0.evidence } == [.tone])
    precondition(run(rest + [bang] + quiet).isEmpty)
    var bench = ShotEngine(["SW": sig], includeTaps: true)
    precondition((rest + [bang] + quiet).compactMap { bench.feed($0)?.evidence } == [.tap])
    for period in [30, 40, 50, 61] {
      let hops = (0..<1600).map { i in
        i % period < period - 10 ? carrier : Frame(peak: (19200, -61, 18), impact: -75)
      }
      let hit = rest + [bang] + hops
      precondition(run(hit).map { $0.evidence } == [.hops])
      precondition(run(rest + hops).map { $0.evidence } == [.tagOnly])
      precondition(run(hit + hit).map { $0.club } == ["SW", "SW"])
      precondition(run(hit, ["SW": sig, "LW": sig]).isEmpty)
      precondition(run(hit, [:]).isEmpty)
      precondition(run(rest + quiet + [bang] + hops).isEmpty)
    }
    let date = Date()
    let green = CLLocation(latitude: 33.76, longitude: -84.4)
    func fix(_ age: Double = 0, _ accuracy: Double = 5, _ lat: Double = 33.76) -> ShotFix? {
      ShotFix(
        CLLocation(
          coordinate: .init(latitude: lat, longitude: -84.4), altitude: 0,
          horizontalAccuracy: accuracy, verticalAccuracy: 5,
          timestamp: date.addingTimeInterval(-age)), at: date, near: green)
    }
    precondition(
      fix(16) == nil && fix(-3) == nil && fix(0, 26) == nil && fix(0, -1) == nil
        && fix(0, 5, 33.2) == nil)
    let session = UUID()
    func shot(
      _ position: ShotFix?, _ seconds: Double, _ hole: Int = 1, _ id: UUID = session
    ) -> LoggedShot {
      LoggedShot(
        holeNumber: hole, club: "SW", lat: position?.lat, lon: position?.lon,
        timestamp: date.addingTimeInterval(seconds), session: id, accuracy: position?.accuracy,
        fixTimestamp: position?.timestamp, evidence: .hops)
    }
    let first = shot(fix(), 0)
    let next = shot(fix(0, 6, 33.761), 60)
    let decoded = try JSONDecoder().decode(
      [LoggedShot].self, from: JSONEncoder().encode([first, next]))
    precondition((110...112).contains(decoded[0].distance(to: decoded[1])!))
    for other in [
      shot(nil, 20), shot(fix(), 10, 2), shot(fix(), 10, 1, UUID()),
      shot(fix(), -1),
    ] { precondition(first.distance(to: other) == nil) }
    print("Passed shot gating, cooldown, GPS, storage and distance checks")
  }
}
