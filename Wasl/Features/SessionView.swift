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
                    if session.phase == .preparing {
                        VStack(alignment: .leading, spacing: 10) {
                            ProgressView(value: session.downloadProgress)
                            Text("Preparing on-device voice following")
                                .font(.subheadline)
                                .waslMutedForeground()
                        }
                        .waslCard()
                    }

                    if let source = session.source {
                        QuranTextView(
                            ayah: source,
                            fontSize: model.progress.preferences().fontSize,
                            revealedSDKWords: source.sdkWordCount,
                            hideAllSDKWords: false,
                            highlightSDKWord: session.highlightedWord,
                            ink: ink,
                            cover: cover
                        )
                        .frame(minHeight: 80)
                        .waslCard()
                    }

                    destinationBlock

                    if session.listening {
                        VStack(spacing: 10) {
                            Label("Listening", systemImage: "mic.fill")
                                .font(.headline)
                                .accessibilityLabel("Listening")
                            Button("Stop listening") { session.pause() }
                                .buttonStyle(WaslSecondaryButtonStyle())
                        }
                        .waslCard()
                    }

                    if !session.voiceFlags.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Check this word.")
                                .font(.headline)
                            Text("Review with your teacher.")
                                .font(.subheadline)
                                .waslMutedForeground()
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
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }

            actionBar
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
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
                Text(session.listening ? "Hafs · Listening" : "Hafs · Manual")
                    .font(.caption.weight(.semibold))
                    .waslMutedForeground()
            }
            Spacer()
            Button(session.phase == .interrupted ? "Resume" : "Pause") {
                if session.phase == .interrupted {
                    session.resumeAfterInterruption()
                } else {
                    session.pause()
                }
            }
            .font(.body.weight(.semibold))
            .frame(minHeight: 44)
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
                highlightSDKWord: nil,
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
                    highlightSDKWord: nil,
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
