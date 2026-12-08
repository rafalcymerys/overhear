/// Discarding the utterance under way from the bubble's button — the cancel
/// word, clicked rather than said.
extension DictationEngine {
    /// Throw away the utterance under way and keep dictating: the cancel word,
    /// asked for by a click rather than said. A batch being recorded ends
    /// where it is; one being transcribed has its result dropped. Either way
    /// it reports `wakeWordCancel`, as the spoken word does, and the next
    /// batch starts.
    func discardUtterance() {
        guard isDictating else { return }
        discardRequested = true
        recordingGeneration += 1
    }

    /// Whether the batch just ended was discarded, answered once. What was
    /// heard up to the click goes with it.
    func takeDiscard() -> Bool {
        guard discardRequested else { return false }
        discardRequested = false
        queue.removeAll()
        return true
    }
}
