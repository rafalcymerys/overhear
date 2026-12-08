import Foundation

/// The engine's half of the live preview: when the batch being recorded is
/// due to be transcribed early, and whether what that pass found may still be
/// shown. `Specs/LivePreview.md`.
///
/// A value the engine owns rather than state spread through it, so the loop
/// asks one question per chunk and nothing else about recording changes.
struct LivePreview {
    /// Whether to preview at all. Pushed into the running engine and read from
    /// the next chunk on, so toggling it reloads nothing.
    var isEnabled = false

    /// The pass in flight, if any. One at a time: a pass still running when
    /// the next is due means the model is slower than speech, and queueing
    /// another behind it would only make the preview later.
    private var pass: Task<Void, Never>?

    /// Which batch is being recorded, if any. A pass reports back only while
    /// its own batch still is, so a preview can never arrive after the
    /// transcription that replaced it, or after a cancel or a stop that
    /// discarded it.
    private var serial = 0
    private var recording: Int?

    /// Only what was loud enough to be speech counts towards the first
    /// preview: a pause the batch has not yet ended on is not more of a word
    /// to go on.
    private var spokenChunks = 0
    private var previewedAt = 0

    /// A batch has begun recording. Returns the serial its passes carry.
    mutating func beginBatch() -> Int {
        serial += 1
        recording = serial
        spokenChunks = 0
        previewedAt = 0
        return serial
    }

    mutating func endBatch() {
        recording = nil
    }

    /// Called for each chunk once the batch has heard speech. Whether the
    /// batch so far, `chunks` long, should be transcribed now.
    mutating func isDue(afterChunk quiet: Bool, chunks: Int) -> Bool {
        if !quiet { spokenChunks += 1 }
        guard isEnabled, pass == nil else { return false }
        guard spokenChunks >= BatchRules.previewMinimumChunks,
              chunks - previewedAt >= BatchRules.previewIntervalChunks else { return false }
        previewedAt = chunks
        return true
    }

    /// Transcribe `audio` off the recording loop, which carries on taking
    /// chunks while this runs, and hand what it found to `deliver`.
    ///
    /// A failure is nobody's business: the batch has not ended, and the
    /// transcription that ends it is the one that counts. Only that one feeds
    /// the run of failures that stops the engine.
    mutating func start(_ audio: [Float],
                        serial: Int,
                        transcribe: @escaping @Sendable ([Float]) async throws -> Transcription,
                        deliver: @escaping @Sendable (String?, Int) async -> Void) {
        pass = Task {
            let result = try? await transcribe(audio)
            await deliver(result?.text, serial)
        }
    }

    /// A pass for `serial` has finished. Whether what it found may be shown.
    mutating func finish(_ serial: Int) -> Bool {
        pass = nil
        return isEnabled && recording == serial
    }

    /// The pass in flight, handed over to be waited for before the batch it
    /// previewed is transcribed. The model is not asked two things at once:
    /// waiting costs the remainder of one pass, and the alternative is two
    /// decodes sharing a model that was never meant to run them side by side.
    mutating func takePass() -> Task<Void, Never>? {
        defer { pass = nil }
        return pass
    }
}
