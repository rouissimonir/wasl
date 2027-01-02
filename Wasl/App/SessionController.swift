import AVFoundation
import Foundation
import SwiftUI

@MainActor
final class SessionController: ObservableObject {
    @Published var phase: SessionPhase = .idle
    @Published var range = PassageRange(surah: 67, startAyah: 1, endAyah: 10)
    @Published var mode: PracticeMode = .nextAyah
    @Published var sourceAyah = 1
    @Published var hint: HintLevel = .covered
    @Published var listening = false
    @Published var showCloseChoices = false
    @Published var results: SessionResults?
    @Published var errorMessage: String?
    @Published var downloadProgress: Double = 0
    @Published var highlightedWord: Int?
    @Published var followedAyah: Int?
    @Published var voiceFlags: [VoiceFlag] = []
    @Published var needsSelfAssessment = false
    @Published var emphasizeHint = false
    @Published var voiceFlow = VoiceSessionFlow()
    @Published var usedVoice = false

    let edition: EditionBundle
    private let progress: ProgressRepository
    private let clock: Clock
    private let makeEngine: () -> any RecitationEngine
    private let requestMicrophone: () async -> Bool
    private var sessionRecord: PracticeSessionRecord?
    private var boundaryStates: [BoundaryAttemptState] = []
    private var currentIndex = 0
    private var engine: (any RecitationEngine)?
    private var eventTask: Task<Void, Never>?
    private var segmentID = UUID()
    private var hintTask: Task<Void, Never>?
    private var interruptionObserver: NSObjectProtocol?
    private var practiced = 0
    private var independent = 0
    private var assisted = 0

    init(
        edition: EditionBundle,
        progress: ProgressRepository,
        clock: Clock,
        makeEngine: @escaping () -> any RecitationEngine = { TilawaAdapter() },
        requestMicrophone: @escaping () async -> Bool = { await MicrophonePermission.request() }
    ) {
        self.edition = edition
        self.progress = progress
        self.clock = clock
        self.makeEngine = makeEngine
        self.requestMicrophone = requestMicrophone
    }

    var source: AyahRecord? { ayah(sourceAyah) }
    var destination: AyahRecord? { ayah(sourceAyah + 1) }

    var currentBoundary: BoundaryID? {
        guard sourceAyah + 1 <= range.endAyah else { return nil }
        return BoundaryID(
            editionID: edition.edition.id,
            editionVersion: edition.edition.version,
            surah: range.surah,
            fromAyah: sourceAyah,
            toAyah: sourceAyah + 1
        )
    }

    var passageProgressLabel: String {
        let name = edition.surahs.first { $0.number == range.surah }?.nameTransliterated ?? ""
        let ayah = followedAyah ?? sourceAyah
        if let word = highlightedWord {
            return String(localized: "Following \(name) \(range.surah):\(ayah) · word \(word)")
        }
        return String(localized: "Passage \(name) \(range.startAyah)–\(range.endAyah) · ayah \(ayah)")
    }

    func ayah(_ number: Int) -> AyahRecord? {
        edition.ayahs.first { $0.surah == range.surah && $0.ayah == number }
    }

    func flags(for ayah: Int) -> Set<Int> {
        Set(voiceFlags.filter { $0.ayah == ayah }.map(\.word))
    }

    func start(range: PassageRange, mode: PracticeMode, voice: Bool) {
        stopVoiceObservers()
        self.range = range
        self.mode = mode
        sourceAyah = range.startAyah
        hint = mode == .follow ? .fullAyah : .covered
        practiced = 0
        independent = 0
        assisted = 0
        results = nil
        errorMessage = nil
        downloadProgress = 0
        highlightedWord = nil
        followedAyah = nil
        voiceFlags = []
        needsSelfAssessment = false
        usedVoice = false
        voiceFlow = VoiceSessionFlow()
        boundaryStates = range.boundaries.map { pair in
            BoundaryAttemptState(
                boundary: BoundaryID(
                    editionID: edition.edition.id,
                    editionVersion: edition.edition.version,
                    surah: range.surah,
                    fromAyah: pair.0,
                    toAyah: pair.1
                )
            )
        }
        currentIndex = 0
        let record = PracticeSessionRecord(editionID: edition.edition.id, range: range, mode: mode, startedAt: clock.now())
        sessionRecord = record
        try? progress.recordSession(record)
        if voice && edition.edition.capabilities.voiceTracking && edition.edition.riwayah == "hafs" {
            usedVoice = true
            voiceFlow.apply(.choseVoice)
            phase = .preparing
            observeInterruptions()
        } else if voice {
            voiceFlow.apply(.voiceUnavailable)
            errorMessage = voiceFlow.fallbackDetail
            phase = .manualPractice
            scheduleHintEmphasis()
        } else {
            phase = .manualPractice
            scheduleHintEmphasis()
        }
    }

