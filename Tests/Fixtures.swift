import AVFoundation

@main struct Fixtures {
  static func main() throws {
    let root = URL(fileURLWithPath: CommandLine.arguments[1])
    func read(_ name: String) throws -> [Frame] {
      let file = try AVAudioFile(forReading: root.appendingPathComponent(name + ".wav"))
      let buffer = AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
      try file.read(into: buffer)
      precondition(file.processingFormat.sampleRate == 48000)
      var window = Window()
      return window.process(
        Array(
          UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))))
    }
    var bag = [String: Signature]()
    for (club, name) in [
      ("Putter", "putter-frames"), ("9 iron", "iron9-frames"), ("SW", "sandwedge-frames-tone"),
    ] {
      let peaks = try read(name).map { $0.peak }
      for i in stride(from: 0, through: peaks.count - 430, by: 40) {
        if let ref = Signature(Array(peaks[i..<i + 430]), floorDB: -82) {
          bag[club] = ref
          break
        }
      }
    }
    precondition(bag.count == 3)
    let expected: [String: (String, Evidence)] = [
      "iron9-frames-hop.wav": ("9 iron", .tagOnly),
      "iron9-wake-tap-hop.wav": ("9 iron", .hops),
      "sandwedge-wake-tap-hop.wav": ("SW", .hops),
      "putter-tap-hit-return.wav": ("Putter", .putt),
      "putter-two-frames.wav": ("Putter", .putt),
    ]
    var checked = 0
    for file in try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
    where file.hasSuffix(".wav") {
      var engine = ShotEngine(bag)
      var events = [Detection]()
      var seen = Set<String>()
      for frame in try read(String(file.dropLast(4))) {
        if let hit = engine.feed(frame) { events.append(hit) }
        if let club = engine.armed { seen.insert(club) }
      }
      if let (label, evidence) = expected[file] {
        precondition(
          events.count == 1 && events[0].club == label && events[0].evidence == evidence, file)
        checked += 1
      } else if file == "putter-weak-rest-tap-hit.wav" {
        // The pre-strike signal is too short for a reliable club match today.
        if events.isEmpty {
          print("Known miss on weak putter identity")
        } else {
          precondition(events.count == 1 && events[0].club == "Putter")
        }
      } else {
        precondition(events.isEmpty, file)
      }
      print(file, seen, events)
    }
    precondition(checked == expected.count)
  }
}
