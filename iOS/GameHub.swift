import SwiftUI
import UniformTypeIdentifiers

func strokeText(_ n: Double?, digits: Int = 1, signed: Bool = false) -> String {
  guard let n, n.isFinite else { return "—" }
  return String(format: signed && n > 0 ? "%+.*f" : "%.*f", digits, n)
}
func roundDelta(_ n: Int) -> String { n == 0 ? "E" : (n > 0 ? "+\(n)" : "\(n)") }
func golfDistance(_ yards: Double?, meters: Bool) -> String {
  guard let yards else { return "—" }
  return strokeText(yards * (meters ? 0.9144 : 1), digits: 0) + (meters ? " m" : " yd")
}
struct GameCard<Content: View>: View {
  let title: String
  @ViewBuilder let content: () -> Content
  init(_ title: String, @ViewBuilder _ content: @escaping () -> Content) {
    self.title = title
    self.content = content
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(title).font(Theme.semiBold(19)).foregroundStyle(Theme.ink)
      content()
    }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
      .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
      .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line))
  }
}
struct GameLine: View {
  let label, value: String
  init(_ label: String, _ value: String) {
    self.label = label
    self.value = value
  }
  var body: some View {
    HStack {
      Text(label).font(Theme.regular(15)).foregroundStyle(Theme.muted)
      Spacer()
      Text(value).font(Theme.semiBold(16)).multilineTextAlignment(.trailing).monospacedDigit()
    }
  }
}
struct GameNumber: View {
  let label, value: String
  init(_ label: String, _ value: String) {
    self.label = label
    self.value = value
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(value).font(Theme.condensedScaled(31)).lineLimit(1).minimumScaleFactor(0.6)
      Text(label).font(Theme.regular(14)).lineLimit(2).minimumScaleFactor(0.8)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
struct GamePage<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 16) { content() }
        .font(Theme.regular(15)).foregroundStyle(Theme.ink)
        .padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: 630)
    }.background(Theme.paper).navigationBarTitleDisplayMode(.inline)
  }
}

