# Status Display

The menu bar icon, its menu, and the overlay — the bubble beside the caret.

The icon is one dot in every state. What changes is its colour and how it
moves, so the states can be told apart at a glance without any of them reading
as a different icon.

## Menu bar icon reflects the engine state

1. Open Overhear with setup complete and watch the icon through a full cycle:
   loading, idle, start dictation, speak, pause for transcription, say the
   cancel word.

Assert: loading shows the dot at full strength, pulsing.
Assert: idle shows the same dot dimmed and still.
Assert: the ready state shows the dot at full strength, still.
Assert: speaking sends a ring out from the dot, in orange.
Assert: transcribing draws a ring inward onto the dot, in orange, faster than
the one speaking sends out.
Assert: the cancel word shakes the dot in red for about a second, then returns
to the ready state.
Assert: the dot is white on a dark menu bar and black on a light one, in every
state that is not coloured.

## Setting up shows an exclamation

1. Open Overhear with a permission missing or no model downloaded.
2. Look at the menu bar icon.

Assert: the icon is a red circle with an exclamation mark through it, larger
than the dot the other states draw.
Assert: it stays that way for as long as anything setup covers is missing.
Assert: granting the last permission, or finishing the model download, replaces
it with the ordinary states without the app being restarted.
Assert: revoking a permission after setup was finished brings it back.

## A Hot Word model that will not load shows the same exclamation

1. Quit Overhear after a completed setup.
2. Truncate `melspectrogram.onnx` in
   `~/Library/Application Support/Overhear/models/` to a few bytes, so the file
   is there but will not load.
3. Open Overhear.
4. Look at the menu bar icon, then click it.

Assert: the icon shows the exclamation rather than the idle dot.
Assert: setup does not open over it — the files are on disk, so setup counts
them as settled and it is the engine that fails on them — `Specs/Setup.md`.
Assert: it is the same mark unfinished setup draws — both mean dictation cannot
happen and only the user can change that.
Assert: the menu says which of the two it is, since the icon does not: it names
the failure the engine recorded, in a line of its own, in the place
**Finish Setup…** would otherwise take.
Assert: **Start Listening** is not offered, since it could not work.
Assert: the menu offers **Try Again**, which brings the engine up again, and
**Re-download Models**, which deletes the Hot Word models and every
transcription model from disk and opens the setup window.

## A transcription model that will not load shows the same exclamation

1. Quit Overhear after a completed setup, with Whisper Base active.
2. Truncate `AudioEncoder.mlmodelc/model.mil` in Whisper Base's folder under
   `~/Library/Application Support/Overhear/whisper/` to a few bytes, so the
   folder still holds its `.mlmodelc` bundles but Whisper cannot load them.
3. Open Overhear.
4. Look at the menu bar icon, then click it.

Assert: the icon shows the exclamation rather than the idle dot.
Assert: setup does not open over it — the files are on disk, so setup counts
them as settled and it is the engine that fails on them — `Specs/Setup.md`.
Assert: it is the same mark unfinished setup draws — both mean dictation cannot
happen and only the user can change that.
Assert: the menu says which of the two it is, since the icon does not: it names
the failure the engine recorded, in a line of its own, in the place
**Finish Setup…** would otherwise take.
Assert: **Start Listening** is not offered, since it could not work.
Assert: the menu offers **Try Again**, which brings the engine up again, and
**Re-download Models**, which deletes the Hot Word models and every
transcription model from disk and opens the setup window.

## A failed batch keeps dictation running

1. Start dictation with TextEdit focused and the overlay shown.
2. Say `HelloEn`, pause two seconds, and let it arrive.
3. Delete the active model's folder under
   `~/Library/Application Support/Overhear/whisper/` while dictation is still
   running.
4. Say `SentenceEn` and pause two seconds.

Assert: the menu bar icon stays in its dictating states throughout — speaking
sends its ring out, pausing draws one in, and the exclamation never appears.
Assert: the bubble says the utterance could not be transcribed, in red for
about a second the way the cancel word is shown, then returns to the stop
button.
Assert: nothing is inserted into the document for that utterance.
Assert: the menu offers **Stop Listening**, as it did before.
Assert: dictation is still active afterwards, ready for the next utterance.
Assert: the failure leaves nothing behind — nothing in the menu names it once
the next utterance has transcribed.

## Repeated failures stop the engine

1. From the case above, with the model's folder still gone, say `HelloEn` three
   times, pausing two seconds after each.

Assert: dictation stops of its own accord rather than failing once per
utterance for as long as the user keeps speaking.
Assert: the bubble disappears.
Assert: the icon shows the exclamation, and the menu names the failure and
offers **Try Again** and **Re-download Models** — the same as a model that
would not load.

