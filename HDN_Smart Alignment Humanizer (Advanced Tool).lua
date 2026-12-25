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
smartZonesEnabled = smartZonesEnabled or false
local suppressClose = false   -- prevents script exit after menu
local menuWasOpen = false
local menuCooldown = 0   -- frames to ignore char<0 after menu
local exitCounter = 0   -- count consecutive char<0 frames before exiting
local resetUndoReady = false
resolveOverlaps = resolveOverlaps or false
extremeMode = false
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
--local hoverDelayIn = 1.5
local hoverDelayOut = 0.316
local lastHoverButton = nil
local showHover = false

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
			"Loads the active note selection for processing.",
			"Saves the committed parameters to Last.",
        }
    },

    seed = {
        title = "Vel.\nSeed",
        lines = {
			"Left‑click re‑rolls only the Velocity random.",
			"Note positions stay as they are.",
        }
    },

    driftseed = {
        title = "Drift\nSeed",
        lines = {
			"Left‑click re‑rolls only the Time Drift random.",
			"Velocities stay as they are.",
        }
    },

    reset = {
        title = "Reset",
        lines = {
			"Left‑click restores notes to pre‑apply state.",
			"Right‑click resets all parameters to defaults.",
        }
    },

    last = {
        title = "Last",
        lines = {
            "Recalls the last committed parameters.",
			" ",
        }
    },

    all_channels = {
        title = "All Channels:",
        lines = {
			"ON: Processes all MIDI channels together",
			"OFF: (Per‑channel) Pick channel → Apply → Humanize",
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
		"●  Any notes beginning before or after are exluded",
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
  [0]  = "Timing humanization is disabled",
  [1]  = "10% = Max note drift: ±3.5ms",
  [2]  = "20% = Max note drift: ±7.8ms",
  [3]  = "30% = Max note drift: ±12.2ms",
  [4]  = "40% = Max note drift: ±16.5ms",
  [5]  = "50% = Max note drift: ±20.9ms",
  [6]  = "60% = Max note drift: ±25.2ms",
  [7]  = "70% = Max note drift: ±29.5ms",
  [8]  = "80% = Max note drift: ±33.9ms",
  [9]  = "90% = Max note drift: ±38.2ms",
  [10] = "100% = Max note drift: ±42.6ms",
  [11] = "110% = Max note drift: ±46.9ms",
  [12] = "120% = Max note drift: ±51.2ms",
  [13] = "130% = Max note drift: ±55.6ms",
  [14] = "140% = Max note drift: ±60.0ms"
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
  [3] = "Reduction disabled — System runs without conditions"
}

local multi_desc = {
  [0] = "Notes are humanized independently\nSmart features are disabled (Per‑channel processing)",
  [1] = "Notes with same start time move together\nSmart features are enabled (All channels)"
}

-- Velocity slider: 0..20, centre 10 = Off.  Each step = ±4 velocity (so ±5 = old "Heavy", ±10 = double).
local velocity_levels, velocity_desc_info = {}, {}
do
  local names = { "Subtle", "Natural", "Obvious", "Very obv.", "Heavy",
                  "Strong", "Very str.", "Intense", "Extreme", "Maximum" }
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

-- Directional timing drift state
local prev_drift_overlap = {
  lock  = 0,   -- OverlapMode 0
  rm    = 0,   -- OverlapMode 1
  chord = 0,   -- OverlapMode 2
  free  = 0    -- OverlapMode 3
}

local prev_drift_chords = {
  single = 0,  -- single notes in chords engine
  chord  = 0   -- chord groups in chords engine
}

-- GLOBALS
o = 40815
l = 40659

function deepcopy(t)
    if type(t) ~= "table" then return t end
    local copy = {}
    for k, v in pairs(t) do
        copy[deepcopy(k)] = deepcopy(v)
    end
    return copy
end

function createMIDIFunc3(I)
    local e={}
    e.allNotes={}
    e.selectedNotes={}
    e._editingNotes_Original={}
    e.editingNotes={}
    e.editorHwnd=nil
    e.take=nil
    e.mediaItem=nil
    e.mediaTrack=nil

    -- ΑΦΑΙΡΟΥΜΕ ΤΟ LIMIT
    e._limitMaxCount = 100000000
    e._isSafeLimit = true

    function e:getMidiNotes()
        reaper.PreventUIRefresh(2)
        reaper.MIDIEditor_OnCommand(self.editorHwnd,o)
        reaper.MIDIEditor_OnCommand(self.editorHwnd,l)
        reaper.PreventUIRefresh(-1)

        local all={}
        local sel={}

        local d,r,p,n,t,s,c,v = reaper.MIDI_GetNote(self.take,0)
        local idx=0

        while d do
            local startQN = reaper.MIDI_GetProjQNFromPPQPos(self.take,n)
            local endQN   = reaper.MIDI_GetProjQNFromPPQPos(self.take,t)

            local note={
                selection=r,
                mute=p,
                startQn=startQN,
                endQn=endQN,
                chan=s,
                pitch=c,
                vel=v,
                take=self.take,
                idx=idx,
                length=endQN-startQN
            }

            table.insert(all,note)
            if r then table.insert(sel,note) end

            idx=idx+1
            d,r,p,n,t,s,c,v = reaper.MIDI_GetNote(self.take,idx)
        end

        self.m_existMaxNoteIdx = idx
        return all, sel
    end

    function e:detectTargetNote()
        if #self.selectedNotes > 0 then
            self._editingNotes_Original = deepcopy(self.selectedNotes)
            self.editingNotes = deepcopy(self.selectedNotes)
            return self.editingNotes
        else
            self._editingNotes_Original = deepcopy(self.allNotes)
            self.editingNotes = deepcopy(self.allNotes)
            return self.editingNotes
        end
    end

    function e:correctOverWrap()
        reaper.MIDIEditor_OnCommand(self.editorHwnd,l)
    end

    function e:_init(take)
        self.editorHwnd = reaper.MIDIEditor_GetActive()
        self.take = take or reaper.MIDIEditor_GetTake(self.editorHwnd)
        if not self.take then return end
        self.allNotes, self.selectedNotes = self:getMidiNotes()
        self.mediaItem = reaper.GetMediaItemTake_Item(self.take)
        self.mediaTrack = reaper.GetMediaItemTrack(self.mediaItem)
    end

    e:_init(I)
    return e
end

function groupByStart(notes)
    local map = {}
    for _, n in ipairs(notes) do
        local key = n.startQn
        if not map[key] then
            map[key] = { startQn = key, notes = {} }
        end
        table.insert(map[key].notes, n)
    end

    local groups = {}
    for _, g in pairs(map) do
        table.insert(groups, g)
    end

    table.sort(groups, function(a, b)
        return a.startQn < b.startQn
    end)

    return groups
end

function resolve_overlaps_with_strength(take, strength, max_ms)
    if not take then return end

    -- 1) Υπολογισμός ppq_per_ms
    local ppq_per_ms =
        (reaper.MIDI_GetPPQPosFromProjTime(take, 1.0)
        - reaper.MIDI_GetPPQPosFromProjTime(take, 0.0)) / 1000.0

    -- 2) Μετατροπή strength → drift_ms (όπως στο humanizer)
    local drift_ms =
        (strength == 0) and 0
        or (0.10 + ((strength - 1) / 13) * 1.6142857) * max_ms

    -- 3) Προσθέτουμε +0.5ms
    local threshold_ms = drift_ms + 0.5

    -- 4) Μετατροπή threshold_ms → threshold_ppq
    local threshold_ppq = threshold_ms * ppq_per_ms

    ----------------------------------------------------------------
    -- 5) Φόρτωση notes
    ----------------------------------------------------------------
    local n = createMIDIFunc3()
    local target = n:detectTargetNote()
    if #target < 1 then return end

    local groups = groupByStart(target)
    table.sort(groups, function(a,b) return a.startQn < b.startQn end)

    ----------------------------------------------------------------
    -- 6) Εφαρμογή overlap fix
    ----------------------------------------------------------------
    for i = 1, #groups-1 do
        local currentGroup = groups[i]
        local nextGroup    = groups[i+1]
        local nextStartQN  = nextGroup.startQn

        for _, note in ipairs(currentGroup.notes) do
            local overlapQN = note.endQn - nextStartQN

            if overlapQN > 0 then
                -- Μετατροπή QN → PPQ
                local overlapPPQ =
                    reaper.MIDI_GetPPQPosFromProjQN(note.take, note.endQn)
                    - reaper.MIDI_GetPPQPosFromProjQN(note.take, nextStartQN)

                if overlapPPQ <= threshold_ppq then
                    -- Κόψιμο της νότας
                    note.endQn = nextStartQN

                    reaper.MIDI_SetNote(
                        note.take, note.idx, note.selection, note.mute,
                        reaper.MIDI_GetPPQPosFromProjQN(note.take, note.startQn),
                        reaper.MIDI_GetPPQPosFromProjQN(note.take, note.endQn),
                        note.chan, note.pitch, note.vel,
                        false
                    )
                end
            end
        end
    end

    reaper.MIDI_Sort(n.take)
    n:correctOverWrap()
end


local prev_drift_free_linked = 0  -- for humanize_mode_free_linked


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


