# Smart Alignment Humanizer (HDN)

A REAPER Lua script that humanizes MIDI timing and velocity in the active MIDI editor.
Unlike a plain random humanizer, it keeps notes that belong together (chords, overlapping
legato chains, notes that start together on different channels) moving together, so the
result sounds loose but not sloppy.

Changes are shown **live** while you move the sliders. Nothing is final until you press **Apply**.

## Requirements

- REAPER 6 or newer (needs Lua 5.3+ for `string.pack` and bit operators)
- Optional: [js_ReaScriptAPI](https://forum.cockos.com/showthread.php?t=212174) — centers the window and pins it on top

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
| **Time Drift** | How far notes can move. 10% ≈ ±3.5 ms … 140% ≈ ±60 ms, up to 280% (≈ ±121 ms). |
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
| **Bypass** | A/B the original vs. the preview. |
| **Last** | Recall the last applied settings. |
| **Reset** | Left: restore notes. Right: reset all settings to default. |
| **All Channels** | ON: work on all channels. OFF: only the channel shown in the editor. |
| **Split Ch.** | Explodes a merged multi-channel item into one track per channel, renames them from the item notes (`CH 1: [Track 5] Name`) and routes each back to its original track. |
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

Everything is in one file (~5,400 lines). The live engine is the `LP.*` block (≈ lines 2100–3340).
The older `run_humanizer()` / `humanize_mode_*()` functions are still in the file but are no longer called by the UI.