    func startVoiceDownload() {
        voiceFlow.apply(.startDownload)
        downloadProgress = voiceFlow.downloadProgress
        phase = .preparing
        Task { await downloadModel() }
    }

    func retryVoiceDownload() {
        voiceFlow.apply(.retryDownload)
        downloadProgress = 0
        errorMessage = nil
        phase = .preparing
        Task { await downloadModel() }
    }

    func requestMicrophoneAndListen() {
        voiceFlow.apply(.requestPermission)
        Task { await beginListening(resuming: false) }
    }

    func continueManually() {
        let skippedSetup = voiceFlow.stage == .downloadNeeded
            || voiceFlow.stage == .downloading
            || voiceFlow.stage == .requestingPermission
            || voiceFlow.needsExplicitResume
        voiceFlow.apply(.continueManually)
        errorMessage = skippedSetup
            ? String(localized: "You chose to practice without the microphone.")
            : voiceFlow.fallbackDetail
        listening = false
        phase = .manualPractice
        Task { await engine?.stopAndDrain() }
        scheduleHintEmphasis()
    }

    func tapHint() {
        guard let destination else { return }
        let page = destination.page.map { String(localized: "Page \($0)") }
        hint = HintLadder.nextLevel(after: hint, ayah: destination, pageLabel: page)
        if currentIndex < boundaryStates.count {
            TransitionReducer.applyHint(&boundaryStates[currentIndex], level: hint)
        }
        emphasizeHint = false
        scheduleHintEmphasis()
    }

    func reveal() {
        hint = .fullAyah
        if currentIndex < boundaryStates.count {
            TransitionReducer.applyHint(&boundaryStates[currentIndex], level: .fullAyah)
        }
    }

    func savePlace() {
        guard let boundary = currentBoundary else { return }
        if currentIndex < boundaryStates.count {
            boundaryStates[currentIndex].saved = true
            TransitionReducer.applyHint(&boundaryStates[currentIndex], level: max(hint, .locationCue))
        }
        try? progress.pinBoundary(boundary.key)
        record(outcome: .assisted, hint: hint, source: .manual, boundary: boundary)
    }

    func saveWordNote(_ flag: VoiceFlag) {
        let word = WordID(editionID: edition.edition.id, surah: flag.surah, ayah: flag.ayah, word: flag.word)
        try? progress.addWordNote(word: word, category: flag.errorClass)
    }

    func saveAllWordNotes() {
        for flag in voiceFlags {
            saveWordNote(flag)
        }
    }

    func practiceFlaggedWords() {
        let flags = results?.wordsToCheck ?? voiceFlags
        guard let first = flags.first else { return }
        let ayahs = flags.map(\.ayah)
        let startAyah = ayahs.min() ?? first.ayah
        let endAyah = max((ayahs.max() ?? first.ayah), startAyah + 1)
        let surahNumber = first.surah
        phase = .idle
        results = nil
        start(
            range: PassageRange(surah: surahNumber, startAyah: startAyah, endAyah: endAyah),
            mode: .nextAyah,
            voice: false
        )
    }

    func remembered() {
        finishBoundary(outcome: hint > .covered ? .assisted : .independent)
    }

    func practiceAgain() {
        finishBoundary(outcome: .practiceAgain)
    }

    func pause() {
        guard listening || phase == .listening else { return }
        voiceFlow.apply(.pause)
        listening = false
        phase = .interrupted
        Task { await engine?.stopAndDrain() }
    }