struct GameHub: View {
  @ObservedObject var store: RoundStore
  @ObservedObject var library: HistoryLibrary
  @Environment(\.dismiss) private var dismiss
  @State private var tab = 0
  @State private var scope = 0
  @State private var limit = 10
  @State private var search = ""
  @State private var season = 0
  @State private var importFile = false
  @State private var exportFile = false
  @State private var restoring = false
  @State private var plan: RestorePlan?
  @State private var backup: HistoryDocument?
  @State private var remove = false
  @State private var error = ""
  private var saved: [SavedRound] { store.rounds.filter { $0.finishedAt != nil && $0.hasContent } }
  private var archive: [PlayRound] {
    let all = (scope == 2 ? [] : library.history.rounds) + (scope == 1 ? [] : saved.map(\.review))
    return all.sorted { $0.time > $1.time }
  }
  private var eligibleSource: [PlayRound] {
    (scope == 2 ? [] : library.history.rounds) + (scope == 1 ? [] : saved.compactMap(\.scored))
  }
  private var sourceText: String { ["Combined", "Arccos", "Yardage"][scope] }
  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        YardageSegmentedControl(
          label: "My game", options: [("Player", 0), ("Rounds", 1), ("Clubs", 2), ("Courses", 3)],
          selection: $tab
        )
        .padding(.horizontal, 18).padding(.vertical, 6)
        if library.busy {
          ProgressView().frame(maxHeight: .infinity)
        } else {
          GamePage {
            if tab != 2 {
              HStack {
                Menu {
                  Picker("Source", selection: $scope) {
                    Text("Combined").tag(0)
                    Text("Arccos").tag(1)
                    Text("Yardage").tag(2)
                  }
                } label: {
                  Label(sourceText, systemImage: "line.3.horizontal.decrease.circle").font(
                    Theme.semiBold(15)
                  ).foregroundStyle(Theme.green)
                }
                Spacer()
                if tab == 0 {
                  Picker("Window", selection: $limit) {
                    Text("Last 5").tag(5)
                    Text("Last 10").tag(10)
                    Text("Last 20").tag(20)
                    Text("All").tag(0)
                  }.tint(Theme.green).accessibilityIdentifier("performanceWindow")
                }
              }.frame(minHeight: 38)
            }
            switch tab {
            case 0:
              let report = PlayerReport(
                eligibleSource, limit: limit == 0 ? nil : limit, windows: library.history.windows)
              if report.holes.isEmpty {
                empty
              } else {
                PlayerPanel(report: report, meters: store.meters)
              }
              PracticeGoalCard(
                rounds: eligibleSource, recommendation: report.focus?.skill, source: sourceText)
              if let result = library.validation {
                NavigationLink {
                  ModelReport(check: result)
                } label: {
                  BacklogSurfaceCard(
                    title: "Personal model",
                    subtitle: "Tested on \(result.testCount) later Arccos rounds"
                  ) {
                    HStack {
                      GameNumber("Avg. error", strokeText(result.overall.mae, digits: 2))
                      GameNumber("Positions", "\(result.overall.predicted) / \(result.testShots)")
                      Image(systemName: "chevron.right")
                    }
                    Text("Strokes remaining · See error by lie").font(Theme.regular(14))
                      .foregroundStyle(Theme.muted)
                  }
                }.buttonStyle(.plain).accessibilityIdentifier("modelCheck")
              }
              dataPanel
            case 1:
              historyList
            case 2:
              ClubPanel(
                profiles: library.profiles, local: ClubGuide.local(store.rounds),
                meters: store.meters)
            default:
              let report = PlayerReport(eligibleSource)
              if report.courses.isEmpty {
                empty
              } else {
                Text("\(report.courses.count) courses · \(report.rounds.count) eligible rounds")
                  .font(Theme.semiBold(17))
                ForEach(report.courses) { item in
                  NavigationLink {
                    CoursePanel(item: item, store: store)
                  } label: {
                    GameCard(item.name) {
                      HStack {
                        GameNumber("Rounds", "\(item.rounds.count)")
                        GameNumber("Best 18", item.best18.map(String.init) ?? "—")
                        GameNumber("vs par / 18", strokeText(item.averageRelative, signed: true))
                        Image(systemName: "chevron.right")
                      }
                    }
                  }.buttonStyle(.plain)
                }
              }
            }
          }.id(tab).onChange(of: scope) { _, _ in
            season = 0
            search = ""
          }
        }
      }.background(Theme.paper).navigationTitle("My game").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
          ToolbarItem(placement: .topBarTrailing) {
            Menu {
              Button("Import Arccos snapshot") {
                restoring = false
                importFile = true
              }
              Button("Restore Yardage rounds") {
                restoring = true
                importFile = true
              }
              Button("Export Yardage rounds") { exportRounds() }
              if !library.history.rounds.isEmpty {
                Button("Remove Arccos history", role: .destructive) { remove = true }
              }
            } label: {
              Image(systemName: "ellipsis.circle")
            }.accessibilityLabel("Manage history")
          }
        }
        .fileImporter(
          isPresented: $importFile, allowedContentTypes: [.data], allowsMultipleSelection: false
        ) { result in
          do {
            if let url = try result.get().first {
              if restoring {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 64 * 1024 * 1024 else { throw RoundFileError.invalidRound }
                plan = try store.restorePlan(Data(contentsOf: url, options: .mappedIfSafe))
              } else {
                Task { await library.load(from: url) }
              }
            }
          } catch { self.error = error.localizedDescription }
        }
        .sheet(item: $plan) { preview in
          RestoreSheet(plan: preview, store: store) {
            scope = 2
            tab = 1
          }
        }
        .fileExporter(
          isPresented: $exportFile, document: backup, contentType: .json,
          defaultFilename: "Yardage-round-backup"
        ) { result in
          if case .failure(let issue) = result { error = issue.localizedDescription }
        }
        .alert(
          "Import snapshot?", isPresented: Binding(get: { library.preview != nil }, set: { _ in })
        ) {
          Button("Cancel", role: .cancel) { library.preview = nil }
          Button("Import") {
            library.accept()
            scope = 0
          }
        } message: {
          Text(
            "Replace imported history with \(library.preview?.rounds.count ?? 0) rounds? Your Yardage rounds stay separate."
          )
        }
        .alert("Remove imported history from this phone?", isPresented: $remove) {
          Button("Cancel", role: .cancel) {}
          Button("Remove", role: .destructive) {
            library.remove()
            scope = 0
          }
        }
        .alert(
          "History",
          isPresented: Binding(
            get: { library.issue != nil || !error.isEmpty },
            set: { _ in
              library.issue = nil
              error = ""
            })
        ) {
          Button("OK") {
            library.issue = nil
            error = ""
          }
        } message: {
          Text(library.issue ?? error)
        }
    }.environmentObject(library).tint(Theme.green).preferredColorScheme(.light)
  }
  func exportRounds() {
    do {
      backup = try HistoryDocument(store.backupData())
      exportFile = true
    } catch { self.error = error.localizedDescription }
  }
  private var dataPanel: some View {
    GameCard("History on this phone") {
      GameLine("Arccos", "\(library.history.rounds.count) rounds · \(library.profiles.count) clubs")
      GameLine("Yardage", "\(saved.count) finished rounds")
      Text(
        "Imported rounds stay separate from live scorecards. Player stats exclude flagged rounds and unscored holes."
      ).foregroundStyle(Theme.muted)
      if library.history.rounds.isEmpty {
        SecondaryButton(title: "Import Arccos snapshot") {
          restoring = false
          importFile = true
        }
      }
      if !store.rounds.isEmpty {
        SecondaryButton(title: "Export Yardage rounds") { exportRounds() }
      }
    }
  }
  private var empty: some View {
    ContentUnavailableView(
      "No scored rounds", systemImage: "flag.checkered",
      description: Text("Finish a round or import your converted Arccos history from the menu."))
  }
  @ViewBuilder private var historyList: some View {
    let entries = archive
    let years = Set(entries.map { Calendar.current.component(.year, from: $0.date) }).sorted(by: >)
    let matches = entries.filter {
      (search.isEmpty || $0.course.localizedCaseInsensitiveContains(search))
        && (season == 0 || Calendar.current.component(.year, from: $0.date) == season)
    }
    HStack {
      TextField("Find a course", text: $search).textFieldStyle(.roundedBorder)
        .autocorrectionDisabled()
      Picker("Season", selection: $season) {
        Text("All years").tag(0)
        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
      }.tint(Theme.green)
    }
    Text("\(matches.count) rounds · \(matches.filter(\.excluded).count) excluded").font(
      Theme.semiBold(16))
    ForEach(matches) { r in RoundLink(round: r, store: store) }
  }
}

