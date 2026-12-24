import AVFoundation
import SwiftUI

private final class AudioProcessor {
  private var window = Window()
  private var expected: Int64?
  func process(_ samples: [Float], _ offset: Int64) -> ([Frame], Bool) {
    let gap = expected != nil && expected != offset
    if gap { window = Window() }
    expected = offset + Int64(samples.count)
    return (window.process(samples), gap)
  }
}

final class ScanSession: ObservableObject {
  @Published var message =
    "Cover the other tags. Hold one face down for 15 seconds, then start scanning and turn it up in bright light."
  @Published var listening = false
  @Published var result: Signature?
  private var engine: AVAudioEngine?
  private var token = 0
  private var audioActive = false
  var stream: (([Frame], Date, Bool) -> Void)?
  var ended: ((String) -> Void)?
  private var observers = [NSObjectProtocol]()
  private var timer: Timer?
  private var lastBuffer = Date()
  func stop() {
    timer?.invalidate()
    timer = nil
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers = []
    stream = nil
    let onEnd = ended
    ended = nil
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
    onEnd?(message)
  }
  func start(stream: (([Frame], Date, Bool) -> Void)? = nil, ended: ((String) -> Void)? = nil) {
    stop()
    self.stream = stream
    self.ended = ended
    result = nil
    listening = true
    message = "Allow microphone access, then expose one tag."
    let id = token
    AVAudioApplication.requestRecordPermission { [weak self] allowed in
      DispatchQueue.main.async {
        guard let self, self.token == id else { return }
        if !allowed {
          self.message = "Allow microphone access in Settings to listen."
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
      let worker = DispatchQueue(label: "yardage.analysis", qos: .userInitiated)
      let slots = DispatchSemaphore(value: 4)
      let processor = AudioProcessor()
      engine = e
      node.installTap(onBus: 0, bufferSize: 2048, format: fmt) { [weak self] buffer, time in
        guard let ptr = buffer.floatChannelData?[0], slots.wait(timeout: .now()) == .success else {
          return
        }
        let samples = Array(UnsafeBufferPointer(start: ptr, count: Int(buffer.frameLength)))
        let offset = time.sampleTime
        let end = Date()
        worker.async { [weak self] in
          let (frames, gap) = processor.process(samples, offset)
          DispatchQueue.main.async { [weak self] in
            defer { slots.signal() }
            guard let self, self.token == id else { return }
            self.lastBuffer = end
            if let stream = self.stream {
              stream(frames, end, gap)
            } else {
              if gap {
                self.samples = []
                self.previous = nil
              }
              self.receive(frames.map { $0.peak }, id)
            }
          }
        }
      }
      samples = []
      previous = nil
      try e.start()
      lastBuffer = Date()
      for name in [
        AVAudioSession.interruptionNotification, AVAudioSession.mediaServicesWereResetNotification,
        NSNotification.Name.AVAudioEngineConfigurationChange,
      ] {
        observers.append(
          NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
            [weak self] note in
            guard let self, self.token == id else { return }
            if name == .AVAudioEngineConfigurationChange
              && (note.object as? AVAudioEngine) !== self.engine
            {
              return
            }
            self.message = "Audio interrupted. Restart listening."
            self.stop()
          })
      }
      timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
        guard let self, self.token == id else {
          timer.invalidate()
          return
        }
        if self.lastBuffer.timeIntervalSinceNow < -4 {
          self.message = "Microphone stalled. Restart listening."
          self.stop()
        }
      }
      if stream != nil {
        message = "Listening"
        return
      }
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
    if let match = Signature(Array(samples.prefix(430)), floorDB: -82) {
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
