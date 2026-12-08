import Foundation

/// The microphone's side of the dictation loop: feeding the queue the recorder
/// drains, and what a device going away does to a session.
///
/// Apart from `DictationEngine.swift` so that file stays the loop itself —
/// batching, the cancel word, the stop rules. The state it shares with the
/// loop is internal rather than private for that reason only; nothing outside
/// the engine reads it.
extension DictationEngine {
    /// Feed the queue from the microphone, and handle a device going away.
    func pumpAudio() async {
        for await event in capture.events() {
            if Task.isCancelled { return }

            switch event {
            case .chunk(let chunk):
                // The first chunk is proof the input stream is actually
                // delivering, which is the honest moment to call the engine
                // ready rather than merely loaded.
                if !hasAudio {
                    hasAudio = true
                    emit(.idle)
                    resumeIfIntended()
                }
                queue.append(chunk)
                if queue.count > BatchRules.maxQueuedChunks {
                    queue.removeFirst(queue.count - BatchRules.maxQueuedChunks)
                }

            case .interrupted(let reason):
                emit(.warning("Audio device changed: \(reason)"))
                // Dictation does not survive a lost device — the user starts
                // again rather than wondering how much of what they said was
                // heard.
                let wasDictating = isDictating
                recordingGeneration += 1
                isDictating = false
                isFinishing = false
                hasAudio = false
                queue.removeAll()
                cancelWord?.reset()
                if wasDictating {
                    // The utterance is gone either way; the intention to be
                    // dictating is not. Whoever was talking into the old device
                    // means to carry on into the new one.
                    resume.expect()
                    emit(.idle)
                }
            }
        }
    }

    /// Start dictating again for someone who never stopped — the device under
    /// them changed and has now started delivering.
    ///
    /// Nothing here reaches back for the audio that was lost. Dictation picks
    /// up from the first chunk of the new device, so a sentence cut in half by
    /// the switch stays unsaid rather than arriving stitched to whatever
    /// followed it.
    private func resumeIfIntended() {
        guard resume.claim() else { return }
        isDictating = true
    }
}
