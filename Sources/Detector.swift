import AVFoundation
import Accelerate
import Cocoa

let app = NSApplication.shared
let fft = vDSP_create_fftsetup(10, FFTRadix(kFFTRadix2))!
let hann = (0..<1024).map { Float(0.5 - 0.5 * cos(Double($0) * 2 * Double.pi / 1024)) }
func analyze(_ p: UnsafePointer<Float>, _ rate: Double) -> (Int, Int, Int) {
  var a = Array(repeating: Float(0), count: 1024)
  var b = a
  vDSP_vmul(p, 1, hann, 1, &a, 1, 1024)
  a.withUnsafeMutableBufferPointer { x in
    b.withUnsafeMutableBufferPointer { y in
      var z = DSPSplitComplex(realp: x.baseAddress!, imagp: y.baseAddress!)
      vDSP_fft_zip(fft, &z, 1, 10, FFTDirection(FFT_FORWARD))
    }
  }
  var best: Float = 0
  var sum: Float = 0
  var k = 0
  let lo = Int(ceil(15000 * 1024 / rate))
  let hi = min(512, Int(23000 * 1024 / rate))
  for i in lo..<hi {
    let power = a[i] * a[i] + b[i] * b[i]
    sum += power
    if power > best {
      best = power
      k = i
    }
  }
  return (
    Int(Double(k) * rate / 1024), Int(10 * log10(max(1e-16, best / 65536))),
    Int(10 * log10(max(1, best * Float(hi - lo) / max(sum, 1e-16))))
  )
}

let models: [[Double]] = [
  [
    17906.0, 17906.0, 17906.0, 17859.0, 17718.0, 17718.0, 17718.0, 17718.0, 17718.0, 17859.0,
    17906.0, 17906.0, 17906.0, 17953.0, 17953.0, 18000.0, 18000.0, 18000.0, 17953.0, 17953.0,
    17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17718.0, 17718.0, 17718.0, 17859.0, 17906.0,
    17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 18281.0, 18281.0, 18281.0, 17953.0, 17906.0,
    17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0,
    17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0,
    17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0,
    17531.0, 17531.0, 17531.0, 17531.0, 17906.0, 17906.0, 17906.0, 17906.0, 17906.0, 17859.0,
    17859.0, 17812.0, 17812.0, 17812.0, 17859.0, 17859.0,
  ],
  [
    17671.0, 17718.0, 17812.0, 17859.0, 17859.0, 17812.0, 17812.0, 17484.0, 17484.0, 17484.0,
    17484.0, 17484.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17484.0, 17484.0, 17484.0,
    17484.0, 17484.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17484.0, 17484.0, 17484.0,
    17484.0, 17484.0, 17812.0, 17859.0, 17859.0, 17859.0, 17812.0, 17765.0, 17671.0, 17671.0,
    17671.0, 17671.0, 17718.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 18234.0,
    18234.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0,
    17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0,
    17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0, 17859.0,
    17859.0, 17859.0, 17859.0, 17671.0, 17671.0, 17671.0,
  ],
]
typealias Peak = (Int, Int, Int)
func norm(_ x: [Double]) -> [Double] {
  let avg = x.reduce(0, +) / Double(x.count)
  let y = x.map { $0 - avg }
  let size = sqrt(y.reduce(0) { $0 + $1 * $1 })
  return y.map { $0 / max(size, 1) }
}
let references = models.map { norm($0) }
struct Match {
  var a = 0.0, b = 0.0
  var name: String {
    guard max(a, b) >= 0.64, abs(a - b) >= 0.12 else { return "Uncertain" }
    return a > b ? "A" : "B"
  }
}
func score(_ peaks: [Peak]) -> Match {
  guard peaks.count == 430 else { return Match() }
  var x = [Double]()
  var good = 0
  for (h, d, s) in peaks {
    if (17200...18450).contains(h) && d >= -65 && s >= 11 {
      x.append(Double(h))
      good += 1
    } else {
      x.append(17880)
    }
  }
  guard good >= 350 else { return Match() }
  let cycles = (0..<5).map { norm(Array(x[($0 * 86)..<($0 * 86 + 86)])) }
  let scores = references.map { ref -> Double in
    var best = 0.0
    for shift in 0..<86 {
      var sum = 0.0
      for c in cycles {
        for i in 0..<86 { sum += c[i] * ref[(i + shift) % 86] }
      }
      best = max(best, sum / 5)
    }
    return best
  }
  return Match(a: scores[0], b: scores[1])
}
struct Reader {
  var peaks = [Peak](), last = "", best = Match()
  mutating func add(_ p: [Peak]) -> Match? {
    peaks += p
    guard peaks.count >= 430 else { return nil }
    peaks = Array(peaks.suffix(430))
    let m = score(peaks)
    if max(m.a, m.b) > max(best.a, best.b) { best = m }
    defer { last = m.name }
    return m.name != "Uncertain" && m.name == last ? m : nil
  }
}
if CommandLine.arguments.contains("--self-test") {
  for (idx, model) in models.enumerated() {
    let samples: [Peak] = (0..<430).map { (Int(model[($0 + 13) % 86]), -30, 18) }
    precondition(score(samples).name == (idx == 0 ? "A" : "B"))
    precondition(score(samples.map { ($0.0, -90, 4) }).name == "Uncertain")
    var reader = Reader()
    precondition(reader.add(samples) == nil)
    precondition(reader.add(Array(samples.prefix(86))) != nil)
  }
  precondition(score(Array(repeating: (18750, -25, 18), count: 430)).name == "Uncertain")
  print("Detector checks passed")
  exit(0)
}
if CommandLine.arguments.count == 2 && CommandLine.arguments[1].hasSuffix(".csv") {
  let data = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
  let rows = data.split(separator: "\n").dropFirst().map {
    $0.split(separator: ",").map { Double($0)! }
  }
  for st in [11, 27, 35, 50, 66, 79.5, 90, 109] {
    var reader = Reader()
    let samples: [Peak] = rows.filter { $0[0] >= st && $0[0] < st + 2 }.map {
      (Int($0[1]), Int($0[2]), Int($0[3]))
    }
    var names = [String]()
    for i in stride(from: 0, to: samples.count - 49, by: 50) {
      if let m = reader.add(Array(samples[i..<i + 50])) { names.append(m.name) }
    }
    print(st, names, reader.best)
  }
  exit(0)
}
let window = NSWindow(
  contentRect: NSMakeRect(0, 0, 620, 432), styleMask: [.titled, .closable, .miniaturizable],
  backing: .buffered, defer: false)