local function GetUserSelectionZones(take)
    local _, noteCount = reaper.MIDI_CountEvts(take)
    local selNotes = {}
    -- Collect selected notes
    for i = 0, noteCount - 1 do
        local _, sel, _, s, e = reaper.MIDI_GetNote(take, i)
        if sel then
            table.insert(selNotes, {start = s, stop = e, dur = e - s})
        end
    end
    local selectedCount = #selNotes
    if selectedCount == 0 then
        return "ALL"
    end
    if not smartZonesEnabled then
        return false
    end
    if selectedCount < 1 then
        return false
    end
    -- Sort by start time
    table.sort(selNotes, function(a,b) return a.start < b.start end)
    local zones = {}
    -- Initialize first zone
    local curStart = selNotes[1].start
    local curStop  = selNotes[1].stop
    local curLast  = selNotes[1]  -- Last note in current zone
	for i = 2, #selNotes do
		local curr = selNotes[i]

		-- If curr doesn't exist, stop the loop
		if not curr then break end

		local gap = curr.start - curLast.stop
        local maxDur = math.max(curLast.dur, curr.dur)
        local threshold = ComputeElasticThreshold(take, curLast, curr) --threshold = x"PreSetted numbers"* maxDur
        if gap <= threshold then
            -- Continue current zone
            if curr.stop > curStop then curStop = curr.stop end
            curLast = curr  -- Continue current zone
        else
            -- Start new zone
            table.insert(zones, { start = curStart, stop = curStop })
            curStart = curr.start
            curStop  = curr.stop
            curLast  = curr  -- Reset last note
        end
    end
    -- Add final zone
    table.insert(zones, { start = curStart, stop = curStop })
    return zones
end

local function IsInZone(nStart, zones, nEnd, note)
    if zones == "ALL" then return true end
    if zones == false or not zones then return note.sel == true end

    local eps = 1e-9
    for _, z in ipairs(zones) do
        -- Fully inside zone (strict 100%)
        if nStart >= z.start - eps and nEnd <= z.stop + eps then
            return true
        end
        -- Exact boundary match (start and end align with zone edges)
        -- Useful for cases like 4/4 aligning with 16th boundaries
        if math.abs(nStart - z.start) <= eps and math.abs(nEnd - z.stop) <= eps then
            return true
        end
    end
    return false
end

-- DRIFT STYLE ENGINE (ADDED)
-- ===========================
local function GetCompressionForMode(mode)
  if mode == MODE_NATURAL     then return 0.65
  elseif mode == MODE_GROOVE  then return 0.50
  elseif mode == MODE_EXPRESSIVE then return 0.40
  elseif mode == MODE_CHAOTIC then return 0.30
  elseif mode == MODE_TRUE_RANDOM then return 1.00
  end
  return 1.0
end

local function GenerateDrift(mode, range)
  if not range or range == 0 then return 0 end

  if mode == MODE_TRUE_RANDOM then
    return (math.random() - 0.5) * 2 * range
  end

  local raw = (math.random() - 0.5) * 2 * range

  if mode == MODE_NATURAL then
    raw = raw * math.abs(raw / range) ^ 0.35

  elseif mode == MODE_GROOVE then
    local sign = (math.random() < 0.5) and -1 or 1
    raw = raw * 0.7 + sign * (range * 0.15)

  elseif mode == MODE_EXPRESSIVE then
    raw = raw * 1.35

  elseif mode == MODE_CHAOTIC then
    raw = raw * (1.0 + math.random() * 0.75)
  end

  return raw * GetCompressionForMode(mode)
end
-- BIAS OFFSET
local function apply_bias(d, full_drift, bias_percent)
    if not d or full_drift == 0 then
        return d
    end

    local raw = bias_percent or 0
    local bias

    if raw < 0 then
        -- Right: -100 → -1.0
        bias = raw / 150
    else
        -- Left: +100 → +0.5
        bias = raw / 200
    end

    -- Bias intensity (0.5 = balanced)
    local offset = bias * full_drift * 0.5

    return d + offset
end

-- ENGINE: VELOCITY
-- ===========================
function apply_vel_musical(take, orig_vel, v_str, startppq)
  if APPLY_COMMIT_MODE then
      return orig_vel
  end
  -- OFF = no processing
  if v_str == 0 then 
    return orig_vel 
  end
  -- Convert PPQ to project time
  local proj_time = reaper.MIDI_GetProjTimeFromPPQPos(take, startppq)
  -- Determine beat position
  local _, beat = reaper.TimeMap2_timeToBeats(0, proj_time)
  local is_downbeat = math.abs(beat - math.floor(beat + 0.5)) < 0.01
  -- Drift amount (symmetric)
  local abs_v = math.abs(v_str)
  local drift = math.random(-abs_v * 4, abs_v * 4)
  -- Determine if we are in reversed mode
  local reverse = (v_str > 0)

  -- NORMAL LOGIC (positive values)
  -- Downbeat: reduce negative drift
  -- Offbeat:  reduce positive drift
  -------------------------------------------------------
  if not reverse then
    if is_downbeat then
      if drift < 0 then drift = drift * 0.50 end
    else
      if drift > 0 then drift = drift * 0.50 end
    end

  -- REVERSED LOGIC (negative values)
  -- Downbeat: reduce positive drift
  -- Offbeat:  reduce negative drift
  -------------------------------------------------------
  else
    if is_downbeat then
      if drift > 0 then drift = drift * 0.50 end
    else
      if drift < 0 then drift = drift * 0.50 end
    end
  end

  -- Final clamp
  return math.max(1, math.min(127, math.floor(orig_vel + drift + 0.5)))
end

-- ENGINE: ADVANCED OVERLAP
-- ===========================
function select_overlaps_chain1(take)
  reaper.MIDI_Sort(take)
  local _, noteCount = reaper.MIDI_CountEvts(take)
  if noteCount == 0 then return {} end

  local notes = {}
  for i = 0, noteCount - 1 do
    local ok, sel, mute, startppq, endppq, chan, pitch, vel = reaper.MIDI_GetNote(take, i)
    if ok then
      notes[#notes+1] = {
        idx = i,
        start = startppq,
        ending = endppq,
        dur = endppq - startppq,
        chan = chan,
        pitch = pitch,
        vel = vel,
        sel = false,
        chain2 = false
      }
    end
  end
  -- continue select_overlaps_chain1 from Part 1
  for i = 1, #notes do
    local n1 = notes[i]
    local best_target_idx, max_dur = -1, -1
    for j = 1, #notes do
      if i ~= j and n1.chan == notes[j].chan and n1.pitch ~= notes[j].pitch then
        local n2 = notes[j]
        if n2.start > n1.start and n2.start < n1.ending and n2.ending > n1.ending then
          if n2.dur > max_dur then
            max_dur = n2.dur
            best_target_idx = j
          end
        end
      end
    end
    if best_target_idx ~= -1 then
      n1.sel = true
      notes[best_target_idx].sel = true
    end
  end
  local channel_groups = {}
  for _, n in ipairs(notes) do
    channel_groups[n.chan] = channel_groups[n.chan] or {}
    table.insert(channel_groups[n.chan], n)
  end
  for _, group in pairs(channel_groups) do
    table.sort(group, function(a,b) return a.start < b.start end)
    local chain, last_end, skipping = {}, -1, false
    for _, n in ipairs(group) do
      if n.sel then
        if #chain > 0 and n.start < last_end then
          table.insert(chain, n)
        else
          chain = {n}
          skipping = false
        end
        if skipping then
          n.sel = false
          n.chain2 = true
        end
        if #chain == 5 then
          chain[5].sel = false
          chain[5].chain2 = true
          skipping = true
        end
        last_end = n.ending
      else
        chain = {}
        skipping = false
        last_end = -1
      end
    end
  end
  return notes
end

