import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var step = 0
    @State private var surah = 67
    @State private var startAyah = 1
    @State private var endAyah = 10
    @State private var voice = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        languagePicker
                        stepLabel
                        stepContent
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }

                footer
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
            }
            .waslBackground()
            .navigationTitle("Wasl")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var languagePicker: some View {
        HStack(spacing: 10) {
            Button("English") { setLanguage("en") }
                .buttonStyle(WaslChipButtonStyle(selected: selectedLanguage == "en"))
            Button("العربية") { setLanguage("ar") }
                .buttonStyle(WaslChipButtonStyle(selected: selectedLanguage == "ar"))
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }

    private var stepLabel: some View {
        Text("Step \(step + 1) of 3")
            .font(.subheadline.weight(.semibold))
            .waslMutedForeground()
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case 0:
            VStack(alignment: .leading, spacing: 16) {
                Text("Remember what comes next.")
                    .font(.largeTitle.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Practice the exact places where you lose your way, with as little help as you need.")
                    .font(.title3)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Quran text stays right to left in every language.")
                    .font(.body)
                    .waslMutedForeground()
                    .fixedSize(horizontal: false, vertical: true)
            }
        case 1:
            VStack(alignment: .leading, spacing: 16) {
                Text("Which riwayah do you read?")
                    .font(.title.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(model.editions.installedEditions(), id: \.id) { edition in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Hafs")
                            .font(.headline)
                        Text(edition.capabilities.voiceTracking
                             ? String(localized: "Manual practice is available. Voice following can be downloaded later and stays on this device.")
                             : String(localized: "Manual practice only."))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(edition.reviewStatus)
                            .font(.footnote)
                            .waslMutedForeground()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .waslCard()
                }
                Text("Qalun stays unavailable until a verified edition is reviewed.")
                    .font(.footnote)
                    .waslMutedForeground()
                    .fixedSize(horizontal: false, vertical: true)
            }
        default:
            VStack(alignment: .leading, spacing: 16) {
                Text("Choose a familiar passage")
                    .font(.title.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Surah", selection: $surah) {
                        ForEach(model.edition.surahs) { item in
                            Text("\(item.number). \(item.nameTransliterated)").tag(item.number)
                        }
                    }
                    .pickerStyle(.menu)
                    let count = model.edition.surahs.first { $0.number == surah }?.ayahCount ?? 1
                    Stepper("Start \(startAyah)", value: $startAyah, in: 1...count)
                    Stepper("End \(endAyah)", value: $endAyah, in: startAyah...count)
                }
                .waslCard()
                Text("Wasl processes recitation on this device. The first voice model download is about 41.7 MB. Pronunciation is not graded.")
                    .font(.footnote)
                    .waslMutedForeground()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        if step < 2 {
            Button("Continue") { step += 1 }
                .buttonStyle(WaslPrimaryButtonStyle())
        } else {
            VStack(spacing: 12) {
                Button("Practice without microphone") {
                    finish(voice: false)
                }
                .buttonStyle(WaslPrimaryButtonStyle())
                Button("Follow my recitation") {
                    finish(voice: true)
                }
                .buttonStyle(WaslSecondaryButtonStyle())
                .disabled(!model.edition.edition.capabilities.voiceTracking)
            }
        }
    }

    private var selectedLanguage: String {
        if let override = model.languageOverride {
            return override
        }
        return model.locale.language.languageCode?.identifier == "ar" ? "ar" : "en"
    }

    private func setLanguage(_ code: String) {
        model.languageOverride = code
        model.progress.preferences().language = code
    }

    private func finish(voice: Bool) {
        let prefs = model.progress.preferences()
        prefs.hasCompletedOnboarding = true
        prefs.lastSurah = surah
        prefs.lastStartAyah = startAyah
        prefs.lastEndAyah = max(endAyah, startAyah + 1)
        model.objectWillChange.send()
        model.session.start(
            range: PassageRange(surah: surah, startAyah: startAyah, endAyah: max(endAyah, startAyah + 1)),
            mode: .nextAyah,
            voice: voice
        )
    }
}
