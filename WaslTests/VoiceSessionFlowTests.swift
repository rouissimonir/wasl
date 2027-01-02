import SwiftData
import XCTest
@testable import Wasl

final class VoiceSessionFlowTests: XCTestCase {
    func testChoosingVoiceOpensDownloadStep() {
        var flow = VoiceSessionFlow()
        flow.apply(.choseVoice)
        XCTAssertEqual(flow.stage, .downloadNeeded)
        XCTAssertTrue(flow.isActiveVoicePath)
    }

    func testDownloadSuccessMovesToMicrophoneStep() {
        var flow = VoiceSessionFlow()
        flow.apply(.choseVoice)
        flow.apply(.startDownload)
        flow.apply(.downloadProgress(0.4))
        XCTAssertEqual(flow.downloadProgress, 0.4, accuracy: 0.001)
        flow.apply(.downloadSucceeded)
        XCTAssertEqual(flow.stage, .requestingPermission)
        XCTAssertEqual(flow.downloadProgress, 1)
    }

    func testDownloadFailureAllowsRetry() {
        var flow = VoiceSessionFlow()
        flow.apply(.choseVoice)
        flow.apply(.startDownload)
        flow.apply(.downloadFailed)
        XCTAssertEqual(flow.stage, .downloadFailed)
        XCTAssertEqual(flow.fallback, .downloadFailed)
        flow.apply(.retryDownload)
        XCTAssertEqual(flow.stage, .downloading)
        XCTAssertNil(flow.fallback)
    }

    func testPermissionDeniedFallsBackToManual() {
        var flow = readyForPermission()
        flow.apply(.permissionDenied)
        XCTAssertEqual(flow.stage, .fallbackManual)
        XCTAssertEqual(flow.fallback, .microphoneDenied)
        XCTAssertFalse(flow.isActiveVoicePath)
    }

    func testPauseAndInterruptionRequireExplicitResume() {
        var flow = readyForPermission()
        flow.apply(.permissionGranted)
        XCTAssertEqual(flow.stage, .listening)
        flow.apply(.pause)
        XCTAssertEqual(flow.stage, .paused)
        XCTAssertTrue(flow.needsExplicitResume)
        flow.apply(.resume)
        XCTAssertEqual(flow.stage, .listening)
        flow.apply(.interrupt)
        XCTAssertEqual(flow.stage, .interrupted)
        XCTAssertTrue(flow.needsExplicitResume)
        flow.apply(.resume)
        XCTAssertEqual(flow.stage, .listening)
    }

    func testUnavailableVoiceFallsBackWithoutListening() {
        var flow = VoiceSessionFlow()
        flow.apply(.voiceUnavailable)
        XCTAssertEqual(flow.stage, .fallbackManual)
        XCTAssertEqual(flow.fallback, .unavailable)
    }

    func testCheckerFlagsDoNotChangeMastery() {
        let flags = [
            VoiceFlag(id: "1", surah: 67, ayah: 2, word: 3, state: "confirmed", errorClass: "check")
        ]
        XCTAssertEqual(VoiceMastery.outcomeAfterFlags(.independent, flags: flags), .independent)
        XCTAssertEqual(VoiceMastery.outcomeAfterFlags(.assisted, flags: flags), .assisted)
    }

    private func readyForPermission() -> VoiceSessionFlow {
        var flow = VoiceSessionFlow()
        flow.apply(.choseVoice)
        flow.apply(.startDownload)
        flow.apply(.downloadSucceeded)
        return flow
    }
}

@MainActor
final class SessionVoiceStateTests: XCTestCase {
    func testSimulatedFlagDoesNotLowerMasteryAndAppearsInResults() throws {
        let session = try makeSession(microphoneGranted: true)
        session.start(range: PassageRange(surah: 67, startAyah: 1, endAyah: 3), mode: .nextAyah, voice: true)
        session.startVoiceDownload()
        waitUntil(session) { $0.voiceFlow.stage == .requestingPermission }
        session.requestMicrophoneAndListen()
        waitUntil(session) { $0.phase == .listening }

        let flag = VoiceFlag(id: "flag-1", surah: 67, ayah: 1, word: 2, state: "confirmed", errorClass: "check")
        session.applySimulatedObservation(.flag(flag))
        XCTAssertEqual(session.voiceFlags.map(\.id), ["flag-1"])

        session.remembered()
        session.remembered()
        XCTAssertEqual(session.phase, .results)
        XCTAssertEqual(session.results?.wordsToCheck.map(\.id), ["flag-1"])
        XCTAssertEqual(session.results?.independent, 2)
        XCTAssertEqual(session.results?.revisit, 0)
    }

