--[[===========================================================================
   HDN Humanizer Engine  —  Precision Timing Architecture (2026)

   Core Systems:
     • Smart Alignment Engine (Multichannel Timing Cohesion)
     • RM Drift Model (Segment-Based, Directionally Smoothed)
     • LOCK Precision Mode (Zero-Shift Overlap Stabilization)
     • Strict Focus-Zone Selection (Context-Aware Drift Targeting)
     • Smart Note-Cluster Selection (Adaptive Chain Recognition)
     • Chord Intelligence Mode (Harmonic Group Timing Logic)
     • Free-Mode Timing (Linked & Unlinked Variants)
     • Bias Curve Integration (Musical Timing Skew)
     • Velocity Shaping Engine (Dynamic Performance Modeling)

   Architectural Features:
     • 4-Note Segment Drift Blocks with Leader/Follower Mapping
     • Global Time-Map Resolution for Cross-Channel Alignment
     • Overlap-Aware Drift Reduction (RM/LOCK Hybrid Logic)
     • Multichannel Drift Cohesion with Priority Scoring
     • Zero-Drift Enforcement for LOCK (Linked & Unlinked)
     • Full-Drift Preservation for Single‑Note Events
     • High-Resolution PPQ Drift Scaling (Strength-Adaptive)
     • Cleaned & Refined Core — No Legacy Advanced Engine

   Status: Fully Operational • Optimized • Stable
===========================================================================]]--

local scale = tonumber(reaper.GetExtState("SmartAlignmentHDN", "gui_scale")) or 1.0
if scale < 0.85 then scale = 1.0 end
local function getScaled(val) return math.floor(val * scale) end
local scaleDebounce = 0
-- "Overlap & channel settings" section (Reduction / Focus / Multichannel) can be collapsed.
-- Collapsed = simple single-channel randomizer: the engine uses Focus: Free + Multichannel: Linked
-- (the hidden slider values are kept and come back when the section is opened again).
advCollapsed = (reaper.GetExtState("SmartAlignmentHDN", "advCollapsed") == "1")
local ADV_HEADER_H = 24                         -- height of the section header row (unscaled px)
local function winH()                           -- window height for the current scale + section state
  return getScaled(436 + ADV_HEADER_H) - (advCollapsed and 9 * getScaled(21) or 0)
end
-- INFO MODE (top-right button cycles through it):
--   1 = Show Info  : every description is shown
--   2 = Hover Info : only the description of the control under the mouse is shown
--   3 = Hide Info  : no descriptions (compact layout)
-- showDescriptions stays as "layout with descriptions" (modes 1 and 2) for the rest of the code.
INFO_LABELS = { "Show Info", "Hover Info", "Hide Info" }
infoMode, showDescriptions = 1, true
function infoMode_load()
  local m = tonumber(reaper.GetExtState("SmartAlignmentHDN", "infoMode"))
  if not m or m < 1 or m > 3 then                 -- older versions only stored show / hide
    m = (reaper.GetExtState("SmartAlignmentHDN", "showDescriptions") == "0") and 3 or 1
  end
  infoMode, showDescriptions = m, (m ~= 3)
end
function infoMode_save()
  reaper.SetExtState("SmartAlignmentHDN", "infoMode", tostring(infoMode), true)
  reaper.SetExtState("SmartAlignmentHDN", "showDescriptions", showDescriptions and "1" or "0", true)
end
smartZonesEnabled = smartZonesEnabled or false
local suppressClose = false   -- prevents script exit after menu
local menuWasOpen = false
local menuCooldown = 0   -- frames to ignore char<0 after menu
local exitCounter = 0   -- count consecutive char<0 frames before exiting
resolveOverlaps = resolveOverlaps or false
------------------------------------------------------
suppressHoverOneFrame = false
suppressHoverUntilMouseLeaves = false
-- HOVER DELAY SYSTEM (GLOBAL STATE)
local firstHoverDelay = 1.8        -- Initial hover delay
local repeatHoverDelay = 3.95      -- Delay for subsequent hovers
local isFirstHover = true          -- Tracks first‑hover state
local lastActiveButton = nil
local hoverStartTime = 0
local hoverEndTime = 0
local hoverDelayOut = 0.316
local lastHoverButton = nil
local showHover = false
-- close any open hover overlay (every button click does this first)
local function resetHover()
  suppressHoverOneFrame = true
  showHover, activeKey, activeButton = false, nil, nil
  lastHoverButton, lastActiveButton = nil, nil
  hoverStartTime = reaper.time_precise()
  hoverEndTime   = reaper.time_precise()
end

local function isMouseInRect(r)
    return gfx.mouse_x >= r.x and gfx.mouse_x <= r.x + r.w
       and gfx.mouse_y >= r.y and gfx.mouse_y <= r.y + r.h
end

local applyFlash = 0
local applyFlashPhase = 0
local applyFlashVisible = false
local seedArmed = false
-- Last button animation state
local lastAnimActive   = false
local lastAnimProgress = 0.0   -- 0.0 → 1.0
local lastAnimDuration = 0.38   -- In seconds (e.g., 0.18 → 180 ms)
local lastAnimStartTime = 0.0
local function trigger_last_anim()
  lastAnimActive    = true
  lastAnimProgress  = 0.0
  lastAnimStartTime = reaper.time_precise()
end
local function update_last_anim()
  if not lastAnimActive then return end
  local now = reaper.time_precise()
  local t = (now - lastAnimStartTime) / lastAnimDuration
  if t >= 1.0 then
    t = 1.0
    lastAnimActive = false
  end
  lastAnimProgress = t
end
-- INITIAL SETTINGS
local savedState = reaper.GetExtState("SmartAlignmentHDN", "smartZonesEnabled")
local smartZonesEnabled
if savedState == "" then
    smartZonesEnabled = true  -- Enabled on first launch
else
    smartZonesEnabled = (savedState == "1")
end

local InfoText = {
    apply = {
        title = "Apply",
        lines = {
			"Apply current settings and commit changes.",
			"Saves the committed parameters to Last.",
        }
    },

    seed = {
        title = "Vel.\nSeed",
        lines = {
			"Re‑rolls only the Velocity random.",
			"Note positions stay as they are.",
        }
    },

    driftseed = {
        title = "Drift\nSeed",
        lines = {
			"Re‑rolls only the Time Drift random.",
			"Velocities stay as they are.",
        }
    },

    reset = {
        title = "Reset",
        lines = {
			"Left‑click discards the preview changes.",
			"Right‑click: defaults, again: previous settings.",
        }
    },

    last = {
        title = "Last",
        lines = {
            "Recalls the last applied settings,",
			"including knobs, Bias and Fix overlaps.",
        }
    },

    all_channels = {
        title = "All Channels:",
        lines = {
			"ON: Processes all MIDI channels together",
			"OFF: Pick a channel → Humanize → Apply",
        }
    },

    split = {
        title = "Split Channels:",
        lines = {
            "Extracts MIDI channels into separate tracks",
        }
    },
}

InfoText["smart_zones_tip"] = {
    title = "",
    lines = {
		"Smart Zones: ON",
		" ",
		"●  Groups selected notes into zones",
		"●  Notes starting outside a zone are excluded",
		"●  Only notes inside boundaries belong to the zone",
		"●  Splits zones only when a gap justifies it",
		" ",
		" ",
		"Smart Zones: OFF",
		" ",
		"●  Processes only the selected notes",
		" ",
		" ",
		" ",
		" ",
		"ON → Zone‑based processing",
        "OFF → Selection‑only processing"
    }
}

-- RANDOM MODES (ADDED)
-- ===========================

MODE_NATURAL     = 1
MODE_GROOVE      = 2
MODE_EXPRESSIVE  = 3
MODE_CHAOTIC     = 4
MODE_TRUE_RANDOM = 5

currentRandomMode = MODE_NATURAL

local randomModeLabels = {
  [MODE_NATURAL]     = "Natural - Smooth, subtle variation",
  [MODE_GROOVE]      = "Groove - Rhythmic, directional motion",
  [MODE_EXPRESSIVE]  = "Expressive - Musical, dynamic variation",
  [MODE_CHAOTIC]     = "Chaotic - Wild, unpredictable movement",
  [MODE_TRUE_RANDOM] = "True Random - Pure unshaped randomness"
}

--  STABLE DATA + CHORDS MODE
-- ===========================

local strength_desc = {
  [0]  = "Timing humanization is disabled",   -- other steps: see the Time Drift row description
}

-- Reduction slider: 9 steps (0..8) = 10% .. 90% reduction.  The map holds the share of Time Drift
-- that overlapped notes KEEP:  step 0 -> 90% (only 10% reduction) ... step 8 -> 10% (90% reduction).
local reduction_desc = {}
for i = 0, 8 do
  reduction_desc[i] = string.format("Overlapped notes receive %d%% of Time Drift", (9 - i) * 10)
end

-- NEW ORDER: Lock, Chain, Chords, Free
local overlap_desc = {
  [0] = "Chords & Overlaps locked — Others full Time Drift",
  [1] = "Overlapping Note Chains (up to 4) receive Reduction",
  --[1] = "Overlapping notes use specific Reduction Mode strength",
  [2] = "Chords & Overlaps receive Reduction",
  [3] = "No Reduction: all notes get full Time Drift"
}

local multi_desc = {
  [0] = "Notes are humanized independently\nPer‑channel processing",
  [1] = "Notes with same start time move together\nAll channels are processed"
}

-- Velocity slider: 0..20, centre 10 = Off.  Each step = ±4 velocity (so ±5 = old "Heavy", ±10 = double).
local velocity_levels, velocity_desc_info = {}, {}
do
  local names = { "Subtle", "Natural", "Obvious", "Very obv.", "Heavy",
                  "Strong", "Very str.", "Intense", "Extreme", "Max" }
  local descs = { "Very slight velocity variations", "Balanced dynamic movement",
                  "Noticeable dynamic changes", "Wide dynamic range", "Full expressive velocity drift" }
  for idx = 0, 20 do
    local d = math.abs(idx - 10)
    if d == 0 then
      velocity_levels[idx]    = "Off"
      velocity_desc_info[idx] = "Velocity humanization is disabled"
    else
      velocity_levels[idx]    = names[d]
      velocity_desc_info[idx] = (descs[d] or string.format("Beyond full range: up to ±%d velocity", d * 4))
        .. ((idx < 10) and " (Offbeat Emphasis)" or " (Downbeat Emphasis)")
    end
  end
end

local velocityColors = {
  [1] = {0.137255, 0.513725, 0.901961, 1},
  [2] = {0.098039, 0.470588, 0.886275, 1},
  [3] = {0.286275, 0.411765, 0.929412, 1},
  [4] = {0.603922, 0.313725, 0.847059, 1},
  [5] = {0.917647, 0.149020, 0.329412, 1}
}

modeColors = {
    Natural    = {0.45,0.89,0.44,1},
    Groove     = {0.22,0.70,1.03,1},
    Expressive = {0.79,0.52,0.95,1},
    Chaotic    = {0.92,0.69,0.29,1},
    Random     = {1.00,0.35,0.21,1},
}

local reduction_map = {}
for i = 0, 8 do reduction_map[i] = (9 - i) / 10 end

local warningRed = {1, 0.1, 0.2, 1}
local defaultBlue = {0.643137, 0.678431, 0.713725, 1}

local reductionColors = {}
do
  local base = {
    {0.098039, 0.470588, 0.886275, 1}, {0.239216, 0.431373, 0.909804, 1},
    {0.411765, 0.364706, 0.917647, 1}, {0.643137, 0.301961, 0.823529, 1},
    {0.917647, 0.149020, 0.329412, 1}
  }
  for i = 0, 8 do
    local t = i / 2
    local k = math.floor(t)
    local f = t - k
    local c1, c2 = base[k + 1], base[math.min(k + 2, 5)]
    reductionColors[i] = {
      c1[1] + (c2[1] - c1[1]) * f, c1[2] + (c2[2] - c1[2]) * f, c1[3] + (c2[3] - c1[3]) * f, 1
    }
  end
end

local strengthColors = {
  [0]  = defaultBlue,
  [1]  = {0.3686, 0.6078, 0.8392, 1},
  [2]  = {0.2667, 0.5725, 0.8745, 1},
  [3]  = {0.1804, 0.5333, 0.8824, 1},
  [4]  = {0.1255, 0.4980, 0.8941, 1},
  [5]  = {0.0980, 0.4745, 0.8863, 1},
  [6]  = {0.2549, 0.4353, 0.9020, 1},
  [7]  = {0.4235, 0.3804, 0.8980, 1},
  [8]  = {0.5725, 0.3412, 0.8627, 1},
  [9]  = {0.6902, 0.2941, 0.7843, 1},
  [10] = {0.917647, 0.149020, 0.329412, 1},
  [11] = {0.927647, 0.139020, 0.319412, 1},
  [12] = {0.937647, 0.129020, 0.309412, 1},
  [13] = {0.947647, 0.119020, 0.299412, 1},
  [14] = {0.957647, 0.109020, 0.289412, 1}
}

-- Extended ranges (Time Drift 150–280%, Velocity 6–10): red keeps heating up towards orange
local HOT_COLOR = {1.0, 0.55, 0.15, 1}
local function lerp_color(a, b, t)
  return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, 1 }
end
function strength_color(v)
  if v <= 14 then return strengthColors[v] end
  return lerp_color(strengthColors[14], HOT_COLOR, (v - 14) / 14)
end
function velocity_color(dist)
  if dist <= 5 then return velocityColors[dist] end
  return lerp_color(velocityColors[5], HOT_COLOR, (dist - 5) / 5)
end

--------------- SMART ZONES ---------------
-- ============================================================
-- ELASTIC LINEAR THRESHOLD ENGINE FOR ZONES
-- Linear scaling + extrapolation + extreme limit
-- ============================================================

local minMultiplier = 0.25
local maxMultiplier = 6
local extremeLimitFactor = 512

-- Returns PPQ length of one whole note (1/1) based on project tempo
local function GetWholeNotePPQ(take)
    -- Beat 0 time
    local t0 = reaper.TimeMap2_beatsToTime(0, 0)
    -- Beat 1 time
    local t1 = reaper.TimeMap2_beatsToTime(0, 1)

    -- Convert both to PPQ using the SAME take
    local ppq0 = reaper.MIDI_GetPPQPosFromProjTime(take, t0)
    local ppq1 = reaper.MIDI_GetPPQPosFromProjTime(take, t1)

    local ppqPerBeat = ppq1 - ppq0
    return ppqPerBeat * 4  -- whole note = 4 beats
end

local function GetElasticMultiplier(take, maxDur)
    local wholePPQ = GetWholeNotePPQ(take)
    local factor = wholePPQ / maxDur

    -- EXTREME LIMIT
    if factor > extremeLimitFactor then
        factor = extremeLimitFactor
    end

    -- ================================
    -- NEW HYBRID ENGINE:
    -- Linear for factor >= 1  (1/1 and smaller notes)
    -- Extreme rule for factor < 1 (2/1, 4/1, 8/1...)
    -- ================================

    if factor >= 1 then
        -- LINEAR REGION (unchanged)
        local slope = (maxMultiplier - minMultiplier) / (64 - 1)
        return minMultiplier + slope * (factor - 1)
    else
        -- EXTREME REGION (ONLY for durations >= 1/1)
        -- threshold = duration / 8
        -- so multiplier must be 1/8
        local expo = 1/8
        return expo
    end
end

local function ComputeElasticThreshold(take, curLast, curr)
    local d1 = curLast.dur
    local d2 = curr.dur

    local maxDur = math.max(d1, d2)
    local minDur = math.min(d1, d2)

    -- ================================
    -- OPPOSITE ADAPTIVE LINEAR WEIGHTING
    -- Reference points:
    -- similarity = 1.0   → weightBig = 1.0
    -- similarity = 1/64  → weightBig = 0.5
    -- ================================

    local similarity = minDur / maxDur

    local simAt1   = 1.0
    local simAt64  = 1/64
    local wAt1     = 1.0
    local wAt64    = 0.05

    -- Linear slope between the two reference points
    local slope = (wAt64 - wAt1) / (simAt64 - simAt1)

    -- Linear mapping + extrapolation
    local weightBig = wAt1 + slope * (similarity - simAt1)

    -- Weighted effective duration
    local effectiveDur = weightBig * maxDur + (1 - weightBig) * minDur

    -- Pass effective duration into the elastic multiplier engine
    local multiplier = GetElasticMultiplier(take, effectiveDur)

    return multiplier * effectiveDur
end

-- SPLIT LOGIC
-- ===========================
function execute_split_logic(item)

  -- Read notes from the merged item
  local _, notes = reaper.GetSetMediaItemInfo_String(item, "P_NOTES", "", false)

  -- Parse channel → name mapping
  local nameMap = {}
  for line in notes:gmatch("[^\r\n]+") do

    -- Match: CH 1: [Track 5] Synth MELODY 1
    local ch_num, ch_name =
      line:match("[Cc][Hh]%s*(%d+)%s*[:%-]%s*(.*)")

    -- Fallback: CHANNEL 1: Something
    if not ch_num then
      ch_num, ch_name =
        line:match("[Cc][Hh][Aa][Nn][Nn][Ee][Ll]%s*(%d+)%s*[:%-]%s*(.*)")
    end

    if ch_num and ch_name then
      -- Trim whitespace
      ch_name = ch_name:gsub("^%s*(.-)%s*$", "%1")
      nameMap[tonumber(ch_num)] = ch_name
    end
  end

  -- If no mapping found, ask user
  if next(nameMap) == nil then
    local resp = reaper.ShowMessageBox(
      "No Track Names in MIDI Item Notes Detected.\n\nStill want to continue?",
      "Smart Alignment Assistant",
      4
    )
    if resp ~= 6 then return end
  end

  -- Begin split
  reaper.Undo_BeginBlock()
  reaper.SelectAllMediaItems(0, false)
  reaper.SetMediaItemSelected(item, true)

  -- Explode by channel
  reaper.Main_OnCommand(40894, 0)

-- Rename exploded tracks + items + takes
for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local ok, tr_name = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)

    -- Detect exploded tracks: [chan X]
    if ok and tr_name:lower():match("%[chan%s*%d+]$") then

        -- Get first item to detect channel
        local it = reaper.GetTrackMediaItem(tr, 0)
        if it then
            local tk = reaper.GetActiveTake(it)
            if tk and reaper.TakeIsMIDI(tk) then

                local _, noteCount = reaper.MIDI_CountEvts(tk)
                if noteCount > 0 then

                    -- Read channel from first note
                    local _, _, _, _, _, chan =
                        reaper.MIDI_GetNote(tk, 0)

                    local ch_num = chan + 1
                    local finalName = nameMap[ch_num] or ("Unnamed " .. ch_num)
                    local newName = "Ch " .. ch_num .. ": " .. finalName

                    -- Rename track
                    reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", newName, true)

                    -- Rename ALL items + takes inside this track
                    local item_count = reaper.GetTrackNumMediaItems(tr)

                    for ii = 0, item_count - 1 do
                        local it2 = reaper.GetTrackMediaItem(tr, ii)
                        if it2 then
                            -- Item name
                            reaper.GetSetMediaItemInfo_String(it2, "P_NAME", newName, true)

                            -- Take name
                            local take2 = reaper.GetActiveTake(it2)
                            if take2 then
                                reaper.GetSetMediaItemTakeInfo_String(take2, "P_NAME", newName, true)
                            end
                            ------------------------------------------------------------
                            -- REMOVE NOTES / COMMENTS FROM EXPLODED ITEMS
                            ------------------------------------------------------------
                            reaper.GetSetMediaItemInfo_String(it2, "P_NOTES", "", true)
                        end
                    end

                    ------------------------------------------------------------
                    -- FORCE ALL NOTES TO CHANNEL 1 (AFTER RENAME)
                    ------------------------------------------------------------
                    for ii = 0, item_count - 1 do
                        local it2 = reaper.GetTrackMediaItem(tr, ii)
                        if it2 then
                            local take2 = reaper.GetActiveTake(it2)
                            if take2 and reaper.TakeIsMIDI(take2) then

                                local _, noteCount2 = reaper.MIDI_CountEvts(take2)

                                for n = 0, noteCount2 - 1 do
                                    local ok, sel, muted, startppq, endppq, chan, pitch, vel =
                                        reaper.MIDI_GetNote(take2, n)

                                    -- Set channel to 0 (Channel 1)
                                    reaper.MIDI_SetNote(
                                        take2, n, sel, muted,
                                        startppq, endppq,
                                        0,      -- <<< CHANNEL 1
                                        pitch, vel,
                                        true
                                    )
                                end

                                reaper.MIDI_Sort(take2)
                            end
                        end
                    end
                    ------------------------------------------------------------
                end
            end
        end
    end
end

------------------------------------------------------------
-- ROUTING REBUILD AFTER SPLIT (Exploded → Original Tracks)
------------------------------------------------------------

-- Re-read P_NOTES to extract channel → original track number
local _, notes2 = reaper.GetSetMediaItemInfo_String(item, "P_NOTES", "", false)
local routeMap = {}

for line in notes2:gmatch("[^\r\n]+") do
    -- Match: CH X: [Track Y] NAME...
    local ch, trnum = line:match("[Cc][Hh]%s*(%d+)%s*:%s*%[T[rR][aA][cC][kK]%s*(%d+)%]")
    if ch and trnum then
        routeMap[tonumber(ch)] = tonumber(trnum)
    end
end

-- Identify merged track (parent of the merged item)
local merged_track = reaper.GetMediaItem_Track(item)

-- Remove ALL sends from merged track
local send_count = reaper.GetTrackNumSends(merged_track, 0)
for s = send_count - 1, 0, -1 do
    reaper.RemoveTrackSend(merged_track, 0, s)
end

-- Re-enable master send on merged track
reaper.SetMediaTrackInfo_Value(merged_track, "B_MAINSEND", 1)

------------------------------------------------------------
-- Collect exploded tracks (so we process each ONCE)
------------------------------------------------------------
local explodedTracks = {}

for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local ok, tr_name = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)

    -- Detect exploded tracks: "Ch X: ..."
    local ch_num = tr_name:match("^%s*[Cc][Hh]%s*(%d+)%s*:")
    if ch_num then
        table.insert(explodedTracks, { track = tr, ch = tonumber(ch_num) })
    end
end

