import SwiftUI

final class Tracker: ObservableObject {
  @Published private(set) var running = false
  @Published private(set) var status = "Stopped"
  @Published private(set) var shots = [Shot]()
  @Published private(set) var error: String?
  private var session = UUID()
  private let mic = ScanSession()
  private var engine = ShotEngine([:])
  private var hole: Hole?
  private var since = Date()
  private let file: URL
  init(course: String) {
    file = URL.applicationSupportDirectory.appending(path: "shots-" + course + ".json")
    if FileManager.default.fileExists(atPath: file.path) {
      do { shots = try JSONDecoder().decode([Shot].self, from: Data(contentsOf: file)) } catch {
        self.error = "Cannot read shot history. Tracking paused to protect the file."
      }
    }
  }
  func save(_ updated: [Shot]) {
    guard error == nil else { return }
    do {
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(updated).write(
        to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      shots = updated
    } catch {
      self.error = "Could not save changes. Check device storage and reopen the course."
      stop()
    }
  }
  func changeHole(_ value: Hole) {
    hole = value
    since = Date()
    engine = ShotEngine(engine.bag)
    if running { status = "Waiting for a club" }
  }
  func stop() {
    mic.stop()
    status = "Stopped"
  }
  func start(_ bag: [String: Signature], _ hole: Hole, _ gps: GPS) {
    guard !running, !bag.isEmpty, error == nil else { return }
    session = UUID()
    engine = ShotEngine(bag)
    changeHole(hole)
    running = true
    status = "Starting microphone…"
    mic.start(
      stream: { [weak self] frames, date, gap in
        guard let self, let current = self.hole, date >= self.since else { return }
        if gap { self.engine = ShotEngine(self.engine.bag) }
        for (index, frame) in frames.enumerated() {
          if let event = self.engine.feed(frame) {
            let delay =
              Double(self.engine.tick - event.tick + frames.count - index - 1) * 0.002 + 0.011
            let time = date.addingTimeInterval(-delay)
            let fix = ShotFix(gps.fix, at: time, near: current.green.location)
            let shot = Shot(
              id: UUID(), session: self.session, hole: current.number, time: time, club: event.club,
              evidence: event.evidence, fix: fix, accepted: event.evidence == .hops)
            self.save(self.shots + [shot])
          }
        }
        let next = self.engine.armed.map { "Ready • " + $0 } ?? "Waiting for a club"
        if self.running && self.status != next { self.status = next }
      },
      ended: { [weak self] message in
        self?.running = false
        self?.status = message
      })
  }
}

struct TrackingPanel: View {
  @ObservedObject var tracker: Tracker
  @ObservedObject var gps: GPS
  let hole: Hole
  let live: Bool
  let meters: Bool
  @AppStorage("registeredTags") var data = Data()
  @Environment(\.dismiss) var dismiss
  var bag: [String: Signature] {
    (try? JSONDecoder().decode([String: Signature].self, from: data)) ?? [:]
  }
  func distance(_ shot: Shot) -> String? {
    guard let i = tracker.shots.firstIndex(where: { $0.id == shot.id }),
      let next = tracker.shots.dropFirst(i + 1).first(where: { $0.accepted }),
      let d = shot.distance(to: next)
    else { return nil }
    return "\(Int((meters ? d : d/0.9144).rounded())) \(meters ? "m":"yd") to next shot"
  }
  var body: some View {
    NavigationStack {
      List {
        Section {
          Text(tracker.status).font(.headline)
          if let error = tracker.error { Text(error).foregroundStyle(.red) }
          if tracker.running {
            Button("Stop tracking", role: .destructive) { tracker.stop() }
          } else if bag.isEmpty {
            Text("Register a sensor in My bag first.")
          } else {
            Button("Start tracking") { tracker.start(bag, hole, gps) }
          }
          Text(
            live
              ? "GPS on • Only fresh fixes near this hole are saved."
              : "GPS off • Select Live GPS on the hole screen to include locations."
          )
          .font(.footnote)
        } header: {
          Text("Hole \(hole.number) • Sensor test")
        } footer: {
          Text(
            "Keep one tag exposed until Ready, then tap it. Listening continues when locked until you stop or leave the course. No audio saved. Tests leave scores unchanged."
          )
        }
        Section("Shot history • This course") {
          if tracker.shots.isEmpty { Text("No detections yet") }
          ForEach(tracker.shots.reversed()) { shot in
            VStack(alignment: .leading, spacing: 5) {
              Text("Hole \(shot.hole) • \(shot.club) • \(shot.accepted ? "Logged":"Review")").bold()
              Text(shot.time.formatted(date: .abbreviated, time: .standard)).font(.caption)
              Text(
                shot.evidence.rawValue + " • "
                  + (shot.fix.map { "GPS ±\(Int($0.accuracy.rounded())) m" } ?? "No GPS")
              ).font(.caption)
              if let length = distance(shot) { Text(length) }
              if !shot.accepted {
                Button("Confirm shot") {
                  var updated = tracker.shots
                  if let i = updated.firstIndex(where: { $0.id == shot.id }) {
                    updated[i].accepted = true
                    tracker.save(updated)
                  }
                }.buttonStyle(.bordered)
              }
            }.swipeActions {
              Button("Delete", role: .destructive) {
                tracker.save(tracker.shots.filter { $0.id != shot.id })
              }
            }
          }
        }
      }.navigationTitle("Shot tracking").navigationBarTitleDisplayMode(.inline).toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
      }
    }
  }
}