struct RoundLink: View {
  let round: PlayRound
  @ObservedObject var store: RoundStore
  var body: some View {
    NavigationLink {
      RoundReview(round: round, store: store)
    } label: {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 5) {
          Text(round.course).font(Theme.semiBold(18)).multilineTextAlignment(.leading)
          Text(
            round.date.formatted(date: .abbreviated, time: .omitted)
              + " · \(round.holes.count) holes"
          ).foregroundStyle(Theme.muted)
          Text(
            (round.id.hasPrefix("local-") ? "Yardage" : "Arccos")
              + (round.excluded ? " · Excluded" : "")
          ).font(Theme.semiBold(13)).foregroundStyle(round.excluded ? Theme.flag : Theme.green)
        }
        Spacer()
        VStack {
          Text(round.score > 0 ? String(round.score) : "—").font(Theme.condensedScaled(32))
          Text(round.score > 0 ? roundDelta(round.relative) : "").foregroundStyle(Theme.muted)
        }
        Image(systemName: "chevron.right").font(.caption)
      }.padding(.vertical, 5).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityIdentifier("historyRound")
    Divider()
  }
}
struct CoursePanel: View {
  let item: CoursePerformance
  @ObservedObject var store: RoundStore
  var body: some View {
    GamePage {
      Text(item.name).font(Theme.condensedScaled(34))
      GameCard("Score by hole") {
        Text("Average strokes relative to par · eligible rounds").foregroundStyle(Theme.muted)
        ForEach(item.byHole, id: \.number) { row in
          HStack {
            Text("H\(row.number)").frame(width: 38, alignment: .leading)
            GeometryReader { geo in
              Capsule().fill(row.over > 1 ? Theme.flag : Theme.green).frame(
                width: geo.size.width * min(1, abs(row.over) / 4), height: 7)
            }.frame(height: 7)
            Text(strokeText(row.over, signed: true)).monospacedDigit()
            Text("×\(row.count)").font(Theme.regular(12)).foregroundStyle(Theme.muted)
          }
        }
      }
      ForEach(item.rounds) { round in RoundLink(round: round, store: store) }
    }.navigationTitle("Course history")
  }
}