------------------------------------------------------------
-- Create new sends: Exploded Track → Original Track (ONCE)
------------------------------------------------------------
for _, info in ipairs(explodedTracks) do
    local tr = info.track
    local ch_num = info.ch

    -- Find original track number from routeMap
    local orig_trnum = routeMap[ch_num]
    if orig_trnum then
        local original = reaper.GetTrack(0, orig_trnum - 1)
        if original then

            -- Disable master send on exploded track
            reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 0)

            -- Create send: exploded → original
            local sendIdx = reaper.CreateTrackSend(tr, original)

            -- AUDIO OFF
            reaper.SetTrackSendInfo_Value(tr, 0, sendIdx, "I_SRCCHAN", -1)

            -- MIDI ALL → CH1 (ή ALL→ALL όπως το βλέπεις, αλλά τα notes είναι ήδη ch1)
            reaper.SetTrackSendInfo_Value(tr, 0, sendIdx, "I_MIDIFLAGS", 0)
        end
    end
end

reaper.Undo_EndBlock("Explode and Auto-Rename", -1)
gfx.quit()
reaper.MIDIEditor_LastFocused_OnCommand(2, false)
end

-- TIME DRIFT MODES (the [ ms | note ] switch on the Bias row)
--   "ms"   : max drift in milliseconds, the same at any tempo        (values.strength = index in DRIFT_MS)
--   "note" : max drift as a note length, follows the tempo, in steps (values.strength = index in DRIFT_NOTE_QN)
-- 0 = Off in both modes.
DRIFT_MS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 16, 18, 20, 23, 26, 30, 35, 40, 45, 50, 60, 70, 80, 90, 100, 120 }
DRIFT_MS_DEFAULT = 15                                          -- 20 ms (the old default was 50% = 20.9 ms)
DRIFT_NOTE_QN, DRIFT_NOTE_LABEL, DRIFT_NOTE_NAME = {}, {}, {}  -- quarter notes / "1/64T" / "1/64 triplet"
do  -- 1/1024 ... 1/32, each straight, dotted (x 1.5) and triplet (x 2/3), sorted by length
  local list = {}
  for _, div in ipairs({ 1024, 512, 256, 128, 64, 32 }) do
    local qn, n = 4 / div, "1/" .. div
    list[#list + 1] = { qn * 2 / 3, n .. "T", n .. " triplet" }
    list[#list + 1] = { qn,         n,        n }
    list[#list + 1] = { qn * 1.5,   n .. "D", n .. " dotted" }
  end
  table.sort(list, function(a, b) return a[1] < b[1] end)
  for k, e in ipairs(list) do DRIFT_NOTE_QN[k], DRIFT_NOTE_LABEL[k], DRIFT_NOTE_NAME[k] = e[1], e[2], e[3] end
end
-- old saved "%" step (0..28) -> nearest ms step (for settings saved by older versions)
function drift_old_pct_to_ms(s)
  s = tonumber(s) or 0
  if s <= 0 then return 0 end
  local ms = (0.10 + ((s - 1) / 13) * 1.6142857) * 35
  local best, bd = 1, math.huge
  for k, v in ipairs(DRIFT_MS) do local d = math.abs(math.log(v / ms)) if d < bd then best, bd = k, d end end
  return best
end

-- GUI STATE & PERSISTENCE
-- ===========================
local values = {
  strength = DRIFT_MS_DEFAULT,
  driftMode = (reaper.GetExtState("SmartAlignmentHDN", "driftMode") == "note") and "note" or "ms",
  reductionMode = 4,
  overlapMode = 1,
  multichannel = 1,
  velocity = 10,
  accent = 100,
  swing = 0,   -- -100..100 %, off by default (swing knob next to Time Drift; below 0 = reverse swing)
  swingDiv = nil,   -- swing length, index in SWING_DIVS (loaded below)
  randomMode = MODE_NATURAL,
  bias = 0  -- -100% .. 100%
}

values.bias = values.bias or 0

local allChannelsTick = true

-- KEEP MIDI EDITOR CHANNEL FILTER ACROSS UNDO
-- REAPER resets the editor's channel filter to "All" when an undo reloads
-- the take. If "All Channels" is unticked, remember the editor's channel
-- before the undo and re-apply "Show only channel N" right after it.
local function with_channel_filter_kept(fn)
  local ch = nil
  if not allChannelsTick then
    ch = 0
    local ed = reaper.MIDIEditor_GetActive()
    if ed then
      local v = reaper.MIDIEditor_GetSetting_int(ed, "default_note_chan")
      if v and v >= 0 and v <= 15 then ch = v end
    end
  end
  fn()
  if ch then
    reaper.MIDIEditor_LastFocused_OnCommand(40218 + ch, false)
  end
end

function save_last_values()
  local K = "SmartAlignmentHDN"
  -- last 7th number = format version (v2: velocity 0..20, v3: reduction 0..8, v4: Time Drift in ms / note steps)
  reaper.SetExtState(K, "last_values", string.format("%d,%d,%d,%d,%d,%d,%d", values.strength, values.reductionMode,
    values.overlapMode, values.multichannel, values.velocity, currentRandomMode, 4), true)
  reaper.SetExtState(K, "bias", tostring(values.bias or 0), true)
  reaper.SetExtState(K, "swing", tostring(values.swing or 0), true)
  reaper.SetExtState(K, "resolveOverlaps", resolveOverlaps and "1" or "0", true)
  infoMode_save()
end

-- SWING LENGTH (right-click on the Swing knob): the note value that is swung
-- each length straight, dotted (x 1.5) and triplet (x 2/3): 1/2, 1/2D, 1/2T, 1/4, ... 1/32T
SWING_DIVS, SWING_LABELS, SWING_NAMES = {}, {}, {}        -- quarter notes / short label / menu text
do
  local base, names = { 2, 1, 0.5, 0.25, 0.125 }, { "1/2", "1/4", "1/8", "1/16", "1/32" }
  for k = 1, 5 do
    local i = (k - 1) * 3
    SWING_DIVS[i + 1], SWING_LABELS[i + 1], SWING_NAMES[i + 1] = base[k],         names[k],       names[k]
    SWING_DIVS[i + 2], SWING_LABELS[i + 2], SWING_NAMES[i + 2] = base[k] * 1.5,   names[k] .. "D", names[k] .. " dotted"
    SWING_DIVS[i + 3], SWING_LABELS[i + 3], SWING_NAMES[i + 3] = base[k] * 2 / 3, names[k] .. "T", names[k] .. " triplet"
  end
end
local SWING_DEFAULT = 7                                     -- 1/8
local function swingDivIndex()
  local d = tonumber(values.swingDiv) or SWING_DEFAULT
  return (d >= 1 and d <= #SWING_DIVS) and math.floor(d) or SWING_DEFAULT
end
do  -- saved length ("swingLen"); older versions saved only straight lengths 1..5 as "swingDiv"
  local v = tonumber(reaper.GetExtState("SmartAlignmentHDN", "swingLen"))
  if not v then
    local old = tonumber(reaper.GetExtState("SmartAlignmentHDN", "swingDiv"))
    v = old and (old >= 1 and old <= 5) and (math.floor(old) - 1) * 3 + 1 or nil
  end
  values.swingDiv = v or SWING_DEFAULT
end
local function saveSwingLen()
  reaper.SetExtState("SmartAlignmentHDN", "swingLen", tostring(swingDivIndex()), true)
end

-- Time Drift helpers
local function driftMax() return (values.driftMode == "note") and #DRIFT_NOTE_QN or #DRIFT_MS end
-- tempo shown in note mode: at the start of the item in the MIDI editor, else at the edit cursor
function drift_bpm()
  local t = reaper.GetCursorPosition()
  local ed = reaper.MIDIEditor_GetActive()
  local take = ed and reaper.MIDIEditor_GetTake(ed)
  if take and reaper.ValidatePtr2(0, take, "MediaItem_Take*") then
    local item = reaper.GetMediaItemTake_Item(take)
    if item then t = reaper.GetMediaItemInfo_Value(item, "D_POSITION") end
  end
  local bpm = reaper.TimeMap_GetDividedBpmAtTime(t)
  return (bpm and bpm > 0) and bpm or 120
end
-- max drift of step v in ms (note mode: at the given tempo)
function drift_ms_of(v, mode, bpm)
  if not v or v <= 0 then return 0 end
  if (mode or values.driftMode) == "note" then
    return DRIFT_NOTE_QN[math.min(v, #DRIFT_NOTE_QN)] * 60000 / (bpm or drift_bpm())
  end
  return DRIFT_MS[math.min(v, #DRIFT_MS)]
end
local function saveDriftMode()
  reaper.SetExtState("SmartAlignmentHDN", "driftMode", values.driftMode or "ms", true)
end
-- switch mode; the drift moves to the nearest step of the other mode (same ms at the current tempo)
local function setDriftMode(mode)
  if mode == values.driftMode then return end
  local bpm = drift_bpm()
  local ms = drift_ms_of(values.strength, values.driftMode, bpm)
  values.driftMode = mode
  if ms > 0 then
    local best, bd = 1, math.huge
    for k = 1, driftMax() do
      local d = math.abs(math.log(drift_ms_of(k, mode, bpm) / ms))
      if d < bd then best, bd = k, d end
    end
    values.strength = best
  end
  saveDriftMode()
end

-- FULL VERSION (Last button)
-- ===========================
-- LAST SNAPSHOT: everything "Last" brings back, written ONLY by Apply.
-- (sliders, Random behavior, Accent + Swing knobs, Bias and the "Corrects overlaps" tick)
function save_last_snapshot()
  local str = string.format("4;%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d",
    values.strength or DRIFT_MS_DEFAULT, values.reductionMode or 4, values.overlapMode or 1, values.multichannel or 1,
    values.velocity or 10, currentRandomMode or MODE_NATURAL, values.accent or 100, values.swing or 0,
    math.floor((values.bias or 0) + 0.5), resolveOverlaps and 1 or 0, swingDivIndex(),
    (values.driftMode == "note") and 1 or 0)
  reaper.SetExtState("SmartAlignmentHDN", "last_snapshot", str, true)
end

local function load_last_snapshot()
  local str = reaper.GetExtState("SmartAlignmentHDN", "last_snapshot")
  local ver, body = str:match("^(%d+);(.*)$")
  local f = {}
  for v in (body or ""):gmatch("%-?%d+") do f[#f + 1] = tonumber(v) end
  if not ((ver == "1" and #f == 10) or ((ver == "2" or ver == "3") and #f == 11) or (ver == "4" and #f == 12)) then return false end
  if ver ~= "4" then f[1] = drift_old_pct_to_ms(f[1]) end    -- v1..v3: Time Drift was a % step
  if ver == "2" and f[11] then f[11] = (math.max(1, math.min(5, f[11])) - 1) * 3 + 1 end   -- v2: straight lengths only
  local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
  values.driftMode     = (f[12] == 1) and "note" or "ms"
  values.strength      = clamp(f[1], 0, driftMax())
  saveDriftMode()
  values.reductionMode = clamp(f[2], 0, 8)
  values.overlapMode   = clamp(f[3], 0, 3)
  values.multichannel  = clamp(f[4], 0, 1)
  values.velocity      = clamp(f[5], 0, 20)
  currentRandomMode    = clamp(f[6], MODE_NATURAL, MODE_TRUE_RANDOM)
  values.randomMode    = currentRandomMode
  values.accent        = clamp(f[7], 0, 100)
  values.swing         = clamp(f[8], -100, 100)
  values.bias          = clamp(f[9], -100, 100)
  resolveOverlaps      = (f[10] == 1)
  if f[11] then
    values.swingDiv = clamp(f[11], 1, #SWING_DIVS)
    saveSwingLen()
  end
  return true
end

function load_last_values_full()
  if load_last_snapshot() then          -- normal case: everything from the last Apply
    infoMode_load()
    return
  end
  -- fallback (nothing applied with this version yet): older saved keys
  local str = reaper.GetExtState("SmartAlignmentHDN", "last_values")
  if str ~= "" then
    local s, r, o, m, v, rm, ver =
      str:match("(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),?(%d*)")
    if s then
      values.driftMode     = "ms"
      values.strength      = (ver == "4") and math.min(tonumber(s), #DRIFT_MS) or drift_old_pct_to_ms(s)
      saveDriftMode()
      values.reductionMode = tonumber(r)
      values.overlapMode   = tonumber(o)
      values.multichannel  = tonumber(m)
      values.velocity      = tonumber(v)
      if ver == "" then
        values.velocity = values.velocity + 5      -- legacy 0..10 slider -> same strength on the 0..20 slider
      end
      if ver ~= "3" and ver ~= "4" then
        values.reductionMode = values.reductionMode + 4   -- old 50..90% steps -> same % on the 10..90% slider
      end
      if rm then
        currentRandomMode = tonumber(rm)
        values.randomMode = currentRandomMode
      end
    end
  end
  local b = tonumber(reaper.GetExtState("SmartAlignmentHDN", "bias"))
  if b then values.bias = math.max(-100, math.min(100, b)) end
  local sw = tonumber(reaper.GetExtState("SmartAlignmentHDN", "swing"))
  values.swing = sw and math.max(-100, math.min(100, sw)) or 0

  -- LOAD SHOW / HOVER / HIDE INFO STATE
  ------------------------------------------------------------
  infoMode_load()
    -- LOAD RESOLVE OVERLAPS STATE
  ------------------------------------------------------------
  local ro = reaper.GetExtState("SmartAlignmentHDN", "resolveOverlaps")
  if ro ~= "" then
      resolveOverlaps = (ro == "1")
  end

end

-- startup: only the Random behavior of the last saved settings is loaded
function load_last_values()
  local rm = reaper.GetExtState("SmartAlignmentHDN", "last_values"):match("%d+,%d+,%d+,%d+,%d+,(%d+)")
  if rm then
    currentRandomMode = tonumber(rm)
    values.randomMode = currentRandomMode
  end
end

-- ORDER OF BLOCKS
------------------------------------------------------------
local infoOrder = {
    "apply",
    "driftseed",
    "seed",
    "reset",
    "last",
    "all_channels",
    "split"
}

-- FULL INFO LIST PANEL (FINAL VERSION)
------------------------------------------------------------
local function drawFullInfoList(activeKey)
    local padding   = getScaled(10)
    local spacing   = getScaled(10)
    local lineSpace = getScaled(15.75)
    local dummyW    = getScaled(55) * 0.90
    local dummyH    = getScaled(24) * 0.90
    gfx.setfont(1, fontFace, getScaled(OverlayUI.fontSize))              -- normal
    gfx.setfont(2, "Arial", getScaled(OverlayUI.fontSize + 1.25))         -- bold ONLY for labels
    local startX = getScaled(20)
    local startY = getScaled(40)

	-- DO NOT DRAW ANY OVERLAY UNTIL HOVER DELAY HAS PASSED
	------------------------------------------------------------
	if not showHover then
		return
	end

	-- SPECIAL CASE: SMART ZONES HOVER OVERLAY (TEXT ONLY)
	------------------------------------------------------------
	if activeKey == "smart_zones_tip" then
		gfx.setfont(1, fontFace, getScaled(OverlayUI.fontSize)+0.5)
		gfx.set(
			OverlayUI.textColor[1],
			OverlayUI.textColor[2],
			OverlayUI.textColor[3],
			1
		)
		local lines = InfoText["smart_zones_tip"].lines
		local lineSpace = getScaled(17.3)
		if advCollapsed then                     -- short window: drop the empty lines, tighter spacing
			local packed = {}
			for _, l in ipairs(lines) do if not l:match("^%s*$") then packed[#packed + 1] = l end end
			lines, lineSpace = packed, getScaled(15)
		end
		-- Start slightly below default
		local y = getScaled(40) + getScaled(7)
		for _, line in ipairs(lines) do
			-- bullets: -, •, ●, ○
			local isBullet = line:match("^%s*[%-•●○]")
			if isBullet then
				gfx.x = getScaled(40)   -- left margin
			else
				local tw = gfx.measurestr(line)
				gfx.x = (gfx.w - tw) / 2
			end
			gfx.y = y
			gfx.drawstr(line)
			y = y + lineSpace
		end
		return
	end
    for _, key in ipairs(infoOrder) do
        -- collapsed section = short window: show only the block of the button under the mouse
        local bothSeeds = activeKey == "both_seeds" and (key == "seed" or key == "driftseed")
        if advCollapsed and key ~= activeKey and not bothSeeds then goto next_info end
        -- Move both wide blocks UP by 2 pixels
        if key == "all_channels" or key == "split" then
            startY = startY - getScaled(6)
        end
        -- Extra vertical offset ONLY for Split Channels (whole block)
        if key == "split" then
            startY = startY + getScaled(9)
        end
        local data  = InfoText[key]
        local lines = data.lines
        local isWide = (key == "all_channels" or key == "split")

        -- Base Y for this block
        ------------------------------------------------------------
        local drawY = startY
        if key == "all_channels" then
            drawY = drawY - getScaled(1)
        end
        if key == "split" then
            drawY = drawY + getScaled(10) + getScaled(1)
        end

        -- Text only (not the highlight): All Channels 2px up, Split Channels 4px up
        local textShift = 0
        if key == "all_channels" then textShift = getScaled(2)
        elseif key == "split" then textShift = getScaled(4) end

        -- Block height
        ------------------------------------------------------------
        local blockH = (#lines * lineSpace) + getScaled(1.5)

        -- Highlight
        ------------------------------------------------------------
        if activeKey == "both_seeds" and key == "driftseed" then
            -- one highlight around the Drift Seed block and the Vel. Seed block under it
            local seedH = (#InfoText.seed.lines * lineSpace) + getScaled(1.5)
            local bothH = blockH + getScaled(OverlayUI.fontSize * 0.93) + getScaled(14) + seedH
            gfx.set(1, 1, 1, 0.06)
            gfx.rect(startX - padding + getScaled(3), drawY - padding + getScaled(3),
                     getScaled(314), bothH + padding*0.98, true)
        end
        -- round button: always listed between the two Seed blocks (collapsed: only while it is hovered)
        if key == "driftseed" and (not advCollapsed or activeKey == "both_seeds") then
            local cx, cy = startX + dummyW / 2, drawY + (blockH + getScaled(OverlayUI.fontSize * 0.93)
                           + getScaled(14) + dummyH) / 2
            local r, d = getScaled(7), getScaled(2)
            gfx.set(0.30, 0.30, 0.30, 1); gfx.circle(cx, cy, r, 1, 1)
            gfx.set(0.55, 0.55, 0.55, 1); gfx.circle(cx, cy, r, 0, 1)
            gfx.set(1, 1, 1, 1)
            gfx.circle(cx - d, cy - ((scale == 0.85) and 1 or 0), math.max(1, getScaled(1.3)), 1, 1)
            if scale ~= 0.85 then                               -- same look as the real button
              gfx.circle(cx + d, cy, math.max(1, getScaled(1.3)), 1, 1)
              local jy = cy + ((scale == 1.25 or scale == 1.5) and 1 or 0)
              gfx.line(cx - d, jy, cx + d, jy, 1)
            end
            gfx.setfont(1, fontFace, getScaled(OverlayUI.fontSize))
            -- dimmer than the other texts; normal colour only while the round button is hovered
            if activeKey == "both_seeds" then
              gfx.set(OverlayUI.textColor[1], OverlayUI.textColor[2], OverlayUI.textColor[3], 1)
            else
              gfx.set(0.52, 0.52, 0.52, 1)
            end
            local note = "Re‑rolls Velocity Seed & Time Drift Seed"
            local _, nh = gfx.measurestr(note)
            gfx.x, gfx.y = startX + dummyW + spacing, cy - nh / 2
            gfx.drawstr(note)
        end

        if key == activeKey then
            gfx.set(1, 1, 1, 0.06)
            if isWide then
                gfx.rect(startX - padding + getScaled(3), drawY - padding + getScaled(4),
                         getScaled(314), blockH + padding*2.67, true)
            else
                gfx.rect(startX - padding + getScaled(3), drawY - padding + getScaled(3),
                         getScaled(314), blockH + padding*0.98 - ((key == "driftseed") and getScaled(3) or 0), true)
            end
        end

        -- NORMAL BLOCKS (Apply, Seed, Reset, Last)
        ------------------------------------------------------------
        local textX
        if not isWide then
            gfx.setfont(1)   -- always normal font
            gfx.set(0.30, 0.30, 0.30, 1)
            -- two-line titles (the Seed dummies) get a slightly taller box, grown equally up and down
            local grow = data.title:find("\n", 1, true) and getScaled(3) or 0
            gfx.rect(startX, drawY - grow, dummyW, dummyH + grow * 2, true)

            gfx.set(1, 1, 1, 1)
            if data.title:find("\n", 1, true) then
                -- two-line title (Vel. / Seed, Drift / Seed): slightly smaller font
                local lines = {}
                for l in (data.title .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
                local fs = getScaled(OverlayUI.fontSize) * 0.82
                gfx.setfont(1, fontFace, fs)
                local _, lh = gfx.measurestr("Ag")
                local total = lh * #lines
                for k, l in ipairs(lines) do
                    local tw = gfx.measurestr(l)
                    gfx.x = startX + (dummyW - tw) / 2
                    gfx.y = drawY + (dummyH - total) / 2 + (k - 1) * lh
                    gfx.drawstr(l)
                end
                gfx.setfont(1, fontFace, getScaled(OverlayUI.fontSize))
            else
                local tw = gfx.measurestr(data.title)
                gfx.x = startX + (dummyW - tw) / 2
                gfx.y = drawY + (dummyH - getScaled(OverlayUI.fontSize)) / 2
                gfx.drawstr(data.title)
            end
            textX = startX + dummyW + spacing

        -- WIDE BLOCKS (All Channels, Split Channels)
        ------------------------------------------------------------
        else
            gfx.set(1, 1, 1, 1)
            -- BOLD ONLY FOR LABELS
            if key == "all_channels" or key == "split" then
                gfx.setfont(2)   -- Arial Black
            else
                gfx.setfont(1)
            end
            gfx.x = startX
            gfx.y = drawY - textShift
            gfx.drawstr(data.title)
            -- Return to normal font for descriptions
            gfx.setfont(1)
            textX = startX
        end

        -- Description lines (always normal font)
        ------------------------------------------------------------
        local y
        if not isWide then
            y = drawY + dummyH - getScaled(OverlayUI.fontSize) - getScaled(8)
            -- the Seed dummies are taller: their text starts as much higher, level with the box top
            if data.title:find("\n", 1, true) then y = y - getScaled(3) end
        else
            y = drawY + getScaled(OverlayUI.fontSize) + getScaled(4) - textShift
        end
        gfx.set(OverlayUI.textColor[1],
                OverlayUI.textColor[2],
                OverlayUI.textColor[3], 1)
        -- hovering the round button: the two Seed texts take the dimmer colour instead
        if activeKey == "both_seeds" and (key == "seed" or key == "driftseed") then
            gfx.set(0.60, 0.60, 0.60, 1)
        end
        for _, line in ipairs(lines) do
            gfx.x = textX
            gfx.y = y
            gfx.drawstr(line)
            y = y + lineSpace
        end

        -- Spacing between blocks
        ------------------------------------------------------------
        startY = startY + blockH + getScaled(OverlayUI.fontSize * 0.93)
        if key == "driftseed" and (not advCollapsed or activeKey == "both_seeds") then
          startY = startY + getScaled(14)                -- room for the round button's dummy
        end
        ::next_info::
    end
end

-- =====================================================================
-- LIVE PREVIEW ENGINE  (real-time, cancellable)
--
--   Seed   = new random field (one fixed random set per note, kept until the next Seed)
--   Params = pure recompute from that field (no REAPER calls) + ONE MIDI_SetAllEvts
--   Apply  = commit (undo point)        Close / Reset(left) = restore original bytes
--
--   Direction of every note is stored in the random field, so changing
--   Time Drift / Reduction / Focus / Bias / Velocity never re-rolls the dice.
-- =====================================================================
local LP = { S = nil, lastSig = nil, lastUA = 0, bypass = false }

-- Normalized (range = 1) version of GenerateDrift(): u in [-1,1], s = +-1, c in [0,1]
function LP.shape_raw(mode, u, s, c)
  if mode == MODE_TRUE_RANDOM then return u end
  local raw = u
  if mode == MODE_NATURAL then
    raw = u * math.abs(u) ^ 0.35            -- most values near the centre, few big ones
  elseif mode == MODE_GROOVE then
    raw = u * 0.7 + s * 0.15                -- a push in one direction per note
  elseif mode == MODE_EXPRESSIVE then
    raw = u * 1.35                          -- wider than the slider range
  elseif mode == MODE_CHAOTIC then
    raw = u * (1.0 + c * 0.75)              -- erratic amount, up to 1.75x
  end
  return raw
end

-- ---------------------------------------------------------------------
-- SNAPSHOT: parse the take's raw event buffer once per session
-- ---------------------------------------------------------------------
function LP.snapshot(take)
  reaper.MIDI_Sort(take)
  local okb, buf = reaper.MIDI_GetAllEvts(take, "")
  if not okb or not buf or #buf == 0 then return nil end

  local ppq, flags, msg, kind = {}, {}, {}, {}
  local E, pos, len, t = 0, 1, #buf, 0
  local unpack, byte = string.unpack, string.byte
  while pos <= len do
    local off, fl, m
    off, fl, m, pos = unpack("i4Bs4", buf, pos)
    t = t + off
    E = E + 1
    ppq[E], flags[E], msg[E], kind[E] = t, fl, m, 1
  end

  -- pair note-ons with note-offs (FIFO per channel/pitch)
  local queues, cand_on, cand_off, nc = {}, {}, {}, 0
  for e = 1, E do
    local m = msg[e]
    if #m == 3 then
      local b1, b2, b3 = byte(m, 1, 3)
      local typ = b1 & 0xF0
      if typ == 0x90 and b3 > 0 then
        nc = nc + 1
        cand_on[nc] = e; cand_off[nc] = 0
        local key = (b1 & 0x0F) * 128 + b2
        local q = queues[key]
        if not q then q = { h = 1, t = 0 }; queues[key] = q end
        q.t = q.t + 1; q[q.t] = nc
      elseif typ == 0x80 or (typ == 0x90 and b3 == 0) then
        local q = queues[(b1 & 0x0F) * 128 + b2]
        if q and q.h <= q.t then
          cand_off[q[q.h]] = e
          q.h = q.h + 1
        end
      end
    end
  end

  local N = 0
  local st, en, ch, pit, vel, stat, sel, mute, onEv, offEv = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
  for c = 1, nc do
    local eon, eoff = cand_on[c], cand_off[c]
    if eoff ~= 0 then
      N = N + 1
      local b1, b2, b3 = byte(msg[eon], 1, 3)
      st[N] = ppq[eon]; en[N] = ppq[eoff]
      ch[N] = b1 & 0x0F; pit[N] = b2; vel[N] = b3; stat[N] = b1
      sel[N]  = (flags[eon] & 1) == 1
      mute[N] = (flags[eon] & 2) == 2
      onEv[N] = eon; offEv[N] = eoff
      kind[eon] = 2; kind[eoff] = 0
    end
  end
  if N == 0 then return nil end

  local chl = {}
  for c = 0, 15 do chl[c] = {} end
  for i = 1, N do local l = chl[ch[i]]; l[#l + 1] = i end

  -- upper bound = end-of-source marker (CC123) if the take has one
  local bound = nil
  do
    local m = msg[E]
    if m and #m == 3 then
      local b1, b2 = byte(m, 1, 2)
      if (b1 & 0xF0) == 0xB0 and b2 == 123 then bound = ppq[E] end
    end
  end

  -- previous note with the same channel+pitch (for overlap trimming).  Groups that ALREADY
  -- overlap in the original data are ambiguous for REAPER's note-on/off pairing -> frozen.
  local prevSame, lastOf, badKey, frozen = {}, {}, {}, {}
  for i = 1, N do
    local key = ch[i] * 128 + pit[i]
    local pv = lastOf[key]
    if pv then
      prevSame[i] = pv
      if st[i] < en[pv] then badKey[key] = true end
    end
    lastOf[key] = i
  end
  for i = 1, N do frozen[i] = badKey[ch[i] * 128 + pit[i]] or false end

  local cur, curMsg, curVel, ord = {}, {}, {}, {}
  for e = 1, E do cur[e] = ppq[e]; curMsg[e] = msg[e]; ord[e] = e end
  for i = 1, N do curVel[i] = vel[i] end

  local _, h = reaper.MIDI_GetHash(take, false, "")
  local ppq_per_ms = (reaper.MIDI_GetPPQPosFromProjTime(take, 1.0)
                    - reaper.MIDI_GetPPQPosFromProjTime(take, 0.0)) / 1000.0
  local ppq_per_qn = reaper.MIDI_GetPPQPosFromProjQN(take, 1) - reaper.MIDI_GetPPQPosFromProjQN(take, 0)

  return {
    take = take, origBuf = buf, hash = h, written = false, detached = false, extreme = false,
    E = E, N = N, ppq = ppq, flags = flags, msg = msg, kind = kind,
    st = st, en = en, ch = ch, pit = pit, vel = vel, stat = stat, sel = sel, mute = mute,
    onEv = onEv, offEv = offEv, chl = chl, bound = bound,
    cur = cur, curMsg = curMsg, curVel = curVel, ord = ord, key = {}, parts = {},
    Dn = {}, inz = {}, chords = {}, ppqPerMs = ppq_per_ms, ppqPerQN = ppq_per_qn,
    prevSame = prevSame, frozen = frozen, NS = {}, NE = {}, NV = {}, Pl = {}, Am = {},
  }
end

-- ---------------------------------------------------------------------
-- RANDOM FIELD (re-rolled only by Seed)
-- ---------------------------------------------------------------------
-- Two independent random fields: Time Drift (note positions) and Velocity.
function LP.fill_time_field(S)
  math.randomseed(math.floor(reaper.time_precise() * 1000000) + 1)
  local U, Sg, C = {}, {}, {}
  for i = 1, S.N do
    U[i]  = math.random() * 2 - 1
    Sg[i] = (math.random() < 0.5) and -1 or 1
    C[i]  = math.random()
  end
  S.U, S.Sg, S.C = U, Sg, C
end

function LP.fill_vel_field(S)
  math.randomseed(math.floor(reaper.time_precise() * 1000000) + 2)
  local Vu, Vs, Vc, Vw = {}, {}, {}, {}
  for i = 1, S.N do
    Vu[i] = math.random() * 2 - 1
    Vs[i] = (math.random() < 0.5) and -1 or 1
    Vc[i] = math.random()
    Vw[i] = math.random()
  end
  S.Vu, S.Vs, S.Vc, S.Vw, S.Gv, S.Va = Vu, Vs, Vc, Vw, {}, {}
end

function LP.fill_field(S)
  LP.fill_time_field(S)
  LP.fill_vel_field(S)
end

-- Velocity: the same random numbers, shaped by "Random behavior"  (re-shaping never re-rolls the seed)
function LP.shaped_vel(S, mode)
  local g = S.Gv[mode]
  if g then return g end
  g = {}
  local Vu, Vs, Vc = S.Vu, S.Vs, S.Vc
  for i = 1, S.N do g[i] = LP.shape_raw(mode, Vu[i], Vs[i], Vc[i]) end
  S.Gv[mode] = g
  return g
end

-- ---------------------------------------------------------------------
-- ZONES (same rules as GetUserSelectionZones / IsInZone, from the snapshot)
-- ---------------------------------------------------------------------
function LP.zones(S, flag)
  local selNotes = {}
  for i = 1, S.N do
    if S.sel[i] then
      selNotes[#selNotes + 1] = { start = S.st[i], stop = S.en[i], dur = S.en[i] - S.st[i] }
    end
  end
  if #selNotes == 0 then return "ALL" end
  if not flag then return false end
  table.sort(selNotes, function(a, b) return a.start < b.start end)
  local zones = {}
  local curStart, curStop, curLast = selNotes[1].start, selNotes[1].stop, selNotes[1]
  for i = 2, #selNotes do
    local curr = selNotes[i]
    local gap = curr.start - curLast.stop
    local threshold = ComputeElasticThreshold(S.take, curLast, curr)
    if gap <= threshold then
      if curr.stop > curStop then curStop = curr.stop end
      curLast = curr
    else
      zones[#zones + 1] = { start = curStart, stop = curStop }
      curStart, curStop, curLast = curr.start, curr.stop, curr
    end
  end
  zones[#zones + 1] = { start = curStart, stop = curStop }
  return zones
end

function LP.get_inz(S, flag)
  local k = flag and 1 or 0
  local inz = S.inz[k]
  if inz then return inz end
  local zones = LP.zones(S, flag)
  inz = {}
  local N, st, en = S.N, S.st, S.en
  if zones == "ALL" then
    for i = 1, N do inz[i] = true end
  elseif zones == false then
    for i = 1, N do inz[i] = S.sel[i] end
  else
    local eps = 1e-9
    for i = 1, N do
      local s, e, v = st[i], en[i], false
      for z = 1, #zones do
        local zz = zones[z]
        if zz.start - eps > s then break end
        if s >= zz.start - eps and e <= zz.stop + eps then v = true; break end
      end
      inz[i] = v
    end
  end
  S.inz[k] = inz
  return inz
end

-- Position of every note inside its bar.  TimeMap2_timeToBeats returns the beats SINCE THE MEASURE START
-- as its FIRST value (the 2nd one is the measure count - using that made every note a "downbeat").
--   down  = the note sits on a beat (position inside the bar is a whole number of beats)
--   first = the note sits on the first beat of the bar
function LP.downbeats(S)
  local d, f = S.down, S.first
  if d then return d, f end
  d, f = {}, {}
  for i = 1, S.N do
    local proj_time = reaper.MIDI_GetProjTimeFromPPQPos(S.take, S.st[i])
    local pos, _, cml = reaper.TimeMap2_timeToBeats(0, proj_time)
    cml = cml or 4
    d[i] = math.abs(pos - math.floor(pos + 0.5)) < 0.01
    f[i] = (pos < 0.01) or (pos > cml - 0.01)
  end
  S.down, S.first = d, f
  return d, f
end

-- Amount of the bar-accent rule (1 = full).  Lowered so the velocities keep more of their random feel:
--   normal notes: 72%   (28% looser)      first note of every bar: 91%   (9% looser)
local LP_ACCENT_AMOUNT = 0.72
local LP_FIRST_AMOUNT  = 0.91

-- How strictly the bar accents are followed, per "Random behavior" (wilder modes = looser)
local LP_STRICT = {
  [MODE_NATURAL] = 1.00, [MODE_GROOVE] = 0.85, [MODE_TRUE_RANDOM] = 0.70,
  [MODE_EXPRESSIVE] = 0.50, [MODE_CHAOTIC] = 0.25
}

-- Accent assignment.  The random velocity values of the processed notes are only RE-DEALT, never changed:
-- the same set of values, so the random you got stays exactly as random (same spread, same extremes).
--   * emphasised class (downbeats in Downbeat mode / offbeats in Offbeat mode) is dealt stronger values,
--     so it keeps out of the weakest ones (a soft shift, notes still keep their relative order);
--   * the FIRST note of each bar gets one of the strongest values (Downbeat mode) or one of the
--     weakest (Offbeat mode: the bar start is the un-accented note).
-- Strictness follows the mode: Natural 100% ... Chaotic 25%.
function LP.vel_assign(S, P, inz)
  local key = P.mode .. ":" .. (P.zoneFlag and 1 or 0) .. ":" .. ((P.vstr < 0) and "d" or "o")
            .. ":" .. math.floor(P.accent * 100 + 0.5)
  local cached = S.Va[key]
  if cached then return cached end
  local G = LP.shaped_vel(S, P.mode)
  local down, first = LP.downbeats(S)
  local frozen, Vw = S.frozen, S.Vw
  local Z, n = {}, 0
  for i = 1, S.N do
    if inz[i] and not frozen[i] then n = n + 1; Z[n] = i end
  end
  local out = {}
  if n == 0 then S.Va[key] = out; return out end

  -- percentile rank of every random value
  local byVal = {}
  for k = 1, n do byVal[k] = Z[k] end
  table.sort(byVal, function(a, b)
    if G[a] ~= G[b] then return G[a] < G[b] end
    return a < b
  end)
  local r, sorted_vals = {}, {}
  for k = 1, n do
    r[byVal[k]] = (k - 0.5) / n
    sorted_vals[k] = G[byVal[k]]
  end

  local strictMode = (LP_STRICT[P.mode] or 0.7) * P.accent    -- the knob scales the whole rule
  local strict = strictMode * LP_FIRST_AMOUNT             -- first note of the bar
  local strictLift = strictMode * LP_ACCENT_AMOUNT        -- all other notes
  local emphDown = (P.vstr < 0)
  local nE = 0
  for k = 1, n do
    local i = Z[k]
    if (emphDown and down[i]) or ((not emphDown) and not down[i]) then nE = nE + 1 end
  end
  -- how far the emphasised class is lifted: enough to keep it out of the weakest ~20% of the values.
  -- (the smaller the other class, the more lift is needed; never extreme)
  local pD = (n - nE) / n
  local lift = math.max(0.3, math.min(0.85, 0.2 / math.max(pD, 0.2) + 0.05)) * strictLift
  local topKey = 1 + lift
  local keyOf = {}
  for k = 1, n do
    local i = Z[k]
    local isE = (emphDown and down[i]) or ((not emphDown) and not down[i])
    local kk = r[i] + (isE and lift or 0)
    if first[i] then
      if emphDown then
        kk = (1 - strict) * r[i] + strict * (topKey - 0.3 + 0.4 * Vw[i])    -- among the strongest
      else
        kk = (1 - strict) * r[i] + strict * (0.15 * Vw[i] - 0.1)            -- among the weakest
      end
    end
    keyOf[i] = kk
  end
  local byKey = {}
  for k = 1, n do byKey[k] = Z[k] end
  table.sort(byKey, function(a, b)
    if keyOf[a] ~= keyOf[b] then return keyOf[a] < keyOf[b] end
    return a < b
  end)
  for k = 1, n do out[byKey[k]] = sorted_vals[k] end
  S.Va[key] = out
  return out
end

-- Soft limit for the velocity range: a note that the drift pushes towards 127 (or 1) is eased in
-- instead of being cut off flat.  Only the part that goes beyond the knee is compressed, order is kept
-- (a bigger push still ends higher), notes that stay inside the range are not touched at all.
local LP_KNEE = 12
function LP.soft_limit(x0, x)
  if x > x0 then
    local b = (x0 > 127 - LP_KNEE) and x0 or (127 - LP_KNEE)
    if x > b then
      local H = 127 - b
      if H <= 0 then return 127 end
      local u = (x - b) / H
      return b + H * u / (1 + u)
    end
  elseif x < x0 then
    local b = (x0 < 1 + LP_KNEE) and x0 or (1 + LP_KNEE)
    if x < b then
      local H = b - 1
      if H <= 0 then return 1 end
      local u = (b - x) / H
      return b - H * u / (1 + u)
    end
  end
  return x
end

-- ---------------------------------------------------------------------
-- STRUCTURE (built once, independent of Time Drift / Reduction / Bias)
-- ---------------------------------------------------------------------
-- A) LOCK / CHAIN, linked  (4-note segments of overlap chains)
function LP.build_adv(S)
  local st, en, N = S.st, S.en, S.N
  local rep, clen, nseg = {}, {}, 0
  local segBy, scoreBy = {}, {}
  for c = 0, 15 do
    local list = S.chl[c]
    local n, i = #list, 1
    while i <= n do
      local current_end = en[list[i]]
      local j = i + 1
      while j <= n do
        local id = list[j]
        if st[id] < current_end then
          if en[id] > current_end then current_end = en[id] end
          j = j + 1
        else break end
      end
      local total = j - i
      local seg
      for k = 1, total do
        local id = list[i + k - 1]
        if (k - 1) % 4 == 0 then
          nseg = nseg + 1; rep[nseg] = id; clen[nseg] = total; seg = nseg
        end
        local key = st[id]
        local ex = scoreBy[key]
        if not ex or total > ex then segBy[key] = seg; scoreBy[key] = total end
      end
      i = i + total
    end
  end
  local noteSeg = {}
  for id = 1, N do noteSeg[id] = segBy[st[id]] end
  S.adv = { rep = rep, clen = clen, nseg = nseg, noteSeg = noteSeg, segD = {} }
  return S.adv
end

-- B) FREE, linked  (groups by identical start, all channels)
function LP.build_free(S)
  local st, N = S.st, S.N
  local rep, gOf, nG, last = {}, {}, 0, nil
  for id = 1, N do
    local s = st[id]
    if s ~= last then nG = nG + 1; rep[nG] = id; last = s end
    gOf[id] = nG
  end
  S.free = { rep = rep, gOf = gOf, nG = nG, gD = {} }
  return S.free
end

-- C) per-note engine (Unlinked, Lock/Chain/Free): overlap flag per note
function LP.build_basic(S)
  local st, en = S.st, S.en
  local ov = {}
  for c = 0, 15 do
    local list = S.chl[c]
    local n = #list
    for a = 1, n do
      local ia = list[a]
      local ea = en[ia]
      local b = a + 1
      while b <= n do
        local ib = list[b]
        if st[ib] >= ea then break end
        if st[ib] > st[ia] then ov[ia] = true; ov[ib] = true end
        b = b + 1
      end
    end
  end
  S.basic = { ov = ov }
  return S.basic
end

-- D) CHORDS (linked / unlinked) : zone dependent
function LP.build_chords(S, inz)
  local N, st, en, ch, chl = S.N, S.st, S.en, S.ch, S.chl
  local ovl = {}
  for c = 0, 15 do
    local list = chl[c]
    local n = #list
    for a = 1, n do
      local ia = list[a]
      local ea = en[ia]
      local b = a + 1
      while b <= n do
        local ib = list[b]
        if st[ib] >= ea then break end
        if en[ib] > st[ia] then ovl[ia] = true; ovl[ib] = true end
        b = b + 1
      end
    end
  end

  local cS, cRep, cChord, cOver, cIdxOfStart, cIdx = {}, {}, {}, {}, {}, {}
  for c = 0, 15 do
    local list = chl[c]
    local n, i, k = #list, 1, 0
    local starts, reps, chords, overs, map = {}, {}, {}, {}, {}
    while i <= n do
      local id = list[i]
      if inz[id] then
        local s0 = st[id]
        k = k + 1
        starts[k] = s0; reps[k] = id
        local cnt, ov, j = 0, false, i
        while j <= n and st[list[j]] == s0 do
          local jd = list[j]
          if inz[jd] then
            cnt = cnt + 1
            if ovl[jd] then ov = true end
            cIdx[jd] = k
          end
          j = j + 1
        end
        chords[k] = cnt > 1; overs[k] = ov
        map[s0] = k
        i = j
      else
        i = i + 1
      end
    end
    cS[c], cRep[c], cChord[c], cOver[c], cIdxOfStart[c] = starts, reps, chords, overs, map
  end

  local gS, gRep, gChord, gOver, gIdxOfStart = {}, {}, {}, {}, {}
  local g, last = 0, nil
  local zoneIds, nz = {}, 0
  for id = 1, N do
    if inz[id] then
      nz = nz + 1; zoneIds[nz] = id
      local s0 = st[id]
      if s0 ~= last then
        g = g + 1
        gS[g] = s0; gRep[g] = id; gChord[g] = false; gOver[g] = false
        gIdxOfStart[s0] = g
        last = s0
      end
      local k, c = cIdx[id], ch[id]
      if cChord[c][k] then gChord[g] = true end
      if cOver[c][k] then gOver[g] = true end
    end
  end

  -- leader / follower (cross channel, zone notes only)
  local maxLen = 0
  for p = 1, nz do
    local id = zoneIds[p]
    local l = en[id] - st[id]
    if l > maxLen then maxLen = l end
  end
  local leaderStart = {}
  for p = 1, nz do
    local b = zoneIds[p]
    local sb, eb = st[b], en[b]
    local lb = eb - sb
    local bestLen, bestOrd, bestStart = nil, nil, nil
    local lowStart = eb - maxLen
    local q = p - 1
    while q >= 1 do
      local a = zoneIds[q]
      if st[a] < lowStart then break end
      local la = en[a] - st[a]
      if eb <= en[a] and lb < la then
        local ord = ch[a] * (N + 1) + a
        if not bestLen or la > bestLen or (la == bestLen and ord < bestOrd) then
          bestLen, bestOrd, bestStart = la, ord, st[a]
        end
      end
      q = q - 1
    end
    q = p + 1
    while q <= nz and st[zoneIds[q]] == sb do
      local a = zoneIds[q]
      local la = en[a] - st[a]
      if eb <= en[a] and lb < la then
        local ord = ch[a] * (N + 1) + a
        if not bestLen or la > bestLen or (la == bestLen and ord < bestOrd) then
          bestLen, bestOrd, bestStart = la, ord, st[a]
        end
      end
      q = q + 1
    end
    leaderStart[b] = bestStart
  end

  local kLinked, kUnl = {}, {}
  for p = 1, nz do
    local id = zoneIds[p]
    local ls = leaderStart[id]
    kLinked[id] = gIdxOfStart[ls or st[id]]
    local k = ls and cIdxOfStart[ch[id]][ls] or nil
    kUnl[id] = k or cIdx[id]
  end

  return {
    cS = cS, cRep = cRep, cChord = cChord, cOver = cOver,
    gS = gS, gRep = gRep, gChord = gChord, gOver = gOver,
    kLinked = kLinked, kUnl = kUnl, gD = {}, cD = {},
  }
end

-- ---------------------------------------------------------------------
-- DRIFT (normalized: multiply by Time Drift F afterwards).  Everything below
-- is pure Lua: no REAPER calls, O(notes).
-- ---------------------------------------------------------------------
-- Reduction also pulls the affected notes back towards their ORIGINAL position:
-- 90% reduction = 15% closer (linear: 50% -> 8.3%, 10% -> 1.7%), applied to the final displacement
-- (so it works on top of Bias as well, not only on the note's own random offset).
local LP_PULL_PER_REDUCTION = 0.15 / 0.9
local function lp_pull(rp) return (1 - rp) * LP_PULL_PER_REDUCTION end

local function lp_walk(prev, x, maxd)
  local d = x - prev
  if d > maxd then d = maxd elseif d < -maxd then d = -maxd end
  return prev + d
end

function LP.drift_adv(S, P, inz, Dn)
  local A = S.adv or LP.build_adv(S)
  local rp = (P.overlapMode == 0) and 0 or (reduction_map[P.reduction] or 0.30)
  local U, rep, clen, segD = S.U, A.rep, A.clen, A.segD
  -- The smoothing walk runs on the UNREDUCED random values, Reduction is applied afterwards.
  -- (Reducing before smoothing let the first group of a chain inherit leftover drift from the
  --  previous note, so it only "obeyed" Reduction from the second group on.)
  -- LOCK = reduction 0 -> overlapped notes stay exactly put.
  local prev = 0
  local pull = (P.overlapMode == 1) and lp_pull(rp) or 0      -- Chain mode only (Lock has no Reduction)
  local segP, segA = A.segP, A.segA
  if not segP then segP = {}; segA = {}; A.segP = segP; A.segA = segA end
  for s = 1, A.nseg do
    prev = lp_walk(prev, U[rep[s]], 0.5)
    segD[s] = prev                                      -- the note's own (unreduced) drift
    if clen[s] > 1 then segA[s] = rp; segP[s] = pull    -- Reduction is applied to the FINAL displacement
    else                segA[s] = 1;  segP[s] = 0 end
  end
  local noteSeg, Pl, Am = A.noteSeg, S.Pl, S.Am
  for id = 1, S.N do
    if inz[id] then
      local sg = noteSeg[id]
      Dn[id] = segD[sg]; Am[id] = segA[sg]; Pl[id] = segP[sg]
    end
  end
end

function LP.drift_free(S, P, inz, Dn)
  local Fr = S.free or LP.build_free(S)
  local U, rep, gD = S.U, Fr.rep, Fr.gD
  local prev = 0
  for g = 1, Fr.nG do
    prev = lp_walk(prev, U[rep[g]], 0.5)
    gD[g] = prev
  end
  local gOf, Pl, Am = Fr.gOf, S.Pl, S.Am
  for id = 1, S.N do
    if inz[id] then Dn[id] = gD[gOf[id]]; Am[id] = 1; Pl[id] = 0 end
  end
end

function LP.drift_basic(S, P, inz, Dn)
  local B = S.basic or LP.build_basic(S)
  local ov, U = B.ov, S.U
  local G = U                                   -- timing does not depend on "Random behavior" (velocity only)
  local rp = (P.overlapMode == 0) and 0 or (reduction_map[P.reduction] or 0.30)
  local free = (P.overlapMode == 3)
  local pull = (P.overlapMode == 1) and lp_pull(rp) or 0
  local Pl, Am = S.Pl, S.Am
  local prev = 0
  for id = 1, S.N do
    if inz[id] then
      if ov[id] then
        prev = lp_walk(prev, G[id], 0.5)
        Dn[id] = prev
        Am[id] = free and 1 or rp                  -- Reduction on the FINAL displacement (LOCK: exactly 0)
        Pl[id] = free and 0 or pull
      else
        prev = lp_walk(prev, U[id], 0.5)
        Dn[id] = prev; Am[id] = 1; Pl[id] = 0
      end
    end
  end
end

function LP.drift_chords(S, P, inz, Dn)
  local k = P.zoneFlag and 1 or 0
  local C = S.chords[k]
  if not C then C = LP.build_chords(S, inz); S.chords[k] = C end
  local G = S.U                                 -- timing does not depend on "Random behavior" (velocity only)
  local rp = reduction_map[P.redUI] or 0.30
  if P.multichannel == 1 then
    local boosted = rp * 1.60
    if boosted > 1 then boosted = 1 end
    local gD, gP, gA, prev = C.gD, C.gP, C.gA, 0
    if not gP then gP = {}; gA = {}; C.gP = gP; C.gA = gA end
    local pull = lp_pull(rp)
    for g = 1, #C.gS do
      prev = lp_walk(prev, G[C.gRep[g]], 0.58)
      local red = C.gChord[g] or C.gOver[g]
      gD[g] = prev
      gA[g] = red and boosted or 1
      gP[g] = red and pull or 0
    end
    local kL, Pl, Am = C.kLinked, S.Pl, S.Am
    for id = 1, S.N do
      if inz[id] then local k = kL[id]; Dn[id] = gD[k]; Am[id] = gA[k]; Pl[id] = gP[k] end
    end
  else
    local cD = C.cD
    local cP, cA = C.cP, C.cA
    if not cP then cP = {}; cA = {}; C.cP = cP; C.cA = cA end
    local pull = lp_pull(rp)
    for c = 0, 15 do
      local arr, parr, aarr = cD[c], cP[c], cA[c]
      if not arr then arr = {}; cD[c] = arr end
      if not parr then parr = {}; cP[c] = parr end
      if not aarr then aarr = {}; cA[c] = aarr end
      local reps, chords, overs = C.cRep[c], C.cChord[c], C.cOver[c]
      local prev = 0
      for q = 1, #reps do
        prev = lp_walk(prev, G[reps[q]], 0.5)
        local red = chords[q] or overs[q]
        arr[q] = prev
        aarr[q] = red and rp or 1
        parr[q] = red and pull or 0
      end
    end
    local kU, ch, Pl, Am = C.kUnl, S.ch, S.Pl, S.Am
    for id = 1, S.N do
      if inz[id] then
        local c, k = ch[id], kU[id]
        Dn[id] = cD[c][k]; Am[id] = cA[c][k]; Pl[id] = cP[c][k]
      end
    end
  end
end

-- ---------------------------------------------------------------------
-- BIAS: one closed-form curve per note.  d = the note's own normalized drift (-1..1),
-- b = Bias (-1 early .. +1 late).  It is a 30 / 20 / 50 blend of three effects:
--   30%  constant push of every note (the original Bias:  +0.25 late / -0.333 early at 100%)
--   20%  damping of the drifts on the opposite side
--   50%  range shift: the whole random range slides towards the bias side
-- At |b| = 100% a small extra lift guarantees that NO note ever crosses to the other side,
-- and because the curve stays strictly increasing, notes do not pile up on the grid either.
-- ---------------------------------------------------------------------
local LP_BIAS_GAIN = 3
function LP.bias_curve(d, b)
  if b == 0 then return d end
  local dir, bb = 1, b
  if b < 0 then dir, bb = -1, -b end
  local over = 0
  if bb > 1 then over = bb - 1; bb = 1 end            -- beyond 100%: extra push + wider range (below)
  local e = d * dir                                   -- positive = towards the bias side
  if e > 1 then e = 1 elseif e < -1 then e = -1 end
  local sA = (dir > 0) and 0.25 or (1 / 3)            -- original constant push
  local cst = bb * (0.3 * sA + 0.25)
  local y
  if e >= 0 then y = e * (1 - 0.25 * bb) + cst
  else           y = e * (1 - 0.45 * bb) + cst end
  y = y + 0.3 * (1 - sA) * bb * bb * (1 - e) * 0.5    -- guarantee at 100%: lowest note lands at 0, not beyond
  if over > 0 then
    -- every further 100% pushes the whole range another half Time Drift towards the bias side
    -- and widens it by 25%: stays strictly increasing, nothing ever crosses to the other side
    y = y * (1 + 0.25 * over) + 0.5 * over
  end
  return y * dir
end

-- ---------------------------------------------------------------------
-- SWING.  unit = swing length in quarter notes (1/8 = 0.5).  Notes go in pairs of two units counted
-- from the bar start; a note whose ORIGINAL start sits on the second note of a pair (the "and" for
-- 1/8) is pushed later.  100% = +0.4 unit: that note moves from 50% to 70% of the pair (a bit heavier
-- than a triplet shuffle).  Reverse swing (below 0%) pulls that note earlier instead: -100% = 50% -> 30%
-- of the pair.  Other notes are not touched.  Computed once per session and length from
-- the original positions (tempo changes are respected).
-- ---------------------------------------------------------------------
local LP_SWING_MAX = 0.40      -- shift at 100%, in units
local LP_SWING_TOL = 0.08      -- how far a note may be from the exact position and still swing:
                               -- 0.08 quarter note at most (as for 1/8), 0.16 unit for shorter lengths
function LP.swing_offsets(S, unit, dir)
  dir = (dir and dir < 0) and -1 or 1                      -- -1 = reverse swing (earlier)
  local key = dir * unit
  S.swFull = S.swFull or {}
  if S.swFull[key] then return S.swFull[key] end
  local o, take, st, pair = {}, S.take, S.st, 2 * unit
  local tol = math.min(LP_SWING_TOL, 0.16 * unit)          -- in quarter notes
  for i = 1, S.N do
    local qn = reaper.MIDI_GetProjQNFromPPQPos(take, st[i])
    local _, qnBar = reaper.TimeMap_QNToMeasures(0, qn)
    local p = (qn - (qnBar or 0)) / pair
    local f = p - math.floor(p)
    if math.abs(f - 0.5) * pair <= tol then
      o[i] = reaper.MIDI_GetPPQPosFromProjQN(take, qn + dir * LP_SWING_MAX * unit) - st[i]
    else
      o[i] = 0
    end
  end
  S.swFull[key] = o
  return o
end

-- ---------------------------------------------------------------------
-- PARAMETERS (UI -> engine), identical mapping to run_humanizer()
-- ---------------------------------------------------------------------
function LP.params(S)
  local P = {}
  P.strength    = values.strength                    -- step of the current Time Drift mode (0 = Off)
  P.reduction   = values.reductionMode
  P.redUI       = values.reductionMode or 4          -- chords engine reads the UI value
  P.overlapMode = values.overlapMode
  P.multichannel = values.multichannel
  P.mode        = currentRandomMode
  P.zoneFlag    = smartZonesEnabled and true or false
  P.vstr        = 10 - (values.velocity or 10)
  P.accent      = math.max(0, math.min(100, values.accent or 100)) / 100   -- 1 = full down/offbeat rules, 0 = pure random
  P.bypass      = LP.bypass
  local braw    = values.bias or 0
  if braw > 100 then braw = 100 elseif braw < -100 then braw = -100 end
  P.bias        = braw / 100 * LP_BIAS_GAIN          -- GUI -100..100 %  ->  internal -300..+300 %
  P.swing       = math.max(-100, math.min(100, values.swing or 0)) / 100   -- 0 = off, 1 = heavy, -1 = heavy reverse
  P.swingUnit   = SWING_DIVS[swingDivIndex()]                          -- swing length (quarter notes)
  P.F = LP.drift_ppq(S)                              -- max drift in ticks
  P.msTempo = (values.driftMode ~= "note")           -- ms mode: corrected per note for tempo changes
  if P.bypass then                                    -- BYPASS: original notes, nothing is processed
    P.F, P.vstr, P.trim, P.swing = 0, 0, false, 0
  end
  if advCollapsed then                                -- section collapsed: plain randomizer
    P.overlapMode, P.multichannel = 3, 1              -- Focus: Free, Multichannel: Linked
  end
  if P.overlapMode == 2 then P.engine = "chords"
  elseif P.overlapMode == 3 and P.multichannel == 1 then P.engine = "free"
  elseif P.multichannel == 1 then P.engine = "adv"
  else P.engine = "basic" end
  return P
end

-- ms mode: ticks per ms at each note / at the take start (1.0 when the tempo does not change),
-- so a drift in ms stays the same in time at any tempo.  Computed once per session.
function LP.ms_scale(S)
  if S.msScale then return S.msScale end
  local sc, take, st = {}, S.take, S.st
  for i = 1, S.N do
    local t = reaper.MIDI_GetProjTimeFromPPQPos(take, st[i])
    local d = reaper.MIDI_GetPPQPosFromProjTime(take, t + 0.01) - st[i]
    sc[i] = (S.ppqPerMs > 0 and d > 0) and (d / 10) / S.ppqPerMs or 1
  end
  S.msScale = sc
  return sc
end
-- max Time Drift in ticks (ms mode: at the take start tempo; per note see LP.ms_scale)
function LP.drift_ppq(S)
  local v = values.strength or 0
  if v <= 0 then return 0 end
  if values.driftMode == "note" then
    return DRIFT_NOTE_QN[math.min(v, #DRIFT_NOTE_QN)] * (S.ppqPerQN or 960)
  end
  return DRIFT_MS[math.min(v, #DRIFT_MS)] * S.ppqPerMs
end

-- Compute new positions/velocities into S.cur / S.curMsg.  Returns true if anything changed.
function LP.compute(S, P)
  local N, st, en, vel = S.N, S.st, S.en, S.vel
  local inz = LP.get_inz(S, P.zoneFlag)
  local Dn = S.Dn
  local F = P.F
  local msScale = (P.msTempo and F ~= 0) and LP.ms_scale(S) or nil
  local e = P.engine
  if P.bypass then                                    -- nothing to compute, notes go back to the original
    -- (F = 0 and velocity off: the loops below simply copy the original positions)
  elseif e == "adv"    then LP.drift_adv(S, P, inz, Dn)
  elseif e == "free"   then LP.drift_free(S, P, inz, Dn)
  elseif e == "basic"  then LP.drift_basic(S, P, inz, Dn)
  else                      LP.drift_chords(S, P, inz, Dn) end

  local vstr = P.vstr
  local Vu, down
  if vstr ~= 0 then
    down = LP.downbeats(S)
    if P.vrank ~= false and P.accent > 0 then Vu = LP.vel_assign(S, P, inz) else Vu = LP.shaped_vel(S, P.mode) end
  end
  local useKnee = (P.vknee ~= false)
  local damp = 1 - 0.5 * (P.accent or 1)             -- unwanted side: x0.5 at full accent, untouched at 0
  local a4 = math.abs(vstr) * 4
  local bound, frozen = S.bound, S.frozen
  local NS, NE, NV = S.NS, S.NE, S.NV
  local bias = P.bias
  local usePull, Pl = (P.pull ~= false), S.Pl
  local useAmp, Am = (P.amp ~= false), S.Am
  local sw = P.swing or 0
  local swFull = (sw ~= 0) and LP.swing_offsets(S, P.swingUnit or 0.5, sw) or nil
  if sw < 0 then sw = -sw end                       -- reverse swing: offsets are already negative

  -- phase 1: swing + drift + velocity
  for i = 1, N do
    local ns, ne, nv = st[i], en[i], vel[i]
    if inz[i] and not frozen[i] then
      -- SWING: works even with Time Drift off; the drift below is added on top of it
      local swo = swFull and swFull[i] * sw or 0
      if F == 0 and swo ~= 0 then
        local len = ne - ns
        local s2 = math.floor(ns + swo + 0.5)
        if s2 < 0 then s2 = 0 end                         -- reverse swing at the item start
        local e2 = s2 + len
        -- a swung note that would run past the end of the item is shortened, not pushed back
        -- (pushing it back would cancel its swing)
        if bound and e2 > bound then
          if s2 < bound - 1 then e2 = bound
          else s2 = math.max(0, bound - len); e2 = s2 + len end
        end
        ns, ne = s2, e2
      end
      if F ~= 0 then
        local len = ne - ns
        local d = (bias ~= 0) and LP.bias_curve(Dn[i], bias) or Dn[i]
        -- REDUCTION acts on the final displacement (bias included), so raising it can only bring a
        -- note closer to its original position, never farther:  share kept  x  (1 - extra pull)
        if useAmp then
          local am = Am[i]
          if am ~= 1 then d = d * am end
        end
        if usePull then
          local pl = Pl[i]
          if pl ~= 0 then d = d * (1 - pl) end
        end
        local s2 = math.floor(ns + swo + d * F * (msScale and msScale[i] or 1) + 0.5)
        if s2 < 0 then s2 = 0 end
        local e2 = s2 + len
        if bound and e2 > bound then
          if swo ~= 0 and s2 < bound - 1 then
            e2 = bound                                  -- swung note: shorten it (as above)
          else
            s2 = bound - len
            if s2 < 0 then s2 = 0 end
            e2 = s2 + len
          end
        end
        ns, ne = s2, e2
      end
      if vstr ~= 0 then
        local drift = Vu[i] * a4
        if vstr > 0 then
          if down[i] then if drift > 0 then drift = drift * damp end
          else            if drift < 0 then drift = drift * damp end end
        else
          if down[i] then if drift < 0 then drift = drift * damp end
          else            if drift > 0 then drift = drift * damp end end
        end
        local x = vel[i] + drift
        if useKnee then x = LP.soft_limit(vel[i], x) end
        nv = math.floor(x + 0.5)
        if nv < 1 then nv = 1 elseif nv > 127 then nv = 127 end
      end
    end
    NS[i], NE[i], NV[i] = ns, ne, nv
  end

  -- phase 2: same channel+pitch notes must never overlap after the drift
  -- (what "Correct overlapping notes" does): the earlier note is cut at the later one's start.
  -- This keeps note-on/note-off pairing unambiguous, so no note is stretched, cut short or lost.
  if P.trim ~= false then
    local prevSame = S.prevSame
    for i = 1, N do
      local pv = prevSame[i]
      if pv and not frozen[i] then
        local ps = NS[pv]
        if NS[i] <= ps then
          NS[i] = ps + 1
          NE[i] = NS[i] + (en[i] - st[i])
        end
        if NE[pv] > NS[i] then NE[pv] = NS[i] end
      end
    end
  end

  -- phase 3: write into the event arrays, detect changes
  local cur, curMsg, curVel = S.cur, S.curMsg, S.curVel
  local onEv, offEv, stat, pit = S.onEv, S.offEv, S.stat, S.pit
  local changed = false
  for i = 1, N do
    local eon, eoff = onEv[i], offEv[i]
    if cur[eon] ~= NS[i] then cur[eon] = NS[i]; changed = true end
    if cur[eoff] ~= NE[i] then cur[eoff] = NE[i]; changed = true end
    if curVel[i] ~= NV[i] then
      curVel[i] = NV[i]
      curMsg[eon] = string.char(stat[i], pit[i], NV[i])
      if S.suf then S.suf[eon] = nil end          -- message changed: re-pack it in emit
      changed = true
    end
  end
  return changed
end

-- ---------------------------------------------------------------------
-- EMIT: sorted event buffer -> single MIDI_SetAllEvts
-- ---------------------------------------------------------------------
function LP.emit(S)
  local E, cur, key, ord, kind = S.E, S.cur, S.key, S.ord, S.kind
  local flags, curMsg, parts = S.flags, S.curMsg, S.parts
  local suf = S.suf                              -- packed "flags + message" per event, cached
  if not suf then suf = {}; S.suf = suf end
  local M = E + 1
  -- same tick: note-off (kind 0) < other events (1) < note-on (2)
  for e = 1, E do key[e] = (cur[e] * 4 + kind[e]) * M + e end
  -- insertion sort: the order from the previous render is already almost sorted
  for i = 2, E do
    local v = ord[i]
    local kv = key[v]
    local j = i - 1
    while j >= 1 and key[ord[j]] > kv do
      ord[j + 1] = ord[j]
      j = j - 1
    end
    ord[j + 1] = v
  end
  -- each event = 4-byte delta + cached suffix (same bytes as string.pack("i4Bs4", ...))
  local pack, prevp, k = string.pack, 0, 0
  for i = 1, E do
    local e = ord[i]
    local p = cur[e]
    local sx = suf[e]
    if not sx then sx = pack("Bs4", flags[e], curMsg[e]); suf[e] = sx end
    parts[k + 1] = pack("i4", p - prevp)
    parts[k + 2] = sx
    k = k + 2
    prevp = p
  end
  return table.concat(parts, "", 1, k)
end

function LP.write(S)
  reaper.MIDI_SetAllEvts(S.take, LP.emit(S))
  reaper.MIDI_Sort(S.take)
  local _, h = reaper.MIDI_GetHash(S.take, false, "")
  S.hash = h
  if not S.written then
    S.written = true
    LP.check_notes(S)                                  -- early warning/repair if REAPER drops any note
  end
end

-- ---------------------------------------------------------------------
-- EXTERNAL EDIT GUARD: did somebody else touch the take while previewing?
--   selection-only change -> ignored (preview keeps its snapshot selection)
--   anything else          -> session detaches, the take is left exactly as is
-- ---------------------------------------------------------------------
function LP.sync(S)
  if S.detached then return false end
  if not reaper.ValidatePtr2(0, S.take, "MediaItem_Take*") then S.detached = true; return false end
  local _, h = reaper.MIDI_GetHash(S.take, false, "")
  if h == S.hash then return true end
  local okb, buf = reaper.MIDI_GetAllEvts(S.take, "")
  if not okb or not buf then S.detached = true; return false end
  local counts, unpack = {}, string.unpack
  for e = 1, S.E do
    local k = S.cur[e] .. ":" .. S.curMsg[e]
    counts[k] = (counts[k] or 0) + 1
  end
  local pos, len, t, n = 1, #buf, 0, 0
  while pos <= len do
    local off, fl, m
    off, fl, m, pos = unpack("i4Bs4", buf, pos)
    t = t + off
    n = n + 1
    local k = t .. ":" .. m
    local c = counts[k]
    if not c or c == 0 then S.detached = true; return false end
    counts[k] = c - 1
  end
  if n ~= S.E then S.detached = true; return false end
  S.hash = h
  return true
end

function LP.render()
  local S = LP.S
  if not S or not LP.sync(S) then return end
  local P = LP.params(S)
  if LP.compute(S, P) then
    LP.write(S)
    local now = reaper.time_precise()
    if now - LP.lastUA > 0.08 then
      LP.lastUA = now
      reaper.UpdateArrange()
    end
  end
end

-- ---------------------------------------------------------------------
-- SESSION CONTROL
-- ---------------------------------------------------------------------
function LP.signature()
  return table.concat({
    values.strength, values.driftMode or "ms", values.reductionMode, values.overlapMode, values.multichannel,
    values.velocity, values.accent or 100, values.swing or 0, swingDivIndex(), string.format("%.3f", values.bias or 0),
    currentRandomMode, smartZonesEnabled and 1 or 0, advCollapsed and 1 or 0
  }, ",")
end

function LP.editor_take()
  local ed = reaper.MIDIEditor_GetActive()
  return ed and reaper.MIDIEditor_GetTake(ed) or nil
end

function LP.begin(take)
  local S = LP.snapshot(take)
  if not S then return nil end
  LP.S = S
  if allChannelsTick then reaper.MIDIEditor_LastFocused_OnCommand(40217, false) end
  seedArmed = true
  return S
end

-- restore the exact original bytes (Reset-left / window closed / Ctrl+Z)
function LP.cancel()
  local S = LP.S
  if not S then return false end
  LP.S = nil
  LP.bypass = false
  seedArmed = false
  if S.written and not S.detached and LP.sync(S) then
    reaper.MIDI_SetAllEvts(S.take, S.origBuf)
    reaper.MIDI_Sort(S.take)
    reaper.UpdateArrange()
  end
  return true
end

-- ---------------------------------------------------------------------
-- NOTE SAFETY NET: every note of the session must still exist in the take.
-- (very short notes, e.g. drum-machine hits, must never disappear)
-- ---------------------------------------------------------------------
function LP.note_count(take)
  local _, n = reaper.MIDI_CountEvts(take)
  return n or 0
end

-- re-insert any note that is in the session but missing from the take; returns how many were missing
function LP.repair(S)
  local okb, buf = reaper.MIDI_GetAllEvts(S.take, "")
  if not okb or not buf then return 0 end
  local have, queues, unpack, byte = {}, {}, string.unpack, string.byte
  local pos, len, t = 1, #buf, 0
  local ons = {}
  while pos <= len do
    local off, fl, m
    off, fl, m, pos = unpack("i4Bs4", buf, pos)
    t = t + off
    if #m == 3 then
      local b1, b2, b3 = byte(m, 1, 3)
      local typ = b1 & 0xF0
      local key = (b1 & 0x0F) * 128 + b2
      if typ == 0x90 and b3 > 0 then
        local q = queues[key]; if not q then q = { h = 1, t = 0 }; queues[key] = q end
        q.t = q.t + 1; q[q.t] = t
      elseif typ == 0x80 or (typ == 0x90 and b3 == 0) then
        local q = queues[key]
        if q and q.h <= q.t then
          local k = (b1 & 0x0F) .. ":" .. b2 .. ":" .. q[q.h]
          have[k] = (have[k] or 0) + 1
          q.h = q.h + 1
        end
      end
    end
  end
  local missing = 0
  for i = 1, S.N do
    local k = S.ch[i] .. ":" .. S.pit[i] .. ":" .. S.cur[S.onEv[i]]
    if have[k] and have[k] > 0 then
      have[k] = have[k] - 1
    else
      missing = missing + 1
      reaper.MIDI_InsertNote(S.take, S.sel[i], S.mute[i], S.cur[S.onEv[i]], S.cur[S.offEv[i]],
                             S.ch[i], S.pit[i], S.curVel[i], true)
    end
  end
  if missing > 0 then
    reaper.MIDI_Sort(S.take)
    local _, h = reaper.MIDI_GetHash(S.take, false, "")
    S.hash = h
  end
  return missing
end

function LP.check_notes(S)
  if LP.note_count(S.take) >= S.N then return true end
  local fixed = LP.repair(S)
  if LP.note_count(S.take) < S.N then
    reaper.ShowConsoleMsg(string.format(
      "Smart Alignment: %d note(s) could not be kept by REAPER (%d restored).\n", S.N - LP.note_count(S.take), fixed))
    return false
  end
  return true
end

-- ---------------------------------------------------------------------
-- OVERLAP FIX (Apply only).  Same rule as before, but PER CHANNEL: a note whose end reaches into the
-- next note-start of ITS OWN channel by no more than the Time Drift is cut at that start.
-- Notes of other channels are never looked at.
-- ---------------------------------------------------------------------
function LP.overlap_fix(S)
  local N = S.N
  -- threshold: the max Time Drift (+1.4 %) + 0.5 ms, in ticks
  local thr = LP.drift_ppq(S) * 35.5 / 35 + 0.5 * S.ppqPerMs
  local anySel = false
  for i = 1, N do if S.sel[i] then anySel = true break end end
  local cur, onEv, offEv = S.cur, S.onEv, S.offEv
  local changed = false
  for c = 0, 15 do
    local list = {}
    for _, id in ipairs(S.chl[c]) do
      if (not anySel) or S.sel[id] then list[#list + 1] = id end
    end
    table.sort(list, function(a, b)
      local sa, sb = cur[onEv[a]], cur[onEv[b]]
      if sa ~= sb then return sa < sb end
      return a < b
    end)
    local n, i = #list, 1
    while i <= n do
      local s0 = cur[onEv[list[i]]]
      local j = i
      while j <= n and cur[onEv[list[j]]] == s0 do j = j + 1 end      -- group [i, j-1] = same start
      if j <= n then
        local nextStart = cur[onEv[list[j]]]
        for k = i, j - 1 do
          local id = list[k]
          local ov = cur[offEv[id]] - nextStart
          if ov > 0 and ov <= thr then
            cur[offEv[id]] = nextStart
            changed = true
          end
        end
      end
      i = j
    end
  end
  if changed then LP.write(S) end
end

-- Apply: keep what is on screen, add the undo point
function LP.commit()
  local S = LP.S
  local take, had = nil, false
  if S then
    if not S.detached then LP.sync(S) end
    take, had = S.take, true
    LP.S = nil
  else
    take = LP.editor_take()
  end
  LP.bypass = false

  -- The notes on screen ARE the result.  No REAPER note-editing action ("Correct overlapping notes"
  -- etc.) is run here any more: the preview already keeps same-pitch notes from overlapping, and
  -- those actions are what could remove very short notes.
  if had and not S.detached then
    if resolveOverlaps then LP.overlap_fix(S) end
    LP.check_notes(S)                                  -- nothing may be lost: restore if REAPER dropped any
  end

  reaper.Undo_BeginBlock()
  if allChannelsTick then reaper.MIDIEditor_LastFocused_OnCommand(40217, false) end
  if take then reaper.MIDI_Sort(take) end
  save_last_values()
  save_last_snapshot()                                 -- what "Last" will bring back
  reaper.UpdateArrange()
  reaper.Undo_OnStateChange("Apply Smart Alignment")
  reaper.Undo_EndBlock("Apply Smart Alignment", -1)
  return had
end

-- parameter changed -> start a session if needed, then re-render
-- the running preview session; a new one when the editor shows another take or the old one is gone.
-- returns S, fresh (true = just started)
function LP.session()
  local S = LP.S
  local take = LP.editor_take()
  if S and take and take ~= S.take then LP.cancel(); S = nil end
  if S and (S.detached or not reaper.ValidatePtr2(0, S.take, "MediaItem_Take*")) then
    LP.S = nil; S = nil
  end
  if S then return S, false end
  if not take then return nil end
  S = LP.begin(take)
  return S, S ~= nil
end

function LP.update()
  local S, fresh = LP.session()
  if not S then return end
  if fresh then LP.fill_field(S) end
  LP.render()
end

-- Seed button: new random field
-- kind: nil = both fields, "vel" = only the Velocity random, "drift" = only the Time Drift random
function LP.seed(kind)
  local S, fresh_session = LP.session()
  if not S then return end
  if fresh_session or (kind ~= "vel" and kind ~= "drift") then
    LP.fill_field(S)                       -- a new session always needs both fields
  elseif kind == "vel" then
    LP.fill_vel_field(S)
  else
    LP.fill_time_field(S)
  end
  LP.render()
  LP.lastSig = LP.signature()
end

-- BYPASS button: A/B between the original notes and the humanized preview.
-- The random field and all parameters are kept, so switching back is instant and identical.
function LP.set_bypass(flag)
  LP.bypass = flag and true or false
  if LP.S and not LP.S.detached then LP.render() end
end

-- called once per frame
function LP.tick()
  -- first frames after opening: start the preview with the values the script opened with
  if LP.pendingAuto then
    LP.autoFrames = (LP.autoFrames or 0) + 1
    if LP.S then
      LP.pendingAuto = false
    elseif LP.editor_take() then
      LP.pendingAuto = false
      LP.seed()
    elseif LP.autoFrames > 90 then
      LP.pendingAuto = false                      -- no MIDI editor found: give up quietly
    end
  end
  local sig = LP.signature()
  if sig == LP.lastSig then return end
  LP.lastSig = sig
  LP.update()
end
-- ===== END LIVE PREVIEW ENGINE =====

-- GUI DRAWING SETUP
-- ===========================
local fontFace, baseFontSize = "Arial", 15

-- OverlayUI (ONLY the fields used by the module)
-- ===========================
OverlayUI = {
    fontSize = baseFontSize - 1,
    lineSpacing = getScaled(15),
    textColor = {0.85, 0.85, 0.85, 1},
}

local sliders = {
  {label = "Time Drift",       key = "strength",     min = 0, max = 28},
  {label = "Reduction", key = "reductionMode",min = 0, max = 8},
  {label = "Focus",   key = "overlapMode",  min = 0, max = 3},
  {label = "Multichannel",   key = "multichannel", min = 0, max = 1},
  {label = "Velocity",       key = "velocity",     min = 0, max = 20}
}

local lastMouseCap, activeSlider, sliderRects = 0, nil, {}
local scaleRect, tickRect, justSplitRect =  {w=45, h=18}, {}, {}
local biasRect = nil
local tickOverlapRect = {x = 0, y = 0, w = 0, h = 0}

-- Double‑click globals
local lastClickTime_bias = 0
local lastClickX_bias, lastClickY_bias = 0, 0
local biasLockUntilRelease = false
local biasDragging = false
-- velocity accent knob (0..100, opens at 100 = full downbeat/offbeat rules)

-- Mouse movement globals
local lastMouseX, lastMouseY = 0, 0

-- GUI HELPERS
-- ===========================
showDescriptions = true

local function setColor(c, opacity)
  gfx.r, gfx.g, gfx.b, gfx.a = c[1], c[2], c[3], opacity or c[4]
end

local function pointInRect(x, y, r)
  return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

local function drawCheckbox(x, y, label, state)
  local size = getScaled(12)
  tickRect = {x = x, y = y - 2, w = size + getScaled(80), h = size + 4}

  setColor({0.3, 0.3, 0.3, 1})
  gfx.rect(x, y, size, size, false)

  if state then
    setColor(defaultBlue)
    gfx.rect(x + 2, y + 2, size - 4, size - 4, true)
  end

  setColor({1, 1, 1, 0.85})
  gfx.setfont(1, fontFace, getScaled(13))
  gfx.x, gfx.y = x + size + 6, y - 1
  gfx.drawstr(label)
end

local function drawMiniSplit(x, bottomY, rightX, label)
  -- Outlined action button with a "split" icon (one line branching into three).
  -- bottomY = bottom edge to align with (Last/Reset/Seed/Apply)
  -- rightX  = right edge to align with (end of the "All Channels" text)
  local h = getScaled(16)
  local y = bottomY - h
  local w = rightX - x

  gfx.setfont(1, fontFace, getScaled(12))
  local label_w, label_h = gfx.measurestr(label)

  local iconW = getScaled(12)
  local gap = getScaled(5)

  justSplitRect = {x = x, y = y, w = w, h = h}

  local hover  = pointInRect(gfx.mouse_x, gfx.mouse_y, justSplitRect)
  local lClick = (gfx.mouse_cap & 1) == 1

  -- background feedback
  if lClick and hover then
    setColor({1, 1, 1, 0.28})
    gfx.rect(x, y, w, h, true)
  elseif hover then
    setColor({1, 1, 1, 0.10})
    gfx.rect(x, y, w, h, true)
  end

  -- outline
  if hover then setColor({0.60, 0.60, 0.60, 1}) else setColor({0.38, 0.38, 0.38, 1}) end
  gfx.rect(x, y, w, h, false)

  -- icon + label centered together inside the frame
  local contentW = iconW + gap + label_w
  local startX = math.floor(x + (w - contentW) / 2)

  -- split icon: stem + three branches
  local cy = math.floor(y + h / 2)
  local ix = startX
  local stem = getScaled(4)
  local d = getScaled(4)
  local ex = ix + iconW - 1
  setColor({1, 1, 1, hover and 1 or 0.85})
  gfx.line(ix, cy, ix + stem, cy)
  gfx.line(ix + stem, cy, ex, cy - d)
  gfx.line(ix + stem, cy, ex, cy)
  gfx.line(ix + stem, cy, ex, cy + d)

  -- label
  setColor({1, 1, 1, hover and 1 or 0.85})
  gfx.x = startX + iconW + gap
  gfx.y = y + (h - label_h) / 2
  gfx.drawstr(label)
end

-- ROTARY KNOB (value 0..100, 270 degree sweep, 100 = fully clockwise)
local function drawKnob(cx, cy, r, v, hover, lo)
  local A0, A1 = -135 * math.pi / 180, 135 * math.pi / 180
  -- lo = -100: centre knob, 0 at 12 o'clock, -100 fully left, +100 fully right
  local ang = (lo == -100) and (A1 * v / 100) or (A0 + (A1 - A0) * (v / 100))
  local function pt(rad, a) return cx + math.sin(a) * rad, cy - math.cos(a) * rad end
  -- body (no ring around it)
  if hover then gfx.set(0.30, 0.30, 0.30, 1) else gfx.set(0.22, 0.22, 0.22, 1) end
  gfx.circle(cx, cy, r - 2, 1, 1)
  -- pointer: 1 px line, about 2.5 px thick at 150% scale (1 px looks too thin there)
  local x1, y1 = pt(r - 2, ang)
  gfx.set(1, 1, 1, 0.95)
  if scale >= 1.5 then
    local nx, ny = math.cos(ang), math.sin(ang)        -- unit vector at 90 degrees to the pointer
    for _, o in ipairs({ -0.75, 0, 0.75 }) do
      gfx.line(cx + nx * o, cy + ny * o, x1 + nx * o, y1 + ny * o, 1)
    end
  else
    gfx.line(cx, cy, x1, y1, 1)
  end
end

-- mouse wheel up / down = next / previous Random behavior (wraps around)
local function stepRandomMode(wheel)
  if wheel > 0 then
    currentRandomMode = currentRandomMode + 1
    if currentRandomMode > 5 then currentRandomMode = 1 end
    save_last_values()
  elseif wheel < 0 then
    currentRandomMode = currentRandomMode - 1
    if currentRandomMode < 1 then currentRandomMode = 5 end
    save_last_values()
  end
end

-- Value knob in the column left of a slider (Swing on Time Drift, Accent on Velocity).
-- Drag up/down = 1 % per pixel, wheel = 5 %, double-click = back to default.
-- Swing goes from -100 to 100 (0 at 12 o'clock), Accent from 0 to 100.
-- Returns: click used, mouse over or dragging.
local KNOB = { swing  = { drag = false, y = 0, v = 0,   last = -1000 },
               accent = { drag = false, y = 0, v = 100, last = -1000 } }
-- true while a knob is dragged and for a moment after a wheel / double-click / menu change:
-- the row label then shows the knob ("Swing 1/8: 60%", "Accent: 70%") instead of the slider
local KNOB_SHOW_S = 1.2
local function knobActive(key)
  local st = KNOB[key]
  return st.drag or (reaper.time_precise() - (st.touch or -100)) < KNOB_SHOW_S
end

local function valueKnob(r, key, default, tip, click, rclick, onRight)
  local st = KNOB[key]
  local before = values[key]
  local kr  = getScaled(8)
  local kcx = r.x - getScaled(25) + getScaled(10) / 2
  local kcy = r.y + r.h / 2
  local dx, dy = gfx.mouse_x - kcx, gfx.mouse_y - kcy
  local over = (dx * dx + dy * dy) <= (kr + getScaled(2)) ^ 2
  local v = values[key] or default
  local lo = (key == "swing") and -100 or 0
  drawKnob(kcx, kcy, kr, v, over or st.drag, lo)
  if over and not st.drag then                       -- tooltip (same delay as the overlap tick)
    if not st.hover then st.hover = os.clock() end
    if os.clock() - st.hover > 0.15 then tooltipText = tip .. v .. "%" end
  else
    st.hover = nil
  end
  local used = false
  if rclick and over and onRight then onRight(); used = true end
  if click and over then
    local now = os.clock()
    if now - st.last < 0.35 then values[key] = default; st.drag = false; st.touch = reaper.time_precise()
    else st.drag = true; st.y, st.v = gfx.mouse_y, v end
    st.last, used = now, true
  end
  if st.drag then
    if (gfx.mouse_cap & 1) == 1 then
      local nv = st.v + (st.y - gfx.mouse_y) / math.max(1, getScaled(1))
      values[key] = math.max(lo, math.min(100, math.floor(nv + 0.5)))
    else
      st.drag = false
    end
  end
  if over and gfx.mouse_wheel ~= 0 then
    values[key] = math.max(lo, math.min(100, (values[key] or default) + ((gfx.mouse_wheel > 0) and 5 or -5)))
    gfx.mouse_wheel = 0
    st.touch = reaper.time_precise()
  end
  if st.drag or values[key] ~= before then st.touch = reaper.time_precise() end
  return used, over or st.drag
end

-- RANDOM MODE MENU (ADDED)
-- ===========================
local function showRandomModeMenu()
    local menu = ""
    for mode = MODE_NATURAL, MODE_TRUE_RANDOM do
        local label = randomModeLabels[mode]
        if mode == currentRandomMode then
            menu = menu .. "!" .. label .. "|"
        else
            menu = menu .. label .. "|"
        end
    end

    gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y

    -- Block script exit while menu is open
    suppressClose = true
    local sel = gfx.showmenu(menu)

    -- Force a UI update and yield one scheduler tick to avoid race conditions
    gfx.update()
    reaper.defer(function() end)  -- tiny scheduling tick

    -- Now clear suppression and set cooldown safely
    suppressClose = false
    menuWasOpen = true
    menuCooldown = 3
    lastMouseCap = gfx.mouse_cap

	if sel and sel >= MODE_NATURAL and sel <= MODE_TRUE_RANDOM then
		currentRandomMode = sel
		save_last_values()   -- FIX: store mode persistence
	end

end
-- right-click on the Swing knob: choose the swing length
local function showSwingMenu()
  local cur, items = swingDivIndex(), {}
  for k = 1, #SWING_NAMES do items[k] = ((k == cur) and "!" or "") .. SWING_NAMES[k] end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  suppressClose = true                            -- the menu must not close the script
  local sel = gfx.showmenu(table.concat(items, "|"))
  gfx.update()
  reaper.defer(function() end)
  suppressClose, menuWasOpen, menuCooldown = false, true, 3
  lastMouseCap = gfx.mouse_cap
  sel = sel or 0
  if sel >= 1 and sel <= #SWING_DIVS then
    KNOB.swing.touch = reaper.time_precise()      -- show "Swing <length>: x%" on the Time Drift row
    values.swingDiv = sel
    saveSwingLen()
  end
end
-- SHOW/HIDE DESCRIPTIONS BUTTON (FULLY EDITABLE COLORS)
-- INFO BUTTON COLOR THEMES
------------------------------------------------------------
local infoHideColors = {
    bgNormal = {0.20, 0.20, 0.20, 1},
    bgHover  = {0.40, 0.40, 0.40, 1},
    outline   = {0.39, 0.39, 0.39, 1},
    textAlphaNormal = 0.72,
    textAlphaHover  = 1.00
}

local infoShowColors = {
    bgNormal  = {0.12, 0.12, 0.12, 1},
    bgHover   = {0.26, 0.26, 0.26, 1},
    outline   = {0.32, 0.32, 0.32, 1},
    textAlphaNormal = 0.50,
    textAlphaHover  = 1.00
}

-- DPI BUTTON COLORS
------------------------------------------------------------
local dpiHideColors = {
    bgNormal = {0.20, 0.20, 0.20, 1},
    bgHover  = {0.40, 0.40, 0.40, 1},
    outline   = {0.39, 0.39, 0.39, 1},
    textAlphaNormal = 0.72,
    textAlphaHover  = 1.00,
	text     = {1, 1, 1, 1}
}
local dpiShowColors = {
    bgNormal  = {0.12, 0.12, 0.12, 1},
    bgHover   = {0.26, 0.26, 0.26, 1},
    outline   = {0.32, 0.32, 0.32, 1},
    text      = {1, 1, 1, 1},
    textAlphaNormal = 0.50,
    textAlphaHover  = 1.00
}

-- DEFAULT COLORS FOR LAST / RESET / APPLY
------------------------------------------------------------
local bypassOnColors = {
    bgNormal = {0.88, 0.40, 0.13, 1},
    bgHover  = {0.96, 0.52, 0.22, 1},
    text     = {1, 1, 1, 1}
}

local defaultButtonColors = {
    bgNormal = {0.25, 0.25, 0.25, 1},
    bgHover  = {0.40, 0.40, 0.40, 1},
    text     = {1, 1, 1, 0.85}
}

-- SMART ZONES BUTTON COLORS
------------------------------------------------------------
local smartZonesColors = {
    -- When info display is enabled
    info_on = {
        on = {
            bgNormal = {0.12636, 0.15744, 0.1248, 0.00},
            bgHover  = {0.12636, 0.15744, 0.1248, 0.85},
            outline  = {0.316, 0.50, 0.30, 0.015},
            -- Text Settings
            textRGB         = {0.23, 0.51, 0.22, 1},
            textAlphaNormal = 1.00,
            textAlphaHover  = 1.00
        },
        off = {
			bgNormal = {0.175, 0.128, 0.124, 0.00},
			bgHover  = {0.175, 0.128, 0.124, 0.85},
			outline  = {0.42, 0.28, 0.22, 0.00},

			-- Text Settings
			textRGB         = {0.60, 0.22, 0.22, 1},
			textAlphaNormal = 1.00,
			textAlphaHover  = 1.00,
        }
    },
    -- When info display is disabled
    info_off = {
        on = {
			bgNormal  = {0.12, 0.12, 0.12, 0},
			bgHover   = {0.26, 0.26, 0.26, 0.30},
			outline   = {0.32, 0.32, 0.32, 0},
            -- Text Settings
            textRGB         = {1, 1, 1, 1},
            textAlphaNormal = 0.45,
            textAlphaHover  = 0.80
        },
        off = {
			bgNormal  = {0.12, 0.12, 0.12, 0},
			bgHover   = {0.26, 0.26, 0.26, 0.30},
			outline   = {0.32, 0.32, 0.32, 0},
            -- Text Settings
            textRGB         = {1, 1, 1, 1},
            textAlphaNormal = 0.45,
            textAlphaHover  = 0.80
        }
    }
}

-- SHOW/HIDE DESCRIPTIONS BUTTON
------------------------------------------------------------
local function drawDescriptionToggleButton()
    local btnW = getScaled(76)
    local btnH = getScaled(18)

    local y = getScaled(14) - getScaled(3)
    local x = gfx.w - btnW - getScaled(12)

    local hover = pointInRect(gfx.mouse_x, gfx.mouse_y, {x=x, y=y, w=btnW, h=btnH})
    local isHide = showDescriptions

    -- select correct theme
    local C = isHide and infoHideColors or infoShowColors

    -- background
    local bg = hover and C.bgHover or C.bgNormal
    gfx.set(bg[1], bg[2], bg[3], bg[4])
    gfx.rect(x, y, btnW, btnH, true)

    -- outline
    gfx.set(C.outline[1], C.outline[2], C.outline[3], C.outline[4])
    gfx.rect(x, y, btnW, btnH, false)

    -- text
    local label = INFO_LABELS[infoMode] or "Show Info"    -- the CURRENT mode
    local textAlpha = hover and C.textAlphaHover or C.textAlphaNormal

    gfx.set(1, 1, 1, textAlpha)
    gfx.setfont(1, fontFace, getScaled(baseFontSize))

    local tw = gfx.measurestr(label)
    gfx.x = x + (btnW - tw) / 2
    gfx.y = y + (btnH - getScaled(baseFontSize)) / 2
    gfx.drawstr(label)

    -- click
    local leftDownNow  = (gfx.mouse_cap & 1) == 1
    local leftDownPrev = (lastMouseCap & 1) == 1
    local leftClick    = leftDownNow and not leftDownPrev

    if leftClick and hover then                          -- Show -> Hover -> Hide -> Show
        infoMode = (infoMode % 3) + 1
        showDescriptions = (infoMode ~= 3)
        infoMode_save()
    end
end

-- SMART ZONES TOGGLE BUTTON (UPDATED WITH INACTIVE LOOK)
---------------------------------------------------------
local function drawSmartZonesButton()
    -- 1. Basic dimensions and position
    local btnW = getScaled(110)
    local btnH = getScaled(18)
    local y = getScaled(14) - getScaled(3) -- Same vertical line as Info button
    local x = (gfx.w - btnW) / 2           -- Horizontal centering
    -- 2. Hover detection
    local hover = pointInRect(gfx.mouse_x, gfx.mouse_y, {x=x, y=y, w=btnW, h=btnH})

	-- OVERLAY ACTIVATION FOR SMART ZONES HOVER
	------------------------------------------------------------
	if hover then
		activeKey = "smart_zones_tip"
	else
		if activeKey == "smart_zones_tip" then
			activeKey = nil
		end
	end
    -- 3. Select color group (info on/off)
    local currentGroup = showDescriptions and smartZonesColors.info_on or smartZonesColors.info_off
    -- 4. Select theme variant (smart zones on/off)
    local C = smartZonesEnabled and currentGroup.on or currentGroup.off

    -- Button drawing
    ------------------------------------------------------------
    -- Background
    local bg = hover and C.bgHover or C.bgNormal
    gfx.set(bg[1], bg[2], bg[3], bg[4])
    gfx.rect(x, y, btnW, btnH, true)
    -- OUTLINE
    gfx.set(C.outline[1], C.outline[2], C.outline[3], C.outline[4])
    gfx.rect(x, y, btnW, btnH, false)
    -- Text (color and alpha)
    local tRGB   = C.textRGB or {1, 1, 1} -- Default white if RGB missing
    local tAlpha = hover and C.textAlphaHover or C.textAlphaNormal
    gfx.set(tRGB[1], tRGB[2], tRGB[3], tAlpha)
    gfx.setfont(1, fontFace, getScaled(baseFontSize))
    -- Label and text centering
    local label = smartZonesEnabled and "Smart Zones ON" or "Smart Zones OFF"
    local tw = gfx.measurestr(label)
    gfx.x = x + (btnW - tw) / 2
    gfx.y = y + (btnH - getScaled(baseFontSize)) / 2
    gfx.drawstr(label)

    -- Click logic (always active)
    ------------------------------------------------------------
    local leftDownNow  = (gfx.mouse_cap & 1) == 1
    local leftDownPrev = (lastMouseCap & 1) == 1
    local leftClick    = leftDownNow and not leftDownPrev
	if leftClick and hover then
        -- 1. Toggle state & save (same as before)
        smartZonesEnabled = not smartZonesEnabled
        reaper.SetExtState("SmartAlignmentHDN", "smartZonesEnabled", smartZonesEnabled and "1" or "0", true)

        -- Force re-read trigger (focus toggle)
        ------------------------------------------------------------
        local activeEditor = reaper.MIDIEditor_GetActive()
        if activeEditor and reaper.JS_Window_SetFocus then   -- js_ReaScriptAPI is optional
            -- A) Send focus to MIDI editor (this wakes the notes)
            reaper.JS_Window_SetFocus(activeEditor)
            -- B) Small one-frame delay so REAPER can update
            reaper.defer(function()
                -- C) Pull focus back to our window
                local hwnd = reaper.JS_Window_Find("Smart Alignment Humanizer (HDN)", true)
                if hwnd then
                    reaper.JS_Window_SetFocus(hwnd)
                    -- D) Re-pin to prevent UI from hiding
                    if reaper.JS_Window_AttachTopmostPin then
                        reaper.JS_Window_AttachTopmostPin(hwnd)
                    end
                end
				-- E) Trigger data update here.
				-- If you have a note-reading function (e.g. GetNotes()),
				-- call it here so the script updates immediately.
				-- if GetUserSelectionZones then GetUserSelectionZones(reaper.MIDIEditor_GetTake(activeEditor)) end
            end)
        end
        -- 2. Mouse cleanup (prevents accidental double-click)
        lastMouseCap = -1
        gfx.mouse_x = -1
        lClick = false
    end
end

local function drawSegmentedSlider(i, s, val, x, y, w, h)
  local sx, sw = x + getScaled(132), w - getScaled(140)
  local steps = s.max - s.min + 1
  -- Time Drift (1) and Velocity (5): boxes touch each other (no gaps); every box edge is rounded
  -- to a whole pixel from the same grid, so there are never uneven gaps or overlaps.
  local gapless = ((i == 1 and values.driftMode ~= "note") or i == 5)
  local spacing = gapless and 0 or ((i == 1) and getScaled(2) or getScaled(3))   -- note mode: steps
  local boxW = (sw - spacing * (steps - 1)) / steps

  sliderRects[i] = {x = sx, y = y, w = sw, h = h}

  local isGhosted =
    (values.strength == 0)
    and (s.key == "reductionMode" or s.key == "overlapMode" or s.key == "multichannel")

  local alpha = isGhosted and 0.30 or 1.0

  for step = 0, steps - 1 do
    local bx = sx + step * (boxW + spacing)
    local bw = boxW
    if gapless then
      local x0 = math.floor(sx + step * sw / steps + 0.5)
      local x1 = math.floor(sx + (step + 1) * sw / steps + 0.5)
      bx, bw = x0, x1 - x0
    end

local idx = step + s.min
local fill = false

if i == 5 then
    -- CENTER-OUT LOGIC ONLY FOR VELOCITY
    local center = 10

    if val == center then
        -- only the center box is filled when the value is exactly Off
        fill = (idx == center)
    else
        -- when shifted left or right, the center box should also be considered filled
        if idx == center then
            fill = true
        elseif val > center then
            -- to the right of Off
            fill = (idx > center and idx <= val)
        else
            -- to the left of Off
            fill = (idx < center and idx >= val)
        end
    end
else
    -- standard behavior for all other sliders
    fill = (idx <= val)
	-- SPECIAL: Overlap Mode & Multichannel → only highlight the selected box
	if s.key == "overlapMode" or s.key == "multichannel" then
		fill = (idx == val)
	end
end

if fill then
    -- COLOR LOGIC
    local c

    if i == 1 then
        -- colour by the drift in ms (same colours as before: 20 ms = blue ... 120 ms = hot)
        local ms = drift_ms_of(values.strength)
        local eq = (ms <= 0) and 0 or math.floor(1 + 13 * (ms / 35 - 0.1) / 1.6142857 + 0.5)
        c = strength_color(math.max(1, math.min(28, eq)))
    elseif i == 2 then
        c = reductionColors[values.reductionMode]
		elseif i == 5 then
			local v_idx = values.velocity
			local dist = math.abs(v_idx - 10)

			-- direction color
			local targetColor = velocity_color(dist) or defaultBlue

			-- new pivot color
			local pivotColor = {1, 1, 1, 1}

			if dist == 0 then
				-- Off
				c = defaultBlue
			else
				if idx == 10 then
					-- 65% pivotColor + 35% targetColor
					c = {
						pivotColor[1] * 0.50 + targetColor[1] * 0.50,
						pivotColor[2] * 0.50 + targetColor[2] * 0.50,
						pivotColor[3] * 0.50 + targetColor[3] * 0.50,
						1
					}
				else
					-- remaining boxes: full color
					c = targetColor
				end
			end
    else
        c = defaultBlue
    end

    setColor(c, alpha)
else
    setColor({0.3, 0.3, 0.3, 1}, alpha * 0.4)
end

    gfx.rect(bx, y, bw, h, true)
  end
end

local function drawBiasSlider(x, y, w, h)
    biasRect = {x = x, y = y, w = w, h = h}

    -- background
	local b = values.bias or 0

	if math.abs(b) <= 3 then
		-- CENTER ZONE BACKGROUND
		gfx.set(0.15, 0.15, 0.15, 1)
	else
		-- ACTIVE BACKGROUND
		gfx.set(0.21, 0.21, 0.21, 1)
	end

	gfx.rect(x, y, w, h, true)

	local center_x = x + w / 2

	if math.abs(values.bias) <= 3 then
		-- CENTER ZONE COLOR
		gfx.set(0.10, 0.10, 0.10, 1)
	else
		-- ACTIVE ZONE COLOR
		gfx.set(0.5, 0.5, 0.5, 1)
	end

	gfx.line(center_x, y + 1, center_x, y + h - 2)

    -- bias value
	local v = values.bias or 0

	-- SNAP TO CENTER (±3%)
	if math.abs(v) <= 3 then
		v = 0
	end

	-- SNAP TO ±25% (±1%)
	if math.abs(v - 25) <= 1 then
		v = 25
	elseif math.abs(v + 25) <= 1 then
		v = -25
	end

	-- SNAP TO ±50% (±1%)
	if math.abs(v - 50) <= 1 then
		v = 50
	elseif math.abs(v + 50) <= 1 then
		v = -50
	end

	-- SNAP TO ±75% (±1%)
	if math.abs(v - 75) <= 1 then
		v = 75
	elseif math.abs(v + 75) <= 1 then
		v = -75
	end

	-- SNAP TO MAX (≥97%)
	if v >= 97 then
		v = 100
	end

	-- SNAP TO MIN (≤ -97%)
	if v <= -97 then
		v = -100
	end

	values.bias = v

    local t = v / 100
    local handle_x = center_x + t * (w/2 - getScaled(4))
    local handle_w = getScaled(6)

    -- COLOR LOGIC: different color if not centered
    if v ~= 0 then
        gfx.set(0.88, 0.938125, 1, 1)
    else
        gfx.set(0.35, 0.375, 0.41, 1)
    end

    -- handle
    gfx.rect(handle_x - handle_w/2, y + 1, handle_w, h - 2, true)
end

local function drawButton(text, x, y, w, h, colors, alpha, forceHover)
    local hover = forceHover or pointInRect(gfx.mouse_x, gfx.mouse_y, {x=x, y=y, w=w, h=h})

    -- background
    local bg = hover and colors.bgHover or colors.bgNormal
    setColor(bg)
    gfx.a = alpha or 1
    gfx.rect(x, y, w, h, true)

    -- outline (optional)
    if colors.outline then
        gfx.set(colors.outline[1], colors.outline[2], colors.outline[3], colors.outline[4])
        gfx.rect(x, y, w, h, false)
    end

    -- text alpha logic
    local ta = colors.textAlphaNormal or 1
    if hover and colors.textAlphaHover then
        ta = colors.textAlphaHover
    end

    -- text
    gfx.setfont(1, fontFace, getScaled(baseFontSize), 0)
    gfx.set(colors.text[1], colors.text[2], colors.text[3], (colors.text[4] or 1) * ta)

    if text:find("\n", 1, true) then
        -- two-line label (the two Seed buttons): the lower word ("Seed") is 1pt smaller than the normal
        -- font, the upper word ("Vel." / "Drift") is 2pt smaller and sits 1px lower
        local lines = {}
        for l in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
        gfx.setfont(1, fontFace, getScaled(baseFontSize - 1), 0)
        local _, lh = gfx.measurestr("Ag")
        local total = lh * #lines
        for k, l in ipairs(lines) do
            local dy = 0
            if k == 1 then
                gfx.setfont(1, fontFace, getScaled(baseFontSize - 2), 0)
                dy = getScaled(1)
            else
                gfx.setfont(1, fontFace, getScaled(baseFontSize - 1), 0)
            end
            local tw = gfx.measurestr(l)
            gfx.x = x + (w - tw) / 2
            gfx.y = y + (h - total) / 2 + (k - 1) * lh + dy
            gfx.drawstr(l)
        end
        return
    end

    local tw, th = gfx.measurestr(text)
    gfx.x = x + (w - tw) / 2
    gfx.y = y + (h - th) / 2
    gfx.drawstr(text)
end

local function updateScale(newScale)
  scale = newScale
  reaper.SetExtState("SmartAlignmentHDN", "gui_scale", tostring(scale), true)
  gfx.quit()

  reaper.defer(function()
    local w, h = getScaled(339), winH()
    local ok, l, t, r, b = false
    if reaper.JS_Window_GetRect then ok, l, t, r, b = reaper.JS_Window_GetRect(reaper.GetMainHwnd()) end   -- js_ReaScriptAPI is optional

    if ok then
      gfx.init("Smart Alignment Humanizer (HDN)", w, h, 0,
        l + (r - l - w) / 2,
        t + (b - t - h) / 2)
    else
      gfx.init("Smart Alignment Humanizer (HDN)", w, h, 0, 200, 200)
    end

  end)
end

function load_persistent_settings_only()
    -- LOAD SHOW / HOVER / HIDE INFO STATE
    infoMode_load()

    -- LOAD RANDOM VELOCITY MODE
    local rm = reaper.GetExtState("SmartAlignmentHDN", "randomMode")
    if rm ~= "" then
        currentRandomMode = tonumber(rm)
        values.randomMode = currentRandomMode
    end

    -- LOAD RESOLVE OVERLAPS STATE
    local ro = reaper.GetExtState("SmartAlignmentHDN", "resolveOverlaps")
    if ro ~= "" then
        resolveOverlaps = (ro == "1")
    end
end

load_persistent_settings_only()

-- MAIN LOOP
-- ===========================
local function main()
tooltipText = nil
tooltipTopLeft = false      -- true = draw the tooltip up-left of the mouse (controls near the bottom right)
-- START: robust char/menu/exit handling (paste here, replacing old block)
local char = gfx.getchar()
lClick = (gfx.mouse_cap & 1) == 1

if char == 32 then
    reaper.Main_OnCommand(40044, 0) -- Play/Stop toggle
    char = 0
end

if char == 27 then
    reaper.Main_OnCommand(40635, 0) -- Remove time selection
    return reaper.defer(main)
end

if char < 0 then
    -- If we are in a menu suppression/cooldown state, consume the negative char safely
    if (menuCooldown and menuCooldown > 0) or suppressClose or menuWasOpen then
        -- decrement cooldown if present
        if menuCooldown and menuCooldown > 0 then
            menuCooldown = menuCooldown - 1
            if menuCooldown == 0 then
                menuWasOpen = false
                suppressClose = false
            end
        else
            -- clear transient flags if they were set
            menuWasOpen = false
            suppressClose = false
            lastMouseCap = gfx.mouse_cap
        end
        -- do NOT increment exitCounter here; this was a menu-related negative char
        exitCounter = 0
    else
        -- Not a menu case: require two consecutive negative frames to actually exit
        exitCounter = exitCounter + 1
        if exitCounter >= 2 then
            return
        else
            -- consume this frame and continue (avoid immediate exit on single negative)
            return
        end
    end
else
    -- normal char: reset exit counter
    exitCounter = 0
end
-- END: robust char/menu/exit handling

  -- UNDO / REDO PASS-THROUGH
  local ctrl  = (gfx.mouse_cap & 4 == 4)
  local shift = (gfx.mouse_cap & 8 == 8)

  if ctrl then
    if char == 26 or char == 25 then LP.cancel(); LP.lastSig = LP.signature() end
    if char == 26 then
      if shift then
        with_channel_filter_kept(function() reaper.Main_OnCommand(40030, 0) end) -- Redo
      else
        with_channel_filter_kept(function() reaper.Main_OnCommand(40029, 0) end) -- Undo
      end
    elseif char == 25 then
      with_channel_filter_kept(function() reaper.Main_OnCommand(40030, 0) end) -- Redo
    end
  end

  local cap = gfx.mouse_cap
  local lClick = (cap & 1) == 1 and not ((lastMouseCap & 1) == 1)
  local rClick = (cap & 2) == 2 and not ((lastMouseCap & 2) == 2)

  -- Update last animation (placed here)
  ------------------------------------------------------
  update_last_anim()

  setColor({0.1, 0.1, 0.1, 1})
  gfx.rect(0, 0, gfx.w, gfx.h, true)

  local margin, lineH = getScaled(8), getScaled(21)
  local y = getScaled(14)

  local buttonsY = gfx.h - getScaled(75)          -- two rows of buttons at the bottom

  scaleRect.x, scaleRect.y = margin + getScaled(5), y - getScaled(3)

	-- DPI BUTTON THEME SWITCH
	local dpiTheme = showDescriptions and dpiHideColors or dpiShowColors

	drawButton(
		tostring(math.floor(scale*100)) .. "%",
		scaleRect.x, scaleRect.y,
		getScaled(45), getScaled(18),
		dpiTheme,
		1
	)

y = y + lineH * 1.5

drawDescriptionToggleButton()
drawSmartZonesButton()

-- GHOST‑WHEEL FLAG (reset before loop)
------------------------------------------------------------
local mouseIsOverAnySliderOrDescription = true
-- -> Reset -> Seed -> Apply)
local btnW, btnH = getScaled(51), getScaled(30)
local spacing = getScaled(57) -- Spacing between buttons

-- TOP ROW:    Last | Reset | Vel. Seed | Drift Seed
-- BOTTOM ROW: Bypass (from the left edge of Last to the right edge of Vel. Seed) | Apply
local driftSeedR = {x = gfx.w - getScaled(63), y = buttonsY, w = btnW, h = btnH}
local seedRect   = {x = driftSeedR.x - spacing, y = buttonsY, w = btnW, h = btnH}
local resetR     = {x = seedRect.x - spacing, y = buttonsY, w = btnW, h = btnH}
local lastR      = {x = resetR.x - spacing, y = buttonsY, w = btnW, h = btnH}

local rowGap  = getScaled(6)
local row2Y   = buttonsY + btnH + rowGap
local applyR  = {x = driftSeedR.x, y = row2Y, w = btnW, h = btnH}
local bypassR = {x = lastR.x, y = row2Y, w = (seedRect.x + seedRect.w) - lastR.x, h = btnH}

local offsetY = -2

driftSeedR.y = driftSeedR.y + offsetY
seedRect.y   = seedRect.y   + offsetY
resetR.y     = resetR.y     + offsetY
lastR.y      = lastR.y      + offsetY
applyR.y     = applyR.y     + offsetY
bypassR.y    = bypassR.y    + offsetY

-- Left column: "All Channels" is centred vertically on the Last button,
-- "Split Ch." is centred vertically on the Bypass button
local tickSize = getScaled(12)
local rowY = lastR.y + (lastR.h - tickSize) / 2
local rowHeight = getScaled(17)

drawCheckbox(margin + 2, rowY, "All Channels", allChannelsTick)
-- Right edge of the Split frame = end of the "All Channels" text
gfx.setfont(1, fontFace, getScaled(13))
local allChW = gfx.measurestr("All Channels")
local splitRight = (margin + 2) + getScaled(12) + 6 + allChW
-- never reach into the Bypass button (a click there must not start a split)
splitRight = math.min(splitRight, lastR.x - getScaled(4))
local splitH = getScaled(16)
drawMiniSplit(margin + 2, bypassR.y + (bypassR.h + splitH) / 2, splitRight, "Split Ch.")

-- Hover detection for the six buttons (plus smart zones)
------------------------------------------------------
local overlayButtonRects = {
    apply = applyR,
    driftseed = driftSeedR,
    seed = seedRect,
    reset = resetR,
    last = lastR,
    all_channels = tickRect,
    split = justSplitRect,

    -- Smart Zones hover area
    smart_zones_tip = {
        x = (gfx.w - getScaled(110)) / 2,
        y = getScaled(14) - getScaled(3),
        w = getScaled(110),
        h = getScaled(18)
    }
}

activeButton = nil

-- Mouse on the round "both seeds" button: both Seed buttons light up (it does what both do).
do
  local dx = gfx.mouse_x - (seedRect.x + seedRect.w + driftSeedR.x) / 2
  local dy = gfx.mouse_y - (seedRect.y + seedRect.h / 2)
  overSeedsDot = (dx * dx + dy * dy) <= (getScaled(7) + getScaled(1)) ^ 2
end

-- 0) GLOBAL DISABLE OF HOVER WHEN INFO IS HIDDEN
------------------------------------------------------------
if not showDescriptions then
    activeButton = nil
    showHover = false
    goto skip_hover_detection
end

-- 1) SOFT RESET (ONE FRAME ONLY) — FOR ALL BUTTONS EXCEPT SMART ZONES
------------------------------------------------------------
if suppressHoverOneFrame then
    activeButton     = nil
    activeKey        = nil
    lastHoverButton  = nil
    lastActiveButton = nil
    showHover        = false

    suppressHoverOneFrame = false
    goto skip_hover_detection
end

-- 2) HARD RESET (UNTIL MOUSE LEAVES) — ONLY FOR SMART ZONES
------------------------------------------------------------
if suppressHoverUntilMouseLeaves then

    activeButton     = nil
    activeKey        = nil
    lastHoverButton  = nil
    lastActiveButton = nil
    showHover        = false

    if pointInRect(gfx.mouse_x, gfx.mouse_y, overlayButtonRects.smart_zones_tip) then
        goto skip_hover_detection
    else
        suppressHoverUntilMouseLeaves = false
    end
end

-- 3) NORMAL HOVER DETECTION (ONLY IF NO SUPPRESSION)
------------------------------------------------------------
activeButton = nil
for key, r in pairs(overlayButtonRects) do
    if pointInRect(gfx.mouse_x, gfx.mouse_y, r) then
        activeButton = key
        break
    end
end
if overSeedsDot then activeButton = "both_seeds" end      -- info of both Seeds, one highlight

::skip_hover_detection::


-- While a fader / knob / Bias is held, passing over a button must not open its info
-- (it would hide the value being adjusted).
if (gfx.mouse_cap & 1) == 0 then activeSlider = nil end
adjustingControl = (gfx.mouse_cap & 1) == 1
                   and (activeSlider ~= nil or biasDragging or KNOB.swing.drag or KNOB.accent.drag)
if adjustingControl then
    activeButton, activeKey = nil, nil
    lastHoverButton, lastActiveButton = nil, nil
    showHover = false
end

-- HOVER IN / HOVER OUT DELAY LOGIC (SEPARATE DELAYS)
------------------------------------------------------
local now = reaper.time_precise()
-- Entered a button
if activeButton and activeButton ~= lastHoverButton then
    hoverStartTime = now
    lastHoverButton = activeButton
    lastActiveButton = activeButton   -- Keep last active button
end
-- Exited a button
if not activeButton and lastHoverButton ~= nil then
    hoverEndTime = now
    lastHoverButton = nil
    -- When leaving all buttons → next hover counts as first
    isFirstHover = true
end
-- Hover-in (with different delay on first hover)
if activeButton then

    -- Select delay depending on first or repeated hover
    local currentDelay = isFirstHover and firstHoverDelay or repeatHoverDelay
    if infoMode == 1 then currentDelay = currentDelay * 0.5 end   -- Show Info: descriptions come up twice as fast
    if now - hoverStartTime >= currentDelay then
        showHover = true
        isFirstHover = false   -- from now on use repeatHoverDelay
    end
end
-- Hover-out
if not activeButton then
    if now - hoverEndTime >= hoverDelayOut then
        showHover = false
    end
end
-- Bias slider mouse handling
if biasRect and pointInRect(gfx.mouse_x, gfx.mouse_y, biasRect) then
    mouseIsOverAnySliderOrDescription = true
    -- Wheel adjust (±5)
	if gfx.mouse_wheel > 0 then
		values.bias = math.min(100, (values.bias or 0) + 5)
		reaper.SetExtState("SmartAlignmentHDN", "bias", tostring(values.bias), true)
		gfx.mouse_wheel = 0
	elseif gfx.mouse_wheel < 0 then
		values.bias = math.max(-100, (values.bias or 0) - 5)
		reaper.SetExtState("SmartAlignmentHDN", "bias", tostring(values.bias), true)
		gfx.mouse_wheel = 0
	end
    -- Double‑click detection
    if lClick and (lastMouseCap & 1) == 0 then
        local now = reaper.time_precise()
        local dt = now - lastClickTime_bias

		if dt < 0.35 and pointInRect(lastClickX_bias, lastClickY_bias, biasRect) then
			values.bias = 0
			reaper.SetExtState("SmartAlignmentHDN", "bias", tostring(values.bias), true)
			biasLockUntilRelease = true
		end

        lastClickTime_bias = now
        biasDragging = true          -- this press started ON the bias bar
        lastClickX_bias = gfx.mouse_x
        lastClickY_bias = gfx.mouse_y
    end
end

-- Bias drag: ONLY a press that started on the bias bar drives it (and it keeps following the mouse
-- until release).  Passing over the bar while holding another slider/button does nothing.
if biasRect then
    if (gfx.mouse_cap & 1) == 0 then biasDragging = false end
    if biasDragging
       and not biasLockUntilRelease
       and (gfx.mouse_cap & 1) == 1
       and (gfx.mouse_x ~= lastMouseX or gfx.mouse_y ~= lastMouseY)
    then
        local rel = (gfx.mouse_x - biasRect.x) / biasRect.w
        rel = math.max(0, math.min(1, rel))
        values.bias = math.floor(((rel - 0.5) * 200) + 0.5)
        reaper.SetExtState("SmartAlignmentHDN", "bias", tostring(values.bias), true)
    end
end

-- GLOBAL GHOST‑WHEEL KILLER
------------------------------------------------------
if not mouseIsOverAnySliderOrDescription then
    gfx.mouse_wheel = 0
end

-- Step 4: Draw the descriptive block centered
------------------------------------------------------
if (showHover and lastActiveButton) or activeKey == "smart_zones_tip" then
    drawFullInfoList(activeKey or lastActiveButton)
end

drawButton("Last",  lastR.x,   lastR.y,   lastR.w,   lastR.h,  defaultButtonColors, 1)
-- Last button animation bar (passing swipe, manually clipped)
if lastAnimProgress > 0 then
    local x      = lastR.x
    local y      = lastR.y + lastR.h - (lastR.h * 0.10)   -- 10% from bottom
    local w_full = lastR.w
    local h_bar  = lastR.h * 0.10   -- 10% from bottom

    -- Bar width (fixed or DPI‑scaled)
    local w_anim = getScaled(98)

    -- Position: starts from the right and moves left
    local x_anim = x + w_full - (lastAnimProgress * (w_full + w_anim))

    -- Manual clipping:
    local clip_left  = x
    local clip_right = x + w_full

    local draw_x = math.max(x_anim, clip_left)
    local draw_w = math.min(x_anim + w_anim, clip_right) - draw_x

    if draw_w > 0 then
        gfx.set(1.00, 1.00, 1.00, 0.19)
        gfx.rect(draw_x, y, draw_w, h_bar, true)
    end
end

drawButton("Reset", resetR.x,  resetR.y,  resetR.w,  resetR.h, defaultButtonColors, 1)
drawButton("Vel.\nSeed",   seedRect.x,   seedRect.y,   seedRect.w,   seedRect.h,   defaultButtonColors, 1, overSeedsDot)
drawButton("Drift\nSeed",  driftSeedR.x, driftSeedR.y, driftSeedR.w, driftSeedR.h, defaultButtonColors, 1, overSeedsDot)
-- small round button on the gap between Vel. Seed and Drift Seed = both seeds at once
local bothR = getScaled(7)
local bothX = (seedRect.x + seedRect.w + driftSeedR.x) / 2
local bothY = seedRect.y + seedRect.h / 2
local bdx, bdy = gfx.mouse_x - bothX, gfx.mouse_y - bothY
local overBoth = (bdx * bdx + bdy * bdy) <= (bothR + getScaled(1)) ^ 2
gfx.set(0.10, 0.10, 0.10, 1)                                   -- dark ring keeps it apart from the buttons
gfx.circle(bothX, bothY, bothR + getScaled(2), 1, 1)
if overBoth then gfx.set(0.52, 0.52, 0.52, 1) else gfx.set(0.27, 0.27, 0.27, 1) end
gfx.circle(bothX, bothY, bothR, 1, 1)
if overBoth then gfx.set(0.75, 0.75, 0.75, 1) else gfx.set(0.55, 0.55, 0.55, 1) end
gfx.circle(bothX, bothY, bothR, 0, 1)
gfx.set(1, 1, 1, overBoth and 1 or 0.70)                    -- two small dots = two seeds
gfx.circle(bothX - getScaled(2), bothY - ((scale == 0.85) and 1 or 0), math.max(1, getScaled(1.3)), 1, 1)
if scale ~= 0.85 then                                          -- 85% zoom: left dot only
  gfx.circle(bothX + getScaled(2), bothY, math.max(1, getScaled(1.3)), 1, 1)
  local joinY = bothY + ((scale == 1.25 or scale == 1.5) and 1 or 0)   -- 125% / 150%: line 1 px lower
  gfx.line(bothX - getScaled(2), joinY, bothX + getScaled(2), joinY, 1)   -- joins the two dots
end
drawButton("Apply", applyR.x,  applyR.y,  applyR.w,  applyR.h, defaultButtonColors, 1)
drawButton(LP.bypass and "Bypassed" or "Bypass", bypassR.x, bypassR.y, bypassR.w, bypassR.h,
           LP.bypass and bypassOnColors or defaultButtonColors, 1)

-- APPLY FLASH FULL-BUTTON BLINK (slightly inset fill)
if applyFlash > 0 then
    local speed = 0.38

    if applyFlashVisible then
        -- Inner filled highlight (not outline)
        gfx.set(0.99, 0.99, 0.99, 0.38)
        -- 2px inset to avoid touching the outline
        gfx.rect(
            applyR.x + 2,
            applyR.y + 2,
            applyR.w - 4,
            applyR.h - 4,
            true -- filled
        )
    end

    applyFlash = applyFlash - speed

    if applyFlash <= 0 then
        applyFlashVisible = not applyFlashVisible
        applyFlashPhase = applyFlashPhase + 1

        if applyFlashPhase < 6 then
            applyFlash = 1
        else
            applyFlash = 0
            applyFlashVisible = false
        end
    end
end

local buttons = {
    { key = "last",         rect = lastR },
    { key = "reset",        rect = resetR },
    { key = "seed",         rect = seedRect },
    { key = "driftseed",    rect = driftSeedR },
    { key = "apply",        rect = applyR },
}

-- RIGHT CLICK MENU TRIGGER
if rClick then
    local velocityRect = sliderRects[5]
    if velocityRect and pointInRect(gfx.mouse_x, gfx.mouse_y, velocityRect) then
        showRandomModeMenu()
        -- Prevent the click that closed the menu from being treated as a UI click
        lastMouseCap = cap
        -- DO NOT return here; allow main loop to continue and handle char/menu cooldown logic
    end
end
-- RIGHT CLICK ON RESET → Reset all parameters to defaults
if rClick and pointInRect(gfx.mouse_x, gfx.mouse_y, resetR) then
		resetHover()
    local defaults = {
        driftMode = "ms",
        strength = DRIFT_MS_DEFAULT,
        reductionMode = 4,
        overlapMode = 1,
        multichannel = 1,
        velocity = 10,
        accent = 100,
        swing = 0,
        swingDiv = SWING_DEFAULT,
        bias = 0
    }
    -- Second Right-click brings back the previous settings, as long as nothing was changed since the reset
    local restore = resetUndo ~= nil
    for k, v in pairs(defaults) do
      if values[k] ~= v then restore = false end
    end
    if restore then
      values, resetUndo = resetUndo, nil
      reaper.SetExtState("SmartAlignmentHDN", "bias", tostring(values.bias or 0), true)
    else
      resetUndo, values = values, defaults
    end
    saveSwingLen()
    saveDriftMode()
    lastMouseCap = cap
end
-- LEFT CLICK LOGIC
  if lClick then
if pointInRect(gfx.mouse_x, gfx.mouse_y, scaleRect) and (reaper.time_precise() > scaleDebounce) then
        -- Set a 0.5 second "dead zone" (debounce) to prevent double-clicks
        scaleDebounce = reaper.time_precise() + 0.5

        updateScale(
            (scale == 1.0)  and 1.25 or
            (scale == 1.25) and 1.5  or
            (scale == 1.5)  and 0.85 or
            1.0
        )
        -- THE SHAKE: Force the script to re-calculate mouse position
        -- This fixes the "sticky" button issue when the mouse doesn't move
        gfx.mouse_x = -1
        gfx.mouse_y = -1
        lClick = false
        -- Re-attach the official Topmost Pin after the window resizes
        if reaper.JS_Window_AttachTopmostPin then
            reaper.defer(function()
                local hwnd = reaper.JS_Window_Find("Smart Alignment Humanizer (HDN)", true)
                if hwnd then
                    reaper.JS_Window_AttachTopmostPin(hwnd)
                end
            end)
        end
    elseif pointInRect(gfx.mouse_x, gfx.mouse_y, tickRect) then
		resetHover()
      allChannelsTick = not allChannelsTick

      -- SYNC WITH MIDI EDITOR CHANNEL FILTER
      -- ON  -> "Channel: Show all channels" (40217) = filter off
      -- OFF -> "Channel: Show only channel N" (40218..40233) = filter on,
      --        N = the editor's current "Draw events on channel"
      if allChannelsTick then
        reaper.MIDIEditor_LastFocused_OnCommand(40217, false)
      else
        local ed = reaper.MIDIEditor_GetActive()
        local ch = 0
        if ed then
          local v = reaper.MIDIEditor_GetSetting_int(ed, "default_note_chan")
          if v and v >= 0 and v <= 15 then ch = v end
        end
        reaper.MIDIEditor_LastFocused_OnCommand(40218 + ch, false)
      end

    elseif pointInRect(gfx.mouse_x, gfx.mouse_y, justSplitRect) then
		resetHover()
      LP.cancel()   -- uncommitted preview is discarded before splitting
      local ed = reaper.MIDIEditor_GetActive()
      local tk = reaper.MIDIEditor_GetTake(ed)
      if tk then execute_split_logic(reaper.GetMediaItemTake_Item(tk)) end

elseif pointInRect(gfx.mouse_x, gfx.mouse_y, resetR) then
		resetHover()
		-- LEFT CLICK ON RESET → restore the notes to their pre-preview state
		LP.cancel()
		LP.lastSig = LP.signature()
		-- Cancels the seed → Apply will not animate
		seedArmed = false

	elseif pointInRect(gfx.mouse_x, gfx.mouse_y, bypassR) then
		resetHover()
		LP.set_bypass(not LP.bypass)

	elseif pointInRect(gfx.mouse_x, gfx.mouse_y, lastR) then
		resetHover()
		load_last_values_full()

	elseif overBoth then
		-- BOTH SEEDS: what Vel. Seed and Drift Seed do, in one go (one new random field for both)
		resetHover()
		LP.bypass = false
		LP.seed()                  -- nil = Time Drift AND Velocity random
		save_last_values()
		seedArmed = true
		trigger_last_anim()

	elseif pointInRect(gfx.mouse_x, gfx.mouse_y, seedRect) then
		resetHover()
		-- New random field → rendered live. Nothing is final until Apply.
		LP.bypass = false          -- a new Seed is meant to be heard
		LP.seed("vel")             -- VELOCITY random only
		save_last_values()
		-- Arms the Apply animation
		seedArmed = true
		-- Trigger last animation
		trigger_last_anim()

elseif pointInRect(gfx.mouse_x, gfx.mouse_y, driftSeedR) then
		resetHover()
	LP.bypass = false
	LP.seed("drift")           -- TIME DRIFT random only (note positions)
	save_last_values()
	seedArmed = true
	trigger_last_anim()

elseif pointInRect(gfx.mouse_x, gfx.mouse_y, applyR) then
		resetHover()
	-- COMMIT: what is on screen becomes permanent (+ undo point)
	if LP.bypass then LP.set_bypass(false) end     -- Apply commits the humanized result
	LP.commit()
	LP.lastSig = LP.signature()
	---------------------------------------------------------
    -- Trigger last animation (always)
    trigger_last_anim()
    -- Run animation only if Seed was armed
    if seedArmed then
        applyFlash = 1
        applyFlashPhase = 0
        applyFlashVisible = true
    end
    -- Seed is always consumed after Apply
    seedArmed = false

else
    -- Freeze slider hit-testing during hover mode
    if not showHover then
        for i, r in ipairs(sliderRects) do
            if pointInRect(gfx.mouse_x, gfx.mouse_y, r) then
                activeSlider = i
                break
            end
        end
    end
end
	end
  if activeSlider and (cap & 1) == 1 then
    local r, s = sliderRects[activeSlider], sliders[activeSlider]
    values[s.key] =
      math.max(
        s.min,
        math.min(
          s.max,
          math.floor(
            math.max(0, math.min(1, (gfx.mouse_x - r.x) / r.w))
            * (s.max - s.min + 1)
          ) + s.min
        )
      )
	else
		if not showHover then
			activeSlider = nil
		end
	end

-- MAIN SLIDER LOOP
------------------------------------------------------------
-- Time Drift fader: 28 ms steps or 18 note steps (+ Off)
sliders[1].max = driftMax()
if values.strength > sliders[1].max then values.strength = sliders[1].max end
if not showHover then
for i, s in ipairs(sliders) do
    -- SECTION HEADER "Overlap & channel settings" (click = collapse / expand)
    ------------------------------------------------------------
    if i == 2 then
      local hh = getScaled(ADV_HEADER_H)
      local hr = { x = margin, y = y - getScaled(6), w = gfx.w - margin * 2, h = hh - getScaled(4) }
      local hov = pointInRect(gfx.mouse_x, gfx.mouse_y, hr)
      local c = hov and 0.85 or 0.62
      local tcx, tcy, ts = margin + getScaled(6), hr.y + hr.h / 2, getScaled(4)
      gfx.set(c, c, c, 1)
      if advCollapsed then                                  -- pointing right = closed
        gfx.triangle(tcx - ts * 0.6, tcy - ts, tcx - ts * 0.6, tcy + ts, tcx + ts * 0.8, tcy)
      else                                                  -- pointing down = open
        gfx.triangle(tcx - ts, tcy - ts * 0.6, tcx + ts, tcy - ts * 0.6, tcx, tcy + ts * 0.8)
      end
      gfx.setfont(1, fontFace, getScaled(baseFontSize - 1))
      local title = advCollapsed and "Focus:" or "Overlap & channel settings"   -- closed: "Focus: Free · Linked"
      local focusCut = (advCollapsed and scale == 1.5) and 1 or 0
      gfx.setfont(1, fontFace, getScaled(baseFontSize - 1) - focusCut)
      local tw, th = gfx.measurestr(title)
      gfx.x, gfx.y = margin + getScaled(16), tcy - th / 2
      gfx.drawstr(title)
      local xEnd, lineEnd, overTick = gfx.x, hr.x + hr.w, false
      if advCollapsed then                                  -- show what is used while closed
        gfx.set(0.45, 0.89, 0.44, 1)
        gfx.drawstr("  Free · Linked")
        xEnd = gfx.x
        gfx.setfont(1, fontFace, getScaled(baseFontSize - 1))    -- "Fix overlaps" keeps its size
        -- the "Corrects overlaps" tick lives on the (hidden) Focus row: closed, it sits here
        local lbl = "Fix overlaps"
        local lw = gfx.measurestr(lbl)
        local bs = getScaled(12)
        local faders = sliderRects[1]                            -- text ends where the faders end
        local lx = math.floor(faders.x + faders.w + 0.5) - lw
        local bx, by = lx - getScaled(5) - bs, tcy - bs / 2
        tickOverlapRect.x, tickOverlapRect.y = bx - 2, hr.y      -- clicked by the overlap-tick handler below
        tickOverlapRect.w, tickOverlapRect.h = (hr.x + hr.w) - (bx - 2), hr.h
        overTick = pointInRect(gfx.mouse_x, gfx.mouse_y, tickOverlapRect)
        setColor({0.3, 0.3, 0.3, 1})                        -- same look as the tick next to Focus
        gfx.rect(bx, by, bs, bs, false)
        if resolveOverlaps then
          setColor(defaultBlue)
          gfx.rect(bx + 2, by + 2, bs - 4, bs - 4, true)
        end
        local lc = overTick and 0.95 or 0.75
        gfx.set(lc, lc, lc, 1)
        gfx.x, gfx.y = lx, tcy - th / 2
        gfx.drawstr(lbl)
        lineEnd = bx - getScaled(8)
      end
      if lineEnd > xEnd + getScaled(8) then
        gfx.set(0.30, 0.30, 0.30, 1)                        -- thin line up to the right edge (or the tick)
        gfx.line(xEnd + getScaled(8), tcy, lineEnd, tcy, 1)
      end
      if hov then
        mouseIsOverAnySliderOrDescription = true
        if overTick then
          tooltipText = "Corrects overlaps\nat any distance\nbelow the target\nTime Drift.\n(Used on Apply.)"
        elseif advCollapsed then
          tooltipText = "Click to show Reduction, Focus\nand Multichannel.\nClosed = Focus: Free, Linked."
        end
      end
      if lClick and hov and not overTick then
        advCollapsed = not advCollapsed
        reaper.SetExtState("SmartAlignmentHDN", "advCollapsed", advCollapsed and "1" or "0", true)
        local d, wx, wy = gfx.dock(-1, 0, 0, 0, 0)          -- keep the window where it is
        gfx.init("", getScaled(339), winH(), d, wx, wy)
        lClick = false
      end
      y = y + hh
    end
    if advCollapsed and i >= 2 and i <= 4 then
      -- hidden rows: no hit area left behind (ipairs over sliderRects must not stop, so no nil)
      sliderRects[i] = { x = -1, y = -1, w = 0, h = 0 }
      goto next_slider
    end
    -- text of this row: always in Show Info, only while the mouse is over the row in Hover Info
    local rowTop = y - getScaled(6)
    local rowHover = gfx.mouse_y >= rowTop and gfx.mouse_y < rowTop + lineH * 3
                     and gfx.mouse_x >= 0 and gfx.mouse_x < gfx.w
    local showRowText = (infoMode == 1) or (infoMode == 2 and rowHover)
    gfx.setfont(1, fontFace, getScaled(baseFontSize))

    local isInactive =
      (values.strength == 0)
      and (s.key == "reductionMode" or s.key == "overlapMode" or s.key == "multichannel")

    setColor(isInactive and {0.67,0.67,0.67,0.67} or {1, 1, 1, 0.85}, isInactive and 0.3 or 1)

    -- while its knob is being adjusted, a row shows the knob instead of its slider value
    local kOver = (s.key == "strength" and knobActive("swing") and "swing")
               or (s.key == "velocity" and knobActive("accent") and "accent") or nil
    local rowLabel = (kOver == "swing" and ("Swing " .. SWING_LABELS[swingDivIndex()]))
                  or (kOver == "accent" and "Accent") or s.label
    local zoomCut = (scale == 1.5) and 1 or 0                          -- 150% zoom: row texts 1pt smaller
    -- Time Drift: a long value ("1/1024D", "120 ms") must not run into the Swing knob:
    -- then label + value are 1 pt smaller (2 pt at most) - only when they would not fit
    -- (the same for "Swing 1/16D: -100%" while the Swing knob is turned)
    local driftCut = 0
    local swingTight = kOver == "swing" and math.abs(values.swing or 0) == 100
                       and (SWING_LABELS[swingDivIndex()]:match("1/16[DT]$") or SWING_LABELS[swingDivIndex()]:match("1/32[DT]$"))
    local txt
    if kOver == "swing" then
      txt = ((values.swing or 0) == 0) and "Off" or (values.swing .. "%")
    elseif s.key == "strength" and not kOver and (values.strength or 0) > 0 then
      txt = (values.driftMode == "note") and DRIFT_NOTE_LABEL[values.strength] or (DRIFT_MS[values.strength] .. " ms")
    end
    if txt then
      local knobLeft = getScaled(132) - getScaled(25) + getScaled(10) / 2 - getScaled(8)   -- from the left margin
      for c = 0, 2 do
        driftCut = c
        gfx.setfont(1, fontFace, getScaled(baseFontSize) - zoomCut - c)
        local w1 = gfx.measurestr(swingTight and ("Swing" .. SWING_LABELS[swingDivIndex()] .. ": ") or (rowLabel .. ": "))
        gfx.setfont(1, fontFace, getScaled(baseFontSize) - zoomCut - c, 98)
        if w1 + gfx.measurestr(txt) <= knobLeft - getScaled(3) then break end
      end
    end
    gfx.setfont(1, fontFace, getScaled(baseFontSize) - zoomCut - driftCut)   -- same size on every row
    gfx.x, gfx.y = margin, y
    -- 1/16D, 1/16T, 1/32D, 1/32T at 100% only: no gap after "Swing", and "Swing" in the description grey
    if swingTight then
      setColor({0.53, 0.53, 0.53, 1}, 1)       -- between the description grey and the dim Bias grey
      gfx.drawstr("Swing")
      setColor({1, 1, 1, 0.85}, 1)
      gfx.drawstr(SWING_LABELS[swingDivIndex()] .. ": ")
    else
      gfx.drawstr(rowLabel .. ": ")
    end

    -- VALUE DISPLAY
    ------------------------------------------------------------
    local dV =
      (s.key == "strength"
        and (values[s.key] == 0 and "Off"
             or ((values.driftMode == "note") and DRIFT_NOTE_LABEL[values[s.key]] or (DRIFT_MS[values[s.key]] .. " ms"))))
	  or (s.key == "reductionMode"
	  and math.floor(100 - (reduction_map[values[s.key]] * 100) + 0.5) .. "%")
      --or (s.key == "reductionMode"
      --and ((values[s.key]+1)*10).."%")
      or (s.key == "overlapMode"
        and ({[0]="Lock", [1]="Chain", [2]="Chord", [3]="Free"})[values.overlapMode])
      or (s.key == "multichannel"
        and ({[0]="Unlinked", [1]="Linked"})[values.multichannel])
      or velocity_levels[values.velocity]

    local valColor =
      (s.key == "strength" and values[s.key] == 0
        or s.key == "velocity" and values.velocity == 10)
      and warningRed or {1,1,1,0.85}
    if kOver then
      local kv = values[kOver] or ((kOver == "accent") and 100 or 0)
      dV = (kOver == "swing" and kv == 0) and "Off" or (kv .. "%")
      valColor = (dV == "Off") and warningRed or {1,1,1,0.85}
    end

	local fontSize = getScaled(baseFontSize)
	local yOffset, xOffset = 0, 0
	-- NEW: 1px lower for ALL mode labels at 125% DPI
	if scale == 1.25 then
		yOffset = yOffset + 1
	end

    setColor(valColor, isInactive and 0.3 or 1)
    gfx.setfont(1, fontFace, fontSize - zoomCut - driftCut, 98)

    gfx.x = gfx.x + xOffset
    gfx.y = gfx.y + yOffset
    if scale == 0.85 then gfx.y = gfx.y - 1 end      -- 85% zoom: values 1 px higher
    gfx.drawstr(dV)

    -- SLIDER DRAW
    ------------------------------------------------------------
    drawSegmentedSlider(
      i, s, values[s.key],
      margin, y - getScaled(6),
      gfx.w - margin * 2 + getScaled(4),
      lineH
    )

-- OVERLAP TICKBOX DRAW (ONLY FOR FOCUS MODE)
------------------------------------------------
if s.key == "overlapMode" then
    local r = sliderRects[i]
    if r then
        local boxSize = getScaled(10)

        tickOverlapRect.x = r.x - getScaled(25)
        tickOverlapRect.y = r.y + (r.h - boxSize) / 2
        tickOverlapRect.w = boxSize
        tickOverlapRect.h = boxSize

        -- ζωγράφισε το κουτάκι (χωρίς label)
        drawCheckbox(
            tickOverlapRect.x,
            tickOverlapRect.y,
            "",
            resolveOverlaps
        )

		-- ΜΟΝΟ αυτό μπαίνει εδώ
		if isMouseInRect(tickOverlapRect) then
			-- Αν δεν έχουμε ξεκινήσει ήδη να μετράμε, πάρε τον τρέχοντα χρόνο
			if not mouseStartTime then
				mouseStartTime = os.clock()
			end

			-- Αν πέρασαν π.χ. 0.5 δευτερόλεπτα, τότε δείξε το κείμενο
			if os.clock() - mouseStartTime > 0.15 then
				tooltipText = "Corrects overlaps\nat any distance\nbelow the target\nTime Drift."
			end
		else
			-- Αν το ποντίκι βγήκε από το rect, μηδένισε τον χρόνο
			mouseStartTime = nil
		end
    end
end

    -- KNOBS: Swing on the Time Drift line, Accent on the Velocity line
    ------------------------------------------------------------
    if (s.key == "strength" or s.key == "velocity") and sliderRects[i] then
      local used, active
      if s.key == "strength" then
        used, active = valueKnob(sliderRects[i], "swing", 0, "Swing (" .. SWING_NAMES[swingDivIndex()] .. " notes).\n12 o'clock = 0% (off).\nRight: swing, up to 100%.\nLeft: reverse swing (the\nnote moves earlier).\nRight-click: swing length\n1/2 ... 1/32, each also\ndotted and triplet.\nNow: ", lClick, rClick, showSwingMenu)
      else
        used, active = valueKnob(sliderRects[i], "accent", 100, "Downbeat / offbeat accents.\n100% = full rules,\n0% = pure random.\nNow: ", lClick)
      end
      if used then lClick = false end
      if active then mouseIsOverAnySliderOrDescription = true end
    end

    -- UNIVERSAL SLIDER WHEEL HANDLER (NO GHOST WHEEL)
    ------------------------------------------------------------
    do
        local r = sliderRects[i]

        if r and pointInRect(gfx.mouse_x, gfx.mouse_y, r) then
            if gfx.mouse_wheel > 0 then
                values[s.key] = math.min(s.max, values[s.key] + 1)
            elseif gfx.mouse_wheel < 0 then
                values[s.key] = math.max(s.min, values[s.key] - 1)
            end
            gfx.mouse_wheel = 0
            mouseIsOverAnySliderOrDescription = true
        end
    end

    -- VELOCITY SPECIAL WHEEL HANDLER
    ------------------------------------------------------------
    if s.key == "velocity" then
        local velocityRect = sliderRects[5]

        local subY = y + lineH * 1.6 + getScaled(1)
        local subRect = {
            x = 0,
            y = subY,
            w = gfx.w,
            h = getScaled(baseFontSize) + getScaled(6)
        }

        local overSlider = velocityRect and pointInRect(gfx.mouse_x, gfx.mouse_y, velocityRect)
        local overSub    = pointInRect(gfx.mouse_x, gfx.mouse_y, subRect)

        -- Wheel on slider → change velocity mode
        if overSlider then
            if gfx.mouse_wheel > 0 then
                values.velocity = math.min(20, values.velocity + 1)
            elseif gfx.mouse_wheel < 0 then
                values.velocity = math.max(0, values.velocity - 1)
            end
            gfx.mouse_wheel = 0
            mouseIsOverAnySliderOrDescription = true

        -- Wheel on description → change randomizer mode
        elseif overSub then
            stepRandomMode(gfx.mouse_wheel)
            gfx.mouse_wheel = 0
            mouseIsOverAnySliderOrDescription = true
        end
    end

    -- DESCRIPTION LOGIC
    ------------------------------------------------------------
    local infoT, subT = ""

    if s.key == "strength" then
        local v = values.strength
        if v == 0 then
          infoT = strength_desc[0]
        elseif values.driftMode == "note" then
          local bpm = drift_bpm()
          infoT = string.format("%s = Max drift ±%.1f ms at %s BPM", DRIFT_NOTE_LABEL[v], drift_ms_of(v, "note", bpm),
                                (math.abs(bpm - math.floor(bpm + 0.5)) < 0.05) and string.format("%d", math.floor(bpm + 0.5)) or string.format("%.1f", bpm))
        else
          infoT = string.format("Max note drift: ±%d ms (same at any tempo)", DRIFT_MS[v])
        end

    elseif s.key == "reductionMode" then
        if values.overlapMode == 2 then
			local displayPercent = math.floor(reduction_map[values.reductionMode or 4] * 100 + 0.5)
            infoT = "Overlapped notes + chords receive " .. displayPercent .. "% Time Drift"
        else
            infoT = reduction_desc[values.reductionMode]
        end
        subT = 'Only active when “Focus” is Chain or Chord'

    elseif s.key == "overlapMode" then
        if values.overlapMode == 2 then
            infoT = overlap_desc[2]
            subT = "Large notes pull smaller parallel notes with them"
        else
            infoT = overlap_desc[values.overlapMode]
        end

    elseif s.key == "multichannel" then
        local ft = multi_desc[values.multichannel]
        infoT, subT = ft:match("(.-)\n(.*)")

    elseif s.key == "velocity" then
        infoT = velocity_desc_info[values.velocity]

        local modeNames = {
            [1] = "Natural",
            [2] = "Groove",
            [3] = "Expressive",
            [4] = "Chaotic",
            [5] = "Random"
        }

        modeLabel = modeNames[currentRandomMode] or "Random"
        subT = "Random behavior: " .. modeLabel .. " (R‑Click / Wheel on slider)"
    end

	-- DRAW FIRST LINE
	------------------------------------------------------------
	setColor({0.67,0.67,0.67,0.67}, isInactive and 0.3 or 1)
	gfx.setfont(1, fontFace, getScaled(baseFontSize))

	local tw = gfx.measurestr(infoT)
	gfx.x, gfx.y = (gfx.w - tw) / 2, y + lineH * 0.8 + getScaled(3)
	if showRowText then
		gfx.drawstr(infoT)
	end
	-- Independent vertical offset for Bias block when Show Info is ON
	local biasOffset = showDescriptions and 0 or getScaled(-17)
	-- DRAW BIAS SLIDER
	if s.key == "strength" then
		local biasH = lineH * 0.5
		local sx = margin
		local sw = gfx.w - margin * 2 + getScaled(4)
		local sy = y + lineH * 1.4 + getScaled(9) + biasOffset

		local biasValue = values.bias or 0

		drawBiasSlider(
			sx + getScaled(131.5),
			sy,
			sw - getScaled(140),
			biasH,
			biasValue
		)
		-- TIME DRIFT UNIT SWITCH  [ ms | note ]  at the left of the Bias row
		do
			local h, segW, gap = getScaled(14), getScaled(27), getScaled(2)
			local x0, y0 = margin, math.floor(sy + biasH / 2 - h / 2 + 0.5)
			gfx.setfont(1, fontFace, getScaled(baseFontSize - 3))
			local over = gfx.mouse_x >= x0 and gfx.mouse_x <= x0 + 2 * segW + gap
			             and gfx.mouse_y >= y0 and gfx.mouse_y <= y0 + h
			for k, lab in ipairs({ "ms", "note" }) do
				local bx = x0 + (k - 1) * (segW + gap)
				local mode = (k == 1) and "ms" or "note"
				local on = (values.driftMode == mode)
				if on then gfx.set(0.67, 0.67, 0.67, 1) else gfx.set(0.3, 0.3, 0.3, over and 0.75 or 0.55) end
				gfx.rect(bx, y0, segW, h, true)
				local tw, th = gfx.measurestr(lab)
				if on then gfx.set(0.10, 0.10, 0.10, 1) else gfx.set(0.75, 0.75, 0.75, 1) end
				gfx.x, gfx.y = bx + (segW - tw) / 2, y0 + (h - th) / 2
				gfx.drawstr(lab)
				if lClick and gfx.mouse_x >= bx and gfx.mouse_x <= bx + segW and gfx.mouse_y >= y0 and gfx.mouse_y <= y0 + h then
					setDriftMode(mode)
					lClick = false
				end
			end
			if over then
				mouseIsOverAnySliderOrDescription = true
				tooltipText = "Time Drift unit:\nms = fixed time, any tempo\nnote = follows the tempo, in\nsteps 1/1024 ... 1/32 (with\ndotted and triplet)"
			end
			gfx.setfont(1, fontFace, getScaled(baseFontSize))
		end
	end

	-- Bias Label (uses the same font & size as the sub‑descriptions)
	------------------------------------------------------------
	if s.key == "strength" then
		local rawBias   = values.bias or 0
		local biasLabel = string.format("Bias: %d%%", rawBias)
		-- same baseline as sub-descriptions
		local subY = y + lineH * 1.6 + getScaled(1)
		-- Note: Uses the same font size as the sub‑descriptions (baseFontSize)
		gfx.setfont(1, fontFace, getScaled(baseFontSize))
		-- Dynamic color for Bias label/value
		if math.abs(rawBias) <= 3 then
			-- CENTER ZONE TEXT COLOR
			gfx.set(0.40, 0.40, 0.40, 1)
		else
			-- ACTIVE TEXT COLOR
			gfx.set(0.70, 0.70, 0.70, 1)
		end

		gfx.x = margin + getScaled(61)
		gfx.y = subY + 0.9
		if showRowText then
			gfx.drawstr(biasLabel)
		end
	end

    -- DRAW SECOND LINE (VELOCITY SPECIAL)
    ------------------------------------------------------------
    if subT and subT ~= "" then

        if i == 2 and (values.overlapMode == 0 or values.overlapMode == 3) then
            setColor({0.60, 0.22, 0.22, 1}, isInactive and 0.3 or 1)
        else
            setColor({0.40, 0.40, 0.40, 1}, isInactive and 0.3 or 1)
        end

        local subY = y + lineH * 1.6 + getScaled(1)

        if s.key ~= "velocity" then
            local stw = gfx.measurestr(subT)
            gfx.x, gfx.y = (gfx.w - stw) / 2, subY
		if showRowText then
			gfx.drawstr(subT)
		end

        else

			-- "Random behavior: <mode> (Wheel here or R-Click bar)": first two parts in the normal font,
			-- the part in brackets 1 pt smaller; the mouse wheel works on the slider and on this line
			local big, small = getScaled(baseFontSize), getScaled(baseFontSize - 1)
			local before, mode = "Random behavior: ", modeLabel
			gfx.setfont(1, fontFace, big)
			local before_w = gfx.measurestr(before)
			local mode_w   = gfx.measurestr(mode)
			gfx.setfont(1, fontFace, small)
			local tail, tw = { " (", "Wheel here", " or ", "R-Click bar", ")" }, {}
			for k = 1, 5 do tw[k] = gfx.measurestr(tail[k]) end
			local sub_w = before_w + mode_w + tw[1] + tw[2] + tw[3] + tw[4] + tw[5]
			local base_x = (gfx.w - sub_w) / 2
			local base_y = subY + (showDescriptions and 0 or -9)

			-- wheel on this line = next / previous Random behavior
			local subRect = {
				x = base_x,
				y = base_y,
				w = sub_w,
				h = getScaled(baseFontSize) + getScaled(6)
			}
			-- Mouse wheel on the description
			if pointInRect(gfx.mouse_x, gfx.mouse_y, subRect) then
				stepRandomMode(gfx.mouse_wheel)
				gfx.mouse_wheel = 0
				mouseIsOverAnySliderOrDescription = true
			end

			-- highlight while the mouse is over the Velocity slider or this line
			local velocityRect = sliderRects[5]
			local isHover =
				(velocityRect and pointInRect(gfx.mouse_x, gfx.mouse_y, velocityRect))
				or pointInRect(gfx.mouse_x, gfx.mouse_y, subRect)

			gfx.setfont(1, fontFace, big)
			gfx.set(0.40, 0.40, 0.40, 1)
			gfx.x, gfx.y = base_x, base_y
			gfx.drawstr(before)
			local c = modeColors[modeLabel] or {0.67, 0.67, 0.67, 1}
			gfx.set(c[1], c[2], c[3], c[4])
			gfx.x, gfx.y = base_x + before_w, base_y
			gfx.drawstr(mode)
			gfx.setfont(1, fontFace, small)
			local x = base_x + before_w + mode_w
			for k = 1, 5 do                          -- "Wheel here" / "R-Click bar" light up on hover
				local g = isHover and ((k % 2 == 0) and 0.71 or 0.48) or 0.40
				gfx.set(g, g, g, 1)
				gfx.x, gfx.y = x, base_y + ((k >= 2 and k <= 4) and 1 or 0)
				gfx.drawstr(tail[k])
				x = x + tw[k]
			end
			gfx.setfont(1, fontFace, getScaled(baseFontSize))
		end
    end

    y = y + lineH * 3
    ::next_slider::
end
end
-- CLICK HANDLER FOR OVERLAP TICKBOX (AFTER SLIDER LOOP)
------------------------------------------------------------
if lClick and pointInRect(gfx.mouse_x, gfx.mouse_y, tickOverlapRect) then
    resolveOverlaps = not resolveOverlaps
    save_last_values()
    lClick = false
    -- ΠΡΟΣΟΧΗ: ΧΩΡΙΣ return εδώ
end
-- TOOLTIP DRAW (πάνω από όλα τα UI elements)
if adjustingControl then tooltipText = nil end
if tooltipText then
    local pad = getScaled(6)

    -- Σπάμε το κείμενο σε γραμμές
    local lines = {}
    for line in tooltipText:gmatch("[^\n]+") do
        table.insert(lines, line)
    end

    gfx.setfont(1, fontFace, getScaled(baseFontSize))

    -- Measure width & height
    local maxW = 0
    local _, lineH = gfx.measurestr("A")
    for _, line in ipairs(lines) do
        local w = gfx.measurestr(line)
        if w > maxW then maxW = w end
    end
    local totalH = #lines * lineH

    -- Tooltip position: down-right of the mouse, or up-left for controls near the bottom right,
    -- and never outside the window
    local tw, th = maxW + pad * 2, totalH + pad * 2
    local bx, by
    if tooltipTopLeft then
      bx, by = gfx.mouse_x - getScaled(12) - tw, gfx.mouse_y - getScaled(12) - th
    else
      bx, by = gfx.mouse_x + getScaled(12), gfx.mouse_y + getScaled(12)
    end
    bx = math.max(0, math.min(bx, gfx.w - tw))
    by = math.max(0, math.min(by, gfx.h - th))

    -- Background
    gfx.set(0.27, 0.27, 0.27, 1)
    gfx.rect(bx, by, maxW + pad*2, totalH + pad*2, 1)

    -- Text
    gfx.set(1, 1, 1, 1)
    local startX = bx + pad

    for i, line in ipairs(lines) do
        gfx.x = startX
        gfx.y = by + pad + ((i - 1) * lineH)
        gfx.drawstr(line)
    end
end

-- Unlock drag when the mouse button is released
if (gfx.mouse_cap & 1) == 0 then
    biasLockUntilRelease = false
end
-- Refresh mouse state
lastMouseX, lastMouseY = gfx.mouse_x, gfx.mouse_y
lastMouseCap = gfx.mouse_cap

-- LIVE PREVIEW: one render per frame, only if a parameter changed
LP.tick()

gfx.update()
reaper.defer(main)
end

-- INIT
-- ===========================
-- Load ONLY ShowDescriptions on startup
infoMode_load()

local w, h = getScaled(339), winH()
local ok, l, t, r, b = false
    if reaper.JS_Window_GetRect then ok, l, t, r, b = reaper.JS_Window_GetRect(reaper.GetMainHwnd()) end   -- js_ReaScriptAPI is optional

if ok then
  gfx.init(
    "Smart Alignment Humanizer (HDN)",
    w, h, 0,
    l + (r - l - w) / 2,
    t + (b - t - h) / 2
  )
else
  gfx.init("Smart Alignment Humanizer (HDN)", w, h, 0, 200, 200)
end

if reaper.JS_Window_FindEx then
    hwnd = reaper.JS_Window_Find("Smart Alignment Humanizer (HDN)", true)
    if hwnd then reaper.JS_Window_AttachTopmostPin(hwnd) end
end

load_last_values()
LP.lastSig = LP.signature()
LP.pendingAuto = true
main()

function Exit()
    -- window closed / script stopped without Apply → undo the preview
    pcall(LP.cancel)
    local midi_editor = reaper.MIDIEditor_GetActive()
    if midi_editor then
        -- give the focus back to the MIDI editor (needs js_ReaScriptAPI; without it nothing is done.
        -- SetCursorContext() cannot do this: its 2nd argument is an envelope, not a window)
        if reaper.JS_Window_SetFocus then
            reaper.JS_Window_SetFocus(midi_editor)
        end
    end
end

reaper.atexit(Exit)