import AVFoundation
import Accelerate
import CoreLocation
import Foundation
import SwiftUI
import UserNotifications

private let monitorFFT = vDSP_create_fftsetup(10, FFTRadix(kFFTRadix2))!
private let monitorHann = (0..<1024).map {
  Float(0.5 - 0.5 * cos(Double($0) * 2 * Double.pi / 1024))
}

func analyzeUltrasonicFrame(_ pointer: UnsafePointer<Float>, sampleRate: Double) -> Peak {
  var real = Array(repeating: Float(0), count: 1024)
  var imag = real
  vDSP_vmul(pointer, 1, monitorHann, 1, &real, 1, 1024)
  real.withUnsafeMutableBufferPointer { x in
    imag.withUnsafeMutableBufferPointer { y in
      var split = DSPSplitComplex(realp: x.baseAddress!, imagp: y.baseAddress!)
      vDSP_fft_zip(monitorFFT, &split, 1, 10, FFTDirection(FFT_FORWARD))
    }
  }
  var best: Float = 0
  var sum: Float = 0
  var bestBin = 0
  let lo = Int(ceil(15000 * 1024 / sampleRate))
  let hi = min(512, Int(23000 * 1024 / sampleRate))
  for i in lo..<hi {
    let power = real[i] * real[i] + imag[i] * imag[i]
    sum += power
    if power > best {
      best = power
      bestBin = i
    }
  }
  let hz = Int(Double(bestBin) * sampleRate / 1024)
  let db = Int(10 * log10(max(1e-16, best / 65536)))
  let snr = Int(10 * log10(max(1, best * Float(max(1, hi - lo)) / max(sum, 1e-16))))
  return (hz, db, snr)
}

