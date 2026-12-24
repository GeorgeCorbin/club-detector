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
      print(t, result)
      precondition(result == answer)
    }
  }
}