    func handleAudioInterruption() {
        guard usedVoice, voiceFlow.stage == .listening || voiceFlow.stage == .paused else { return }
        voiceFlow.apply(.interrupt)
        listening = false
        phase = .interrupted
        Task { await engine?.stopAndDrain() }
    }

    func resumeAfterInterruption() {
        guard voiceFlow.needsExplicitResume || phase == .interrupted else { return }
        phase = .preparing
        Task { await beginListening(resuming: true) }
    }

    func continueFromClose() {
        showCloseChoices = false
    }

    func saveAndExit() {
        showCloseChoices = false
        finalize(status: .finished)
    }

    func discardAttempt() {
        showCloseChoices = false
        stopVoiceObservers()
        if let sessionRecord {
            try? progress.finishSession(sessionRecord, status: .discarded)
        }
        phase = .idle
        results = nil
        voiceFlow.apply(.finish)
    }

    func finish() {
        finalize(status: .finished)
    }

    /// Test and preview entry. Production UI never calls this.
    func applySimulatedObservation(_ observation: EngineObservation) {
        handle(observation)
    }

    private func finishBoundary(outcome: AttemptOutcome) {
        guard let boundary = currentBoundary else {
            finalize(status: .finished)
            return
        }
        let scored = VoiceMastery.outcomeAfterFlags(outcome, flags: voiceFlags)
        record(outcome: scored, hint: hint, source: listening ? .voice : .manual, boundary: boundary)
        advance()
    }

    private func record(outcome: AttemptOutcome, hint: HintLevel, source: EvidenceSource, boundary: BoundaryID) {
        let day = LocalDay.from(clock.now(), calendar: clock.calendar)
        let attempt = AttemptRecord(
            id: UUID(),
            sessionID: sessionRecord?.id ?? UUID(),
            boundaryKey: boundary.key,
            time: clock.now(),
            localDay: day.value,
            outcome: outcome,
            hintLevel: hint.rawValue,
            evidenceSource: source,
            ignored: false
        )
        try? progress.saveAttempt(attempt)
        practiced += 1
        if outcome == .independent { independent += 1 }
        if outcome == .assisted || outcome == .practiceAgain { assisted += 1 }
        refreshReminders()
    }

    private func refreshReminders() {
        let today = LocalDay.from(clock.now(), calendar: clock.calendar)
        let due = progress.reviewItems().filter { $0.dueDay <= today.value }.count
        let enabled = progress.preferences().remindersEnabled
        Task { await DueReminder.refresh(enabled: enabled, dueCount: due) }
    }

    private func advance() {
        hint = mode == .follow ? .fullAyah : .covered
        highlightedWord = nil
        needsSelfAssessment = false
        if sourceAyah + 1 < range.endAyah {
            sourceAyah += 1
            currentIndex += 1
            scheduleHintEmphasis()
        } else {
            finalize(status: .finished)
        }
    }

    private func finalize(status: SessionStatus) {
        hintTask?.cancel()
        listening = false
        stopVoiceObservers()
        Task { await engine?.stopAndDrain() }
        if let sessionRecord {
            try? progress.finishSession(sessionRecord, status: status)
        }
        results = SessionResults(
            practiced: practiced,
            independent: independent,
            revisit: assisted,
            manual: !usedVoice || voiceFlow.stage == .fallbackManual,
            wordsToCheck: voiceFlags
        )
        voiceFlow.apply(.finish)
        phase = .results
    }

    private func downloadModel() async {
        do {
            let adapter = engine ?? makeEngine()
            engine = adapter
            try await adapter.prepare { [weak self] fraction, _ in
                Task { @MainActor in
                    self?.voiceFlow.apply(.downloadProgress(fraction))
                    self?.downloadProgress = self?.voiceFlow.downloadProgress ?? fraction
                }
            }
            voiceFlow.apply(.downloadSucceeded)
            downloadProgress = 1
            phase = .preparing
        } catch {
            voiceFlow.apply(.downloadFailed)
            errorMessage = voiceFlow.detail
            phase = .recoverableError
        }
    }

