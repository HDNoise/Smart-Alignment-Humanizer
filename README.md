# Smart Alignment Humanizer (HDN)

A REAPER Lua script that humanizes MIDI timing and velocity in the active MIDI editor.
Unlike a plain random humanizer, it keeps notes that belong together (chords, overlapping
legato chains, notes that start together on different channels) moving together, so the
result sounds loose but not sloppy.

Changes are shown **live** while you move the sliders. Nothing is final until you press **Apply**.

## Requirements

- REAPER 6 or newer (needs Lua 5.3+ for `string.pack` and bit operators)
- Optional: [js_ReaScriptAPI](https://forum.cockos.com/showthread.php?t=212174) — centers the window, pins it on top and gives focus back to the MIDI editor. The script also runs without it.

## Install

1. Copy `HDN_Smart Alignment Humanizer (Advanced Tool).lua` into your REAPER `Scripts` folder.
2. *Actions → Show action list → New action → Load ReaScript…* and pick the file.
3. Open a MIDI item in the MIDI editor, then run the action.

## Use

1. Select notes (or select none = whole take).
2. Move the sliders — the notes update in real time.
3. **Apply** to keep the result (one undo step). **Reset** (left-click) or closing the window throws the preview away.

## Controls

| Control | What it does |
|---|---|
| **Time Drift** | The most a note can move, in one of two units (see the `ms | note` switch). **ms**: 1 … 120 ms, the same at any tempo. **note**: steps from 1/1024 to 1/32, each also triplet (T) and dotted (D) — 18 steps, sorted by length. Follows the tempo; the row below shows what it is in ms at the current tempo (e.g. `1/64T = Max drift ±20.8 ms at 120 BPM`). |
| `ms | note` switch (left of the Bias bar) | Picks the Time Drift unit. Switching keeps about the same amount (20 ms → 1/64T at 120 BPM). Remembered, and saved with **Last**. |
| Swing knob (left of Time Drift) | Swing, off by default. **12 o'clock = 0% (off).** Turn right for swing: the second note of each pair moves later (50% → 60% of the pair, 100% → 70%). Turn left for **reverse swing**: that note moves earlier (-50% → 40%, -100% → 30%). Other notes stay. Applied before the random drift. Drag, wheel, double-click = 0%. **Right-click: swing length** 1/2, 1/4, 1/8 (default), 1/16, 1/32, each also dotted and triplet (remembered). |
| **Overlap & channel settings** (header) | Click to open/close the Reduction, Focus and Multichannel rows. Closed = simple randomizer: uses Focus **Free** + **Linked** and the window gets shorter; the header then reads `Focus: Free · Linked` and carries the overlap tick (`Fix overlaps`). Your hidden settings come back when you open it again. |
| **Reduction** | How much less the "protected" notes move (10–90%). |
| **Focus** | Which notes get the Reduction: **Lock** (chords/overlaps don't move at all), **Chain** (overlapping chains, in 4-note blocks), **Chord** (chords and overlaps), **Free** (no protection). |
| **Multichannel** | **Linked**: notes with the same start move together, across all channels. **Unlinked**: each note on its own. |
| **Velocity** | Center = off. Right = downbeat accents, left = offbeat accents. Each step = ±4 velocity. |
| Velocity knob | How strictly the downbeat/offbeat accent rule is followed (0 = pure random). |
| Right-click / wheel on velocity text | Random style: Natural, Groove, Expressive, Chaotic, True Random (affects velocity). |
| **Bias** bar | Pushes all notes early (left) or late (right). Double-click = center. |
| Overlap tick (next to Focus) | On Apply, trims note ends that run into the next note of the same channel by less than the Time Drift. |
| **Smart Zones** | ON: selected notes are grouped into zones (split by large gaps); only notes fully inside a zone are changed. OFF: only selected notes. |
| **Drift Seed / Vel. Seed** | Re-roll the timing or velocity random only. Moving sliders never re-rolls. |
| Small round button between them | Both seeds at once. |
| **Bypass** | A/B the original vs. the preview. |
| **Last** | Recall the settings of the last Apply: all sliders, Random behavior, both knobs, Bias and the overlap tick. |
| **Reset** | Left: restore notes. Right: reset all settings to default. |
| **All Channels** | ON: work on all channels. OFF: only the channel shown in the editor. |
| **Split Ch.** | Explodes a merged multi-channel item into one track per channel, renames them from the item notes (`CH 1: [Track 5] Name`) and routes each back to its original track. |
| **Show / Hover / Hide Info** (top-right) | Click to cycle. Show: all descriptions, button help after ~0.9 s. Hover: only the description of the row under the mouse, button help after ~1.8 s. Hide: no descriptions, no button help, tighter layout. |
| Scale (top-left) | UI size 85 / 100 / 125 / 150%. |
| Space / Esc / Ctrl+Z | Play-stop / clear time selection / undo (preview is cancelled first). |

## How it works (short)

- On first change the script takes a snapshot of the take's raw MIDI and makes one fixed random number per note.
- Each slider change only re-computes positions from that snapshot and writes the whole take back in one call (`MIDI_SetAllEvts`), so preview is fast and exact.
- Drift is a smoothed random walk (each note can only change so much from the previous one), so timing feels like a player, not noise.
- Same-pitch notes are kept from overlapping after the move, and a safety check re-inserts any note REAPER drops.
- If the take is edited outside the script during preview, the preview detaches and leaves the take alone.

Settings are saved with `SetExtState` under `SmartAlignmentHDN`.

## Code notes

Everything is in one file (~4,400 lines). The live engine is the `LP.*` block (≈ lines 1000–2270): it parses the take once, keeps one random value per note, and on every change recomputes the notes and writes the whole take back with one `MIDI_SetAllEvts`. The rest is the GUI (`main()` and its draw helpers).