window.backgroundColor = NSColor(srgbRed: 0.046, green: 0.13, blue: 0.15, alpha: 1)
let mint = NSColor(srgbRed: 0.49, green: 0.95, blue: 0.78, alpha: 1)
func label(_ y: Int, _ size: CGFloat, _ title: String, _ color: NSColor = .white) -> NSTextField {
  let f = NSTextField(labelWithString: title)
  f.frame = NSMakeRect(30, CGFloat(y), 560, size * 1.5 + 5)
  f.font = NSFont.systemFont(ofSize: size, weight: size >= 24 ? .bold : .medium)
  f.textColor = color
  f.lineBreakMode = .byTruncatingHead
  window.contentView!.addSubview(f)
  return f
}
let tag = label(375, 14, "CLUB DETECTOR     /     BLIND TEST     •     01", mint)
let result = label(274, 55, "Ready")
let hint = label(244, 17, "Cover both sensors face down for 15 seconds before each trial.")
let sub = label(213, 15, "Start a trial, then uncover just one sensor near the keyboard.", mint)
let meter = NSProgressIndicator(frame: NSMakeRect(30, 191, 560, 8))
meter.isIndeterminate = false
meter.maxValue = 15
window.contentView!.addSubview(meter)
let history = label(132, 19, "No guesses yet")
let notes = label(
  100, 13, "A = original      B = second      ? = uncertain      •      No audio saved", mint)
