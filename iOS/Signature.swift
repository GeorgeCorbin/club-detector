import Foundation

typealias Peak = (Int, Int, Int)

struct Signature: Codable {
  let shape: [Double]
  let rest: Double
  static func normalized(_ data: [Double]) -> [Double] {
    let mean = data.reduce(0, +) / Double(data.count)
    let centered = data.map { $0 - mean }
    let size = sqrt(centered.reduce(0) { $0 + $1 * $1 })
    return centered.map { $0 / max(1e-9, size) }
  }
  init?(_ peaks: [Peak], floorDB: Int = -65) {
    guard peaks.count == 430 else { return nil }
    let values = peaks.map { (h, d, s) -> Double in
      (17100...18600).contains(h) && d >= floorDB && s >= 11 ? Double(h) : 0
    }
    let good = values.filter { $0 > 0 }.sorted()
    guard good.count >= 350 else { return nil }
    let hz = good[good.count / 2]
    let cycles = (0..<5).map { n in
      Self.normalized(values[(n * 86)..<(n * 86 + 86)].map { $0 == 0 ? hz : $0 })
    }
    var average = [Double](repeating: 0, count: 86)
    for cycle in cycles { for i in 0..<86 { average[i] += cycle[i] / 5 } }
    // A steady tone and random noise must not register as a repeating tag.
    let coherence = average.reduce(0) { $0 + $1 * $1 }
    guard coherence > 0.53, good[good.count - 10] - good[10] >= 240 else { return nil }
    var median = [Double]()
    for i in 0..<86 { median.append(cycles.map { $0[i] }.sorted()[2]) }
    rest = hz
    shape = Self.normalized(median)
  }
  func similarity(_ other: Signature) -> Double {
    guard abs(rest - other.rest) <= 110 else { return 0 }
    var best = 0.0
    for shift in 0..<86 {
      var sum = 0.0
      for i in 0..<86 { sum += shape[i] * other.shape[(i + shift) % 86] }
      best = max(best, sum)
    }
    let energy = shape.reduce(0) { $0 + $1 * $1 } * other.shape.reduce(0) { $0 + $1 * $1 }
    return min(1, best / max(1e-9, sqrt(energy)))
  }
  func identify(_ bag: [String: Signature]) -> String? {
    let sorted = bag.map { ($0.key, similarity($0.value)) }.sorted { $0.1 > $1.1 }
    guard let top = sorted.first, top.1 >= 0.75, top.1 - (sorted.dropFirst().first?.1 ?? 0) > 0.09
    else { return nil }
    return top.0
  }
}
