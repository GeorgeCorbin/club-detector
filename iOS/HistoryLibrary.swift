import SwiftUI
import UniformTypeIdentifiers

struct HistoryDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.json] }
  var data: Data
  init(_ data: Data) { self.data = data }
  init(configuration: ReadConfiguration) throws {
    data = configuration.file.regularFileContents ?? Data()
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}

@MainActor final class HistoryLibrary: ObservableObject {
  @Published private(set) var history = GolfHistory.empty
  @Published private(set) var profiles = [ClubPerformance]()
  @Published private(set) var busy = false
  @Published var issue: String?
  @Published var preview: GolfHistory?
  private var loaded = false
  private(set) var validation: ModelCheck?
  private(set) var baseline = PersonalBaseline(rounds: [])
  // A development Mac may place a converted snapshot here before first launch.
  // Xcode demo tests use separate storage and never open the user's history.
  private var url: URL {
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-demoListening") {
        return URL.documentsDirectory.appending(path: "demo.yardage")
      }
    #endif
    return URL.documentsDirectory.appending(path: "Arccos.yardage")
  }
  private func apply(_ snapshot: GolfHistory) {
    baseline = PersonalBaseline(rounds: snapshot.rounds)
    validation = ModelCheck(rounds: snapshot.rounds)
    profiles = snapshot.profiles
    history = snapshot
    // A local count-only receipt lets a private install verify that Swift read the file.
    let counts = [
      snapshot.rounds.count, snapshot.rounds.filter { !$0.excluded }.count,
      snapshot.rounds.flatMap(\.holes).count, snapshot.rounds.flatMap(\.shots).count,
      snapshot.clubs.count,
    ]
    try? JSONEncoder().encode(counts).write(
      to: URL.cachesDirectory.appending(path: "yardage-load-counts.json"), options: .atomic)
  }
  func load(from source: URL? = nil) async {
    guard !busy, source != nil || !loaded else { return }
    #if targetEnvironment(simulator)
      if source == nil, let fixture = ProcessInfo.processInfo.environment["YARDAGE_FIXTURE"],
        let snapshot = try? GolfHistory.read(Data(fixture.utf8))
      {
        loaded = true
        apply(snapshot)
        return
      }
    #endif
    let input = source ?? url
    if source == nil && !FileManager.default.fileExists(atPath: input.path) {
      loaded = true
      return
    }
    busy = true
    defer { busy = false }
    do {
      let file = try await Task.detached(priority: .userInitiated) {
        let access = input.startAccessingSecurityScopedResource()
        defer { if access { input.stopAccessingSecurityScopedResource() } }
        let size = try input.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 64 * 1024 * 1024 else { throw GolfHistory.Invalid.incompatible }
        return try GolfHistory.read(Data(contentsOf: input, options: .mappedIfSafe))
      }.value
      if source != nil {
        preview = file
      } else {
        apply(file)
        loaded = true
      }
    } catch {
      issue =
        "Couldn’t read this history. Choose a converted Yardage snapshot. Your existing files are unchanged."
    }
  }
  func accept() {
    guard let preview else { return }
    do {
      try JSONEncoder().encode(preview).write(
        to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      loaded = true
      apply(preview)
    } catch { issue = "Unable to save this import. Check available storage." }
    self.preview = nil
  }
  func remove() {
    do {
      try FileManager.default.removeItem(at: url)
      apply(.empty)
      loaded = true
    } catch { issue = "Couldn’t remove the imported snapshot." }
  }
}