let button = NSButton(title: "Start trial 1", target: nil, action: nil)
button.frame = NSMakeRect(22, 28, 190, 48)
button.bezelStyle = .rounded
button.controlSize = .large
button.keyEquivalent = "\r"
window.contentView!.addSubview(button)
let state = label(38, 14, "Microphone off")
state.frame.origin.x = 230
state.frame.size.width = 355
let path = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Logs/ClubDetector.tsv")
func log(_ text: String) {
  do {
    if !FileManager.default.fileExists(atPath: path.path) { try Data().write(to: path) }
    let out = try FileHandle(forWritingTo: path)
    defer { try? out.close() }
    try out.seekToEnd()
    try out.write(contentsOf: Data("\(Date())\t\(text)\n".utf8))
  } catch { notes.stringValue = "Log unavailable. Copy the guesses above." }
}
class Detector: NSObject, NSWindowDelegate {
  var engine: AVAudioEngine?
  var trial = 0, token = 0
  var reader = Reader()
  var guesses = [String]()
  var start: Date?
  var lastEnd: Date?
  func windowWillClose(_ notification: Notification) { app.terminate(nil) }
  func stop() {
    token += 1
    engine?.stop()
    engine?.inputNode.removeTap(onBus: 0)
    engine = nil
    start = nil
    button.title = "Start trial \(trial+1)"
    button.isEnabled = true
    state.stringValue = "Microphone off"
  }
  func fail(_ reason: String) {
    stop()
    result.stringValue = "Check input"
    hint.stringValue = reason
    sub.stringValue = "Use the MacBook microphone at 48 kHz, then retry."
  }
  func finish(_ m: Match?) {
    stop()
    trial += 1
    lastEnd = Date()
    let v = m ?? reader.best
    let guess = m?.name ?? "?"
    guesses.append(guess)
    result.stringValue = m == nil ? "Uncertain" : "Sensor \(guess)"
    result.textColor = guess == "A" ? mint : (guess == "B" ? .systemOrange : .white)
    hint.stringValue = "Cover both face down for 15 seconds before the next trial."
    sub.stringValue = String(
      format: "Pattern scores     A  %.2f      B  %.2f     •     Trial %d saved", v.a, v.b, trial)
    history.stringValue = "Guesses     " + guesses.joined(separator: "   ")
    button.title = "Start trial \(trial+1)"
    log("\(trial)\t\(guess)\t\(v.a)\t\(v.b)")
    meter.doubleValue = 15
  }
  @objc func toggle() {
    if engine != nil {
      stop()
      result.stringValue = "Cancelled"
      hint.stringValue = "No guess recorded. Cover both before retrying."
      sub.stringValue = "Press Return when ready."
      return
    }
    button.isEnabled = false
    state.stringValue = "Waiting for microphone access"
    AVCaptureDevice.requestAccess(for: .audio) { ok in
      DispatchQueue.main.async {
        guard ok else {
          self.fail("Allow Club Detector in Privacy & Security → Microphone.")
          return
        }
        self.listen()
      }
    }
  }
  func listen() {
    let e = AVAudioEngine()
    let node = e.inputNode
    let fmt = node.outputFormat(forBus: 0)
    let rate = fmt.sampleRate
    guard rate == 48000 && fmt.channelCount > 0 else {
      fail("Input is currently \(Int(rate)) Hz.")
      return
    }
    engine = e
    reader = Reader()
    lastEnd = nil
    token += 1
    let id = token
    var carry = [Float]()
    node.installTap(onBus: 0, bufferSize: 1024, format: fmt) { buf, _ in
      guard let p = buf.floatChannelData?[0] else { return }
      var values = [Peak]()
      carry.append(contentsOf: UnsafeBufferPointer(start: p, count: Int(buf.frameLength)))
      var i = 0
      carry.withUnsafeBufferPointer { ptr in
        while i + 1024 <= ptr.count {
          values.append(analyze(ptr.baseAddress! + i, rate))
          i += 96
        }
      }
      carry.removeFirst(i)
      DispatchQueue.main.async {
        guard self.token == id else { return }
        if let m = self.reader.add(values) {
          self.finish(m)
          return
        }
        if let v = values.max(by: { $0.1 < $1.1 }) {
          sub.stringValue =
            v.1 > -65
            ? "Peak   \(v.0) Hz     •     Checking for a repeating pattern…"
            : "Waiting for a high-frequency signal…"
        }
      }
    }
    do { try e.start() } catch {
      fail(error.localizedDescription)
      return
    }
    start = Date()
    meter.doubleValue = 0
    tag.stringValue = String(format: "CLUB DETECTOR     /     BLIND TEST     •     %02d", trial + 1)
    button.isEnabled = true
    button.title = "Cancel trial"
    result.textColor = .white
    result.stringValue = "Listening…"
    hint.stringValue = "Uncover one sensor. Hold it face up near the keyboard."
    sub.stringValue = "Keep the other sensor covered."
    state.stringValue = "Microphone on"
  }
  func tick() {
    if let t = start {
      let seconds = -t.timeIntervalSinceNow
      meter.doubleValue = seconds
      state.stringValue = "Microphone on    •    \(max(0,15-Int(seconds)))s remaining"
      if seconds > 6 { hint.stringValue = "Try one gentle tap against your palm. Keep it face up." }
      if seconds >= 15 { finish(nil) }
    } else if let end = lastEnd, button.isEnabled {
      let remaining = 15 - Int(-end.timeIntervalSinceNow)
      state.stringValue =
        remaining > 0
        ? "Microphone off    •    Cover both for \(remaining)s"
        : "Microphone off    •    Ready for next trial"
    }
  }
}
let detector = Detector()
button.target = detector
button.action = #selector(Detector.toggle)
app.setActivationPolicy(.regular)
window.delegate = detector
window.title = "Club Detector"
window.center()
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in detector.tick() }
log("Session")
app.run()
