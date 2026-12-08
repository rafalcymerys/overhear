# Live Preview

While someone is speaking, what has been heard so far is shown in a small
bubble under the caret, before the pause that inserts it. The bubble is drawn
beside the field and never typed into it: the field still gets one paste per
utterance, as it always has. Where the field does not say where its caret is,
the bubble sits centred at the top of the active screen, just below the menu
bar, instead.

**Preview text while speaking** lives in **Settings… → General**, below **Show
overlay window while listening**, and is on for a fresh install.

## Previews an utterance while it is spoken

1. Start dictation with TextEdit focused, the caret in an empty document.
2. Say `ParagraphEn` without pausing.

Assert: within about two seconds of starting to speak, a bubble appears just
below the caret, showing the words heard so far.
Assert: the bubble's text grows about twice a second as the paragraph goes on.
Assert: nothing is inserted into the document while speech continues.
Assert: once the pause ends the batch, the bubble stays up through
transcribing and disappears the moment the text is inserted.

## Does not preview a word too short to go on

1. Start dictation with TextEdit focused.
2. Say `HelloEn` and pause.

Assert: a single short word inserts as usual, with no bubble or with one only
briefly before the insertion — the first preview waits for nearly a second of
speech.

## The bubble stays out of the way

1. Start dictation with TextEdit focused and say `ParagraphEn`.
2. While the bubble is up, click on the text it covers.

Assert: the click reaches TextEdit; the bubble takes no clicks.
Assert: TextEdit stays the active application throughout.
Assert: with the caret near the bottom of the screen, the bubble sits above the
line rather than below it.
Assert: the bubble grows wider before it grows taller: text stays on one line
until the bubble is about 800 points wide, and only then wraps.
Assert: long text shows its newest words, cut at the front, in at most three
lines.

## The bubble follows focus

1. Open two TextEdit documents side by side and start dictation in the first.
2. Say `ParagraphEn` without pausing.
3. While the bubble is up, click into the second document.

Assert: the bubble moves under the caret in the second document within a
moment of the click.
Assert: when the pause ends the batch, the text is inserted into the second
document, where the bubble was.
Assert: switching to another application with ⌘Tab mid-sentence moves the
bubble to that application's caret in the same way.
Assert: moving focus into a field that does not report where its caret is
moves the bubble to the top of the screen, centred below the menu bar; moving
back into one that does brings it back under the caret.
Assert: moving the caret in the same field — clicking elsewhere in the text,
an arrow key, typing — moves the bubble under the caret's new place within a
moment.
Assert: scrolling the text with a mouse wheel or trackpad carries the bubble
along with the caret while the scroll goes on, and leaves it under the caret
once the scroll stops.
Assert: dragging the window by its title bar carries the bubble along with
it, and resizing the window keeps the bubble under the caret.
Assert: scrolling the caret out of view takes the bubble down; scrolling it
back brings the bubble back under it.
Assert: every move of a bubble already on screen — following the caret, a
scroll, or focus — glides there in about a tenth of a second rather than
jumping; a bubble appearing appears in place.
Assert: the bubble's size never animates — new words widen it, or add a line,
at once, its top-left corner staying put.
Assert: with **Reduce motion** on in System Settings → Accessibility → Display,
moves jump instead of gliding.
Assert: focus is watched only while a bubble is up — nothing is observed
between utterances.

## No caret, bubble at the top of the screen

1. Start dictation with a terminal focused, or a web editor that does not
   report where its cursor is.
2. Say `ParagraphEn`.

Assert: the bubble appears centred horizontally on the active screen, just
below the menu bar.
Assert: it takes no clicks.
Assert: the transcription is inserted as usual.
Assert: with two displays, the bubble is on the display holding the menu bar
in use, not always the primary one.

## Chromium windows get a bubble once they answer

1. Launch Slack (or any Electron app) fresh, and focus the message field.
2. Start dictation and say `ParagraphEn`.

Assert: for the first moments of the first utterance the bubble may sit at the
top of the screen — Chromium builds its accessibility tree only after it is
first asked — `Specs/Spacing.md`.
Assert: once it answers, the bubble moves under the caret.
Assert: the same holds in Google Chrome and Microsoft Teams, and in an empty
field as well as one with text in it — the bubble starts at the left edge of
the empty field, where the words will go.

## Password fields are never previewed

1. Focus a password field and start dictation.
2. Say `HelloEn`.

Assert: no bubble appears, not even at the top of the screen: it would put on
screen what the field hides.

## Cancelling and stopping clear the preview

1. Start dictation and say `ParagraphEn`.
2. While the bubble is up, say `Alexa`.

Assert: the bubble disappears with the cancel, and nothing is inserted.
Assert: doing the same with **Stop Listening** in place of the cancel word does
the same.

## Annotations are not previewed

1. Start dictation and play `Coughing`.

Assert: no bubble shows `(coughing)`, with **Strip transcription annotations**
on — the preview is filtered the way the insertion is —
`Specs/TranscriptionOutput.md`.

## Turning the preview off

1. Turn **Preview text while speaking** off in **Settings… → General** while
   dictating.

Assert: any bubble on screen disappears at once.
Assert: no bubble appears for the following utterances, and dictation itself is
unchanged.
Assert: the model is no longer run while speech continues — only once per
batch, as it is without the preview.
