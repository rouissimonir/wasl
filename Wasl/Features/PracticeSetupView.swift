import SwiftUI

struct PracticeSetupView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var surah = 67
    @State private var startAyah = 1
    @State private var endAyah = 10
    @State private var mode: PracticeMode = .nextAyah
    @State private var voice = false
    @State private var searchLockedStart: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    searchField
                    if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        searchResults
                    }
                    passageCard
                    methodCard
                    voiceCard
                    if model.edition.edition.capabilities.referenceAudio {
                        Text("Listen then recite")
                            .waslCard()
                    }
                    Button("Begin") {
                        begin()
                    }
                    .buttonStyle(WaslPrimaryButtonStyle())
                    .disabled(mode == .nextAyah && endAyah <= startAyah)
                }
                .padding(24)
            }
            .waslBackground()
            .navigationTitle("Practice")
            .onChange(of: surah) { _, newValue in
                let count = model.edition.surahs.first { $0.number == newValue }?.ayahCount ?? 1
                if let locked = searchLockedStart {
                    startAyah = min(locked, count)
                    endAyah = min(locked + 9, count)
                    searchLockedStart = nil
                    return
                }
                startAyah = 1
                endAyah = min(10, count)
            }
            .onChange(of: query) { _, newValue in
                let matches = model.edition.ayahs.filter { SearchNormalizer.matchesAyah(query: newValue, ayah: $0) }
                guard matches.count == 1, let ayah = matches.first else { return }
                let count = model.edition.surahs.first { $0.number == ayah.surah }?.ayahCount ?? ayah.ayah
                if surah == ayah.surah {
                    startAyah = ayah.ayah
                    endAyah = min(ayah.ayah + 9, count)
                } else {
                    searchLockedStart = ayah.ayah
                    surah = ayah.surah
                }
            }
        }
    }

    private var searchField: some View {
        TextField("Search by surah, number, or ayah", text: $query)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.waslTeal.opacity(0.22), lineWidth: 1)
            )
            .accessibilityLabel("Search by surah, number, or ayah")
    }

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Search results")
                .font(.headline)
            if filtered.isEmpty {
                Text("No matching passages.")
                    .waslMutedForeground()
            } else {
                ForEach(filtered) { item in
                    Button {
                        surah = item.number
                    } label: {
                        HStack {
                            Text("\(item.number). \(item.nameTransliterated)")
                                .font(.body.weight(.semibold))
                            Spacer()
                            Text(item.nameArabic)
                                .font(.body)
                                .environment(\.layoutDirection, .rightToLeft)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.number). \(item.nameTransliterated)")
                }
            }
        }
        .waslCard()
    }

    private var passageCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Surah", selection: $surah) {
                ForEach(filtered) { item in
                    Text("\(item.number). \(item.nameTransliterated) · \(item.nameArabic)").tag(item.number)
                }
            }
            .pickerStyle(.menu)
            let count = model.edition.surahs.first { $0.number == surah }?.ayahCount ?? 1
            Stepper("Start ayah \(startAyah)", value: $startAyah, in: 1...count)
            Stepper("End ayah \(endAyah)", value: $endAyah, in: startAyah...count)
        }
        .waslCard()
    }

    private var methodCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Method")
                .font(.headline)
            Picker("Method", selection: $mode) {
                Text("Follow").tag(PracticeMode.follow)
                Text("From memory").tag(PracticeMode.fromMemory)
                Text("Next ayah").tag(PracticeMode.nextAyah)
            }
            .pickerStyle(.segmented)
        }
        .waslCard()
    }

    private var voiceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Follow my recitation", isOn: $voice)
                .disabled(!model.edition.edition.capabilities.voiceTracking)
            Text(model.edition.edition.capabilities.voiceTracking
                 ? String(localized: "Voice following stays on this device. The first use may download about 41.7 MB. Pronunciation is not graded.")
                 : String(localized: "Voice following is unavailable. Manual practice is still available."))
                .font(.footnote)
                .waslMutedForeground()
                .fixedSize(horizontal: false, vertical: true)
        }
        .waslCard()
    }

    private func begin() {
        let end = mode == .nextAyah ? max(endAyah, startAyah + 1) : endAyah
        model.progress.preferences().lastSurah = surah
        model.progress.preferences().lastStartAyah = startAyah
        model.progress.preferences().lastEndAyah = end
        model.session.start(
            range: PassageRange(surah: surah, startAyah: startAyah, endAyah: end),
            mode: mode,
            voice: voice
        )
    }

    private var filtered: [SurahRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return model.edition.surahs }
        let surahHits = model.edition.surahs.filter { SearchNormalizer.matches(query: query, surah: $0) }
        let ayahHits = Set(model.edition.ayahs.compactMap { ayah in
            SearchNormalizer.matchesAyah(query: query, ayah: ayah) ? ayah.surah : nil
        })
        var seen = Set(surahHits.map(\.number))
        var result = surahHits
        for surah in model.edition.surahs where ayahHits.contains(surah.number) && seen.insert(surah.number).inserted {
            result.append(surah)
        }
        return result
    }
}