private struct RestoreSheet: View {
  let plan: RestorePlan
  @ObservedObject var store: RoundStore
  let restored: () -> Void
  @Environment(\.dismiss) var dismiss
  @State private var replacing = Set<UUID>()
  @State private var error: String?
  @State private var confirm = false
  private var added: Int { plan.entries.filter { $0.status == .add }.count }
  var body: some View {
    NavigationStack {
      List {
        if plan.recovery {
          Text(
            "The saved archive is unreadable. Yardage will keep a private copy for recovery and start a new library using only this backup. Rounds missing from the backup will remain unavailable."
          ).foregroundStyle(Theme.flag)
        }
        Text(
          "Add \(added) new rounds and replace \(replacing.count). Different versions stay on this phone unless you select a replacement. Replaced cards are saved in revision history. Arccos history is unchanged."
        )
        ForEach(plan.entries) { item in
          VStack(alignment: .leading, spacing: 7) {
            Text(item.incoming.courseName).font(Theme.semiBold(18))
            Text(item.status.rawValue).foregroundStyle(
              item.status == .add ? Theme.green : Theme.muted)
            Text("Backup · " + detail(item.incoming))
            if item.status == .conflict, let old = item.existing {
              Text("On phone · " + detail(old))
              Toggle(
                "Replace with backup",
                isOn: Binding(
                  get: { replacing.contains(item.id) },
                  set: { value in
                    if value { replacing.insert(item.id) } else { replacing.remove(item.id) }
                  }))
            }
            if item.status == .blocked {
              Text("Skipped. Resolve the course conflict first.").foregroundStyle(Theme.flag)
            }
          }.font(Theme.regular(15))
        }
        if let error { Text(error).foregroundStyle(Theme.flag) }
      }.navigationTitle("Restore rounds").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        .safeAreaInset(edge: .bottom) {
          PrimaryButton(
            title: "Restore \(added + replacing.count) rounds",
            disabled: added + replacing.count == 0
          ) { confirm = true }
          .padding().background(Theme.paper)
        }
        .confirmationDialog(
          "Add \(added) and replace \(replacing.count) rounds?", isPresented: $confirm,
          titleVisibility: .visible
        ) {
          Button(plan.recovery ? "Start new library from backup" : "Restore") {
            do {
              try store.restore(plan, replacing: replacing)
              restored()
              dismiss()
            } catch { self.error = error.localizedDescription }
          }
        }
    }.tint(Theme.green)
  }
  func detail(_ r: SavedRound) -> String {
    let when = (r.modifiedAt ?? r.finishedAt ?? r.startedAt).formatted(
      date: .abbreviated, time: .shortened)
    return "\(when) · \(r.strokes) strokes · \(r.shots.count) shots · "
      + (r.finishedAt == nil ? "Open" : "Finished")
  }
}
