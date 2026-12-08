import XCTest
@testable import Overhear

/// The batch being recorded, transcribed as it grows so the user can see what
/// is being heard before the pause that inserts it.
///
/// The scenarios come from `Specs/LivePreview.md`.
final class LivePreviewTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        try await EngineTestModels.ensure()
    }

    /// Previews arrive while the speaker is still talking, and none of them is
    /// the insertion: that still waits for the pause.
    func testPreviewsTheBatchWhileSpeechContinues() async throws {
        let harness = await makeEngineHarness(transcriber: StubTranscriber(text: "so far"))
        await harness.engine.setPreviewsPartials(true)
        try await activate(harness)

        await harness.audio.sendPacedSpeech(seconds: 3.0)

        try await harness.waitFor(.partialTranscription("so far"))
        try await harness.neverSees(.transcription("so far"), within: .milliseconds(300))

        harness.audio.sendSilence(seconds: 2.0)
        try await harness.waitFor(.transcription("so far"))
    }

    /// An engine nobody asked for previews spends nothing on them: the model
    /// runs once per batch, as it always has.
    func testDoesNotPreviewUnlessAsked() async throws {
        let transcriber = StubTranscriber(text: "so far")
        let harness = await makeEngineHarness(transcriber: transcriber)
        try await activate(harness)

        await harness.audio.sendPacedSpeech(seconds: 3.0)
        harness.audio.sendSilence(seconds: 2.0)
        try await harness.waitFor(.transcription("so far"))

        let previews = await harness.seen().filter {
            if case .partialTranscription = $0 { return true }
            return false
        }
        XCTAssertTrue(previews.isEmpty)
        let batches = await transcriber.recorded()
        XCTAssertEqual(batches.count, 1)
    }

    /// A word too short to go on is not previewed — a model handed a syllable
    /// fills it with a guess.
    func testDoesNotPreviewTheFirstMomentOfSpeech() async throws {
        let transcriber = StubTranscriber(text: "so far")
        let harness = await makeEngineHarness(transcriber: transcriber)
        await harness.engine.setPreviewsPartials(true)
        try await activate(harness)

        harness.audio.sendSpeech(seconds: 0.4)
        harness.audio.sendSilence(seconds: 0.6)
        try await harness.neverSees(.partialTranscription("so far"), within: .milliseconds(300))
    }

    /// The model is asked one thing at a time. A preview still running when
    /// the batch ends is let finish before the batch is transcribed, and what
    /// it found is dropped: the transcription is about to replace it.
    func testTheBatchWaitsForAPreviewInFlightAndDropsIt() async throws {
        let transcriber = GatedTranscriber(text: "so far")
        let harness = await makeEngineHarness(transcriber: transcriber)
        await harness.engine.setPreviewsPartials(true)
        try await activate(harness)

        await harness.audio.sendPacedSpeech(seconds: 2.0)
        harness.audio.sendSilence(seconds: 2.0)

        try await waitUntilStarted(transcriber, count: 1)
        try await Task.sleep(for: .milliseconds(300))
        let whileHeld = await transcriber.started()
        XCTAssertEqual(whileHeld, 1, "the batch must not be decoded alongside its preview")

        await transcriber.release()
        try await waitUntilStarted(transcriber, count: 2)
        await transcriber.release()

        try await harness.waitFor(.transcription("so far"))
        try await harness.neverSees(.partialTranscription("so far"), within: .milliseconds(200))
    }

    /// A preview never outlives a stop: the batch it previewed is discarded,
    /// and so is what it found.
    func testAStopDropsThePreviewInFlight() async throws {
        let transcriber = GatedTranscriber(text: "so far")
        let harness = await makeEngineHarness(transcriber: transcriber)
        await harness.engine.setPreviewsPartials(true)
        try await activate(harness)

        await harness.audio.sendPacedSpeech(seconds: 2.0)
        try await waitUntilStarted(transcriber, count: 1)

        await harness.engine.deactivate()
        await transcriber.release()

        try await harness.neverSees(.partialTranscription("so far"))
        try await harness.neverSees(.transcription("so far"))
    }

    private func waitUntilStarted(_ transcriber: GatedTranscriber,
                                  count: Int,
                                  file: StaticString = #filePath,
                                  line: UInt = #line) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < deadline {
            if await transcriber.started() >= count { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("the transcriber was not asked \(count) times", file: file, line: line)
    }
}

/// What the preview leaves on `AppState` for the caret bubble to draw.
@MainActor
final class LivePreviewStateTests: OverhearTestCase {
    override func setUp() async throws {
        try await super.setUp()
        try await EngineTestModels.ensure()
    }

    func testThePreviewShowsUntilTheBatchIsInserted() async throws {
        let harness = try await makeHarness(transcribing: "so far") { $0.showLivePreview = true }
        defer { harness.controller.stop() }

        await harness.audio.sendPacedSpeech(seconds: 3.0)
        await waitUntil("a preview is shown") { harness.appState.partialTranscription == "so far" }

        harness.audio.sendSilence(seconds: 2.0)
        await waitUntil("the batch is inserted") { harness.injector.injected == ["so far"] }
        XCTAssertNil(harness.appState.partialTranscription)
    }

    func testTurningThePreviewOffClearsIt() async throws {
        let harness = try await makeHarness(transcribing: "so far") { $0.showLivePreview = true }
        defer { harness.controller.stop() }

        await harness.audio.sendPacedSpeech(seconds: 3.0)
        await waitUntil("a preview is shown") { harness.appState.partialTranscription != nil }

        harness.settings.showLivePreview = false
        XCTAssertNil(harness.appState.partialTranscription)
    }

    /// Shown as it will be inserted: an annotation the insertion drops is not
    /// previewed either.
    func testThePreviewIsFilteredLikeTheInsertion() async throws {
        let harness = try await makeHarness(transcribing: "(coughing)") { $0.showLivePreview = true }
        defer { harness.controller.stop() }

        await harness.audio.sendPacedSpeech(seconds: 3.0)
        await assertNever("an annotation is previewed", within: 1.0) {
            harness.appState.partialTranscription != nil
        }
    }
}
