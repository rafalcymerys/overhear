import XCTest
@testable import Overhear

/// The bubble's button mid-utterance: the cancel word, clicked rather than
/// said. `Specs/StatusDisplay.md`.
final class DiscardUtteranceTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        try await EngineTestModels.ensure()
    }

    /// Clicked while speaking, the batch goes untranscribed and dictation
    /// carries on: the next thing said is transcribed as usual.
    func testDiscardsAnUtteranceBeingRecordedAndKeepsListening() async throws {
        let transcriber = StubTranscriber()
        let harness = await makeEngineHarness(transcriber: transcriber)
        try await activate(harness)

        harness.audio.sendSpeech(seconds: 0.5)
        try await harness.waitFor(.speechStart)
        await harness.engine.discardUtterance()

        try await harness.waitFor(.wakeWordCancel)
        let discarded = await transcriber.recorded()
        XCTAssertTrue(discarded.isEmpty, "the discarded batch must not be transcribed")

        harness.audio.send(samples: try SyntheticSample.helloEn.load())
        harness.audio.sendSilence(seconds: 2.0)
        try await harness.waitFor(.transcription("hello world"))
        let batches = await transcriber.recorded()
        XCTAssertEqual(batches.count, 1, "only the utterance after the discard is a batch")
    }

    /// Clicked while Whisper has the batch, its result never reaches the
    /// document — and dictation is still on for the next one.
    func testDiscardsAnUtteranceBeingTranscribed() async throws {
        let transcriber = GatedTranscriber()
        let harness = await makeEngineHarness(transcriber: transcriber)
        try await activate(harness)

        harness.audio.sendSpeech(seconds: 1.0)
        harness.audio.sendSilence(seconds: 2.0)
        try await harness.waitFor(.transcribing)

        await harness.engine.discardUtterance()
        await transcriber.release()

        try await harness.waitFor(.wakeWordCancel)
        try await harness.neverSees(.transcription("hello world"), within: .milliseconds(600))

        harness.audio.send(samples: try SyntheticSample.helloEn.load())
        harness.audio.sendSilence(seconds: 2.0)
        await transcriber.release()
        try await harness.waitFor(.transcription("hello world"))
    }

    /// Outside dictation there is nothing to discard, and nothing is
    /// remembered to discard later.
    func testDoesNothingWhileNotDictating() async throws {
        let transcriber = StubTranscriber()
        let harness = await makeEngineHarness(transcriber: transcriber)
        try await activate(harness)
        await harness.engine.deactivate()
        await harness.engine.discardUtterance()
        await harness.engine.activate()

        harness.audio.send(samples: try SyntheticSample.helloEn.load())
        harness.audio.sendSilence(seconds: 2.0)
        try await harness.waitFor(.transcription("hello world"))
        let cancels = await harness.count(of: .wakeWordCancel)
        XCTAssertEqual(cancels, 0)
    }
}
