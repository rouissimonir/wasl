import Foundation

enum VoiceStage: String, Equatable, Sendable {
    case idle
    case downloadNeeded
    case downloading
    case downloadFailed
    case requestingPermission
    case listening
    case paused
    case interrupted
    case fallbackManual
}

enum VoiceFallback: String, Equatable, Sendable {
    case microphoneDenied
    case downloadFailed
    case unavailable
    case startFailed
}

enum VoiceEvent: Equatable, Sendable {
    case choseVoice
    case voiceUnavailable
    case startDownload
    case downloadProgress(Double)
    case downloadSucceeded
    case downloadFailed
    case retryDownload
    case requestPermission
    case permissionGranted
    case permissionDenied
    case pause
    case interrupt
    case resume
    case finish
    case continueManually
}

struct VoiceSessionFlow: Equatable, Sendable {
    var stage: VoiceStage = .idle
    var downloadProgress: Double = 0
    var fallback: VoiceFallback?

    var isActiveVoicePath: Bool {
        switch stage {
        case .downloadNeeded, .downloading, .downloadFailed, .requestingPermission, .listening, .paused, .interrupted:
            return true
        case .idle, .fallbackManual:
            return false
        }
    }

    var needsExplicitResume: Bool {
        stage == .paused || stage == .interrupted
    }

    mutating func apply(_ event: VoiceEvent) {
        switch event {
        case .choseVoice:
            stage = .downloadNeeded
            downloadProgress = 0
            fallback = nil
        case .voiceUnavailable:
            stage = .fallbackManual
            fallback = .unavailable
        case .startDownload:
            guard stage == .downloadNeeded || stage == .downloadFailed else { return }
            stage = .downloading
            downloadProgress = 0
            fallback = nil
        case .downloadProgress(let fraction):
            guard stage == .downloading else { return }
            downloadProgress = min(max(fraction, 0), 1)
        case .downloadSucceeded:
            guard stage == .downloading else { return }
            stage = .requestingPermission
            downloadProgress = 1
        case .downloadFailed:
            guard stage == .downloading else { return }
            stage = .downloadFailed
            fallback = .downloadFailed
        case .retryDownload:
            guard stage == .downloadFailed else { return }
            stage = .downloading
            downloadProgress = 0
            fallback = nil
        case .requestPermission:
            guard stage == .requestingPermission else { return }
        case .permissionGranted:
            guard stage == .requestingPermission else { return }
            stage = .listening
            fallback = nil
        case .permissionDenied:
            guard stage == .requestingPermission else { return }
            stage = .fallbackManual
            fallback = .microphoneDenied
        case .pause:
            guard stage == .listening else { return }
            stage = .paused
        case .interrupt:
            guard stage == .listening || stage == .paused else { return }
            stage = .interrupted
        case .resume:
            guard stage == .paused || stage == .interrupted else { return }
            stage = .listening
        case .finish:
            stage = .idle
            downloadProgress = 0
        case .continueManually:
            if stage == .downloadFailed {
                fallback = .downloadFailed
            }
            stage = .fallbackManual
        }
    }

    var title: String {
        switch stage {
        case .idle:
            return String(localized: "Voice following")
        case .downloadNeeded:
            return String(localized: "Download voice following")
        case .downloading:
            return String(localized: "Downloading the voice model")
        case .downloadFailed:
            return String(localized: "The voice model could not be downloaded")
        case .requestingPermission:
            return String(localized: "Microphone access")
        case .listening:
            return String(localized: "Listening")
        case .paused:
            return String(localized: "Listening is paused")
        case .interrupted:
            return String(localized: "Listening was interrupted")
        case .fallbackManual:
            return String(localized: "Continuing with manual practice")
        }
    }

    var detail: String {
        switch stage {
        case .idle:
            return String(localized: "Voice following stays off until you choose it.")
        case .downloadNeeded:
            return String(localized: "The first voice session downloads about 41.7 MB. The model stays on this device. Manual practice works without it.")
        case .downloading:
            return String(localized: "About 41.7 MB. Keep Wasl open until this finishes.")
        case .downloadFailed:
            return String(localized: "You can retry the download, or continue with manual practice.")
        case .requestingPermission:
            return String(localized: "Wasl uses the microphone to follow your recitation on this device. Audio is not stored.")
        case .listening:
            return String(localized: "Recite the passage. Wasl follows the words on this device. Pronunciation is not graded.")
        case .paused:
            return String(localized: "Listening is paused. Resume when you are ready to continue.")
        case .interrupted:
            return String(localized: "Listening stopped because audio was interrupted. Resume when you are ready.")
        case .fallbackManual:
            return fallbackDetail
        }
    }

    var nextStep: String {
        switch stage {
        case .idle:
            return String(localized: "Next: choose Follow my recitation, or practice without the microphone.")
        case .downloadNeeded:
            return String(localized: "Next: download the voice model, or practice without the microphone.")
        case .downloading:
            return String(localized: "Next: allow the microphone after the download finishes.")
        case .downloadFailed:
            return String(localized: "Next: retry the download, or continue with manual practice.")
        case .requestingPermission:
            return String(localized: "Next: allow the microphone, or continue without it.")
        case .listening:
            return String(localized: "Next: recite, or pause if you need to stop.")
        case .paused, .interrupted:
            return String(localized: "Next: resume listening when you are ready.")
        case .fallbackManual:
            return String(localized: "Next: continue this passage with hints, then finish when you are done.")
        }
    }

    var fallbackDetail: String {
        switch fallback {
        case .microphoneDenied:
            return String(localized: "Microphone access was declined. You can continue with manual practice.")
        case .downloadFailed:
            return String(localized: "The voice model could not be downloaded. Manual practice is still available.")
        case .unavailable:
            return String(localized: "Voice following is unavailable. Manual practice is still available.")
        case .startFailed:
            return String(localized: "Voice following could not start. Manual practice is still available.")
        case nil:
            return String(localized: "Manual practice is still available.")
        }
    }
}

enum VoiceMastery {
    /// Checker flags are review markers only. They never change an attempt outcome.
    static func outcomeAfterFlags(_ outcome: AttemptOutcome, flags: [VoiceFlag]) -> AttemptOutcome {
        _ = flags
        return outcome
    }
}
