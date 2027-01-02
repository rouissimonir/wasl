import SwiftUI
import UIKit

struct SessionView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let session = model.session
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    voiceStageCard
                    listeningCard
                    resumeCard
                    checkWordCard

                    if showsPassage {
                        if session.listening || session.highlightedWord != nil {
                            Text(session.passageProgressLabel)
                                .font(.subheadline.weight(.semibold))
                                .waslMutedForeground()
                                .accessibilityLabel(session.passageProgressLabel)
                        }

                        if let source = session.source {
                            QuranTextView(
                                ayah: source,
                                fontSize: model.progress.preferences().fontSize,
                                revealedSDKWords: source.sdkWordCount,
                                hideAllSDKWords: false,
                                highlightSDKWord: session.followedAyah == source.ayah ? session.highlightedWord : nil,
                                checkSDKWords: session.flags(for: source.ayah),
                                ink: ink,
                                cover: cover
                            )
                            .frame(minHeight: 80)
                            .waslCard()
                        }

                        destinationBlock
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }

            if showsManualActions {
                actionBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
            } else {
                Button("Finish") { session.finish() }
                    .buttonStyle(WaslSecondaryButtonStyle())
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
            }
        }
        .waslBackground()
        .confirmationDialog("Leave this attempt?", isPresented: Binding(
            get: { session.showCloseChoices },
            set: { session.showCloseChoices = $0 }
        )) {
            Button("Save and exit") { session.saveAndExit() }
            Button("Discard attempt", role: .destructive) { session.discardAttempt() }
            Button("Continue", role: .cancel) { session.continueFromClose() }
        }
        .onAppear {
            if model.progress.preferences().keepScreenAwake {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .accessibilityAction(named: "Reveal continuation") {
            session.reveal()
        }
    }

    private var showsPassage: Bool {
        let stage = model.session.voiceFlow.stage
        return stage == .idle || stage == .listening || stage == .paused || stage == .interrupted || stage == .fallbackManual || model.session.phase == .manualPractice || model.session.phase == .listening
    }

    private var showsManualActions: Bool {
        let session = model.session
        return session.phase == .manualPractice || session.phase == .listening || session.voiceFlow.stage == .fallbackManual
    }

    @ViewBuilder
    private var listeningCard: some View {
        let session = model.session
        if session.listening {
            VStack(alignment: .leading, spacing: 10) {
                Label("Listening", systemImage: "mic.fill")
                    .font(.headline)
                    .accessibilityLabel("Listening")
                Text(session.voiceFlow.detail)
                    .fixedSize(horizontal: false, vertical: true)
                Text(session.voiceFlow.nextStep)
                    .font(.subheadline)
                    .waslMutedForeground()
                    .fixedSize(horizontal: false, vertical: true)
                Button("Pause") { session.pause() }
                    .buttonStyle(WaslSecondaryButtonStyle())
            }
            .waslCard()
        }
    }

    @ViewBuilder
    private var resumeCard: some View {
        let session = model.session
        if session.voiceFlow.needsExplicitResume {
            VStack(alignment: .leading, spacing: 10) {
                Text(session.voiceFlow.title)
                    .font(.headline)
                Text(session.voiceFlow.detail)
                    .fixedSize(horizontal: false, vertical: true)
                Text(session.voiceFlow.nextStep)
                    .font(.subheadline)
                    .waslMutedForeground()
                    .fixedSize(horizontal: false, vertical: true)
                Button("Resume listening") { session.resumeAfterInterruption() }
                    .buttonStyle(WaslPrimaryButtonStyle())
                Button("Continue with manual practice") { session.continueManually() }
                    .buttonStyle(WaslSecondaryButtonStyle())
            }
            .waslCard()
        }
    }

    @ViewBuilder
    private var checkWordCard: some View {
        let session = model.session
        if !session.voiceFlags.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Check this word.")
                    .font(.headline)
                Text("Review with your teacher.")
                    .font(.subheadline)
                    .waslMutedForeground()
                Text("These notes stay on this device and do not change mastery by themselves.")
                    .font(.footnote)
                    .waslMutedForeground()
                ForEach(session.voiceFlags) { flag in
                    Text(flagLabel(flag))
                        .font(.subheadline.weight(.semibold))
                }
                Button("Save note") {
                    if let flag = session.voiceFlags.first {
                        session.saveWordNote(flag)
                    }
                }
                .buttonStyle(WaslSecondaryButtonStyle())
            }
            .waslCard()
        }
    }

    @ViewBuilder
    private var voiceStageCard: some View {
        let session = model.session
        switch session.voiceFlow.stage {
        case .downloadNeeded:
            stageCard(
                title: session.voiceFlow.title,
                detail: session.voiceFlow.detail,
                next: session.voiceFlow.nextStep
            ) {
                Text("If the model is already on this device, this step finishes quickly.")
                    .font(.footnote)
                    .waslMutedForeground()
                    .fixedSize(horizontal: false, vertical: true)
                Button("Download and continue") { session.startVoiceDownload() }
                    .buttonStyle(WaslPrimaryButtonStyle())
                Button("Practice without microphone") { session.continueManually() }
                    .buttonStyle(WaslSecondaryButtonStyle())
            }
        case .downloading:
            stageCard(
                title: session.voiceFlow.title,
                detail: session.voiceFlow.detail,
                next: session.voiceFlow.nextStep
            ) {
                ProgressView(value: session.downloadProgress)
                Text("\(Int(session.downloadProgress * 100))%")
                    .font(.subheadline.weight(.semibold))
                    .waslMutedForeground()
            }
        case .downloadFailed:
            stageCard(
                title: session.voiceFlow.title,
                detail: session.voiceFlow.detail,
                next: session.voiceFlow.nextStep
            ) {
                Button("Retry download") { session.retryVoiceDownload() }
                    .buttonStyle(WaslPrimaryButtonStyle())
                Button("Continue with manual practice") { session.continueManually() }
                    .buttonStyle(WaslSecondaryButtonStyle())
            }
        case .requestingPermission:
            stageCard(
                title: session.voiceFlow.title,
                detail: session.voiceFlow.detail,
                next: session.voiceFlow.nextStep
            ) {
                Button("Allow microphone") { session.requestMicrophoneAndListen() }
                    .buttonStyle(WaslPrimaryButtonStyle())
                Button("Practice without microphone") { session.continueManually() }
                    .buttonStyle(WaslSecondaryButtonStyle())
            }
        case .fallbackManual:
            stageCard(
                title: session.voiceFlow.title,
                detail: session.errorMessage ?? session.voiceFlow.fallbackDetail,
                next: session.voiceFlow.nextStep
            ) { EmptyView() }
        case .idle, .listening, .paused, .interrupted:
            EmptyView()
        }
    }

    private func stageCard<Actions: View>(
        title: String,
        detail: String,
        next: String,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .fixedSize(horizontal: false, vertical: true)
            Text(next)
                .font(.subheadline)
                .waslMutedForeground()
                .fixedSize(horizontal: false, vertical: true)
            actions()
        }
        .waslCard()
    }

    private var header: some View {
        let session = model.session
        return HStack(alignment: .center, spacing: 12) {
            Button("Close") { session.showCloseChoices = true }
                .font(.body.weight(.semibold))
                .frame(minHeight: 44)
            Spacer()
            VStack(spacing: 4) {
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(headerStatus)
                    .font(.caption.weight(.semibold))
                    .waslMutedForeground()
            }
            Spacer()
            if session.listening {
                Button("Pause") { session.pause() }
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 44)
            } else if session.voiceFlow.needsExplicitResume {
                Button("Resume") { session.resumeAfterInterruption() }
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 44)
            } else {
                Color.clear.frame(width: 64, height: 44)
            }
        }
    }

    private var headerStatus: String {
        let session = model.session
        switch session.voiceFlow.stage {
        case .listening:
            return String(localized: "Hafs · Listening")
        case .paused:
            return String(localized: "Hafs · Paused")
        case .interrupted:
            return String(localized: "Hafs · Interrupted")
        case .downloadNeeded, .downloading, .downloadFailed, .requestingPermission:
            return String(localized: "Hafs · Voice")
        case .fallbackManual, .idle:
            return session.listening ? String(localized: "Hafs · Listening") : String(localized: "Hafs · Manual")
        }
    }

    private var actionBar: some View {
        let session = model.session
        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                Button("Hint") { session.tapHint() }
                    .buttonStyle(WaslSecondaryButtonStyle())
                    .background(session.emphasizeHint ? Color.waslGold.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button("Save place") { session.savePlace() }
                    .buttonStyle(WaslSecondaryButtonStyle())
                Button("Reveal") { session.reveal() }
                    .buttonStyle(WaslSecondaryButtonStyle())
            }

            if session.mode == .nextAyah || session.needsSelfAssessment || session.phase == .manualPractice {
                HStack(spacing: 8) {
                    Button("I remembered") { session.remembered() }
                        .buttonStyle(WaslPrimaryButtonStyle())
                    Button("Practice again") { session.practiceAgain() }
                        .buttonStyle(WaslSecondaryButtonStyle())
                }
            }

            Button("Finish") { session.finish() }
                .buttonStyle(WaslSecondaryButtonStyle())
        }
    }

    @ViewBuilder
    private var destinationBlock: some View {
        let session = model.session
        if session.mode == .follow, let destination = session.destination {
            QuranTextView(
                ayah: destination,
                fontSize: model.progress.preferences().fontSize,
                revealedSDKWords: destination.sdkWordCount,
                hideAllSDKWords: false,
                highlightSDKWord: session.followedAyah == destination.ayah ? session.highlightedWord : nil,
                checkSDKWords: session.flags(for: destination.ayah),
                ink: ink,
                cover: cover
            )
            .waslCard()
        } else if let destination = session.destination {
            let page = destination.page.map { "Page \($0)" }
            let presentation = HintLadder.presentation(for: destination, requested: session.hint, pageLabel: page)
            VStack(alignment: .leading, spacing: 10) {
                if let cue = presentation.locationCue {
                    Text(cue)
                        .font(.headline)
                        .accessibilityLabel("Location cue \(cue)")
                }
                QuranTextView(
                    ayah: destination,
                    fontSize: model.progress.preferences().fontSize,
                    revealedSDKWords: presentation.revealedSDKWords,
                    hideAllSDKWords: presentation.revealedSDKWords == 0,
                    highlightSDKWord: session.followedAyah == destination.ayah ? session.highlightedWord : nil,
                    checkSDKWords: session.flags(for: destination.ayah),
                    ink: ink,
                    cover: cover
                )
                .frame(minHeight: 88)
                .accessibilityHint("Covered text stays hidden until you reveal it.")
            }
            .waslCard()
        }
    }

    private var title: String {
        let name = model.edition.surahs.first { $0.number == model.session.range.surah }?.nameTransliterated ?? ""
        return "\(name) \(model.session.range.startAyah)–\(model.session.range.endAyah)"
    }

    private func flagLabel(_ flag: VoiceFlag) -> String {
        let name = model.edition.surahs.first { $0.number == flag.surah }?.nameTransliterated ?? "Surah"
        return "\(name) \(flag.ayah) · word \(flag.word)"
    }

    private var ink: UIColor {
        scheme == .dark
            ? UIColor(red: 242 / 255, green: 239 / 255, blue: 229 / 255, alpha: 1)
            : UIColor(red: 22 / 255, green: 47 / 255, blue: 43 / 255, alpha: 1)
    }

    private var cover: UIColor {
        scheme == .dark
            ? UIColor(white: 1, alpha: 0.16)
            : UIColor(red: 22 / 255, green: 47 / 255, blue: 43 / 255, alpha: 0.14)
    }
}
