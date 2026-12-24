import Foundation

@main struct Replay {
  static func main() throws {
    let rows = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(
      separator: "\n"
    ).dropFirst().map { $0.split(separator: ",").map { Double($0)! } }
    func capture(_ t: Double) -> Signature? {
      let data = rows.drop { $0[0] < t }.prefix(430)
      return Signature(data.map { (Int($0[1]), Int($0[2]), Int($0[3])) })
    }
    let bag = ["A": capture(27)!, "B": capture(50)!]
    for (t, answer) in [
      (79.5, "A"), (109.0, "B"), (11.0, "?"), (35.0, "?"), (66.0, "?"), (90.0, "?"),
    ] {
      let result = capture(t)?.identify(bag) ?? "?"
      #if CHECK_SHOT_ENGINE
        // The original Mac CSV contains only ultrasonic peaks. Use a constant
        // impact floor and check identity independently of strike detection.
        var engine = ShotEngine(bag)
        var labels = Set<String>()
        for row in rows.drop(while: { $0[0] < t }).prefix(850) {
          let peak = (Int(row[1]), Int(row[2]), Int(row[3]))
          let event = engine.feed(Frame(peak: peak, impact: -74))
          precondition(event == nil)
          if let label = engine.armed { labels.insert(label) }
        }
        precondition(labels == (answer == "?" ? [] : [answer]))
      #endif
      print(t, result)
      precondition(result == answer)
    }
  }
}
