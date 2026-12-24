import AVFoundation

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

@MainActor
final class Tracker {
  private var engine: AVAudioEngine?
  private var token = 0
  private var audioActive = false
  private var observers = [NSObjectProtocol]()
  private var timer: Timer?
  private var lastBuffer = Date()
  func stop() {
    token += 1
    timer?.invalidate()
    timer = nil
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers = []
    if let engine {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
    }
    engine = nil
    if audioActive {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      audioActive = false
    }
  }
  func start(stream: @escaping ([Frame], Date, Bool) -> Void, failed: @escaping (String) -> Void) {
    stop()
    let id = token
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
        stop()
        failed("A 48 kHz input is required. Disconnect headphones and retry.")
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
            stream(frames, end, gap)
          }
        }
      }
      try e.start()
      lastBuffer = Date()
      for name in [
        AVAudioSession.interruptionNotification, AVAudioSession.mediaServicesWereResetNotification,
        NSNotification.Name.AVAudioEngineConfigurationChange,
      ] {
        observers.append(
          NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
            [weak self] note in
            MainActor.assumeIsolated {
              guard let self, self.token == id else { return }
              if name == .AVAudioEngineConfigurationChange
                && (note.object as? AVAudioEngine) !== self.engine
              {
                return
              }
              self.stop()
              failed("Audio interrupted. Restart listening.")
            }
          })
      }
      timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
        MainActor.assumeIsolated {
          guard let self, self.token == id else {
            timer.invalidate()
            return
          }
          if self.lastBuffer.timeIntervalSinceNow < -4 {
            self.stop()
            failed("Microphone stalled. Restart listening.")
          }
        }
      }
    } catch {
      stop()
      failed(error.localizedDescription)
    }
  }
}