@MainActor
final class AcousticMonitor: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
  enum Mode: Equatable {
    case idle
    case roundListening
    case clubTest
    case registration
    case diagnostics
  }

  nonisolated static let notificationCategory = "YARDAGE_SHOT_HEARD"
  nonisolated static let saveActionID = "SAVE_SHOT"
  nonisolated static let discardActionID = "DISCARD_SHOT"

  @Published var mode: Mode = .idle
  @Published var roundPaused: Bool = false
  @Published var micPermission: AVAudioApplication.recordPermission = .undetermined
  @Published var statusNote: String? = nil

  // Visual signal meter (0...5) without frequencies on playing screens
  @Published var signalLevel: Int = 0

  // Club test result on Clubs and sensors screen
  @Published var lastTestClassification: AcousticClassification? = nil
  @Published var lastTestTimestamp: Date? = nil

  // Developer diagnostics telemetry (Screen 9 only)
  @Published var peakFrequencyHz: Int = 0
  @Published var cyclePeriodMs: Double = 0
  @Published var burstDurationSec: Double = 0
  @Published var topCandidates: [ClubCandidate] = []
  @Published var logRawClips: Bool = false {
    didSet { UserDefaults.standard.set(logRawClips, forKey: "logRawClips") }
  }
  @Published var savedClipCount: Int = 0

  var onSignatureCaptured: ((Signature) -> Void)?
  var onNotificationDecision: ((UUID, Bool) -> Void)?

  private var engine: AVAudioEngine?
  private var audioSessionActive = false
  private var sessionToken = 0
  private var rollingPeaks: [Peak] = []
  private var burstStartDate: Date? = nil

  override init() {
    super.init()
    logRawClips = UserDefaults.standard.bool(forKey: "logRawClips")
    refreshPermission()
    refreshSavedClipCount()
    configureNotifications()
  }

  func refreshPermission() {
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-demoSensorsOff") {
        micPermission = .denied
        return
      }
      if CommandLine.arguments.contains("-demoListening") {
        micPermission = .granted
        return
      }
    #endif
    micPermission = AVAudioApplication.shared.recordPermission
  }

  func badgeState(autoListeningEnabled: Bool) -> ListeningStatusBadge.State {
    if !autoListeningEnabled || micPermission == .denied {
      return .sensorsOff
    }
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-demoListening") && !roundPaused {
        return .listening
      }
    #endif
    if mode == .roundListening && !roundPaused {
      return .listening
    }
    if roundPaused || micPermission == .granted {
      return .paused
    }
    return .sensorsOff
  }

  func requestMicrophonePermission(completion: ((Bool) -> Void)? = nil) {
    AVAudioApplication.requestRecordPermission { [weak self] allowed in
      Task { @MainActor in
        self?.refreshPermission()
        completion?(allowed)
      }
    }
  }

  func start(mode targetMode: Mode, bag: [String: Signature], location: CLLocation?) {
    stopEngineOnly()
    refreshPermission()
    sessionToken += 1
    let currentToken = sessionToken
    mode = targetMode
    if targetMode == .roundListening {
      roundPaused = false
    }

    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-demoListening") {
        statusNote = nil
        return
      }
    #endif

    switch micPermission {
    case .denied:
      statusNote = "Microphone access is turned off in Settings."
      mode = .idle
      return
    case .undetermined:
      AVAudioApplication.requestRecordPermission { [weak self] allowed in
        Task { @MainActor in
          guard let self, self.sessionToken == currentToken else { return }
          self.refreshPermission()
          if allowed {
            self.beginAudioCapture(token: currentToken, bag: bag, location: location)
          } else {
            self.mode = .idle
            self.statusNote = "Microphone access is turned off in Settings."
          }
        }
      }
    case .granted:
      beginAudioCapture(token: currentToken, bag: bag, location: location)
    @unknown default:
      mode = .idle
    }
  }

  func pauseRoundListening() {
    roundPaused = true
    stopEngineOnly()
  }

  func stop() {
    sessionToken += 1
    mode = .idle
    signalLevel = 0
    statusNote = nil
    stopEngineOnly()
  }

  private func stopEngineOnly() {
    if let e = engine {
      e.stop()
      e.inputNode.removeTap(onBus: 0)
    }
    engine = nil
    if audioSessionActive {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      audioSessionActive = false
    }
    rollingPeaks.removeAll()
    burstStartDate = nil
    signalLevel = 0
  }

  private func beginAudioCapture(token: Int, bag: [String: Signature], location: CLLocation?) {
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.record, mode: .measurement, options: [])
      try session.setPreferredSampleRate(48000)
      try session.setActive(true)
      audioSessionActive = true
      if let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
        try session.setPreferredInput(builtIn)
      }

      let audioEngine = AVAudioEngine()
      let input = audioEngine.inputNode
      let format = input.outputFormat(forBus: 0)
      guard format.channelCount > 0, format.sampleRate >= 44100 else {
        statusNote = "Connect to the built-in iPhone microphone (48 kHz required)."
        stop()
        return
      }
      let sampleRate = format.sampleRate
      var carry = [Float]()
      engine = audioEngine
      rollingPeaks = []

      input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
        guard let channel = buffer.floatChannelData?[0] else { return }
        let frameCount = Int(buffer.frameLength)
        carry.append(contentsOf: UnsafeBufferPointer(start: channel, count: frameCount))
        var offset = 0
        var peaks = [Peak]()
        let strideCount = max(64, Int((0.002 * sampleRate).rounded()))
        carry.withUnsafeBufferPointer { buf in
          while offset + 1024 <= buf.count {
            peaks.append(analyzeUltrasonicFrame(buf.baseAddress! + offset, sampleRate: sampleRate))
            offset += strideCount
          }
        }
        carry.removeFirst(offset)
        if peaks.isEmpty { return }
        Task { @MainActor [weak self] in
          self?.processPeaks(peaks, token: token, bag: bag, location: location)
        }
      }

      try audioEngine.start()
      statusNote = nil
    } catch {
      statusNote = error.localizedDescription
      stop()
    }
  }

  func processPeaks(_ peaks: [Peak], token: Int, bag: [String: Signature], location: CLLocation?) {
    guard token == sessionToken else { return }
    let activeFrames = peaks.filter { (17000...19000).contains($0.0) && $0.1 >= -68 && $0.2 >= 8 }
    if let strongest = activeFrames.max(by: { $0.2 < $1.2 }) {
      peakFrequencyHz = strongest.0
      let clamped = min(5, max(1, (strongest.2 - 6) / 3))
      signalLevel = clamped
      if burstStartDate == nil {
        burstStartDate = Date()
      }
      if let start = burstStartDate {
        burstDurationSec = Date().timeIntervalSince(start)
      }
    } else {
      signalLevel = max(0, signalLevel - 1)
      if signalLevel == 0 {
        burstStartDate = nil
        burstDurationSec = 0
      }
    }

    rollingPeaks.append(contentsOf: peaks)
    if rollingPeaks.count > 860 {
      rollingPeaks.removeFirst(rollingPeaks.count - 860)
    }
    guard rollingPeaks.count >= 430 else { return }
    let window = Array(rollingPeaks.prefix(430))
    if let signature = Signature(window) {
      rollingPeaks.removeFirst(430)
      cyclePeriodMs = estimateCyclePeriodMs(from: window, medianHz: signature.rest)
      topCandidates = Array(signature.rankedCandidates(in: bag).prefix(3))
      if logRawClips {
        writeDiagnosticClip(peaks: window, location: location)
      }
      if mode == .clubTest {
        lastTestClassification = signature.classify(in: bag)
        lastTestTimestamp = Date()
      }
      onSignatureCaptured?(signature)
    } else {
      rollingPeaks.removeFirst(min(50, rollingPeaks.count))
    }
  }

  private func estimateCyclePeriodMs(from peaks: [Peak], medianHz: Double) -> Double {
    let track = peaks.map { (17100...18900).contains($0.0) ? Double($0.0) - medianHz : 0 }
    var bestLag = 86
    var bestCorr = -Double.infinity
    for lag in 78...94 {
      var sum = 0.0
      for i in 0..<(track.count - lag) {
        sum += track[i] * track[i + lag]
      }
      if sum > bestCorr {
        bestCorr = sum
        bestLag = lag
      }
    }
    return Double(bestLag) * 2.0
  }

  // MARK: - Raw diagnostic clip logging

  private var clipsDirectory: URL {
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    return docs.appendingPathComponent("SensorClips", isDirectory: true)
  }

  func refreshSavedClipCount() {
    let files = (try? FileManager.default.contentsOfDirectory(atPath: clipsDirectory.path)) ?? []
    savedClipCount = files.filter { $0.hasSuffix(".tsv") }.count
  }

  func clearSavedClips() {
    try? FileManager.default.removeItem(at: clipsDirectory)
    refreshSavedClipCount()
  }

  private func writeDiagnosticClip(peaks: [Peak], location: CLLocation?) {
    do {
      try FileManager.default.createDirectory(at: clipsDirectory, withIntermediateDirectories: true)
      let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
      let file = clipsDirectory.appendingPathComponent("clip-\(stamp).tsv")
      var lines = ["frame\thz\tdb\tsnr\tlat\tlon"]
      let lat = location.map { String(format: "%.6f", $0.coordinate.latitude) } ?? ""
      let lon = location.map { String(format: "%.6f", $0.coordinate.longitude) } ?? ""
      for (idx, p) in peaks.enumerated() {
        lines.append("\(idx)\t\(p.0)\t\(p.1)\t\(p.2)\t\(lat)\t\(lon)")
      }
      try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
      refreshSavedClipCount()
    } catch {}
  }

  // MARK: - Lock Screen / Pocket quick-action notifications

  private func configureNotifications() {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    let save = UNNotificationAction(
      identifier: Self.saveActionID,
      title: "Save shot",
      options: []
    )
    let discard = UNNotificationAction(
      identifier: Self.discardActionID,
      title: "Not a shot",
      options: [.destructive]
    )
    let category = UNNotificationCategory(
      identifier: Self.notificationCategory,
      actions: [save, discard],
      intentIdentifiers: [],
      options: []
    )
    center.setNotificationCategories([category])
  }

  func postPocketNotificationIfNeeded(for pending: PendingShot, isAppActive: Bool) {
    guard !isAppActive else { return }
    let summary = pending.bannerSummary
    let holeNumber = pending.holeNumber
    let idString = pending.id.uuidString
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) {
      granted, _ in
      guard granted else { return }
      let content = UNMutableNotificationContent()
      content.title = "Shot heard: \(summary)"
      content.body = "Hole \(holeNumber) · Confirm before saving to your round."
      content.categoryIdentifier = Self.notificationCategory
      content.userInfo = ["pendingShotID": idString]
      let req = UNNotificationRequest(
        identifier: idString,
        content: content,
        trigger: nil
      )
      UNUserNotificationCenter.current().add(req)
    }
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let idString = response.notification.request.content.userInfo["pendingShotID"] as? String
    let actionID = response.actionIdentifier
    Task { @MainActor in
      if let idString, let uuid = UUID(uuidString: idString) {
        if actionID == Self.saveActionID {
          self.onNotificationDecision?(uuid, true)
        } else if actionID == Self.discardActionID {
          self.onNotificationDecision?(uuid, false)
        }
      }
      completionHandler()
    }
  }
}
