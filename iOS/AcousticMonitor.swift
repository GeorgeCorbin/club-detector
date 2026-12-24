import AVFoundation
import CoreLocation
import Foundation
import SwiftUI
import UserNotifications

struct TestHit: Codable, Identifiable {
  let id: UUID
  let time: Date
  let club: String
  let evidence: Evidence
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

  private let capture = Tracker()
  private var detector = ShotEngine([:])
  private var listeningSince = Date()
  var onDetection: ((Detection, Date) -> Void)?
  @Published private(set) var readyClub: String?
  @Published var testHits: [TestHit] =
    (try? JSONDecoder().decode(
      [TestHit].self, from: UserDefaults.standard.data(forKey: "testHits") ?? Data())) ?? []
  {
    didSet { UserDefaults.standard.set(try? JSONEncoder().encode(testHits), forKey: "testHits") }
  }
  func resetDetection() {
    detector = ShotEngine(detector.bag)
    listeningSince = Date()
    readyClub = nil
  }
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
    statusNote = nil
    detector = ShotEngine(bag, includeTaps: targetMode == .clubTest)
    listeningSince = Date()
    mode = targetMode
    if targetMode == .roundListening {
      roundPaused = false
    }

    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-demoListening") {
        statusNote = nil
        if CommandLine.arguments.contains("-replayImpact"), let tag = bag["7 iron"] {
          // Simulate spectral observations only. Never open the microphone in demo mode.
          let frames: [Frame] = (0..<600).map { i in
            Frame(peak: (Int(tag.rest + tag.shape[i % 86] * 900), -54, 18), impact: -74)
          }
          let hops: [Frame] = (0..<250).map { i in
            Frame(peak: (i % 30 < 20 ? 18900 : 19200, -52, 18), impact: i == 0 ? -31 : -74)
          }
          processShots(frames + hops, end: Date())
        }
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
    stop()
  }

  func stop() {
    sessionToken += 1
    mode = .idle
    onSignatureCaptured = nil
    signalLevel = 0
    statusNote = nil
    stopEngineOnly()
  }

  private func stopEngineOnly() {
    capture.stop()
    readyClub = nil
    rollingPeaks.removeAll()
    burstStartDate = nil
    signalLevel = 0
  }

  private func beginAudioCapture(token: Int, bag: [String: Signature], location: CLLocation?) {
    capture.start(
      stream: { [weak self] frames, end, gap in
        guard let self, self.sessionToken == token, end >= self.listeningSince else { return }
        if gap {
          self.detector = ShotEngine(bag, includeTaps: self.mode == .clubTest)
          self.rollingPeaks = []
        }
        if self.mode == .clubTest || self.mode == .roundListening {
          self.processShots(frames, end: end)
        }
        if self.mode != .roundListening || self.logRawClips {
          self.processPeaks(frames.map { $0.peak }, token: token, bag: bag, location: location)
        }
      },
      failed: { [weak self] message in
        guard let self, self.sessionToken == token else { return }
        self.stop()
        self.statusNote = message
      })
  }

  func processShots(_ frames: [Frame], end: Date) {
    for (index, frame) in frames.enumerated() {
      guard let event = detector.feed(frame) else { continue }
      let delay = Double(detector.tick - event.tick + frames.count - index - 1) * 0.002 + 0.011
      let time = end.addingTimeInterval(-delay)
      if mode == .clubTest {
        let hit = TestHit(id: UUID(), time: time, club: event.club, evidence: event.evidence)
        testHits = [hit] + Array(testHits.prefix(59))
      } else if mode == .roundListening && !roundPaused {
        onDetection?(event, time)
      }
    }
    if readyClub != detector.armed { readyClub = detector.armed }
  }

  func processPeaks(_ peaks: [Peak], token: Int, bag: [String: Signature], location: CLLocation?) {
    guard token == sessionToken else { return }
    let activeFrames = peaks.filter { (17000...19000).contains($0.0) && $0.1 >= -82 && $0.2 >= 8 }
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
    if let signature = Signature(window, floorDB: -82) {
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
      if mode == .registration { onSignatureCaptured?(signature) }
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
      let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(
        of: ":", with: "-")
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