-- BUILD CHAINS
-- ===========================
function build_chains(notes, chain2_mode)
  local selected = {}
  for _, n in ipairs(notes) do
    if chain2_mode then
      if n.chain2 then table.insert(selected, n) end
    else
      if n.sel and not n.chain2 then table.insert(selected, n) end
    end
  end
  table.sort(selected, function(a,b) return a.start < b.start end)
  local chains, current_chain = {}, {}
  for _, note in ipairs(selected) do
    if #current_chain == 0 then
      table.insert(current_chain, note)
    else
      local prev = current_chain[#current_chain]
      if note.start < prev.ending then
        table.insert(current_chain, note)
      else
        table.insert(chains, current_chain)
        current_chain = {note}
      end
    end
  end
  if #current_chain > 0 then table.insert(chains, current_chain) end
  return chains
end

-- HUMANIZE MODE: ADVANCED
-- ===========================
function humanize_mode_advanced(take, strength, max_ms, notes, OverlapMode, reduction_mode, v_str, bias_percent)
  -- Step 1: Acquire selection zones
  local zones = GetUserSelectionZones(take)
  -- reset directional drift per run (timing only)
  prev_drift_overlap.rm = 0
  -- shared timing setup
  local ppq_per_ms = (reaper.MIDI_GetPPQPosFromProjTime(take, 1.0) - reaper.MIDI_GetPPQPosFromProjTime(take, 0.0)) / 1000.0
  local full_drift = (strength == 0) and 0 or (0.10 + ((strength - 1) / 13) * 1.6142857) * max_ms * ppq_per_ms
  -- Reduction logic
  local reductionPercent
  if OverlapMode == 0 then
      reductionPercent = 0.0 -- Here it stays at 0.0 as originally set
  else
      reductionPercent = reduction_map[reduction_mode] or 0.30
  end
  local reduced_drift = full_drift * reductionPercent

  -- RM + LOCK ENGINE (Smart Alignment)
  ----------------------------------------------------------------
  if OverlapMode == 1 or OverlapMode == 0 then
    reaper.MIDI_Sort(take)
    local _, noteCount = reaper.MIDI_CountEvts(take)
    if noteCount == 0 then return end
    -- Step 1: Collect notes per channel (gather all for alignment)
    local chan_notes = {}
    for c = 0, 15 do chan_notes[c] = {} end
    for i = 0, noteCount - 1 do
      local ok, sel, mute, startppq, endppq, chan, pitch, vel = reaper.MIDI_GetNote(take, i)
      if ok then
        table.insert(chan_notes[chan], {
          idx    = i,
          start  = startppq,
          ending = endppq,
          chan   = chan,
          vel    = vel,
          sel    = sel,
          mute   = mute
        })
      end
    end
    -- 2. Global time map calculation (Leader drift)
    local global_time_map = {}
    for c = 0, 15 do
      local list = chan_notes[c]
      table.sort(list, function(a, b) return a.start < b.start end)
      local i = 1
      while i <= #list do
        local full_chain = { list[i] }
        local current_end = list[i].ending
        local j = i + 1
        while j <= #list do
          local n = list[j]
          if n.start < current_end then
            full_chain[#full_chain+1] = n
            if n.ending > current_end then current_end = n.ending end
            j = j + 1
          else break end
        end
        local total_len = #full_chain
        local current_segment_drift = 0
        for k = 1, total_len do
          if (k - 1) % 4 == 0 then
            local base = (strength == 0) and 0 or ((math.random() - 0.5) * 2 * full_drift)
            local target_amp = (total_len > 1) and ((OverlapMode == 0) and 0.0 or reduced_drift) or full_drift
            if full_drift ~= 0 then
              current_segment_drift = (base / full_drift) * target_amp
            else
              current_segment_drift = 0
            end
            -- Directional smoothing
            do
              local prev = prev_drift_overlap.rm
              local max_delta = full_drift * 0.5
              local delta = current_segment_drift - prev
              if delta > max_delta then delta = max_delta elseif delta < -max_delta then delta = -max_delta end
              local smoothed = prev + delta
              prev_drift_overlap.rm = smoothed
              current_segment_drift = smoothed
            end
          end
          local n = full_chain[k]
          local key = n.start
          local score = total_len
          local existing = global_time_map[key]
          if (not existing) or (score > existing.score) then
            global_time_map[key] = { drift = current_segment_drift, score = score }
          end
        end
        i = i + total_len
      end
    end
    -- Step 3: Execution phase (secondary filtering point)
    reaper.MIDI_DisableSort(take)
    for c = 0, 15 do
      for _, n in ipairs(chan_notes[c]) do
		-- CHANGE POINT:
		-- If note is inside selected zone, process it.
		-- Otherwise, script skips it and keeps it static!
        if IsInZone(n.start, zones, n.ending, n) then 
          local entry = global_time_map[n.start]
          local d
          if entry then
            d = entry.drift
          else
            local base = (strength == 0) and 0 or GenerateDrift(currentRandomMode, full_drift)
            do
              local prev = prev_drift_overlap.rm
              local max_delta = full_drift * 0.5
              local delta = base - prev
              if delta > max_delta then delta = max_delta elseif delta < -max_delta then delta = -max_delta end
              local smoothed = prev + delta
              prev_drift_overlap.rm = smoothed
              d = smoothed
            end
          end
          d = apply_bias(d, full_drift, bias_percent)
          reaper.MIDI_SetNote(
            take, n.idx, n.sel, n.mute,
            n.start + d,
            n.ending + d,
            nil, nil,
            apply_vel_musical(take, n.vel, v_str, n.start),
            false
          )
        end -- End of IsInZone
      end
    end
    reaper.MIDI_Sort(take)
    return
  end
end

-- HUMANIZE MODE: BASIC
-- ===========================
function humanize_mode_basic(take, strength, max_ms, OverlapMode, reduction_mode, v_str, bias_percent)
  reaper.MIDI_Sort(take)
  -- Step 1: Get selection zones (notes chosen by user)
  local zones = GetUserSelectionZones(take)
  -- Reset directional drift
  prev_drift_overlap.lock  = 0
  prev_drift_overlap.rm    = 0
  prev_drift_overlap.chord = 0
  prev_drift_overlap.free  = 0
  local _, noteCount = reaper.MIDI_CountEvts(take)
  local notes = {}
  -- Step 2: Collect ALL notes for accurate overlap calculation
  for i = 0, noteCount - 1 do
    local ok, _, _, s, e, c, p, v = reaper.MIDI_GetNote(take, i)
    if ok then
      notes[#notes+1] = {
        idx = i,
        start = s,
        ending = e,
        chan = c,
        pitch = p,
        vel = v,
        overlap = false
      }
    end
  end
  local ppq_per_ms = (reaper.MIDI_GetPPQPosFromProjTime(take, 1.0) - reaper.MIDI_GetPPQPosFromProjTime(take, 0.0)) / 1000.0
  local full_drift = (strength == 0) and 0 or (0.10 + ((strength - 1) / 13) * 1.6142857) * max_ms * ppq_per_ms
  -- Step 3: Calculate Reduced Drift (for overlaps)
local reduced_drift
if OverlapMode == 0 then
    -- LOCK (unlinked) = NO MOVEMENT for overlaps
    reduced_drift = 0.0
else
    reduced_drift = full_drift * (reduction_map[reduction_mode] or 0.30)
end
  -- Step 4: Find overlaps
  for i = 1, #notes do
    for j = 1, #notes do
      if i ~= j and notes[i].chan == notes[j].chan then
        local a, b = notes[i], notes[j]
        if (b.start > a.start and b.start < a.ending) or (a.start > b.start and a.start < b.ending) then
          a.overlap = true
          b.overlap = true
        end
      end
    end
  end
  reaper.MIDI_DisableSort(take)
  -- 5. Execution Loop
  for _, n in ipairs(notes) do
	-- RAW CHECK POINT:
	-- If note is outside selected zone, skip it completely.
    if IsInZone(n.start, zones, n.ending, n) then 
      local d = 0
      if strength ~= 0 then
        -- Select Drift based on OverlapMode
        if n.overlap then
          if OverlapMode == 3 then d = GenerateDrift(currentRandomMode, full_drift)
          elseif OverlapMode == 2 then d = (math.random() - 0.5) * 2 * full_drift
          else d = GenerateDrift(currentRandomMode, reduced_drift) end
        else
          d = (math.random() - 0.5) * 2 * full_drift
        end
        -- Smoothing
        local mode_key = (OverlapMode == 0 and "lock") or (OverlapMode == 1 and "rm") or (OverlapMode == 2 and "chord") or (OverlapMode == 3 and "free")
        if mode_key then
          local prev = prev_drift_overlap[mode_key]
          local max_delta = full_drift * 0.5
          local delta = d - prev
          if delta > max_delta then delta = max_delta elseif delta < -max_delta then delta = -max_delta end
          d = prev + delta
          prev_drift_overlap[mode_key] = d
        end
      end
      d = apply_bias(d, full_drift, bias_percent)
      reaper.MIDI_SetNote(
        take, n.idx, nil, nil,
        n.start + d,
        n.ending + d,
        nil, nil,
        apply_vel_musical(take, n.vel, v_str, n.start),
        false
      )
    end -- End of IsInZone
  end
  reaper.MIDI_Sort(take)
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

-- GUI STATE & PERSISTENCE
-- ===========================
local values = {
  strength = 5,
  reductionMode = 4,
  overlapMode = 1,
  multichannel = 1,
  velocity = 10,
  accent = 100,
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
  local str = string.format(
    "%d,%d,%d,%d,%d,%d,%d",
    values.strength,
    values.reductionMode,
    values.overlapMode,
    values.multichannel,
    values.velocity,
    currentRandomMode,
    3                       -- format version (v2: velocity 0..20, v3: reduction 0..8)
  )

  reaper.SetExtState(
    "SmartAlignmentHDN",
    "last_values",
    str,
    true
  )

  -- store bias in a separate key
  reaper.SetExtState(
    "SmartAlignmentHDN",
    "bias",
    tostring(values.bias or 0),
    true
  )
  reaper.SetExtState(
    "SmartAlignmentHDN",
    "resolveOverlaps",
    resolveOverlaps and "1" or "0",
    true
  )
  ------------------------------------------------------------
  -- SAVE SHOW/HIDE INFO STATE
  ------------------------------------------------------------
  reaper.SetExtState(
    "SmartAlignmentHDN",
    "showDescriptions",
    showDescriptions and "1" or "0",
    true
  )
end

-- TRIMMED VERSION (startup)
-- ===========================
function load_last_values()
  local str = reaper.GetExtState("SmartAlignmentHDN", "last_values")
  if str ~= "" then
    local s, r, o, m, v, rm =
      str:match("(%d+),(%d+),(%d+),(%d+),(%d+),(%d+)")
    if s then
      -- ACTIVE: load only Random Mode
      if rm then
        currentRandomMode = tonumber(rm)
        values.randomMode = currentRandomMode
      end
    end
  end

  -- LOAD BIAS (startup)
  local b = tonumber(reaper.GetExtState("SmartAlignmentHDN", "bias"))
  values.bias = math.max(-100, math.min(100, b or 0))
end


-- FULL VERSION (Last button)
-- ===========================
function load_last_values_full()
  local str = reaper.GetExtState("SmartAlignmentHDN", "last_values")
  if str ~= "" then
    local s, r, o, m, v, rm, ver =
      str:match("(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),?(%d*)")
    if s then
      values.strength      = tonumber(s)
      values.reductionMode = tonumber(r)
      values.overlapMode   = tonumber(o)
      values.multichannel  = tonumber(m)
      values.velocity      = tonumber(v)
      if ver == "" then
        values.velocity = values.velocity + 5      -- legacy 0..10 slider -> same strength on the 0..20 slider
      end
      if ver ~= "3" then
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

  -- LOAD SHOW/HIDE INFO STATE
  ------------------------------------------------------------
  local savedShow = reaper.GetExtState("SmartAlignmentHDN", "showDescriptions")
  if savedShow == "" then
      showDescriptions = true
  else
      showDescriptions = (savedShow == "1")
  end
    -- LOAD RESOLVE OVERLAPS STATE
  ------------------------------------------------------------
  local ro = reaper.GetExtState("SmartAlignmentHDN", "resolveOverlaps")
  if ro ~= "" then
      resolveOverlaps = (ro == "1")
  end

end

function load_last_values()
  local str = reaper.GetExtState("SmartAlignmentHDN", "last_values")

  if str ~= "" then
    local s, r, o, m, v, rm =
      str:match("(%d+),(%d+),(%d+),(%d+),(%d+),(%d+)")

    if s then
      -- Strength (disabled)
      -- values.strength = tonumber(s)

      -- Reduction Mode (disabled)
      -- values.reductionMode = tonumber(r)

      -- Overlap Mode (disabled)
      -- values.overlapMode = tonumber(o)

      -- Multichannel (disabled)
      -- values.multichannel = tonumber(m)

      -- Velocity (disabled)
      -- values.velocity = tonumber(v)

      -- Active: Load ONLY Random Mode
      if rm then
        currentRandomMode = tonumber(rm)
        values.randomMode = currentRandomMode
      end
    end
  end
end

-- HUMANIZE MODE: FREE + LINKED
-- ===========================
function humanize_mode_free_linked(take, strength, max_ms, v_str, bias_percent)
  -- Step 1: Acquire selection zones
  local zones = GetUserSelectionZones(take)
  reaper.MIDI_Sort(take)
  -- reset directional drift for free linked
  prev_drift_free_linked = 0
  local _, noteCount = reaper.MIDI_CountEvts(take)
  if noteCount == 0 then return end
  -- Step 2: Collect all notes
  local notes = {}
  for i = 0, noteCount - 1 do
    local ok, _, _, s, e, _, _, v = reaper.MIDI_GetNote(take, i)
    if ok then
      notes[#notes+1] = {
        idx = i,
        start = s,
        ending = e,
        vel = v
      }
    end
  end

  local ppq_per_ms = (reaper.MIDI_GetPPQPosFromProjTime(take, 1.0) - reaper.MIDI_GetPPQPosFromProjTime(take, 0.0)) / 1000.0
  local full_drift = (strength == 0) and 0 or (0.10 + ((strength - 1) / 13) * 1.6142857) * max_ms * ppq_per_ms
  -- Group by start time (Linked)
  local groups = {}
  for _, n in ipairs(notes) do
    groups[n.start] = groups[n.start] or {}
    table.insert(groups[n.start], n)
  end
  reaper.MIDI_DisableSort(take)
  -- Step 3: Execute per group
  for start_time, group in pairs(groups) do
    local base = (strength == 0) and 0 or ((math.random() - 0.5) * 2 * full_drift)
    local d = base

    if strength ~= 0 and full_drift ~= 0 then
      -- Smoothing logic
      local prev = prev_drift_free_linked
      local max_delta = full_drift * 0.5
      local delta = base - prev
      if delta > max_delta then delta = max_delta elseif delta < -max_delta then delta = -max_delta end
      d = prev + delta
      prev_drift_free_linked = d
    end
    d = apply_bias(d, full_drift, bias_percent)
    -- Step 4: Zone filter inside group
    for _, n in ipairs(group) do
	  -- If this group note is selected, move it.
	  -- If not (unselected note), leave it static!
      if IsInZone(n.start, zones, n.ending, n) then
        reaper.MIDI_SetNote(
          take, n.idx, nil, nil,
          n.start + d,
          n.ending + d,
          nil, nil,
          apply_vel_musical(take, n.vel, v_str, n.start),
          false
        )
      end
    end
  end
  reaper.MIDI_Sort(take)
end

-- NEW CHORD MODE (ADVANCED) - LINKED / UNLINKED
-- ==========================================================
function humanize_mode_chords_advanced(take, strength, max_ms, v_str, bias_percent)
    reaper.MIDI_Sort(take)
    local zones = GetUserSelectionZones(take)
    -- timing conversion
    local ppq_per_ms =
        (reaper.MIDI_GetPPQPosFromProjTime(take, 1.0)
        - reaper.MIDI_GetPPQPosFromProjTime(take, 0.0)) / 1000.0
    local full_drift =
        (strength == 0) and 0
        or (0.10 + ((strength - 1) / 13) * 1.6142857) * max_ms * ppq_per_ms
    -- UI reduction
    local reduction_mode = values.reductionMode or 4
    local reductionPercent = reduction_map[reduction_mode] or 0.30
    local reduced_drift = full_drift * reductionPercent
    -- reset smoothing
    prev_drift_overlap.rm = 0

    -- 1. COLLECT NOTES PER CHANNEL
    ---------------------------------------------------------
    local chan_notes = {}
    for ch = 0, 15 do chan_notes[ch] = {} end
    local _, noteCount = reaper.MIDI_CountEvts(take)
    if noteCount == 0 then return end
    for i = 0, noteCount - 1 do
        local ok, sel, mute, s, e, ch, p, v = reaper.MIDI_GetNote(take, i)
        if ok then
            local n = {
                idx    = i,
                sel    = sel,
                mute   = mute,
                start  = s,
                ending = e,
                chan   = ch,
                pitch  = p,
                vel    = v,
                is_overlap   = false,
                is_chord     = false,
                leader_start = nil,
                leader_len   = nil
            }
            -- Flag: fully inside zone (or always true if no zones)
            n.inside_zone = IsInZone(n.start, zones, n.ending, n)
            table.insert(chan_notes[ch], n)
        end
    end

    -- 2. CHORD + REAL OVERLAP DETECTION PER CHANNEL
    ---------------------------------------------------------
    local channel_start_info = {}
    for ch = 0, 15 do
        local list = chan_notes[ch]
        table.sort(list, function(a,b) return a.start < b.start end)
        channel_start_info[ch] = {}
        -- Chord detection (zone‑only notes)
        local per_start = {}
        for _, n in ipairs(list) do
            if n.inside_zone then
                per_start[n.start] = per_start[n.start] or {}
                table.insert(per_start[n.start], n)
            end
        end
        for start, grp in pairs(per_start) do
            if #grp > 1 then
                for _, n in ipairs(grp) do n.is_chord = true end
            end
        end
        -- Real overlap detection (full list)
        for i = 1, #list do
            for j = i+1, #list do
                local a = list[i]
                local b = list[j]
                if a.start < b.ending and b.start < a.ending then
                    a.is_overlap = true
                    b.is_overlap = true
                end
            end
        end
        -- Assign flags per start (zone‑only starts)
        for start, grp in pairs(per_start) do
            local is_chord = (#grp > 1)
            local is_overlap = false
            for _, n in ipairs(grp) do
                if n.is_overlap then is_overlap = true break end
            end
            channel_start_info[ch][start] = {
                chord   = is_chord,
                overlap = is_overlap
            }
        end
    end

    -- 3. Leader–follower detection (cross‑channel, zone‑only)
    ---------------------------------------------------------
    local all_notes = {}
    for ch = 0, 15 do
        for _, n in ipairs(chan_notes[ch]) do
            if n.inside_zone then
                table.insert(all_notes, n)
            end
        end
    end
    for i = 1, #all_notes do
        local a = all_notes[i]
        local a_len = a.ending - a.start

        for j = i+1, #all_notes do
            local b = all_notes[j]
            local b_len = b.ending - b.start

            -- A leader of B
            if b.start >= a.start and b.ending <= a.ending and b_len < a_len then
                if not b.leader_len or a_len > b.leader_len then
                    b.leader_start = a.start
                    b.leader_len   = a_len
                end
            end

            -- B leader of A
            if a.start >= b.start and a.ending <= b.ending and a_len < b_len then
                if not a.leader_len or b_len > a.leader_len then
                    a.leader_start = b.start
                    a.leader_len   = b_len
                end
            end
        end
    end

    -- 4. DRIFT CALCULATION
    ---------------------------------------------------------
    local multich = values.multichannel == 1
    local global_time_map = {}
    local channel_time_map = {}
    local channel_prev = {}
    if multich then

        -- LINKED MODE (ONE GLOBAL TIMELINE)
        -----------------------------------------------------
        local smoothing_factor = 0.58
        local linked_boost = 1.60

        local starts = {}
        for ch = 0, 15 do
            for _, n in ipairs(chan_notes[ch]) do
                if n.inside_zone then
                    starts[n.start] = true
                end
            end
        end
        local start_list = {}
        for s,_ in pairs(starts) do table.insert(start_list, s) end
        table.sort(start_list)
        prev_drift_overlap.rm = 0
        for _, s in ipairs(start_list) do
            local is_chord = false
            local is_overlap = false
            for ch = 0, 15 do
                local info = channel_start_info[ch][s]
                if info then
                    if info.chord   then is_chord   = true end
                    if info.overlap then is_overlap = true end
                end
            end
            local base = (strength == 0) and 0 or GenerateDrift(currentRandomMode, full_drift)
            local prev = prev_drift_overlap.rm
            local max_delta = full_drift * smoothing_factor
            local delta = base - prev
            if delta > max_delta then delta = max_delta
            elseif delta < -max_delta then delta = -max_delta end
            local smoothed = prev + delta
            prev_drift_overlap.rm = smoothed
            local boosted = reduced_drift * linked_boost
            if boosted > full_drift then boosted = full_drift end
            local target_amp
            if is_chord or is_overlap then
                target_amp = boosted
            else
                target_amp = full_drift
            end
            local d = (full_drift ~= 0) and ((smoothed / full_drift) * target_amp) or 0
            d = apply_bias(d, full_drift, bias_percent)
            global_time_map[s] = d
        end
    else

        -- UNLINKED MODE (SEPARATE TIMELINE PER CHANNEL)
        -----------------------------------------------------
        for ch = 0, 15 do
            channel_time_map[ch] = {}
            channel_prev[ch] = 0
            local starts = {}
            for _, n in ipairs(chan_notes[ch]) do
                if n.inside_zone then
                    starts[n.start] = true
                end
            end
            local start_list = {}
            for s,_ in pairs(starts) do table.insert(start_list, s) end
            table.sort(start_list)
            for _, s in ipairs(start_list) do
                local info = channel_start_info[ch][s] or {chord=false, overlap=false}
                local base = (strength == 0) and 0 or GenerateDrift(currentRandomMode, full_drift)
                local prev = channel_prev[ch]
                local max_delta = full_drift * 0.5
                local delta = base - prev
                if delta > max_delta then delta = max_delta
                elseif delta < -max_delta then delta = -max_delta end
                local smoothed = prev + delta
                channel_prev[ch] = smoothed
                local target_amp = (info.chord or info.overlap)
                    and reduced_drift
                    or full_drift
                local d = (full_drift ~= 0) and ((smoothed / full_drift) * target_amp) or 0
                d = apply_bias(d, full_drift, bias_percent)
                channel_time_map[ch][s] = d
            end
        end
    end

    -- 5. EXECUTION
    ---------------------------------------------------------
    reaper.MIDI_DisableSort(take)

    for ch = 0, 15 do
        for _, n in ipairs(chan_notes[ch]) do
            if n.inside_zone then
                local d
                if multich then
                    if n.leader_start and global_time_map[n.leader_start] then
                        d = global_time_map[n.leader_start]
                    else
                        d = global_time_map[n.start] or 0
                    end
                else
                    local map = channel_time_map[ch]
                    if n.leader_start and map[n.leader_start] then
                        d = map[n.leader_start]
                    else
                        d = map[n.start] or 0
                    end
                end
                reaper.MIDI_SetNote(
                    take, n.idx, n.sel, n.mute,
                    n.start + d,
                    n.ending + d,
                    nil, nil,
                    apply_vel_musical(take, n.vel, v_str, n.start),
                    false
                )
            end
        end
    end
    reaper.MIDI_Sort(take)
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
        if key == activeKey then
            gfx.set(1, 1, 1, 0.06)
            if isWide then
                gfx.rect(startX - padding + getScaled(3), drawY - padding + getScaled(4),
                         getScaled(314), blockH + padding*2.67, true)
            else
                gfx.rect(startX - padding + getScaled(3), drawY - padding + getScaled(3),
                         getScaled(314), blockH + padding*0.98, true)
            end
        end

        -- NORMAL BLOCKS (Apply, Seed, Reset, Last)
        ------------------------------------------------------------
        local textX
        if not isWide then
            gfx.setfont(1)   -- always normal font
            gfx.set(0.30, 0.30, 0.30, 1)
            gfx.rect(startX, drawY, dummyW, dummyH, true)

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
        else
            y = drawY + getScaled(OverlayUI.fontSize) + getScaled(4) - textShift
        end
        gfx.set(OverlayUI.textColor[1],
                OverlayUI.textColor[2],
                OverlayUI.textColor[3], 1)
        for _, line in ipairs(lines) do
            gfx.x = textX
            gfx.y = y
            gfx.drawstr(line)
            y = y + lineSpace
        end

        -- Spacing between blocks
        ------------------------------------------------------------
        startY = startY + blockH + getScaled(OverlayUI.fontSize * 0.93)
    end
end

-- SMART ZONES TOGGLE BUTTON (FINAL VERSION)
---------------------------------------------------------
local function drawSmartZonesButton()
    local btnW = getScaled(110)
    local btnH = getScaled(18)
    local y = getScaled(14) - getScaled(3)
    local x = (gfx.w - btnW) / 2
    local hover = pointInRect(gfx.mouse_x, gfx.mouse_y, {x=x, y=y, w=btnW, h=btnH})
    local currentGroup = showDescriptions and smartZonesColors.info_on or smartZonesColors.info_off
    local C = smartZonesEnabled and currentGroup.on or currentGroup.off

    -- BUTTON DRAW
    ------------------------------------------------------------
    local bg = hover and C.bgHover or C.bgNormal
    gfx.set(bg[1], bg[2], bg[3], bg[4])
    gfx.rect(x, y, btnW, btnH, true)

    gfx.set(C.outline[1], C.outline[2], C.outline[3], C.outline[4])
    gfx.rect(x, y, btnW, btnH, false)

    local tRGB   = C.textRGB or {1, 1, 1}
    local tAlpha = hover and C.textAlphaHover or C.textAlphaNormal

    gfx.set(tRGB[1], tRGB[2], tRGB[3], tAlpha)
    gfx.setfont(1, fontFace, getScaled(baseFontSize))

    local label = smartZonesEnabled and "Smart Zones ON" or "Smart Zones OFF"
    local tw = gfx.measurestr(label)
    gfx.x = x + (btnW - tw) / 2
    gfx.y = y + (btnH - getScaled(baseFontSize)) / 2
    gfx.drawstr(label)

    -- CLICK LOGIC (WITH FULL OVERLAY RESET)
    ------------------------------------------------------------
    local leftDownNow  = (gfx.mouse_cap & 1) == 1
    local leftDownPrev = (lastMouseCap & 1) == 1
    local leftClick    = leftDownNow and not leftDownPrev
if leftClick and hover then

    -- HARD RESET: BLOCK HOVER UNTIL MOUSE LEAVES
    ------------------------------------------------------------
    suppressHoverUntilMouseLeaves = true

    showHover        = false
    activeKey        = nil
    activeButton     = nil
    lastHoverButton  = nil
    lastActiveButton = nil
    hoverStartTime   = reaper.time_precise()
    hoverEndTime     = reaper.time_precise()

    -- ORIGINAL SMART ZONES LOGIC
    ------------------------------------------------------------
    smartZonesEnabled = not smartZonesEnabled
    reaper.SetExtState("SmartAlignmentHDN", "smartZonesEnabled", smartZonesEnabled and "1" or "0", true)

    local activeEditor = reaper.MIDIEditor_GetActive()
    if activeEditor then
        reaper.JS_Window_SetFocus(activeEditor)
        reaper.defer(function()
            local hwnd = reaper.JS_Window_Find("Smart Alignment Humanizer (HDN)", true)
            if hwnd then 
                reaper.JS_Window_SetFocus(hwnd)
                if reaper.JS_Window_AttachTopmostPin then
                    reaper.JS_Window_AttachTopmostPin(hwnd)
                end
            end
        end)
    end
    lastMouseCap = -1
    gfx.mouse_x = -1
    lClick = false 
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

local LP_COMPRESSION = {
  [MODE_NATURAL] = 0.65, [MODE_GROOVE] = 0.50, [MODE_EXPRESSIVE] = 0.40,
  [MODE_CHAOTIC] = 0.30, [MODE_TRUE_RANDOM] = 1.00
}
local LP_RANK   = { [0] = 0, [1] = 1, [2] = 2 }       -- note-off < other < note-on (same tick)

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
function LP.shape(mode, u, s, c)
  return LP.shape_raw(mode, u, s, c) * (LP_COMPRESSION[mode] or 1.0)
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

  return {
    take = take, origBuf = buf, hash = h, written = false, detached = false, extreme = false,
    E = E, N = N, ppq = ppq, flags = flags, msg = msg, kind = kind,
    st = st, en = en, ch = ch, pit = pit, vel = vel, stat = stat, sel = sel, mute = mute,
    onEv = onEv, offEv = offEv, chl = chl, bound = bound,
    cur = cur, curMsg = curMsg, curVel = curVel, ord = ord, key = {}, parts = {},
    Dn = {}, inz = {}, chords = {}, ppqPerMs = ppq_per_ms,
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
  S.U, S.Sg, S.C, S.Gc = U, Sg, C, {}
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

function LP.shaped(S, mode)
  local g = S.Gc[mode]
  if g then return g end
  g = {}
  local U, Sg, C = S.U, S.Sg, S.C
  for i = 1, S.N do g[i] = LP.shape(mode, U[i], Sg[i], C[i]) end
  S.Gc[mode] = g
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
-- PARAMETERS (UI -> engine), identical mapping to run_humanizer()
-- ---------------------------------------------------------------------
function LP.params(S)
  local P = {}
  P.strength    = values.strength                    -- 0..14 normal, up to 28 with right-drag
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
  P.F = (P.strength == 0) and 0
        or (0.10 + ((P.strength - 1) / 13) * 1.6142857) * 35 * S.ppqPerMs
  if P.bypass then                                    -- BYPASS: original notes, nothing is processed
    P.F, P.vstr, P.trim = 0, 0, false
  end
  if P.overlapMode == 2 then P.engine = "chords"
  elseif P.overlapMode == 3 and P.multichannel == 1 then P.engine = "free"
  elseif P.multichannel == 1 then P.engine = "adv"
  else P.engine = "basic" end
  return P
end

-- Compute new positions/velocities into S.cur / S.curMsg.  Returns true if anything changed.
function LP.compute(S, P)
  local N, st, en, vel = S.N, S.st, S.en, S.vel
  local inz = LP.get_inz(S, P.zoneFlag)
  local Dn = S.Dn
  local F = P.F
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

  -- phase 1: drift + velocity
  for i = 1, N do
    local ns, ne, nv = st[i], en[i], vel[i]
    if inz[i] and not frozen[i] then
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
        local s2 = math.floor(ns + d * F + 0.5)
        if s2 < 0 then s2 = 0 end
        if bound and s2 + len > bound then
          s2 = bound - len
          if s2 < 0 then s2 = 0 end
        end
        ns, ne = s2, s2 + len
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
  local M = E + 1
  for e = 1, E do key[e] = (cur[e] * 4 + LP_RANK[kind[e]]) * M + e end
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
  local pack, prevp = string.pack, 0
  for i = 1, E do
    local e = ord[i]
    local p = cur[e]
    parts[i] = pack("i4Bs4", p - prevp, flags[e], curMsg[e])
    prevp = p
  end
  return table.concat(parts, "", 1, E)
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
  max_ms = 35.5                              -- used by resolve_overlaps_with_strength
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
    values.strength, values.reductionMode, values.overlapMode, values.multichannel,
    values.velocity, values.accent or 100, string.format("%.3f", values.bias or 0),
    currentRandomMode, smartZonesEnabled and 1 or 0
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
  hasRunOnce, resetUndoReady, seedArmed = true, true, true
  return S
end

-- restore the exact original bytes (Reset-left / window closed / Ctrl+Z)
function LP.cancel()
  local S = LP.S
  if not S then return false end
  LP.S = nil
  LP.bypass = false
  seedArmed, resetUndoReady, hasRunOnce, extremeMode = false, false, false, false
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
  local strength = values.strength
  local drift_ms = (strength == 0) and 0 or (0.10 + ((strength - 1) / 13) * 1.6142857) * 35.5
  local thr = (drift_ms + 0.5) * S.ppqPerMs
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
  resetUndoReady, hasRunOnce, extremeMode = false, false, false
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
  reaper.UpdateArrange()
  reaper.Undo_OnStateChange("Apply Smart Alignment")
  reaper.Undo_EndBlock("Apply Smart Alignment", -1)
  return had
end

-- parameter changed -> start a session if needed, then re-render
function LP.update()
  local S = LP.S
  local take = LP.editor_take()
  if S and take and take ~= S.take then LP.cancel(); S = nil end
  if S and (S.detached or not reaper.ValidatePtr2(0, S.take, "MediaItem_Take*")) then
    LP.S = nil; S = nil
  end
  if not S then
    if not take then return end
    S = LP.begin(take)
    if not S then return end
    LP.fill_field(S)
  end
  LP.render()
end

-- Seed button: new random field
-- kind: nil = both fields, "vel" = only the Velocity random, "drift" = only the Time Drift random
function LP.seed(kind)
  extremeMode = false
  local S = LP.S
  local take = LP.editor_take()
  if S and take and take ~= S.take then LP.cancel(); S = nil end
  if S and (S.detached or not reaper.ValidatePtr2(0, S.take, "MediaItem_Take*")) then
    LP.S = nil; S = nil
  end
  local fresh_session = false
  if not S then
    if not take then return end
    S = LP.begin(take)
    if not S then return end
    fresh_session = true
  end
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

-- HUMANIZER RUNNER (UPDATED FOR CHORDS + FREE LINKED)
-- ===================================================
function run_humanizer(strOverride, redOverride, hiddenApply)
  APPLY_COMMIT_MODE = (strOverride == 0 and redOverride == 0 and not hiddenApply)
  local editor = reaper.MIDIEditor_GetActive()
  local take = reaper.MIDIEditor_GetTake(editor)
  if not take then return end

  local item = reaper.GetMediaItemTake_Item(take)
  
-- Hidden apply mode: 1‑tick nudge (perfect fix)
---------------------------------------------------------
if hiddenApply then
    reaper.Undo_BeginBlock()

    local _, noteCount = reaper.MIDI_CountEvts(take)

    for i = 0, noteCount - 1 do
        local ok, sel, muted, startppq, endppq, chan, pitch, vel =
            reaper.MIDI_GetNote(take, i)

        if ok and sel then
            -- 1 tick nudge
            local nudged_start = startppq + 1
            local nudged_end   = endppq   + 1

            -- Step 1: micro‑nudge
            reaper.MIDI_SetNote(
                take, i, sel, muted,
                nudged_start, nudged_end,
                chan, pitch, vel, true
            )

            -- Step 2: return to original position
            reaper.MIDI_SetNote(
                take, i, sel, muted,
                startppq, endppq,
                chan, pitch, vel, true
            )
        end
    end

    reaper.MIDI_Sort(take)
    reaper.Undo_EndBlock("Smart Alignment - Apply (1 tick nudge)", -1)
    return
end

  reaper.Undo_BeginBlock()

  if allChannelsTick then
    reaper.MIDIEditor_LastFocused_OnCommand(40217, false)
  end

  reaper.MIDI_Sort(take)

  -- Extreme mode support
  -- Use overrides if present
  -- Otherwise use default UI values
  ------------------------------------------------------
  local strength  = strOverride or values.strength
  local reduction = redOverride or values.reductionMode
    ------------------------------------------------------
  -- MAX DRIFT IN MS (GLOBAL FOR OVERLAP FIX)
  ------------------------------------------------------
	if extremeMode then
		max_ms = 71      -- διπλό drift για extreme mode
	else
		max_ms = 35.5    -- normal drift
	end


  ------------------------------------------------------
  -- Map UI velocity index (0..10) to v_str (+5..-5)
  local vel_idx = values.velocity  -- 0..10
  local v_map = { 5,4,3,2,1,0,-1,-2,-3,-4,-5 }
  local v_str = v_map[vel_idx + 1]
  local bias_percent = values.bias or 0

    -- CHORDS
  if values.overlapMode == 2 then
    humanize_mode_chords_advanced(
        take,
        strength,
        35,
        v_str,
        bias_percent
    )

  elseif values.overlapMode == 3 and values.multichannel == 1 then
    -- FREE + LINKED
    humanize_mode_free_linked(
      take,
      strength,          -- override‑aware
      35,
      v_str,
      bias_percent
    )

  else
    -- LOCK / RM / FREE+UNLINKED
    if values.multichannel == 1 then
      humanize_mode_advanced(
        take,
        strength,          -- override‑aware
        35,
        select_overlaps_chain1(take),
        values.overlapMode,
        reduction,         -- override‑aware
        v_str,
        bias_percent
      )
    else
      humanize_mode_basic(
        take,
        strength,          -- override‑aware
        35,
        values.overlapMode,
        reduction,         -- override‑aware
        v_str,
        bias_percent
      )
    end
  end

  save_last_values()
  reaper.UpdateArrange()
  reaper.Undo_OnStateChange("Apply Smart Alignment")
  reaper.Undo_EndBlock("Apply Smart Alignment", -1)

end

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
  --{label = "Reduction Mode", key = "reductionMode",min = 0, max = 4},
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
local knobDragging, knobDragY, knobDragV, knobLastClick, knobHoverStart = false, 0, 100, -1000, nil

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
local function drawKnob(cx, cy, r, v, hover)
  local A0, A1 = -135 * math.pi / 180, 135 * math.pi / 180
  local ang = A0 + (A1 - A0) * (v / 100)
  local function pt(rad, a) return cx + math.sin(a) * rad, cy - math.cos(a) * rad end
  local function arc(rad, a, b)
    local steps = math.max(1, math.ceil(30 * math.abs(b - a) / (A1 - A0)))
    local px, py = pt(rad, a)
    for k = 1, steps do
      local x, y = pt(rad, a + (b - a) * k / steps)
      gfx.line(px, py, x, y, 1)
      px, py = x, y
    end
  end
  -- body
  if hover then gfx.set(0.30, 0.30, 0.30, 1) else gfx.set(0.22, 0.22, 0.22, 1) end
  gfx.circle(cx, cy, r - 2, 1, 1)
  -- track + value ring
  gfx.set(0.45, 0.45, 0.45, 1)
  arc(r, A0, A1); arc(r - 1, A0, A1)
  -- pointer
  local x1, y1 = pt(r - 2, ang)
  gfx.set(1, 1, 1, 0.95)
  gfx.line(cx, cy, x1, y1, 1)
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
    local btnW = getScaled(70)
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
    local label = isHide and "Hide Info" or "Show Info"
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

    if leftClick and hover then
        showDescriptions = not showDescriptions
        reaper.SetExtState(
            "SmartAlignmentHDN",
            "showDescriptions",
            showDescriptions and "1" or "0",
            true
        )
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
        if activeEditor then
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
  local gapless = (i == 1 or i == 5)
  local spacing = gapless and 0 or getScaled(3)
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
        c = strength_color(values.strength)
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

local function drawButton(text, x, y, w, h, colors, alpha)
    local hover = pointInRect(gfx.mouse_x, gfx.mouse_y, {x=x, y=y, w=w, h=h})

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
    local w, h = getScaled(339), getScaled(436)
    local ok, l, t, r, b = reaper.JS_Window_GetRect(reaper.GetMainHwnd())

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
    -- LOAD SHOW/HIDE INFO STATE
    local savedShow = reaper.GetExtState("SmartAlignmentHDN", "showDescriptions")
    if savedShow == "" then
        showDescriptions = true
    else
        showDescriptions = (savedShow == "1")
    end

    -- LOAD SMART ZONES (αν έχεις extstate γι’ αυτό)
    local sz = reaper.GetExtState("SmartAlignmentHDN", "smartZones")
    if sz ~= "" then
        smartZones = (sz == "1")
    end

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

::skip_hover_detection::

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
drawButton("Vel.\nSeed",   seedRect.x,   seedRect.y,   seedRect.w,   seedRect.h,   defaultButtonColors, 1)
drawButton("Drift\nSeed",  driftSeedR.x, driftSeedR.y, driftSeedR.w, driftSeedR.h, defaultButtonColors, 1)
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
    suppressHoverOneFrame = true
    showHover        = false
    activeKey        = nil
    activeButton     = nil
    lastHoverButton  = nil
    lastActiveButton = nil
    hoverStartTime   = reaper.time_precise()
    hoverEndTime     = reaper.time_precise()
    values = {
        strength = 5,
        reductionMode = 4,
        overlapMode = 1,
        multichannel = 1,
        velocity = 10,
        accent = 100,
        bias = 0
    }
    -- If Reset is pressed, disable the seed's ability to undo on the next run
    hasRunOnce = false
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
		-- HARD OVERLAY RESET (SAME AS SMART ZONES)
		suppressHoverOneFrame = true

		showHover        = false
		activeKey        = nil
		activeButton     = nil
		lastHoverButton  = nil
		lastActiveButton = nil
		hoverStartTime   = reaper.time_precise()
		hoverEndTime     = reaper.time_precise()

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
		-- HARD OVERLAY RESET (SAME AS SMART ZONES)
		suppressHoverOneFrame = true

		showHover        = false
		activeKey        = nil
		activeButton     = nil
		lastHoverButton  = nil
		lastActiveButton = nil
		hoverStartTime   = reaper.time_precise()
		hoverEndTime     = reaper.time_precise()

      LP.cancel()   -- uncommitted preview is discarded before splitting
      local ed = reaper.MIDIEditor_GetActive()
      local tk = reaper.MIDIEditor_GetTake(ed)
      if tk then execute_split_logic(reaper.GetMediaItemTake_Item(tk)) end

elseif pointInRect(gfx.mouse_x, gfx.mouse_y, resetR) then
		-- HARD OVERLAY RESET (SAME AS SMART ZONES)
		suppressHoverOneFrame = true

		showHover        = false
		activeKey        = nil
		activeButton     = nil
		lastHoverButton  = nil
		lastActiveButton = nil
		hoverStartTime   = reaper.time_precise()
		hoverEndTime     = reaper.time_precise()

		-- LEFT CLICK ON RESET → restore the notes to their pre-preview state
		LP.cancel()
		LP.lastSig = LP.signature()
		-- Cancels the seed → Apply will not animate
		seedArmed = false

	elseif pointInRect(gfx.mouse_x, gfx.mouse_y, bypassR) then
		suppressHoverOneFrame = true
		showHover        = false
		activeKey        = nil
		activeButton     = nil
		lastHoverButton  = nil
		lastActiveButton = nil
		hoverStartTime   = reaper.time_precise()
		hoverEndTime     = reaper.time_precise()
		LP.set_bypass(not LP.bypass)

	elseif pointInRect(gfx.mouse_x, gfx.mouse_y, lastR) then
		-- HARD OVERLAY RESET (SAME AS SMART ZONES)
		suppressHoverOneFrame = true

		showHover        = false
		activeKey        = nil
		activeButton     = nil
		lastHoverButton  = nil
		lastActiveButton = nil
		hoverStartTime   = reaper.time_precise()
		hoverEndTime     = reaper.time_precise()

		load_last_values_full()

	elseif pointInRect(gfx.mouse_x, gfx.mouse_y, seedRect) then
	extremeMode = false
	-- HARD OVERLAY RESET (SAME AS SMART ZONES)
	suppressHoverOneFrame = true

	showHover        = false
	activeKey        = nil
	activeButton     = nil
	lastHoverButton  = nil
	lastActiveButton = nil
	hoverStartTime   = reaper.time_precise()
	hoverEndTime     = reaper.time_precise()
	
		-- New random field → rendered live. Nothing is final until Apply.
		LP.bypass = false          -- a new Seed is meant to be heard
		LP.seed("vel")             -- VELOCITY random only
		save_last_values()
		-- Arms the Apply animation
		seedArmed = true
		-- Trigger last animation
		trigger_last_anim()

elseif pointInRect(gfx.mouse_x, gfx.mouse_y, driftSeedR) then
	extremeMode = false
	suppressHoverOneFrame = true

	showHover        = false
	activeKey        = nil
	activeButton     = nil
	lastHoverButton  = nil
	lastActiveButton = nil
	hoverStartTime   = reaper.time_precise()
	hoverEndTime     = reaper.time_precise()

	LP.bypass = false
	LP.seed("drift")           -- TIME DRIFT random only (note positions)
	save_last_values()
	seedArmed = true
	trigger_last_anim()

elseif pointInRect(gfx.mouse_x, gfx.mouse_y, applyR) then
	-- HARD OVERLAY RESET (SAME AS SMART ZONES)
	suppressHoverOneFrame = true

	showHover        = false
	activeKey        = nil
	activeButton     = nil
	lastHoverButton  = nil
	lastActiveButton = nil
	hoverStartTime   = reaper.time_precise()
	hoverEndTime     = reaper.time_precise()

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
if not showHover then
for i, s in ipairs(sliders) do
    gfx.setfont(1, fontFace, getScaled(baseFontSize))

    local isInactive =
      (values.strength == 0)
      and (s.key == "reductionMode" or s.key == "overlapMode" or s.key == "multichannel")

    setColor(isInactive and {0.67,0.67,0.67,0.67} or {1, 1, 1, 0.85}, isInactive and 0.3 or 1)

    if s.key == "velocity" then
      gfx.setfont(1, fontFace, getScaled(baseFontSize - 1))     -- Velocity row: 1pt smaller (room for the knob)
    end
    gfx.x, gfx.y = margin, y
    gfx.drawstr(s.label .. ": ")
	
    -- VALUE DISPLAY
    ------------------------------------------------------------
    local dV =
      (s.key == "strength"
        and (values[s.key] == 0 and "Off" or (values[s.key]*10).."%"))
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

	local fontSize = getScaled(baseFontSize)
	local yOffset, xOffset = 0, 0
	-- NEW: 1px lower for ALL mode labels at 125% DPI
	if scale == 1.25 then
		yOffset = yOffset + 1
	end
	-- Existing special case for 150% DPI (keep it)
	if scale == 1.5 and s.key == "velocity" and (velocity_levels[values.velocity] == "Very obv." or velocity_levels[values.velocity] == "Very str.") then
		fontSize = fontSize - 1
		yOffset = getScaled(1)
		xOffset = -getScaled(2)
	end
	if s.key == "velocity" then
		fontSize = fontSize - getScaled(1)      -- Velocity row: 1pt smaller (same as its label)
	end

    setColor(valColor, isInactive and 0.3 or 1)
    gfx.setfont(1, fontFace, fontSize, 98)

    gfx.x = gfx.x + xOffset
    gfx.y = gfx.y + yOffset
    if s.key == "velocity" and sliderRects[i] then
      -- never run into the knob: if a level name is still too wide, shrink it a little more
      local knobLeft = sliderRects[i].x - getScaled(30)
      local fs = fontSize
      local tw = gfx.measurestr(dV)
      while gfx.x + tw > knobLeft - getScaled(2) and fs > getScaled(baseFontSize - 5) do
        fs = fs - 1
        gfx.setfont(1, fontFace, fs, 98)
        tw = gfx.measurestr(dV)
      end
    end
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
	


    -- VELOCITY ACCENT KNOB (same column as the overlap tick, on the Velocity slider line)
    ------------------------------------------------------------
    if s.key == "velocity" then
      local r = sliderRects[i]
      if r then
        local kr  = getScaled(8)
        local kcx = r.x - getScaled(25) + getScaled(10) / 2
        local kcy = r.y + r.h / 2
        local dx, dy = gfx.mouse_x - kcx, gfx.mouse_y - kcy
        local over = (dx * dx + dy * dy) <= (kr + getScaled(2)) ^ 2
        local acc = values.accent or 100

        drawKnob(kcx, kcy, kr, acc, over or knobDragging)

        -- tooltip (same look / delay as the overlap tick; own timer)
        if over and not knobDragging then
          if not knobHoverStart then knobHoverStart = os.clock() end
          if os.clock() - knobHoverStart > 0.15 then
            tooltipText = "Downbeat / offbeat accents.\n100% = full rules,\n0% = pure random.\nNow: " .. acc .. "%"
          end
        else
          knobHoverStart = nil
        end

        -- press: drag up/down to change, double-click = back to 100
        if lClick and over then
          local now = os.clock()
          if now - knobLastClick < 0.35 then
            values.accent = 100
            knobDragging = false
          else
            knobDragging = true
            knobDragY, knobDragV = gfx.mouse_y, acc
          end
          knobLastClick = now
          lClick = false
        end
        if knobDragging then
          if (gfx.mouse_cap & 1) == 1 then
            local nv = knobDragV + (knobDragY - gfx.mouse_y) / getScaled(1)
            values.accent = math.max(0, math.min(100, math.floor(nv + 0.5)))
          else
            knobDragging = false
          end
        end
        -- wheel: 5% per notch
        if over and gfx.mouse_wheel ~= 0 then
          local a2 = (values.accent or 100) + ((gfx.mouse_wheel > 0) and 5 or -5)
          values.accent = math.max(0, math.min(100, a2))
          gfx.mouse_wheel = 0
        end
        if over or knobDragging then mouseIsOverAnySliderOrDescription = true end
      end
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
            if gfx.mouse_wheel > 0 then
                currentRandomMode = currentRandomMode + 1
                if currentRandomMode > 5 then currentRandomMode = 1 end
                save_last_values()
            elseif gfx.mouse_wheel < 0 then
                currentRandomMode = currentRandomMode - 1
                if currentRandomMode < 1 then currentRandomMode = 5 end
                save_last_values()
            end
            gfx.mouse_wheel = 0
            mouseIsOverAnySliderOrDescription = true
        end
    end

    -- DESCRIPTION LOGIC
    ------------------------------------------------------------
    local infoT, subT = ""

    if s.key == "strength" then
        local v = values.strength
        infoT = strength_desc[v] or string.format("%d%% = Max note drift: ±%.1fms", v * 10,
                  (0.10 + ((v - 1) / 13) * 1.6142857) * 35)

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
			--subT = "Reduction applies to chords + overlapping notes"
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
	if showDescriptions then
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
		if showDescriptions then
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
		if showDescriptions then
			gfx.drawstr(subT)
		end

        else

			-- VELOCITY DESCRIPTION DRAW + WHEEL (FULL + CENTERED + SMALL FONT)
			------------------------------------------------------------
			local before = "Random behavior: "
			local mode   = modeLabel
			local openP  = " ("
			-- Split text into 3 parts for selective hover
			local text1 = "Wheel here"
			local text2 = " or "
			local text3 = "R-Click bar"
			local closeP = ")"

			-- STEP 1: Measure big-font parts
			------------------------------------------------------------
			gfx.setfont(1, fontFace, getScaled(baseFontSize))
			local before_w = gfx.measurestr(before)
			local mode_w   = gfx.measurestr(mode)

			-- STEP 2: Measure small-font parts
			------------------------------------------------------------
			local smallFont = getScaled(baseFontSize - 1)
			gfx.setfont(1, fontFace, smallFont)
			local open_w_small  = gfx.measurestr(openP)
			local t1_w_small    = gfx.measurestr(text1)
			local t2_w_small    = gfx.measurestr(text2)
			local t3_w_small    = gfx.measurestr(text3)
			local close_w_small = gfx.measurestr(closeP)

			-- STEP 3: Compute total width with mixed fonts
			------------------------------------------------------------
			local sub_w =
				before_w +
				mode_w +
				open_w_small +
				t1_w_small +
				t2_w_small +
				t3_w_small +
				close_w_small

			local sub_w =
				before_w +
				mode_w +
				open_w_small +
				t1_w_small +
				t2_w_small +
				t3_w_small +
				close_w_small
			-- First compute base_x
			local base_x = (gfx.w - sub_w) / 2
			-- Then apply the offset
			local offsetY = showDescriptions and 0 or -9
			local base_y = subY + offsetY

			-- STEP 4: Build subRect for wheel detection
			------------------------------------------------------------
			local subRect = {
				x = base_x,
				y = base_y,
				w = sub_w,
				h = getScaled(baseFontSize) + getScaled(6)
			}
			-- Mouse wheel on the description
			if pointInRect(gfx.mouse_x, gfx.mouse_y, subRect) then
				if gfx.mouse_wheel > 0 then
					currentRandomMode = currentRandomMode + 1
					if currentRandomMode > 5 then currentRandomMode = 1 end
					save_last_values()
				elseif gfx.mouse_wheel < 0 then
					currentRandomMode = currentRandomMode - 1
					if currentRandomMode < 1 then currentRandomMode = 5 end
					save_last_values()
				end
				gfx.mouse_wheel = 0
				mouseIsOverAnySliderOrDescription = true
			end

			-- STEP 5: Hover highlight from slider & description area
			------------------------------------------------------------
			local velocityRect = sliderRects[5]
			local isHover =
				(velocityRect and pointInRect(gfx.mouse_x, gfx.mouse_y, velocityRect))
				or pointInRect(gfx.mouse_x, gfx.mouse_y, subRect)

			-- STEP 6: Draw BEFORE + MODE (big font)
			------------------------------------------------------------
			gfx.setfont(1, fontFace, getScaled(baseFontSize))

			-- BEFORE
			gfx.set(0.40, 0.40, 0.40, 1)
			gfx.x, gfx.y = base_x, base_y
			gfx.drawstr(before)

			-- MODE
			local c = modeColors[modeLabel] or {0.67, 0.67, 0.67, 1}
			gfx.set(c[1], c[2], c[3], c[4])
			gfx.x = base_x + before_w
			gfx.y = base_y
			gfx.drawstr(mode)

			-- STEP 7: Draw open/text1/text2/text3/close (small font)
			------------------------------------------------------------
			gfx.setfont(1, fontFace, smallFont)
			-- Start X position (always absolute, never relative)
			local x0 = base_x + before_w + mode_w
			-- 1. OPEN (
			gfx.set(isHover and 0.48 or 0.40,
					isHover and 0.48 or 0.40,
					isHover and 0.48 or 0.40, 1)
			gfx.x = x0
			gfx.y = base_y
			gfx.drawstr(openP)
			-- 2. TEXT1 ("Wheel here")
			gfx.set(isHover and 0.71 or 0.40,
					isHover and 0.71 or 0.40,
					isHover and 0.71 or 0.40, 1)
			gfx.x = x0 + open_w_small
			gfx.y = base_y + 1
			gfx.drawstr(text1)
			-- 3. TEXT2 (" or ")
			gfx.set(isHover and 0.48 or 0.40,
					isHover and 0.48 or 0.40,
					isHover and 0.48 or 0.40, 1)
			gfx.x = x0 + open_w_small + t1_w_small
			gfx.y = base_y + 1
			gfx.drawstr(text2)
			-- 4. TEXT3 (R-Click bar)
			gfx.set(isHover and 0.71 or 0.40,
					isHover and 0.71 or 0.40,
					isHover and 0.71 or 0.40, 1)
			gfx.x = x0 + open_w_small + t1_w_small + t2_w_small
			gfx.y = base_y + 1
			gfx.drawstr(text3)
			-- 5. CLOSE )
			gfx.set(isHover and 0.48 or 0.40,
					isHover and 0.48 or 0.40,
					isHover and 0.48 or 0.40, 1)
			gfx.x = x0 + open_w_small + t1_w_small + t2_w_small + t3_w_small
			gfx.y = base_y
			gfx.drawstr(closeP)

			-- STEP 8: Restore normal font
			------------------------------------------------------------
			gfx.setfont(1, fontFace, getScaled(baseFontSize))
		end
    end

    y = y + lineH * 3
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

    -- Tooltip position
    local bx = gfx.mouse_x + getScaled(12)
    local by = gfx.mouse_y + getScaled(12)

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
do
    local savedShow = reaper.GetExtState("SmartAlignmentHDN", "showDescriptions")
    if savedShow == "" then
        showDescriptions = true
    else
        showDescriptions = (savedShow == "1")
    end
end

local w, h = getScaled(339), getScaled(436)
local ok, l, t, r, b = reaper.JS_Window_GetRect(reaper.GetMainHwnd())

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
        if reaper.JS_Window_SetFocus then
            reaper.JS_Window_SetFocus(midi_editor)
        else
            reaper.SetCursorContext(2, midi_editor)
        end
    end
end

reaper.atexit(Exit)