## Loading is told apart from idle

1. Open Overhear with setup complete and watch the icon before the model
   finishes loading.

Assert: the dot pulses while the model loads and is still once it is ready.
Assert: the pulsing dot is brighter than the idle one at every point in its
cycle, so a glance never mistakes one for the other.
Assert: the pulse is even — it does not read as progress towards anything,
because nothing here knows how long the load will take.

## Menu contents while idle

1. With **Always-on listening** chosen, ensure dictation is stopped.
2. Click the menu bar icon.

Assert: the menu offers **Start Listening**, **Last Transcriptions**,
**Settings…**, **About Overhear** and **Quit Overhear**.
Assert: with no transcriptions yet, the menu says so under
**Last Transcriptions**.
Assert: **Hold to talk** puts its own line in the first item's place instead —
below.

## Menu contents while the model loads

1. Open Overhear with setup complete.
2. Click the menu bar icon before the icon's dot stops pulsing.

Assert: **Start Listening** is replaced by **Loading the model…**, which is not
an action — it says what is happening and cannot be clicked, because dictation
cannot start before the weights are in memory.
Assert: the rest of the menu is unchanged.
Assert: opening the menu again once the dot has stopped pulsing offers
**Start Listening**.

It is every load rather than the launch. Changing a language or the cancel word
rebuilds the engine and passes through the same state, where the menu has the
same thing to say — `Specs/Languages.md`, `Specs/CancelWord.md`.

## Menu contents while dictating

1. With **Always-on listening** chosen, start dictation.
2. Click the menu bar icon.

Assert: **Start Listening** is replaced by **Stop Listening**.

## Start Listening shows the hotkey

1. Record ⌃⌥D as the listening hotkey in **Settings… → General**, with
   **Always-on listening** chosen.
2. Ensure dictation is stopped and click the menu bar icon.

Assert: **Start Listening** shows ⌃⌥D against its right edge, the way any
menu item shows its shortcut.
Assert: choosing the item still starts dictation.
Assert: recording a different combination changes what the item shows the
next time the menu opens.
Assert: with no hotkey recorded the item shows no shortcut at all — not
⌘D, which would only work while this menu is already open —
`Specs/Settings.md`.
Assert: the combination is shown only while **Always-on listening** is
chosen; **Hold to talk** offers no such item to put it on.

## Stop Listening shows the hotkey

1. With ⌃⌥D recorded and **Always-on listening** chosen, start dictation
   and click the menu bar icon.

Assert: **Stop Listening** shows ⌃⌥D, the same combination
**Start Listening** showed.
Assert: pressing the combination with the menu open stops dictation, as
choosing the item would.
Assert: **Loading the model…** and **Finish Setup…** show no shortcut —
the hotkey does nothing in either state, and a shortcut on a line that
cannot be clicked would say otherwise.

## Menu contents in hold to talk

1. Choose **Hold to talk** in **Settings… → General**, with ⌃⌥D recorded.
2. Click the menu bar icon while idle, while the key is held, and with the
   model still loading.

Assert: **Hold ⌃⌥D to talk** takes the first line in the first two, in place
of **Start Listening** and **Stop Listening** — neither appears in this mode,
where the key is the only way in and out — `Specs/Dictation.md`.
Assert: the line is not an action and cannot be clicked, and shows no shortcut
of its own.
Assert: the line names whatever combination is recorded, and follows a change
to it.
Assert: with no combination recorded it reads **Set a Listening Hotkey…**
instead, which can be clicked and opens **Settings… → General**.
Assert: **Loading the model…** still takes that line while the model loads,
and **Finish Setup…** and the engine failure line still take it in their own
states — those are about the engine, not the mode.

## Menu contents before setup is finished

1. Revoke microphone access in System Settings.
2. Click the menu bar icon.

Assert: **Finish Setup…** replaces **Start Listening**.
Assert: choosing it opens the setup window.
Assert: the same item appears whenever any of the four things setup covers is
missing, not only a permission — the Hot Word models included —
`Specs/Setup.md`.

## Menu contents when a Hot Word model is missing

1. Delete `~/Library/Application Support/Overhear/models/*.onnx` and open
   Overhear offline, with setup otherwise complete.
2. Click the menu bar icon.

Assert: the icon shows the setup exclamation, not the engine error state.
Assert: **Finish Setup…** replaces **Start Listening**, and choosing it opens
the setup window on the **Hot Word models** card.
Assert: the menu carries no download progress, no failure text and no
**Try Again** of its own — all three are on the card now, in a window the user
can see — `Specs/Setup.md`.

## Recent transcriptions accumulate

1. Start dictation with TextEdit focused.
2. Dictate six short utterances, pausing between each.
3. Open the menu bar menu.

