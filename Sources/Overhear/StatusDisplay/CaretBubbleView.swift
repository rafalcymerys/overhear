import AppKit
import SwiftUI

/// What the caret bubble draws. `CaretBubbleController` decides what that is
/// and where it goes.
struct CaretBubbleView: View {
    let content: BubbleContent
    let showsStop: Bool
    /// Whether the pointer is over the button, which turns its microphone
    /// into a stop square. Told by the controller, which follows the pointer
    /// anyway to let the button's click through: a panel that never becomes
    /// active cannot count on SwiftUI's own hover.
    var isHovered = false
    let onStop: () -> Void

    private static let inset: CGFloat = 4
    private static let buttonSize: CGFloat = 20
    private static let glyphSize: CGFloat = 15

    /// Where the stop button sits in a bubble with this frame, in the same
    /// coordinates: its top-left corner, inset — and a little larger than it
    /// is drawn, so a pointer on its edge still counts.
    static func stopButtonFrame(in bubble: NSRect) -> NSRect {
        NSRect(x: bubble.minX + inset, y: bubble.maxY - inset - buttonSize,
               width: buttonSize, height: buttonSize).insetBy(dx: -2, dy: -2)
    }

    var body: some View {
        Group {
            if showsStop {
                withStop
            } else {
                row
            }
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: showsStop || content == .listening ? 14 : 8,
                                    style: .continuous))
    }

    /// The overlay: the stop button first, where it was before anything was
    /// heard, and whatever there is to say after it — so the words grow the
    /// bubble rightwards and the button never moves. The button is the mark
    /// as well: it takes the colour and the motion the menu bar's dot does.
    private var withStop: some View {
        HStack(alignment: .top, spacing: 8) {
            stopButton
            if !words.isEmpty {
                text
                    // Level with the button, a line of text being a little
                    // shorter than it.
                    .padding(.top, 2)
                    .padding(.bottom, 2)
            }
        }
        // Room either side for the cancelled button to shake in.
        .padding(.leading, content == .cancelled ? Self.inset + Self.shake + 1 : Self.inset)
        .padding(.trailing, words.isEmpty ? (content == .cancelled ? Self.inset + Self.shake + 1 : Self.inset) : 10)
        .padding(.vertical, Self.inset)
    }

    /// How far the cancelled button shakes to either side: the dot's shake.
    private static let shake: CGFloat = 3

    /// How far the button's ring reaches: to the edge of the bubble, which
    /// clips anything further.
    private static let ringReach: CGFloat = (buttonSize + 2 * inset) / buttonSize

    /// The motion the button carries, or nil for the still grey of a bubble
    /// waiting for speech.
    private var buttonMark: MarkState? {
        switch content {
        case .stop: return nil
        case .transcribing: return .transcribing
        case .cancelled, .failed: return .cancelled
        case .listening, .text: return .hearing
        }
    }

    private var stopButton: some View {
        Button(action: onStop) {
            if content == .cancelled {
                // Its own view, so the shake starts as it appears and ends
                // with it.
                ShakingStop(size: Self.buttonSize, distance: Self.shake)
            } else {
                buttonFace
            }
        }
        .buttonStyle(.plain)
        // Mid-utterance it is the cancel word: the sentence goes, dictation
        // stays.
        .help(content == .stop ? "Stop listening" : "Discard this sentence")
    }

    private var buttonFace: some View {
        ZStack {
            disc
                // A shade brighter under the pointer, so it reads as a
                // button. The glyph keeps its colour.
                .brightness(isHovered ? hoverBrightening : 0)
                .animation(.easeOut(duration: 0.15), value: isHovered)
            MicStopGlyph(isStop: isHovered, size: Self.glyphSize,
                         color: buttonMark == nil ? .black : .white)
        }
        .frame(width: Self.buttonSize, height: Self.buttonSize)
    }

    /// Less on orange and red than on grey: they are bright already, and a
    /// white glyph washes out on a paler one.
    private var hoverBrightening: Double { buttonMark == nil ? 0.12 : 0.06 }

    @ViewBuilder private var disc: some View {
        switch buttonMark {
        case nil:
            // A quieter disc than black, to sit in the bubble rather
            // than stand out of it.
            Circle()
                .fill(Color.gray.opacity(0.8))
                .frame(width: Self.buttonSize, height: Self.buttonSize)
        case .cancelled:
            // A batch that could not be transcribed: red, still.
            Circle()
                .fill(Color.red)
                .frame(width: Self.buttonSize, height: Self.buttonSize)
        case let mark?:
            // Orange, sending its ring out while speech is heard and
            // drawing one in while it is transcribed.
            LiveMark(state: mark, size: Self.buttonSize, ringReach: Self.ringReach)
        }
    }

    /// The preview on its own, with the overlay off: the mark, then words.
    /// Listening has no words — the moving mark says it.
    private var row: some View {
        HStack(alignment: .top, spacing: 6) {
            // A line tall, so it sits level with the first line of words
            // however many lines there are.
            LiveMark(state: mark)
                .frame(width: 14, height: 16)
            if !words.isEmpty {
                text
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var text: some View {
        Text(words)
            .font(.system(size: 13))
            .foregroundColor(isFailure ? .red : .primary.opacity(0.75))
            // The tail, not the head, once it runs long: the newest words
            // are the ones the speaker is checking.
            .lineLimit(3)
            .truncationMode(.head)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var words: String {
        switch content {
        // Said by the button: still, pulsing, or drawing its ring in.
        case .stop, .listening, .transcribing: return ""
        // Said by the button shaking red, as the menu bar's dot says it.
        case .cancelled: return ""
        case .failed: return "Couldn't transcribe that"
        case .text(let text): return text
        }
    }

    private var mark: MarkState {
        switch content {
        case .transcribing: return .transcribing
        case .cancelled, .failed: return .cancelled
        default: return .hearing
        }
    }

    private var isFailure: Bool {
        content == .cancelled || content == .failed
    }
}

/// The stop button after a cancel: red, square and all, shaken off the way
/// the menu bar's dot is.
private struct ShakingStop: View {
    let size: CGFloat
    let distance: CGFloat

    @State private var shaking = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.red)
                .frame(width: size, height: size)
            Image(systemName: "stop.fill")
                .font(.system(size: 9))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
        .offset(x: shaking ? distance : -distance)
        .animation(.easeInOut(duration: 0.08).repeatForever(autoreverses: true), value: shaking)
        .onAppear { shaking = true }
    }
}

/// What the bubble beside the caret has to say.
enum BubbleContent: Equatable {
    /// Dictating, nothing heard yet: the one thing worth offering is a way out.
    case stop
    /// Speech has started and there is no text to show for it yet.
    case listening
    /// The batch is being transcribed and there was no preview of it: the
    /// button alone, drawing its ring in.
    case transcribing
    /// What the batch being recorded says so far.
    case text(String)
    /// The cancel word was said, for the second it is shown.
    case cancelled
    /// A batch could not be transcribed, for the second it is shown.
    case failed

    /// What the bubble shows for this state of dictation, or nil for nothing.
    ///
    /// The preview is shown whatever the overlay setting says — it has its own
    /// setting, which decides whether there is any text at all. Everything
    /// else is the overlay, and needs it on.
    init?(status: EngineStatus, preview: String?, showCancelled: Bool, showFailedBatch: Bool, showOverlay: Bool) {
        if showOverlay, showFailedBatch, status.isActive { self = .failed; return }
        if showOverlay, showCancelled, status.isActive { self = .cancelled; return }
        if let preview { self = .text(preview); return }
        guard showOverlay else { return nil }
        switch status {
        case .ready: self = .stop
        case .listening: self = .listening
        case .transcribing: self = .transcribing
        default: return nil
        }
    }
}
