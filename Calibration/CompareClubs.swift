import AVFoundation
import Accelerate
import Cocoa
import CoreBluetooth

let app = NSApplication.shared
let window = NSWindow(
  contentRect: NSMakeRect(0, 0, 560, 340), styleMask: [.titled, .closable, .miniaturizable],
  backing: .buffered, defer: false)
func label(_ y: Int, _ size: CGFloat, _ title: String) -> NSTextField {
  let f = NSTextField(labelWithString: title)
  f.frame = NSMakeRect(24, CGFloat(y), 520, 32)
  f.font = NSFont.systemFont(ofSize: size, weight: .medium)
  window.contentView!.addSubview(f)
  return f
}
let status = label(282, 24, "Compare Clubs")
let action = label(237, 17, "Cover both sensors. A = original, B = second. Click Start.")
let mic = label(182, 15, "Keep the unused sensor covered and away from the Mac.")
let radio = label(148, 15, "Use the same distance from the keyboard each time.")
let peak = label(114, 15, "Listening band     15–23 kHz")
let detail = label(76, 13, "Only spectral peaks and Bluetooth counts are logged locally.")
let path = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Logs/CompareClubs.tsv")
FileManager.default.createFile(atPath: path.path, contents: nil)
let file = try! FileHandle(forWritingTo: path)
func log(_ s: String) { file.write(Data((s + "\n").utf8)) }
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
class Scan: NSObject, CBCentralManagerDelegate, NSWindowDelegate {
  var central: CBCentralManager!
  var engine = AVAudioEngine()
  var start: Date?
  var seen = Set<UUID>(), matched = false, near = Set<UUID>()
  var last = 0.0, active = false
  func windowWillClose(_ notification: Notification) { app.terminate(nil) }
  func centralManagerDidUpdateState(_ c: CBCentralManager) {
    log("BLE state \(c.state.rawValue)")
    if c.state == .poweredOn && active {
      c.scanForPeripherals(
        withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
      radio.stringValue = "Bluetooth scanning…"
    } else {
      radio.stringValue = "Bluetooth unavailable (\(c.state.rawValue))"
    }
  }
  func centralManager(
    _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
    advertisementData ad: [String: Any], rssi RSSI: NSNumber
  ) {
    let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
    let id = peripheral.identifier
    seen.insert(id)
    if RSSI.intValue >= -45 && RSSI.intValue < 0 { near.insert(id) }
    if name.lowercased().contains("arccos") || name == "10725" { matched = true }
    radio.stringValue =
      "Bluetooth     \(seen.count) devices · \(near.count) strong · Arccos name \(matched ? "found":"unseen")"
  }
  func begin() {
    guard !active else { return }
    action.stringValue = "Allow access if prompted. Keep both covered."
    active = true
    seen = []
    near = []
    matched = false
    last = 0
    log("Scan \(Date())")
    if central == nil {
      central = CBCentralManager(delegate: self, queue: nil)
    } else {
      centralManagerDidUpdateState(central)
    }
    AVCaptureDevice.requestAccess(for: .audio) { ok in
      DispatchQueue.main.async {
        guard self.active else { return }
        self.start = Date()
        if !ok {
          mic.stringValue = "Microphone access denied"
          log("mic denied")
          return
        }
        let node = self.engine.inputNode
        let fmt = node.outputFormat(forBus: 0)
        let rate = fmt.sampleRate
        log("Rate \(rate)")
        guard rate >= 40000 && fmt.channelCount > 0 else {
          mic.stringValue = "Select the built-in microphone and retry"
          return
        }
        mic.stringValue = "Microphone     \(Int(rate)) Hz"
        var carry = [Float]()
        node.installTap(onBus: 0, bufferSize: 1024, format: fmt) { buf, _ in
          guard let p = buf.floatChannelData?[0] else { return }
          var values = [(Int, Int, Int)]()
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
            guard let start = self.start else { return }
            let t = -start.timeIntervalSinceNow
            for (j, v) in values.enumerated() {
              let (hz, db, snr) = v
              log(
                String(
                  format: "%.4f\t%d\t%d\t%d", t - Double(values.count - j) * 96 / rate, hz, db, snr)
              )
            }
            if t - self.last > 0.15, let v = values.max(by: { $0.1 < $1.1 }) {
              self.last = t
              peak.stringValue =
                "Peak     \(v.0) Hz     \(v.1) dBFS     \(v.2) dB above band average"
            }
          }
        }
        do { try self.engine.start() } catch {
          mic.stringValue = error.localizedDescription
          log("start failed")
        }
      }
    }
  }
  @objc func toggle() {
    if !active {
      begin()
      return
    }
    central.stopScan()
    engine.stop()
    engine.inputNode.removeTap(onBus: 0)
    engine = AVAudioEngine()
    log(radio.stringValue)
    log("Stopped")
    active = false
    start = nil
    status.stringValue = "Scan complete"
    action.stringValue = "Run again to compare another sensor."
    button.title = "Scan again"
  }
  func tick() {
    guard active else { return }
    button.title = "Stop"
    guard let start = start else { return }
    let t = Int(-start.timeIntervalSinceNow)
    if t >= 120 {
      toggle()
      return
    }
    let n = t % 30
    let id = ["A   Original", "B   Second", "A   Original", "B   Second"][t / 30]
    status.stringValue = "\(id)     •     Test \(t/30+1) of 4"
    if n < 16 {
      action.stringValue = "Cover BOTH face down. Get \(id.prefix(1)) ready.   \(16-n)s"
    } else if n < 24 {
      action.stringValue = "Uncover \(id.prefix(1)) only. Hold face up near keyboard.   \(24-n)s"
    } else {
      action.stringValue = "Tap \(id.prefix(1)) gently against your palm ONCE. Keep up.   \(30-n)s"
    }
  }
}
let scan = Scan()
let button = NSButton(title: "Stop", target: scan, action: #selector(Scan.toggle))
button.frame = NSMakeRect(18, 22, 130, 36)
window.contentView!.addSubview(button)
app.setActivationPolicy(.regular)
window.delegate = scan
window.title = "Compare Clubs"
window.center()
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in scan.tick() }
button.title = "Start"
app.run()