Assert: **Last Transcriptions** lists five entries.
Assert: the most recent is first.
Assert: the oldest of the six is not listed.
Assert: entries longer than sixty characters are truncated with an ellipsis.

## Pasting a recent transcription

1. Dictate two utterances so both are listed.
2. Focus TextEdit at an empty line.
3. Open the menu bar menu and click the second entry.

Assert: that transcription is inserted at the cursor.
Assert: the list order is unchanged.
Assert: no new entry is added.

## Recent transcriptions clear on quit

1. Dictate several utterances.
2. Quit Overhear and open it again.
3. Open the menu bar menu.

Assert: **Last Transcriptions** is empty.

## Overlay appears with dictation

1. Confirm **Show overlay window while listening** is on.
2. Start dictation with TextEdit focused, the caret in an empty document.

Assert: a small bubble with a stop button appears just below the caret — the
same bubble the live preview draws in — `Specs/LivePreview.md`.
Assert: nothing appears in the top-right corner of the screen.
Assert: the button shows a microphone; moving the pointer onto it turns the
microphone into a stop square — its body shrinking into the square as its
cradle and stand draw away — and the disc behind it turns a shade brighter;
moving the pointer off turns both back.
Assert: speaking turns the stop button itself orange, its glyph white, and
sends a ring out from it the way the menu bar's dot does — no separate mark
and no label; the button stays where it was, and the bubble the same size.
Assert: once the preview has words, they appear after the button — same
height, the button where it was — so the bubble widens rather than moves.
Assert: after the pause, while the sentence is transcribed, the button's ring
draws inward instead, as the menu bar's does.
Assert: between sentences the button is grey with a black microphone, and
still.
Assert: with **Preview text while speaking** off, it stays on the pulsing
button alone while speaking, and after the pause the button draws its ring
inward with no words beside it.
Assert: once the text is inserted, it returns to the stop button.
Assert: the cancel word turns the stop button red, with a white square, and
shakes it side to side for about a second — no "Cancelled" label — in a bubble
a little wider than the button so the shake has room; then it is the grey stop
button again.
Assert: stopping dictation hides it.

## Overlay with no caret

1. Start dictation with a terminal focused.

Assert: the stop button appears centred at the top of the active screen, just
below the menu bar.
Assert: it moves under the caret when focus moves into a field that reports
one, and back to the top when focus leaves it.
Assert: in a password field it does not appear at all.

## Overlay at a fixed position

1. Set **Settings… → General → Overlay position** to **Top of the screen**.
2. Start dictation with TextEdit focused, and speak a long sentence.

Assert: the bubble appears centred just below the menu bar, wherever the caret
is, and stays there as the caret moves and the text scrolls.
Assert: a preview that wraps grows downwards from the top edge.

3. Set **Overlay position** to **Bottom of the screen** while dictating.

Assert: the bubble moves at once to the centre of the screen just above the
Dock — or above the bottom edge, with the Dock hidden or at the side.
Assert: a preview that wraps grows upwards, its bottom edge staying put.
Assert: in a password field it does not appear at either position.

## Overlay stop button

1. Start dictation so the stop button is showing, and say nothing.
2. Click it.

Assert: dictation stops.
Assert: the bubble disappears.
Assert: the application that had focus keeps it — the click does not bring
Overhear forward or move the caret.
Assert: the menu bar menu offers **Start Listening**.
Assert: its tooltip reads "Stop listening".

## Overlay stop button mid-utterance discards the sentence

1. Start dictation with TextEdit focused and say `ParagraphEn`.
2. While the bubble shows the mark or the preview, click the stop button,
   which has stayed at the bubble's left the whole time.
3. Do it again after the pause, while the sentence is being transcribed.

Assert: each click does what saying the cancel word does — nothing of the
sentence is inserted, the button turns red and shakes for about a second,
and dictation stays on, back at the stop button — `Specs/CancelWord.md`.
Assert: the next thing said is transcribed and inserted as usual.
Assert: its tooltip reads "Discard this sentence" while there is a sentence
to discard.

## Overlay takes clicks only for stop

1. Start dictation with TextEdit focused and say `ParagraphEn`.
2. While the bubble shows the mark or the preview, click on the text it
   covers, anywhere but the stop button.

Assert: the click reaches TextEdit.
Assert: a click on the stop button is the button's.

## Overlay stays above other windows

1. Start dictation in a full-screen application.

Assert: the bubble is visible over it.
Assert: it does not take focus from the application.

## Overlay is suppressed when the setting is off

1. Turn **Show overlay window while listening** off.
2. Start dictation and speak.

Assert: no stop button or mark appears.
Assert: the preview still appears while speaking, as long as **Preview text
while speaking** is on.
Assert: the menu bar icon still reflects each state.
