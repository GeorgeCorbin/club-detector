import CoreLocation
import Foundation

private struct TestCourse: Decodable {
  let id: String
  struct Point: Decodable {
    let lat, lon: Double
    var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
  }
  struct Hole: Decodable {
    let number: Int
    let tee, green: Point
  }
  let holes: [Hole]
}

@main struct StrategyTests {
  static func main() throws {
    // Equatorial, due east. Derive expected metres independently from Core Location.
    let start = CLLocation(latitude: 0, longitude: 0)
    let end = CLLocation(latitude: 0, longitude: 0.002)
    let length = start.distance(from: end)
    func point(_ t: Double, _ latitude: Double = 0) -> [Double] { [latitude * 0.002, t * 0.002] }
    func origin(_ t: Double) -> CLLocation { CLLocation(latitude: 0, longitude: 0.002 * t) }
    func box(_ a: Double, _ b: Double, _ left: Double = -0.2, _ right: Double = 0.2) -> [[Double]] {
      [point(a, left), point(b, left), point(b, right), point(a, right)]
    }
    func layer(_ k: String, _ points: [[Double]], _ holes: [[[Double]]]? = nil) -> Layer {
      Layer(kind: k, points: points, cutouts: holes)
    }
    func plan(
      _ layers: [Layer], from a: Double = 0, to b: Double = 1, clubs: [StrategyClub] = [],
      accuracy: Double = 0
    ) -> StrategyPlan {
      StrategyPlan(
        from: origin(a), to: origin(b), layout: Layout(lines: [:], layers: layers), clubs: clubs,
        accuracy: accuracy)!
    }
    func near(_ actual: Double?, _ expected: Double, _ tolerance: Double = 0.02) {
      guard let actual, abs(actual - expected) < tolerance else {
        fatalError("Expected \(expected), got \(String(describing:actual))")
      }
    }

    let water = layer("water", box(0.5, 0.8))
    let bank = layer("bunker", box(0.25, 0.35))
    let brook = layer("stream", [point(0.9, -0.2), point(0.9, 0.4), point(0.95, 0.5)])
    let missed = layer("water", box(0.4, 0.9, 0.01, 0.5))
    let planA = plan([
      water, bank, brook, missed, layer("fairway", box(0, 1)), layer("bunker", box(-0.2, -0.05)),
      layer("water", box(1.1, 1.3)),
    ])
    precondition(planA.crossings.map(\.kind) == [.bunker, .water, .stream])
    near(planA.crossings[0].entry, length * 0.25)
    near(planA.crossings[1].exit, length * 0.8)
    near(planA.crossings[2].entry, length * 0.9)
    precondition(planA.crossings[2].exit == nil)
    near(planA.layupLimit, length * 0.25 - 10)

    let backwards = plan([water, bank], from: 1, to: 0)
    precondition(backwards.crossings.map(\.kind) == [.water, .bunker])
    near(backwards.crossings[0].entry, length * 0.2)
    near(backwards.crossings[0].exit, length * 0.5)
    let inside = plan([water], from: 0.55)
    near(inside.crossings.first?.entry, 0)
    near(inside.crossings.first?.exit, length * 0.25)
    precondition(inside.layupLimit == nil && inside.suggestion == nil)
    let short = plan([water], to: 0.6)
    near(short.crossings.first?.exit, length * 0.8)
    precondition(short.crossings[0].exit! > short.distance)

    let island = layer("water", box(0.1, 0.8), [box(0.4, 0.55, -0.1, 0.1)])
    let intervals = plan([
      island, layer("water", box(0.7, 0.9)),
      layer("stream", [point(0.15, -0.3), point(0.15, 0.3)]),
    ]).crossings
    precondition(intervals.count == 2)
    near(intervals[0].exit, length * 0.4)
    near(intervals[1].entry, length * 0.55)
    near(intervals[1].exit, length * 0.9)
    let tangent = layer("bunker", [point(0.2, 0.1), point(0.3, 0), point(0.4, 0.1)])
    precondition(plan([tangent, missed]).crossings.isEmpty)
    let notch = layer(
      "bunker",
      [point(0.1, 0.1), point(0.2, -0.2), point(0.3, 0.1), point(0.4, -0.2), point(0.5, 0.1)])
    precondition(plan([notch]).crossings.count == 2)
    precondition(plan([layer("water", [[1, 1], [0], []])]).crossings.isEmpty)
    let empty = Layout(lines: [:], layers: [])
    precondition(StrategyPlan(from: start, to: start, layout: empty, clubs: []) == nil)
    precondition(StrategyPlan(from: start, to: end, layout: empty, clubs: [], accuracy: 30) == nil)

    let wedge = StrategyClub(
      name: "Wedge", medianMeters: 90, lowMeters: 80, highMeters: 98, count: 12)
    let iron = StrategyClub(
      name: "Iron", medianMeters: 100, lowMeters: 94, highMeters: 115, count: 40)
    let driver = StrategyClub(
      name: "Driver", medianMeters: 225, lowMeters: 200, highMeters: 250, count: 30)
    let bag = [iron, wedge, driver]
    let layup = plan([water], clubs: bag)
    precondition(layup.suggestion == .init(club: wedge, use: .layup))
    precondition(plan([water], clubs: bag, accuracy: 7).suggestion == nil)
    precondition(plan([water], to: 0.44, clubs: bag).suggestion?.club == wedge)
    precondition(plan([], clubs: bag).suggestion == .init(club: driver, use: .target))
    precondition(!plan([], clubs: bag).mapped)
    precondition(plan([], to: 0.04, clubs: bag).suggestion == nil)
    precondition(plan([], to: 2, clubs: bag).suggestion == .init(club: driver, use: .first))
    let excluded = [
      StrategyClub(name: "Putter", medianMeters: 100, lowMeters: 90, highMeters: 110, count: 90),
      StrategyClub(name: "New", medianMeters: 100, lowMeters: 85, highMeters: 110, count: 3),
      StrategyClub(name: "Bad", medianMeters: 90, lowMeters: 110, highMeters: 120, count: 14),
    ]
    precondition(plan([], to: 0.45, clubs: excluded).suggestion == nil)
    try atlanta()
    print("Strategy tests passed for synthetic lines and 54 Atlanta holes")
  }

