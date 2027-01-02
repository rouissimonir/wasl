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
            VStack(spacing: 0) {
                Picker("Filter", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)

                if filter == .notes {
                    notesList
                } else {
                    itemsList
                }

                VStack(spacing: 8) {
                    if !canPracticeDifficult {
                        Text(disabledPracticeMessage)
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                            .waslMutedForeground()
                            .frame(maxWidth: .infinity)
                    }
                    if canPracticeDifficult {
                        Button("Practice difficult items") {
                            practiceDifficult()
                        }
                        .buttonStyle(WaslPrimaryButtonStyle())
                    } else {
                        Button("Practice difficult items") {}
                            .buttonStyle(WaslUnavailableButtonStyle())
                            .disabled(true)
                            .accessibilityHint(disabledPracticeMessage)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .waslBackground()
            .navigationTitle("Review")
        }
    }

    private var notesList: some View {
        Group {
            if openNotes.isEmpty {
                emptyState("Word notes appear here after you save one from a practice check.")
            } else {
                List(openNotes) { note in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(noteLabel(note))
                            .font(.headline)
                        Text(note.category)
                            .font(.subheadline)
                            .waslMutedForeground()
                        Button("Mark reviewed") {
                            try? model.progress.resolveWordNote(note)
                        }
                        .buttonStyle(WaslSecondaryButtonStyle())
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    private var itemsList: some View {
        Group {
            if filtered.isEmpty {
                emptyState(emptyItemsMessage)
            } else {
                List(filtered, id: \.boundaryKey) { item in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(label(for: item.boundaryKey))
                            .font(.headline)
                        Text("Last prompt: \(item.lastHintLevel) · Next due: \(item.dueDay)")
                            .font(.subheadline)
                            .waslMutedForeground()
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Button("Retry") { retry(item) }
                                    .buttonStyle(WaslSecondaryButtonStyle())
                                Button("I was pausing") { markLatest(item, ignored: true) }
                                    .buttonStyle(WaslSecondaryButtonStyle())
                            }
                            HStack(spacing: 8) {
                                Button("Tracking was wrong") { markLatest(item, ignored: true) }
                                    .buttonStyle(WaslSecondaryButtonStyle())
                                Button("Remove from review") { try? model.progress.removeBoundary(item.boundaryKey) }
                                    .buttonStyle(WaslSecondaryButtonStyle())
                            }
                        }
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    private func emptyState(_ message: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Text(message)
                .font(.body)
                .multilineTextAlignment(.center)
                .waslMutedForeground()
                .padding(.horizontal, 32)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var canPracticeDifficult: Bool {
        filter != .notes && !filtered.isEmpty
    }

    private var disabledPracticeMessage: String {
        if filter == .notes {
            return String(localized: "Word notes are reviewed one at a time.")
        }
        switch filter {
        case .due:
            return String(localized: "Nothing is due, so there are no difficult items to practice.")
        case .saved:
            return String(localized: "Save a place first to practice it from here.")
        case .notes:
            return String(localized: "Word notes are reviewed one at a time.")
        case .all:
            return String(localized: "Practice a transition first to build this list.")
        }
    }

    private var emptyItemsMessage: String {
        switch filter {
        case .due:
            return String(localized: "Nothing is due. You can still practice a passage.")
        case .saved:
            return String(localized: "Saved places appear here.")
        case .notes:
            return String(localized: "Word notes appear here after you save one from a practice check.")
        case .all:
            return String(localized: "Review items appear here after you practice a transition.")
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
