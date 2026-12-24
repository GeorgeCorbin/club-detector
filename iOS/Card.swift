import SwiftUI

struct Scorecard: View {
  let course: Course
  @Binding var index: Int
  @Environment(\.dismiss) var dismiss
  @AppStorage private var saved: Data
  @State private var clear = false
  init(course: Course, index: Binding<Int>) {
    self.course = course
    _index = index
    _saved = AppStorage(wrappedValue: Data(), "scores." + course.id)
  }
  var scores: [Int] {
    (try? JSONDecoder().decode([Int].self, from: saved))
      ?? Array(repeating: 0, count: course.holes.count)
  }
  func set(_ i: Int, _ n: Int) {
    var s = scores
    s[i] = n
    saved = (try? JSONEncoder().encode(s)) ?? saved
  }
  var body: some View {
    let s = scores
    let played = s.indices.filter { s[$0] > 0 }
    let total = s.reduce(0, +)
    let diff = total - played.reduce(0) { $0 + course.holes[$1].par }
    NavigationStack {
      VStack(alignment: .leading) {
        Text(course.name).font(.headline)
        Text(
          "\(total) strokes   •   \(diff>0 ? "+":"")\(diff) to par   •   \(played.count)/\(s.count)"
        )
        .font(.subheadline)
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
      List {
        let h = course.holes[index]
        Section("Hole \(h.number) • Par \(h.par)") {
          HStack {
            Button {
              set(index, max(0, s[index] - 1))
            } label: {
              Image(systemName: "minus.circle.fill").font(.title).frame(width: 50, height: 50)
            }.disabled(s[index] == 0).accessibilityLabel("Subtract stroke")
            Spacer()
            Text(s[index] == 0 ? "—" : String(s[index])).font(.largeTitle.bold())
            Spacer()
            Button {
              set(index, s[index] + 1)
            } label: {
              Image(systemName: "plus.circle.fill").font(.title).frame(width: 50, height: 50)
            }.accessibilityLabel("Add stroke")
          }.buttonStyle(.borderless)
          Button("Set to par") { set(index, h.par) }
        }
        Section("Tap a hole to edit") {
          ForEach(s.indices, id: \.self) { i in
            Button {
              index = i
            } label: {
              HStack {
                Text("Hole \(course.holes[i].number)")
                Spacer()
                Text("Par \(course.holes[i].par)").foregroundStyle(.secondary)
                Text(s[i] == 0 ? "—" : String(s[i])).bold().frame(width: 46)
                if index == i { Image(systemName: "checkmark") }
              }
            }
          }
        }
        Section {
          Button("Clear scores for new round", role: .destructive) { clear = true }
        } footer: {
          Text("One scorecard per course, saved automatically on this phone.")
        }
      }.navigationTitle("Scorecard").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Done") { dismiss() } }
        .confirmationDialog(
          "Clear all scores for this course?", isPresented: $clear, titleVisibility: .visible
        ) { Button("Clear scores", role: .destructive) { saved = Data() } }
    }
  }
}