    func testDeniedMicrophoneFallsBackToManualPractice() throws {
        let session = try makeSession(microphoneGranted: false)
        session.start(range: PassageRange(surah: 67, startAyah: 1, endAyah: 3), mode: .nextAyah, voice: true)
        session.startVoiceDownload()
        waitUntil(session) { $0.voiceFlow.stage == .requestingPermission }
        session.requestMicrophoneAndListen()
        waitUntil(session) { $0.phase == .manualPractice }
        XCTAssertEqual(session.voiceFlow.fallback, .microphoneDenied)
        XCTAssertFalse(session.listening)
    }

    func testDownloadFailureCanRetryOrContinueManually() throws {
        let engine = SimulatedRecitationEngine()
        engine.prepareError = VoiceEngineError.loadFailed("offline")
        let session = try makeSession(engine: engine, microphoneGranted: true)
        session.start(range: PassageRange(surah: 67, startAyah: 1, endAyah: 3), mode: .nextAyah, voice: true)
        session.startVoiceDownload()
        waitUntil(session) { $0.voiceFlow.stage == .downloadFailed }
        XCTAssertEqual(session.phase, .recoverableError)
        session.continueManually()
        XCTAssertEqual(session.phase, .manualPractice)
        XCTAssertEqual(session.voiceFlow.stage, .fallbackManual)
    }

    func testSkippingDownloadContinuesWithManualPractice() throws {
        let session = try makeSession(microphoneGranted: true)
        session.start(range: PassageRange(surah: 67, startAyah: 1, endAyah: 3), mode: .nextAyah, voice: true)
        XCTAssertEqual(session.voiceFlow.stage, .downloadNeeded)
        session.continueManually()
        XCTAssertEqual(session.phase, .manualPractice)
        XCTAssertEqual(session.voiceFlow.stage, .fallbackManual)
        XCTAssertEqual(session.errorMessage, String(localized: "You chose to practice without the microphone."))
    }

    func testPauseAndResumeStartANewListeningSegment() throws {
        let session = try makeSession(microphoneGranted: true)
        session.start(range: PassageRange(surah: 67, startAyah: 1, endAyah: 3), mode: .nextAyah, voice: true)
        session.startVoiceDownload()
        waitUntil(session) { $0.voiceFlow.stage == .requestingPermission }
        session.requestMicrophoneAndListen()
        waitUntil(session) { $0.phase == .listening }

        session.pause()
        XCTAssertEqual(session.voiceFlow.stage, .paused)
        XCTAssertEqual(session.phase, .interrupted)
        XCTAssertFalse(session.listening)
        XCTAssertTrue(session.voiceFlow.needsExplicitResume)

        session.resumeAfterInterruption()
        waitUntil(session) { $0.phase == .listening }
        XCTAssertEqual(session.voiceFlow.stage, .listening)
        XCTAssertTrue(session.listening)
    }

    func testInterruptionRequiresExplicitResume() throws {
        let session = try makeSession(microphoneGranted: true)
        session.start(range: PassageRange(surah: 67, startAyah: 1, endAyah: 3), mode: .nextAyah, voice: true)
        session.startVoiceDownload()
        waitUntil(session) { $0.voiceFlow.stage == .requestingPermission }
        session.requestMicrophoneAndListen()
        waitUntil(session) { $0.phase == .listening }

        session.handleAudioInterruption()
        XCTAssertEqual(session.voiceFlow.stage, .interrupted)
        XCTAssertEqual(session.phase, .interrupted)
        XCTAssertFalse(session.listening)

        session.resumeAfterInterruption()
        waitUntil(session) { $0.phase == .listening }
        XCTAssertEqual(session.voiceFlow.stage, .listening)
    }

    private func makeSession(
        engine: SimulatedRecitationEngine = SimulatedRecitationEngine(),
        microphoneGranted: Bool
    ) throws -> SessionController {
        let container = try Persistence.container(inMemory: true)
        let repository = try BundledEditionRepository.loadFromBundle(Bundle(for: AppModel.self))
        let edition = try repository.bundle(for: "hafs-tanzil-uthmani-1.1")
        let progress = ProgressRepository(context: ModelContext(container), clock: SystemClock())
        return SessionController(
            edition: edition,
            progress: progress,
            clock: SystemClock(),
            makeEngine: { engine },
            requestMicrophone: { microphoneGranted }
        )
    }

    private func waitUntil(_ session: SessionController, timeout: TimeInterval = 2, predicate: (SessionController) -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if predicate(session) { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTFail("Timed out waiting for session state")
    }
}