  private static func atlanta() throws {
    let layouts = try JSONDecoder().decode(
      [String: Layout].self, from: Data(contentsOf: URL(fileURLWithPath: "iOS/Geometry.json")))
    let courses = try JSONDecoder().decode(
      [TestCourse].self, from: Data(contentsOf: URL(fileURLWithPath: "iOS/Atlanta.json")))
    var plans = [String: StrategyPlan]()
    for course in courses {
      for hole in course.holes {
        let plan = StrategyPlan(
          from: hole.tee.location, to: hole.green.location, layout: layouts[course.id]!, clubs: [])!
        precondition(plan.mapped)
        var previous = 0.0
        for hit in plan.crossings {
          precondition(hit.entry >= previous && hit.entry <= plan.distance)
          if let end = hit.exit {
            precondition(end > hit.entry)
          } else {
            precondition(hit.kind == .stream)
          }
          previous = hit.entry
        }
        plans[course.id + "/" + String(hole.number)] = plan
      }
    }
    precondition(plans.count == 54)
    // Geometry snapshot regressions. Coordinates are mapped, not surveyed.
    let tup = plans["w34772857/1"]!.crossings
    precondition(tup.count == 1 && tup[0].kind == .water)
    precondition(abs(tup[0].entry - 113) < 1 && abs(tup[0].exit! - 115) < 1)
    let chastain = plans["w34772909/14"]!.crossings
    precondition(chastain.count == 1 && chastain[0].kind == .bunker)
    precondition(abs(chastain[0].entry - 120) < 1 && abs(chastain[0].exit! - 142) < 1)
    let browns = plans["w34772849/1"]!.crossings
    precondition(browns.map(\.kind) == [.water, .water])
    precondition(abs(browns[0].entry - 173) < 1 && abs(browns[1].exit! - 290) < 1)
  }
}