    private func beginListening(resuming: Bool) async {
        do {
            if !resuming {
                let granted = await requestMicrophone()
                guard granted else {
                    voiceFlow.apply(.permissionDenied)
                    errorMessage = voiceFlow.fallbackDetail
                    listening = false
                    phase = .manualPractice
                    scheduleHintEmphasis()
                    return
                }
                voiceFlow.apply(.permissionGranted)
            }
            let adapter = engine ?? makeEngine()
            engine = adapter
            if adapter.capabilities == nil {
                try await adapter.prepare { _, _ in }
            }
            segmentID = UUID()
            try await adapter.startMemorization(
                surah: range.surah,
                fromAyah: range.startAyah,
                toAyah: range.endAyah,
                segmentID: segmentID
            )
            if resuming {
                voiceFlow.apply(.resume)
            }
            listening = true
            phase = .listening
            eventTask?.cancel()
            eventTask = Task { [weak self] in
                guard let self else { return }
                for await observation in adapter.events() {
                    await MainActor.run { self.handle(observation) }
                }
            }
        } catch {
            voiceFlow.fallback = .startFailed
            voiceFlow.stage = .fallbackManual
            errorMessage = voiceFlow.fallbackDetail
            listening = false
            phase = .manualPractice
            scheduleHintEmphasis()
        }
    }

    private func handle(_ observation: EngineObservation) {
        switch observation {
        case .position(let position):
            guard position.segmentID == segmentID else { return }
            followedAyah = position.ayah
            if position.locked {
                highlightedWord = position.word
            }
            guard currentIndex < boundaryStates.count else { return }
            if let source, position.ayah == source.ayah {
                TransitionReducer.armIfSourceEnded(
                    &boundaryStates[currentIndex],
                    observedAyah: position.ayah,
                    observedWord: position.word,
                    sourceWordCount: source.sdkWordCount
                )
            }
            if let destination {
                TransitionReducer.observeDestination(
                    &boundaryStates[currentIndex],
                    observedAyah: position.ayah,
                    observedWord: position.word,
                    destinationWordCount: destination.sdkWordCount,
                    locked: position.locked
                )
                if mode == .fromMemory && position.locked && position.ayah == destination.ayah && !boundaryStates[currentIndex].jumped {
                    hint = max(hint, HintLevel(rawValue: min(position.word, 4)) ?? hint)
                }
                if boundaryStates[currentIndex].destinationMatches >= min(2, destination.sdkWordCount) && boundaryStates[currentIndex].armed {
                    let outcome = TransitionReducer.classify(boundaryStates[currentIndex], sessionEndedEarly: false)
                    if outcome == .independent || outcome == .assisted {
                        finishBoundary(outcome: outcome)
                    } else {
                        needsSelfAssessment = true
                    }
                }
            }
        case .flag(let flag):
            if flag.state == "confirmed" {
                if !voiceFlags.contains(where: { $0.id == flag.id }) {
                    voiceFlags.append(flag)
                }
            } else if flag.state == "resolved" || flag.state == "uncertain" {
                voiceFlags.removeAll { $0.id == flag.id }
            }
        case .failed:
            voiceFlow.fallback = .startFailed
            voiceFlow.stage = .fallbackManual
            errorMessage = voiceFlow.fallbackDetail
            phase = .manualPractice
            listening = false
            scheduleHintEmphasis()
        }
    }

    private func scheduleHintEmphasis() {
        hintTask?.cancel()
        emphasizeHint = false
        let delay = progress.preferences().pauseDelay
        let quiet = progress.preferences().quietMode
        hintTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.phase == .manualPractice || self.phase == .listening else { return }
                self.emphasizeHint = !quiet
            }
        }
    }

    private func observeInterruptions() {
        stopVoiceObservers()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard typeValue == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor in
                self?.handleAudioInterruption()
            }
        }
    }

    private func stopVoiceObservers() {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
            self.interruptionObserver = nil
        }
        eventTask?.cancel()
        eventTask = nil
    }
}

struct SessionResults: Equatable {
    var practiced: Int
    var independent: Int
    var revisit: Int
    var manual: Bool
    var wordsToCheck: [VoiceFlag] = []
}
