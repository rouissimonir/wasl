import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Text("Hafs")
                            .font(.headline)
                        Spacer()
                        Text(passageLabel)
                            .font(.subheadline.weight(.semibold))
                            .waslMutedForeground()
                    }
                    .waslCard()

                    let due = model.dueCount()
                    VStack(alignment: .leading, spacing: 14) {
                        if due > 0 {
                            Text("\(due) transitions ready")
                                .font(.title.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text("Nothing is due. You can still practice a passage.")
                                .font(.title3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button("Start") { startDueOrLast() }
                            .buttonStyle(WaslPrimaryButtonStyle())
                        Button("Resume") { startLast() }
                            .buttonStyle(WaslSecondaryButtonStyle())
                        Button("Choose a passage") { model.selectedTab = .practice }
                            .buttonStyle(WaslSecondaryButtonStyle())
                    }
                    .waslCard()
                }
                .padding(24)
            }
            .waslBackground()
            .navigationTitle("Today")
        }
    }

    private var passageLabel: String {
        let prefs = model.progress.preferences()
        let name = model.edition.surahs.first { $0.number == prefs.lastSurah }?.nameTransliterated ?? ""
        return "\(name) \(prefs.lastStartAyah)–\(prefs.lastEndAyah)"
    }

    private func startDueOrLast() {
        let today = LocalDay.from(model.clock.now(), calendar: model.clock.calendar)
        let due = Scheduler.dueItems(model.progress.reviewItems(), today: today, limit: 5)
        if let first = due.first, let boundary = BoundaryID(key: first.boundaryKey) {
            model.session.start(
                range: PassageRange(surah: boundary.surah, startAyah: boundary.fromAyah, endAyah: boundary.toAyah),
                mode: .nextAyah,
                voice: false
            )
        } else {
            startLast()
        }
    }

    private func startLast() {
        let prefs = model.progress.preferences()
        model.session.start(
            range: PassageRange(surah: prefs.lastSurah, startAyah: prefs.lastStartAyah, endAyah: prefs.lastEndAyah),
            mode: .nextAyah,
            voice: false
        )
    }
}
