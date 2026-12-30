import SwiftUI

struct ReviewView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filter: Filter = .due

    enum Filter: String, CaseIterable {
        case due = "Due"
        case saved = "Saved"
        case notes = "Notes"
        case all = "All"
    }

    var body: some View {
        NavigationStack {
            VStack {
                Picker("Filter", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                if filter == .notes {
                    List(openNotes) { note in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(noteLabel(note))
                                .font(.headline)
                            Text(note.category)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button("Mark reviewed") {
                                try? model.progress.resolveWordNote(note)
                            }
                            .font(.caption)
                        }
                        .padding(.vertical, 4)
                    }
                } else {
                    List(filtered, id: \.boundaryKey) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(label(for: item.boundaryKey))
                                .font(.headline)
                            Text("Last prompt: \(item.lastHintLevel) · Next due: \(item.dueDay)")
                                .font(.subheadline)
                            HStack {
                                Button("Retry") { retry(item) }
                                Button("I was pausing") { markLatest(item, ignored: true) }
                                Button("Tracking was wrong") { markLatest(item, ignored: true) }
                                Button("Remove from review") { try? model.progress.removeBoundary(item.boundaryKey) }
                            }
                            .font(.caption)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Button("Practice difficult items") {
                    practiceDifficult()
                }
                .padding()
                .disabled(filter == .notes || filtered.isEmpty)
            }
            .navigationTitle("Review")
        }
    }

    private var filtered: [ReviewItemState] {
        let today = LocalDay.from(model.clock.now(), calendar: model.clock.calendar)
        let items = model.progress.reviewItems()
        switch filter {
        case .due: return items.filter { $0.dueDay <= today.value }
        case .saved: return items.filter(\.pinned)
        case .notes: return []
        case .all: return items
        }
    }

    private var openNotes: [WordNoteRecord] {
        model.progress.wordNotes().filter { $0.status == "open" }
    }

    private func noteLabel(_ note: WordNoteRecord) -> String {
        let name = model.edition.surahs.first { $0.number == note.surah }?.nameTransliterated ?? "Surah"
        return "\(name) \(note.ayah) · word \(note.word)"
    }

    private func practiceDifficult() {
        guard let range = Scheduler.practiceRange(for: filtered) else { return }
        model.session.start(range: range, mode: .nextAyah, voice: false)
    }

    private func label(for key: String) -> String {
        guard let boundary = BoundaryID(key: key) else { return key }
        let name = model.edition.surahs.first { $0.number == boundary.surah }?.nameTransliterated ?? "Surah"
        return "\(name) \(boundary.fromAyah) → \(boundary.toAyah)"
    }

    private func retry(_ item: ReviewItemState) {
        guard let boundary = BoundaryID(key: item.boundaryKey) else { return }
        model.session.start(
            range: PassageRange(surah: boundary.surah, startAyah: boundary.fromAyah, endAyah: boundary.toAyah),
            mode: .nextAyah,
            voice: false
        )
    }

    private func markLatest(_ item: ReviewItemState, ignored: Bool) {
        if let latest = model.progress.attempts().last(where: { $0.boundaryKey == item.boundaryKey }) {
            try? model.progress.ignoreAttempt(id: latest.id)
        }
    }
}
