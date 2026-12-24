import AVFoundation
import Accelerate
import SwiftUI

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

final class ScanSession: ObservableObject {
  @Published var message =
    "Cover the other tags. Hold one face down for 15 seconds, then start scanning and turn it up in bright light."
  @Published var listening = false
  @Published var result: Signature?
  private var engine: AVAudioEngine?
  private var token = 0
  private var audioActive = false
  func stop() {
    token += 1
    if let e = engine {
      e.stop()
      e.inputNode.removeTap(onBus: 0)
    }
    engine = nil
    if audioActive {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      audioActive = false
    }
    listening = false
  }
  func start() {
    stop()
    result = nil
    listening = true
    message = "Allow microphone access, then expose one tag."
    let id = token
    AVAudioApplication.requestRecordPermission { [weak self] allowed in
      DispatchQueue.main.async {
        guard let self, self.token == id else { return }
        if !allowed {
          self.message = "Allow microphone access in Settings to scan."
          self.stop()
          return
        }
        self.begin(id)
      }
    }
  }
  private func begin(_ id: Int) {
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.record, mode: .measurement)
      try session.setPreferredSampleRate(48000)
      try session.setActive(true)
      audioActive = true
      if let mic = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
        try session.setPreferredInput(mic)
      }
      let e = AVAudioEngine()
      let node = e.inputNode
      let fmt = node.outputFormat(forBus: 0)
      guard fmt.channelCount > 0 && fmt.sampleRate == 48000 else {
        message = "A 48 kHz input is required. Disconnect headphones and retry."
        stop()
        return
      }
      var carry = [Float]()
      engine = e
      node.installTap(onBus: 0, bufferSize: 2048, format: fmt) { [weak self] buffer, _ in
        guard let ptr = buffer.floatChannelData?[0] else { return }
        carry.append(contentsOf: UnsafeBufferPointer(start: ptr, count: Int(buffer.frameLength)))
        var i = 0
        var peaks = [Peak]()
        carry.withUnsafeBufferPointer { a in
          while i + 1024 <= a.count {
            peaks.append(analyze(a.baseAddress! + i, 48000))
            i += 96
          }
        }
        carry.removeFirst(i)
        DispatchQueue.main.async { self?.receive(peaks, id) }
      }
      samples = []
      previous = nil
      try e.start()
      message = "Listening for 15 seconds. Hold the lit sensor near the bottom of the phone."
      DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
        guard let self, self.token == id else { return }
        self.message =
          "No consistent signal. Cover the tag, wait 15 seconds and retry in brighter light."
        self.stop()
      }
    } catch {
      message = error.localizedDescription
      stop()
    }
  }
  var samples = [Peak]()
  var previous: Signature?
  func receive(_ peaks: [Peak], _ id: Int) {
    guard id == token else { return }
    samples += peaks
    guard samples.count >= 430 else { return }
    if let match = Signature(Array(samples.prefix(430))) {
      samples.removeFirst(430)
      if let previous, match.similarity(previous) >= 0.70 {
        result = match
        message = "Two consistent readings captured."
        stop()
      } else {
        previous = match
        message = "Signal found. Keep holding still…"
      }
    } else {
      samples.removeFirst(min(50, samples.count))
    }
  }
}
struct ClubBag: View {
  @StateObject private var scanner = ScanSession()
  @Environment(\.dismiss) var dismiss
  @Environment(\.scenePhase) var phase
  @AppStorage("registeredTags") var store = Data()
  @State var name = "Driver"
  @State var identify = false
  @State var note = ""
  @State var pendingRemoval: String?
  let clubs =
    ["Driver", "3 wood", "5 wood", "7 wood", "2 hybrid", "3 hybrid", "4 hybrid", "5 hybrid"]
    + (2...9).map { "\($0) iron" } + ["PW", "GW", "SW", "LW", "Putter"]
  var bag: [String: Signature] {
    (try? JSONDecoder().decode([String: Signature].self, from: store)) ?? [:]
  }
  func save(_ records: [String: Signature]) {
    store = (try? JSONEncoder().encode(records)) ?? store
  }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Picker("Task", selection: $identify) {
            Text("Set up").tag(false)
            Text("Identify").tag(true)
          }.pickerStyle(.segmented)
          if !identify {
            Picker("Club", selection: $name) { ForEach(clubs, id: \.self) { Text($0) } }
          }
          Button(
            scanner.listening ? "Stop listening" : "Scan sensor",
            systemImage: scanner.listening ? "stop.fill" : "waveform"
          ) {
            note = ""
            if scanner.listening {
              scanner.stop()
              scanner.message = "Scan stopped."
            } else {
              scanner.start()
            }
          }
          Text(scanner.message).font(.subheadline)
          if let result = scanner.result {
            if identify {
              Text(result.identify(bag) ?? "No clear match in this bag").font(.title2.bold())
            } else if let conflict = bag.first(where: {
              $0.key != name && result.similarity($0.value) > 0.70
            }) {
              Text("Similar to \(conflict.key). Try isolating one sensor.").foregroundStyle(.orange)
            } else {
              Button(bag[name] == nil ? "Save as \(name)" : "Replace \(name) sensor") {
                var copy = bag
                copy[name] = result
                save(copy)
                scanner.result = nil
                note = "Saved \(name)."
                scanner.message = "Cover the next tag before scanning."
              }
            }
          }
          if !note.isEmpty { Text(note) }
        }
        Section("Saved on this iPhone") {
          if bag.isEmpty { Text("No sensors saved yet").foregroundStyle(.secondary) }
          ForEach(clubs.filter { bag[$0] != nil }, id: \.self) { club in
            HStack {
              Text(club)
              Spacer()
              Button("Remove", role: .destructive) { pendingRemoval = club }
            }
          }
        }
        Section {
          Text(
            "Acoustic scan • No Bluetooth pairing or audio recordings. Test each club in Identify before play. Scans do not add strokes."
          ).font(.footnote)
        }
      }.navigationTitle("My bag").toolbar { Button("Done") { dismiss() } }
        .confirmationDialog(
          "Remove sensor?",
          isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })
        ) {
          Button("Remove", role: .destructive) {
            if let key = pendingRemoval {
              var copy = bag
              copy[key] = nil
              save(copy)
            }
          }
        }
        .onChange(of: identify) { _, _ in
          scanner.result = nil
          note = ""
        }
        .onChange(of: phase) { _, v in
          if v == .background {
            scanner.stop()
            scanner.message = "Scan paused. Start again when ready."
          }
        }
        .onDisappear { scanner.stop() }
    }
  }
}
