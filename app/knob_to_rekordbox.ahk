#Requires AutoHotkey v2.0
#SingleInstance Force
A_HotkeyInterval := 0
A_MaxHotkeysPerInterval := 9999

; ---------------------------------------------------------------
; Aula F75 knob + your VirtualDJ keyboard -> rekordbox,
; posing as a PIONEER DDJ-SX
;
; rekordbox refuses jog/scratch from a generic MIDI device; it is
; reserved for Pioneer hardware. So loopMIDI presents a port NAMED
; after a controller rekordbox trusts, and this script speaks that
; controller's dialect. rekordbox then loads the factory mapping.
;
; SETUP: run START.cmd in the DJ Kit folder (loopMIDI ports, VirtualDJ).
;        The knob sends Volume Down/Up/Mute; PowerToys may remap them
;        to F13/F14/F15. Both work.
;        By hand: in loopMIDI, create a port named exactly  PIONEER DDJ-SX
;        In rekordbox, Preferences > MIDI, import
;        rekordbox\PIONEER DDJ-SX.midi.csv in the DJ Kit  (the full factory
;        mapping; every code below is sent to a row in it)
;
; DDJ-SX must be the target, not a modern DDJ. A port named DDJ-400
; was recognised by name, pulled OUT of the generic MIDI list, then
; handed to a USB layer that found no hardware, so it vanished from
; Preferences. The DDJ-SX era is driven over plain MIDI.
;
; Dialect, from  MidiMappings / PIONEER DDJ-SX.midi.csv :
;   JogScratch    B022 + deck   CC 34, centre-64   (while touched)
;   JogPitchBend  B023 + deck   CC 35, centre-64   (while not touched)
;   JogTouch      9036 + deck   Note 54, 127 / 0
;   Vinyl         9017 + deck   Note 23, toggles scratch mode
;   Browse        B640          CC 64 ch7, centre-64
;   BrowsePress   9641          Note 65 ch7
;
; "+ deck" means the CHANNEL rises per deck: deck 1 = channel 1,
; deck 2 = channel 2. That is how a DDJ-SX addresses its four decks.
; Pads sit 7 channels higher: deck 1 pads = channel 8.
;
; KNOB (works everywhere)
;   turn                  SCRATCH mode: hand on the platter, moves or
;                         scratches the track (needs Vinyl mode ON)
;                         NUDGE mode: pitch bend on a playing track
;   press                 back to SCRATCH mode (touch is automatic)
;   Ctrl + Alt + N        switch SCRATCH / NUDGE
;   Ctrl + turn           browse library
;   Ctrl + press          open folder
;   Ctrl + Alt + 1 / 2    point the knob at deck 1 / deck 2
;   Ctrl + Alt + V        toggle Vinyl mode on the selected deck
;   Ctrl + Alt + Up/Down  scratch speed faster / slower (kept in knob.ini)
;   Ctrl + Alt + K        keyboard layer off / on (to type a search)
;   Ctrl + Alt + Q        quit
;
; KEYBOARD (only while rekordbox is the active window)
;   Ported from  virtualdj\Mappers\KEYBOARD - Hozk.xml (DJ Kit), same keys.
;   Keys with no deck in VirtualDJ ("pad 1", "sync", "filter") act on
;   the selected deck, the same one the knob drives.
; ---------------------------------------------------------------

PORT_NAME := "PIONEER DDJ-SX"

global DEBUG := false
global LOGGING := true      ; writes the log below
global TRACE := false      ; per-click / per-MIDI lines; toggle Ctrl+Alt+L (a measured lag source, 2026-11-08)
global LOG_FILE := A_Temp "\knob_log.txt"   ; not on the USB drive: a write there stalled the jog 20-460 ms (2026-10-31)
global logBuf := ""

; --- DDJ-SX message constants --------------------------------------
global CC_SCRATCH := 0x22   ; 34, jog while touched
global CC_BEND    := 0x23   ; 35, jog while not touched
global NOTE_TOUCH := 0x36   ; 54, jog touch
global NOTE_VINYL := 0x17   ; 23, vinyl mode on/off

global ST_CC7     := 0xB6   ; control change, channel 7 (browse)
global ST_NOTE7   := 0x96   ; note on, channel 7
global CC_BROWSE  := 0x40   ; 64, browse rotary
global NOTE_BROWSE_PRESS := 0x41   ; 65, browse press

; per-deck buttons, sent on channel 1 + deck
global N_PLAY       := 0x0B
global N_CUE        := 0x0C
global N_LOOPIN     := 0x10
global N_LOOPOUT    := 0x11
global N_LOOPHALF   := 0x12
global N_LOOPDOUBLE := 0x13
global N_AUTOLOOP   := 0x14
global N_SYNC       := 0x58
global N_MASTER     := 0x5C   ; Sync+Shift
; Added to the installed mapping: rekordbox's own Tempo Reset on 78, and
; the Master light on 73 (output only, so its echo is not a button press).
global N_TEMPO_RESET := 0x78
global NOTE_MASTER_LED := 0x73
global masterOn := ["unknown", "unknown"]
; Also added: the Sync light on 70 and the Loop Out light (a loop is
; playing) on 71, output only as well.
global NOTE_SYNC_LED := 0x70
global NOTE_LOOP_LED := 0x71
global syncOn := ["unknown", "unknown"]
global loopOn := ["unknown", "unknown"]
global N_RELOOP_EXIT := 0x4D   ; LoopOut+Shift
; Also added: Key Down / Key Up (one semitone) on 6E / 6F.
global N_KEY_DOWN := 0x6E
global N_KEY_UP   := 0x6F
; Headphone CUE: the installed mapping takes it on 77 and lights it on
; 54, so rekordbox's LED echo reaches only this script (MidiIn).
global N_HEADCUE    := 0x77
global NOTE_HEADCUE_LED := 0x54
global headCue := ["unknown", "unknown"]

; channel 7 buttons and controls
global N_LOAD       := 0x46   ; + deck
global N_BACK       := 0x65
global CC_ZOOM      := 0x64   ; Browse+Shift rotary
global CC_XFADER    := 0x1F   ; hi-res, LSB on 0x3F
global CC_CFX       := 0x17   ; + deck, CH1 filter (Color FX) depth

; hi-res controls on channel 1 + deck
global CC_TEMPO     := 0x00
global CC_LEVEL     := 0x13   ; channel fader
global CC_EQ := [0x0F, 0x0B, 0x07]   ; EQ low, mid, high

; FX units: FX1 on channel 5, FX2 on channel 6, buttons 1-3
global ST_FX1 := 0x94
global ST_FX2 := 0x95
global N_FX_ON := 0x47        ; +0, +1, +2
global N_RELEASE_FX := 0x43   ; FXnReleaseFXOn (FX beat knob press)
; Added to the installed mapping: the FX on/off lights on 50-52 of the
; same channel, output only. fxOn: FX1 effects 1-3, then FX2 effects 1-3.
global NOTE_FX_LED := 0x50
global fxOn := ["unknown", "unknown", "unknown", "unknown", "unknown", "unknown"]
global rbFxHeld := Map()      ; rekordbox FX keys held down right now (fxHeld is VirtualDJ's: one name crashed Q-Y)

; Pad banks. The hardware sends a different note per pad mode, so
; the script keeps each deck's mode and sends the matching bank.
; Shift variants are the same bank + 8.
global PAD_MODES := [
    {name: "Hot Cue",   first: 0x00, button: 0x1B},
    {name: "Pad FX 1",  first: 0x10, button: 0x1E},
    {name: "Slicer",    first: 0x20, button: 0x20},
    {name: "Sampler",   first: 0x30, button: 0x22},
    {name: "Beat Jump", first: 0x40, button: 0x69},
    {name: "Pad FX 2",  first: 0x50, button: 0x6B},
]
global PAD_BEATJUMP := 0x40

; --- feel tuning, unchanged from the VirtualDJ script --------------
global SUBSTEPS      := 4
global DRAIN_MS      := 2
global BROWSE_DIVIDE := 1

; Tempo range in rekordbox (PlaySettings.xml: TempoRange0/1 = 6).
; If ALT+T slows the track down instead, set TEMPO_DIR := -1.
global TEMPO_RANGE := 6
global TEMPO_DIR   := 1

global hMidi := 0

; Jog glide (see "--- jog glide ---"): a disc. Speeds in units/ms.
; As on a real jog (Mixxx scratch, Pioneer/Denon wheels) the platter
; moves exactly the distance the knob turned, SUBSTEPS x scale per
; click, so more clicks per second = proportionally faster. Between
; clicks it glides at the click rhythm instead of jumping: it covers
; the distance still owed in ARRIVE x the click gap (gap averaged, a
; lone click assumes FIRST_GAP ms), so a click up to 25% late still
; finds it moving. When the knob stops, a slow move stops with it
; (hand on the record); a spin faster than THROW_RATE clicks/ms is a
; throw and keeps spinning, slowing at a constant rate: from the
; speed cap to 0 in SPINDOWN_MS. The next click grabs it again.
global SPINDOWN_MS := 10000
global V_MAX := 8
; Fastest the send loop can deliver: 63 steps a message, a message
; every ~2-3 ms. Above this the steps piled up and kept playing after
; the knob stopped (82,000 steps, 1.2 s overrun at VirtualDJ zoom 1.0).
global SEND_CAP := 25
; The send loop keeps running this long after the jog stops, so the
; next click starts within ~2 ms instead of waiting ~16 ms for the timer.
global IDLE_MS := 1000
; Clicks up to RATE_WINDOW ms apart are one gesture. At 300 / 100 a slow
; turn on a playing deck (clicks ~400 ms apart) restarted at every click:
; touch, nudge, stop, lift, play, touch again - a stutter per detent.
global RATE_WINDOW := 800   ; logged slow turns: clicks 280-670 ms apart
; A lone step is a small flick of the hand, not a slow push: it glided 375 ms
; at 300 and slow turns up to ~1 s, which read as drifting on (2026-11-04).
; GAP_MAX caps how long one step may take, however slow the turn.
global FIRST_GAP := 60
global GAP_MAX := 100
global MIN_GAP := 5        ; two clicks in one keyboard report are not a spike
global ARRIVE := 1.25
global THROW_RATE := 1 / 30   ; 33 steps/s, ~0.7 turn a second (smooth encoder tops out at ~46/s)
global REGRIP_MS := 400       ; a pause this short in a fast spin is the hand re-gripping: the spin holds its speed and goes on
global glideV := 0.0       ; jog speed, units/ms (signed)
global glideCap := 0.0     ; V_MAX for the current scale
global glideRem := 0.0     ; distance turned that the platter has not covered yet
global glideGap := 100.0   ; click rhythm, ms (averaged)
global glideT := -1e9      ; time of the last click
global glideN := 0         ; clicks since the platter was at rest
global glideCoast := false ; thrown: spinning on its own
global glideAcc := 0.0     ; units moved but not sent yet
global glideLast := 0.0    ; time up to which glideAcc is counted
global glideApp := "rb"
global glidePlayV := 0.0  ; > 0: the deck is playing; its play speed, units/ms
; Raw: each knob step goes straight out, no glide, filter or coast. false =
; the disc (glide + filter), which the user chose over raw (2026-11-04).
global JOG_RAW := false
global VDJ_RAW_CHUNK := 63 ; units per message (0.45 ms of audio each; misbehaves above ~3.5 sens-units a message, measured)
global rawQ := 0.0         ; raw units not sent yet
; VirtualDJ only: the speed sent curves instead of jumping (measured square
; steps on a test tone, 2026-10-31). Two low-pass stages on the position, so
; the distance stays exact; the deck lags about twice this. Calibration knob.
global VDJ_SMOOTH_MS := 10
global VDJ_MAX_V := 32     ; steps/ms, ~14x play speed: above ~16x VirtualDJ's jog misbehaves (measured)
global VDJ_SEND_CAP := 400
global glideY1 := 0.0, glideY2 := 0.0, glideSmLast := 0.0
global browseCount := 0
global touching := false    ; drives scratch vs bend
global touchApp := "rb"     ; the app the hand is on
global deck := 0            ; channel offset: 0 = deck 1, 1 = deck 2
global keysOn := true

; The Aula press arrives as down+up in the same millisecond, so the
; platter is "touched" automatically while the knob turns and let go
; TOUCH_HOLD_MS after the last tick.
global scratchMode := true
global TOUCH_HOLD_MS := 120

; Platter movement per knob click in SCRATCH mode, x SUBSTEPS units.
; Ctrl+Alt+Up / Down changes it live; the value is kept in knob.ini.
global INI := A_ScriptDir "\knob.ini"
; On-screen messages (tooltips, tray notices). Off: the user asked for nothing
; on screen (2026-11-08); each message still goes to the log.
global SHOW_MESSAGES := false
Say(title, text := "") {
    global SHOW_MESSAGES
    Log("say: " title (text != "" ? " - " text : ""))
    if !SHOW_MESSAGES
        return
    if (text = "")
        ToolTip(title)
    else
        TrayTip(text, title)
}
global scratchGain := Integer(IniRead(INI, "knob", "scratchGain", 10))

; Settings are saved a moment later by save_ini.ahk in its own process: the
; first write to the USB after it idles takes ~1.3 s and stalled the knob and
; the key that changed the setting (user 2026-12-07: "when changing stems vs eq
; kills it lags"). Changes within 800 ms go in one write.
global iniPending := Map()
SaveIni(key, value, section := "knob") {
    global iniPending
    iniPending[section "`n" key] := value
    SetTimer(FlushIni, -800)
}
FlushIni() {
    global iniPending, INI
    static pid := 0
    if (pid && ProcessExist(pid))   ; one save at a time: two at once lost one (eqKeys, 13:08)
        return SetTimer(FlushIni, -300)
    args := ""
    for k, v in iniPending {
        p := StrSplit(k, "`n")
        args .= ' "' p[1] '" "' p[2] '" "' v '"'
    }
    iniPending := Map()
    if (args != "")
        try Run('"' A_AhkPath '" "' A_ScriptDir '\save_ini.ahk" "' INI '"' args, , "Hide", &pid)
}

; Ctrl still held from a Ctrl+Alt shortcut must not turn the jog into
; library browse; it is ignored until Ctrl is physically let go.
global ctrlLatched := false

; rekordbox reports Vinyl on/off as the DDJ-SX Vinyl LED (90 0D + deck).
global NOTE_VINYL_LED := 0x0D
global NOTE_VINYL_STATE := 0x3A   ; VinylState: the hardware's own on/off
global vinylOn := ["unknown", "unknown"]
global hMidiIn := 0
global inGui := 0

; Absolute controls. rekordbox cannot tell the script where they are,
; so these are the script's own idea. Moving one with the mouse puts
; them out of step; the next key press jumps it back.
global padMode := [1, 1]
global tempo   := [8192, 8192]
global level   := [16383, 16383]
global eq      := [[8192, 8192, 8192], [8192, 8192, 8192]]   ; deck, then low/mid/high
global cfx     := [8192, 8192]
global xfader  := 8192

; VirtualDJ side: while VirtualDJ is the active window the knob talks
; to "VDJ Port" instead, with the codes of the VirtualDJ mapper
; "SIMPLE_MIDI_0_0 - Hozk Deck" (the old knob_to_midi.ahk). Nothing
; goes to the DDJ-SX port then, so VirtualDJ's own DDJ-SX mapping on
; that port never fires.
global VDJ_PORT := "VDJ Port"
global hVdj := 0
global VDJ_ROT := 0x20      ; 0-JOG32      jogwheel
global VDJ_TCH := 0x22      ; 0-JOG34      touchwheel_touch while_pressed
global VDJ_CUT := [0x35, 0x36]   ; 0-JOG53 / 0-JOG54  deck left / right mute: 127 cut, 1 open
                                 ; (kept for reference; the Space scratch fader now drives the crossfader)
global VDJ_XMID := 0x37          ; 0-JOG55  crossfader to the middle at once ("crossfader 50%")
global VDJ_XFADER := 0x39        ; 0-SLIDER57  crossfader position: 0 = deck 1 end .. 127 = deck 2 end
                                 ; VirtualDJ's Pickup takeover ignores the slider until it matches the
                                 ; fader, so CutHold puts it in the middle with JOG55 and sends 64 on
                                 ; SLIDER57; after that the slider moves it (measured on screen 2026-12-04).
global VDJ_DOWN := 0x32     ; 0-ENCODER50  browser_scroll +1
global VDJ_UP := 0x33       ; 0-JOG51      browser_scroll -1
global VDJ_WINDOW := 0x34   ; 0-ENCODER52  browser_window 'folders,songs'
global app := "rb"

OpenPort(PORT_NAME)
OpenInput(PORT_NAME)
hVdj := OpenOptional(VDJ_PORT)
DllCall("winmm\timeBeginPeriod", "UInt", 1)
SetTimer(VinylOnAtStart, -500)
SetTimer(Drain, DRAIN_MS)
if LOGGING {
    try FileDelete LOG_FILE
    SetTimer(FlushLog, 250)
    Log("script started")
}

; Timestamped trace of hotkeys, key states and MIDI sent. Trace lines are
; skipped unless TRACE is on: FormatTime + the state suffix cost real time on
; every one of the knob's ~46 clicks a second (measured lag source).
Log(text) {
    global LOGGING, TRACE, logBuf
    if !LOGGING
        return
    logBuf .= FormatTime(, "HH:mm:ss") "." Format("{:03}", A_MSec) "  " text "`n"
}

; Hot-path lines (turns, MIDI, touch) only when TRACE is on.
TraceLine(text) {
    global TRACE
    if TRACE
        Log(text)
}

^!l:: {
    global TRACE, ctrlLatched
    ctrlLatched := true
    TRACE := !TRACE
    Log("trace " (TRACE ? "on" : "off"))
}

FlushLog() {
    global logBuf, LOG_FILE
    if (logBuf = "")
        return
    buf := logBuf, logBuf := ""   ; clicks can log while the write runs
    try FileAppend buf, LOG_FILE
}

OpenPort(portName) {
    global hMidi
    deviceID := -1
    numDevs := DllCall("winmm\midiOutGetNumDevs", "UInt")
    caps := Buffer(84, 0)

    Loop numDevs {
        id := A_Index - 1
        DllCall("winmm\midiOutGetDevCapsW", "UPtr", id, "Ptr", caps, "UInt", 84)
        name := StrGet(caps.Ptr + 8, 32, "UTF-16")
        if InStr(name, portName) {
            deviceID := id
            break
        }
    }

    if (deviceID = -1) {
        MsgBox "MIDI port not found: " portName "`n`nIn loopMIDI, create a port named exactly " portName " and start it."
        ExitApp
    }

    if (DllCall("winmm\midiOutOpen", "Ptr*", &hMidi, "UInt", deviceID, "Ptr", 0, "Ptr", 0, "UInt", 0) != 0) {
        MsgBox "Could not open the MIDI port. Another program may be holding it."
        ExitApp
    }

    Say("Knob connected", "Posing as " portName " for rekordbox")
}

; An output port that may not exist: 0 if missing, no error.
OpenOptional(portName) {
    caps := Buffer(84, 0), h := 0
    Loop DllCall("winmm\midiOutGetNumDevs", "UInt") {
        DllCall("winmm\midiOutGetDevCapsW", "UPtr", A_Index - 1, "Ptr", caps, "UInt", 84)
        if InStr(StrGet(caps.Ptr + 8, 32, "UTF-16"), portName) {
            r := DllCall("winmm\midiOutOpen", "Ptr*", &h, "UInt", A_Index - 1, "Ptr", 0, "Ptr", 0, "UInt", 0)
            Log(portName " open " r)
            return r = 0 ? h : 0
        }
    }
    Log(portName " not found")
    return 0
}

VdjSend(cc, value) {
    global hVdj
    DllCall("winmm\midiOutShortMsg", "UPtr", hVdj, "UInt", 0xB0 | (cc << 8) | (value << 16))
    TraceLine("VDJ CC " cc " = " value)
}

; Which program the knob drives: the active one of VirtualDJ and
; rekordbox, or the last of them that was active.
CurrentApp() {
    global app, hVdj
    now := app
    if (hVdj && WinActive("ahk_exe virtualdj.exe"))
        now := "vdj"
    else if WinActive("ahk_exe rekordbox.exe")
        now := "rb"
    if (now != app) {
        app := now
        GlideStop()
        ReleaseTouch()
        Say("Knob", now = "vdj" ? "-> VirtualDJ (VDJ Port)" : "-> rekordbox (DDJ-SX)")
    }
    return app
}

; --- VirtualDJ disc ---
; One knob turn moves the record discTurns turns of a 33 1/3 platter (1.8 s
; of audio each). Delete / End with VirtualDJ in front: faster / slower, by
; DISC_STEP a press (repeating while held), kept in knob.ini. It used to be
; on F11 / F12 and, before that, followed VirtualDJ's zoom by counting key
; presses, but the count drifted from VirtualDJ's real zoom (counted 0.9,
; saved 0.47, 2026-11-03). The encoder sends at most ~46 steps a second, so
; this also sets the top scratch speed: 2 turns -> ~3.6x play speed.
; VirtualDJ keeps its default jogSensitivity values; the deck mapper's
; param_multiply sets the step size: 0.45 ms of audio (multiplier 0.03175,
; 2026-11-14; it was 1.79 ms, which stair-stepped slow moves at 10 ms blocks).
; Steps per knob turn: 46 on the AULA's smooth encoder (measured 2026-11-03).
; Another keyboard: set knobSteps in knob.ini to its clicks per turn.
global KNOB_STEPS := Number(IniRead(INI, "knob", "knobSteps", 46))
THROW_RATE *= KNOB_STEPS / 46   ; tuned on the AULA: a spin throws at the same turns a second on any knob
global DISC_TURN_MS := 1800    ; audio under one platter turn at 33 1/3 rpm
global DISC_STEP := 1.25
global DISC_REPEAT := 250      ; ms between steps while Delete / End is held
global discTurns := Number(IniRead(INI, "knob", "discTurns", 2.0))

; --- VirtualDJ play state, read from the screen ---
; VirtualDJ tells the script nothing, so it looks: the selected deck has
; its A / B label lit, and a playing deck's play button stays lit (paused
; it blinks ~0.5 s on / 0.5 s off). Points are fractions of the client
; area, measured on the Pro layout at 2560x1528 (2026-10-28). Other skins
; or layouts: the colours stop matching, a tooltip says so once, and the
; deck counts as paused (the old behaviour).
global VDJ_PLAY_PTS := [[796 / 2560, 710 / 1528], [1706 / 2560, 710 / 1528]]
global VDJ_DECK_PTS := [[28 / 2560, 330 / 1528], [2530 / 2560, 330 / 1528]]
; Play speed in jog steps per ms, measured with a test tone (2026-10-31).
; Calibration knob: if a forward flick on a playing track dips, raise it;
; if it rushes, lower it.
global VDJ_PLAY_V := 2.24
global vdjDark := [A_TickCount, A_TickCount]   ; when each play button was last seen dark, or last unwatched
global vdjPlayWarned := false
global vdjPlay := [false, false]   ; each deck's last known play state
global vdjSel := 0                 ; selected deck (1, 2), 0 = can't tell
global vdjSelLast := 1             ; the last deck seen selected (stems, when it can't tell now)
SetTimer(VdjWatch, 50)

; All screen reading happens here, never on a click: a PixelGetColor takes
; ~6 ms, and four of them per click queued the clicks and starved the send
; loop (video 2026-10-31). So one read a tick, each point every 200 ms;
; while the knob moves only the selected deck's play button is read.
VdjWatch() {
    global VDJ_DECK_PTS, vdjDark, vdjSel, vdjSelLast, vdjPlayWarned, touching
    static tick := 0, a := "?", b := "?", px := ["?", "?"], bad := 0
    if !WinActive("ahk_exe virtualdj.exe") {
        vdjDark := [A_TickCount, A_TickCount]
        return
    }
    n := Mod(tick++, 4) + 1
    if touching {   ; a held deck's play button isn't lit: nothing to read here
        vdjDark := [A_TickCount, A_TickCount]
        return
    }
    if GlideMoving() {
        if (n != 1)
            return
        if vdjSel {
            vdjDark[3 - vdjSel] := A_TickCount
            px[vdjSel] := VdjPlaySample(vdjSel)
        } else
            vdjDark := [A_TickCount, A_TickCount]
        return
    }
    if (n <= 2)
        px[n] := VdjPlaySample(n)
    else if (n = 3)
        a := VdjDeckPixel(1)
    else {
        b := VdjDeckPixel(2)
        vdjSel := (a = "?" || b = "?" || a = b) ? 0 : (a = "lit" ? 1 : 2)
        if vdjSel
            vdjSelLast := vdjSel
        bad := (!vdjSel || px[vdjSel] = "?") ? bad + 1 : 0
        if (bad >= 10 && !vdjPlayWarned) {   ; 2 s: a popup window isn't a changed skin
            vdjPlayWarned := true
            Log("VDJ play state: can't read the deck / play buttons (skin or layout changed?)")
            Say("Knob: can't see VirtualDJ's play buttons - playing-deck mode off")
            SetTimer(() => ToolTip(), -3000)
        }
    }
}

; VirtualDJ's layout isn't uniform: on a wider window (the PC, 1920 x 1040)
; the play buttons sit lower than on the Laptop (2560 x 1528), where 710/1528
; reads the background and no deck ever looks playing. Measured on the PC
; 2026-12-07: play buttons span 0.50-0.52 of the height.
VdjPlayPt(i) {
    global VDJ_PLAY_PTS
    try WinGetClientPos(, , &w, &h, "A")
    catch
        return VDJ_PLAY_PTS[i]
    return (w && h / w < 0.57) ? [VDJ_PLAY_PTS[i][1], 0.511] : VDJ_PLAY_PTS[i]
}

VdjPlaySample(i) {
    global VDJ_PLAY_PTS, vdjDark, vdjPlay
    px := VdjPixel(VdjPlayPt(i))
    if (px != "lit")
        vdjDark[i] := A_TickCount
    vdjPlay[i] := VdjPlayNext(vdjPlay[i], px, A_TickCount - vdjDark[i])
    return px
}

; A paused deck's button blinks (~500 ms lit, seen at most ~700 ms apart when
; sampled every 200 ms), so only a longer unbroken lit counts as playing.
VdjPlayNext(was, px, litMs) {
    return px != "lit" ? false : litMs > 850 ? true : was
}

; "lit" (VirtualDJ blue), "dark" (unlit grey) or "?" (something else)
VdjPixel(pt) {
    CoordMode("Pixel", "Client")
    try {
        WinGetClientPos(, , &w, &h, "A")
        c := Integer(PixelGetColor(Round(pt[1] * w), Round(pt[2] * h)))
    } catch
        return "?"
    r := (c >> 16) & 0xFF, g := (c >> 8) & 0xFF, b := c & 0xFF
    hi := Max(r, g, b), lo := Min(r, g, b)
    if (hi > 90 && hi - lo > 50)   ; a deck colour: deck 1 blue, deck 2 red
        return "lit"               ; (blue only before 2026-12-04: deck 2 was never seen)
    return hi < 70 ? "dark" : "?"
}

; SCRATCH mode: hand on the platter while the knob turns and glides,
; as in rekordbox. Without it a playing deck only pitch-bends (a narrow
; range), so faster turning hardly sped the track up; touched, the track
; follows the jog like a disc. NUDGE mode (Ctrl+Alt+N) keeps the bend.
VdjTurn(dir) {
    global scratchMode, glidePlayV, VDJ_PLAY_V, vdjPlay, vdjSel, touching, JOG_RAW
    Critical   ; the send loop must not see the touch before the push
    playing := scratchMode && vdjSel && vdjPlay[vdjSel]
    ; Turning forward on a playing record pushes it along: untouched, the jog
    ; adds to the play speed. Grabbing it dipped to a stop on every step
    ; (100 ms steps, measured 2026-11-04). Back, or a scratch already held, grabs.
    if (playing && dir < 0 && !touching) {
        glidePlayV := 0.0
        Push(-dir, VdjStepScale(), "vdj")
        return
    }
    glidePlayV := playing && !JOG_RAW ? VDJ_PLAY_V : 0.0   ; raw: the hand stays down until TouchOff
    if (scratchMode && !touching)
        SmoothStart(NowMs())   ; the hand lands: drop what a forward push still had queued (a +0.4x bump)
    if scratchMode
        TouchOn()
    Push(-dir, VdjStepScale(), "vdj")   ; inside the glide + is track forward; Volume_Up (-1 here) goes forward
}

; One knob step as a multiple of SUBSTEPS jog steps.
VdjStepScale() {
    global discTurns, DISC_TURN_MS, VDJ_PLAY_V, KNOB_STEPS, SUBSTEPS
    return discTurns * DISC_TURN_MS * VDJ_PLAY_V / KNOB_STEPS / SUBSTEPS
}

; Delete / End while VirtualDJ is in front: disc faster / slower, one step
; a press, at once (0 = key up). Held, the keyboard's own repeat steps at
; most every DISC_REPEAT ms. No loop or Sleep here: a sleeping hotkey thread
; froze the jog send loop under it and dropped quick second taps
; (2026-11-29, "input lag"). knob.ini is written when the key comes up.
DiscSens(dir) {
    global discTurns, DISC_STEP, DISC_REPEAT, INI
    static held := 0, last := 0
    if !dir {
        if held
            SaveIni("discTurns", discTurns), Log("disc turns " discTurns)
        KnobKeyUp("disc")
        return held := 0
    }
    KnobKeyDown("disc")
    if (held = dir && A_TickCount - last < DISC_REPEAT)
        return   ; this key's keyboard repeat, too soon
    held := dir, last := A_TickCount
    discTurns := Round(Max(0.25, Min(8, discTurns * DISC_STEP ** dir)), 3)
    DiscOverlay()
}

; The disc speed, always shown in the bottom-left corner of VirtualDJ's
; waveform while VirtualDJ is in front (the user asked for it 2026-11-14:
; "i cant tell"). A click-through label that never takes focus. Placed by
; fractions of the client area, measured on the Pro layout at 2560x1525.
global DISC_OVERLAY := true
global DISC_OVERLAY_PT := [60 / 2560, 254 / 1525]   ; top-left of the label
; (its timer starts at the end of the start-up code: the label reads globals set further down)

DiscOverlay() {
    global discTurns, DISC_OVERLAY, DISC_OVERLAY_PT, calib
    static g := 0, txt := 0, shown := "", lastPos := "", lastHwnd := 0, syncUntil := 0, syncT := 0
    hwnd := DISC_OVERLAY ? WinActive(calib >= 0 ? "A" : "ahk_exe virtualdj.exe") : 0   ; knob setup: in any window
    if (!hwnd || WinGetMinMax(hwnd) = -1) {
        lastHwnd := 0
        if (g && shown != "")
            g.Hide(), shown := ""
        return
    }
    if !g {
        g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale")   ; E0x20: clicks pass through
        g.BackColor := "0B0C0E"
        g.MarginX := 8, g.MarginY := 3
        g.SetFont("s10 bold c1E9FD0", "Segoe UI")
        txt := g.Add("Text", "w1100", "")
        WinSetTransparent(235, g)   ; layered, so the click-through style works
    }
    try WinGetClientPos(&cx, &cy, &cw, &ch, hwnd)
    catch
        return
    ; VirtualDJ (re)started or back in front: tell it the 1 2 3 mode, once a
    ; second for 30 s (one send while it was still starting was lost, 2026-12-04).
    if (hwnd != lastHwnd)
        lastHwnd := hwnd, syncUntil := A_TickCount + 30000
    if (A_TickCount < syncUntil && A_TickCount - syncT >= 1000)
        syncT := A_TickCount, EqKeysSend()
    label := ModesLabel()
    pos := Round(cx + DISC_OVERLAY_PT[1] * cw) " " Round(cy + DISC_OVERLAY_PT[2] * ch)
    if (label != txt.Text) {   ; the box fits the text: a fixed w1100 cut the line off on the Laptop's DPI
        txt.Text := label, txt.Move(, , TextWidth(txt, label) + 8), shown := ""
    }
    if (shown = "" || pos != lastPos) {
        p := StrSplit(pos, " ")
        g.Show("NA x" p[1] " y" p[2] " AutoSize")
        shown := "y", lastPos := pos
    }
}

; Pixel width of s in ctl's font.
TextWidth(ctl, s) {
    hdc := DllCall("GetDC", "Ptr", ctl.Hwnd, "Ptr")
    old := DllCall("SelectObject", "Ptr", hdc, "Ptr", SendMessage(0x31, 0, 0, ctl), "Ptr")   ; WM_GETFONT
    DllCall("GetTextExtentPoint32", "Ptr", hdc, "Str", s, "Int", StrLen(s), "Ptr", sz := Buffer(8))
    DllCall("SelectObject", "Ptr", hdc, "Ptr", old), DllCall("ReleaseDC", "Ptr", ctl.Hwnd, "Ptr", hdc)
    return NumGet(sz, 0, "Int")
}

; The overlay line: every mode the user can't otherwise see (2026-12-04:
; "add an indicator for the space modes, the backspace modes").
ModesLabel() {
    global discTurns, cutMode, CUT_MODES, eqKeys, fxHoldModes, eqHoldModes, fxHeld, knobKey, calib, syncWaitExe
    if (calib >= 0)
        return "KNOB SETUP: turn the knob one full turn, then press it.     " calib " clicks"
    fxs := ""
    for m in ["1", "0"] {
        keys := ""
        Loop 6
            if (SubStr(fxHoldModes, A_Index, 1) = m)
                keys .= SubStr("QWERTY", A_Index, 1)
        if keys
            fxs .= (fxs ? "  " : "") (m = "1" ? "hold " : "toggle ") keys
    }
    ; each part names the key that changes it, so the line explains itself
    return "DISC " Format("{:.2f}", discTurns) " (Del/End)"
        . "   |   SPACE CUT: " CUT_MODES[cutMode] " (Shift+Space)"
        . "   |   1 2 3: " (eqKeys ? "EQ KILLS " HoldToggleText(eqHoldModes, "123", " ") " (Backspace, Shift+key)" : "STEMS" StemsOffText() " (Backspace)")
        . "   |   FX " fxs " (Shift+key)"
        . (syncWaitExe = "virtualdj.exe" ? "   |   NEW MAPPING: restart VirtualDJ" : "")
        . (fxHeld ? "   |   KNOB: FX " SubStr("QWERTY", fxHeld, 1) " AMOUNT" : knobKey ? "   |   KNOB: " KnobKeyName(knobKey) : "")
}

; Stems braked off by 1-5 in STEMS mode. The keyboard map's vinyl brake holds a
; stem silent without muting it, so VirtualDJ's stem pads stay lit; the overlay
; shows it instead (user 2026-12-07: "the stem still doesnt show if its on or
; off"). Mirrors the map's $stem1-5 toggles: one flip per real press.
global stemOff := [[0, 0, 0, 0, 0], [0, 0, 0, 0, 0]], stemBraking := [[0, 0, 0, 0, 0], [0, 0, 0, 0, 0]]   ; per deck
global STEM_NAMES := ["VOCAL", "INSTRU", "BASS", "ACAPELLA", "INSTRUMENTAL"]
; Rows name their deck ("deck 1 ..."): the default deck is the selected one, so
; one state for both decks muted A, then "brought back" B (PC test 13:4x).
;   brake (one padfx 'vinylbrake' call a message): deck 1 JOG95-99, deck 2 JOG105-109
;   mute  (127 mute, 1 unmute):                    deck 1 JOG100-104, deck 2 JOG110-114
global VDJ_STEM_BRAKE := [0x5F, 0x69], VDJ_STEM_MUTE := [0x64, 0x6E]
; Cut: brake that stem for STEM_BRAKE_MS, then mute it with VirtualDJ's own
; mute_stem and end the brake, so VirtualDJ's stem pads show it off (user: "the
; stem is off but not toggled off on the virtual dj STEM OVERLAY"). Back:
; unmute. A press during the brake cancels it. The deck is the one selected at
; the press; the mute goes to that deck even if the selection changes meanwhile.
global STEM_BRAKE_MS := 450   ; a turntable stop (Technics brake ~450 ms)
StemDeck() {
    global vdjSel, vdjSelLast
    return vdjSel ? vdjSel : (VdjReadSelectedDeck() || vdjSelLast)
}
StemPress(k) {
    global stemOff, stemBraking, eqKeys, VDJ_STEM_BRAKE, VDJ_STEM_MUTE, STEM_BRAKE_MS
    static isDown := [0, 0, 0, 0, 0], done := Map()
    if (k < 0)
        return isDown[-k] := 0   ; key up
    if (eqKeys || isDown[k])
        return   ; EQ mode, or key repeat
    isDown[k] := 1, d := StemDeck()
    if stemBraking[d][k] {   ; pressed again during the brake: end it, the stem plays on
        SetTimer(done[d "." k], 0), stemBraking[d][k] := 0, stemOff[d][k] := 0
        VdjSend(VDJ_STEM_BRAKE[d] + k - 1, 127)
    } else if stemOff[d][k] {   ; back: unmute
        stemOff[d][k] := 0, VdjSend(VDJ_STEM_MUTE[d] + k - 1, 1)
    } else {   ; cut: brake now, mute when it has stopped
        stemOff[d][k] := 1, stemBraking[d][k] := 1
        VdjSend(VDJ_STEM_BRAKE[d] + k - 1, 127)
        done[d "." k] := Mute.Bind(d, k)
        SetTimer(done[d "." k], -STEM_BRAKE_MS)
    }
    Log("stem " k " deck " d (stemOff[d][k] ? " off (brake)" : " back"))
    DiscOverlay()

    Mute(d, k) {
        stemBraking[d][k] := 0
        VdjSend(VDJ_STEM_MUTE[d] + k - 1, 127)    ; 127 = mute: VirtualDJ's pad goes off
        VdjSend(VDJ_STEM_BRAKE[d] + k - 1, 127)   ; brake off
    }
}
StemsOffText() {
    global stemOff, STEM_NAMES
    t := ""
    for d, offs in stemOff {
        n := ""
        for i, off in offs
            if off
                n .= (n != "" ? ", " : "") STEM_NAMES[i]
        if (n != "")
            t .= (t != "" ? "  " : "") (d = 1 ? "A " : "B ") n
    }
    return t != "" ? "  OFF: " t : ""
}

; "hold 1  toggle 2 3": which keys of keys are Hold ("1") or Toggle in modes.
HoldToggleText(modes, keys, sep := "") {
    t := ""
    for m in ["1", "0"] {
        k := ""
        Loop StrLen(modes)
            if (SubStr(modes, A_Index, 1) = m)
                k .= (k != "" ? sep : "") SubStr(keys, A_Index, 1)
        if (k != "")
            t .= (t != "" ? "  " : "") (m = "1" ? "hold " : "toggle ") k
    }
    return t
}

; EQ key k (1-3) held in Hold mode, VirtualDJ: kill on press, middle on release.
; eqTurned[k]: the knob moved band k while its key was held (see KnobLevel).
global eqTurned := [0, 0, 0]
EqHoldKey(k, down) {
    global VDJ_EQ_KILL, eqTurned
    static isDown := [0, 0, 0]
    if down {
        if isDown[k]
            return   ; keyboard repeat
        isDown[k] := 1, VdjSend(VDJ_EQ_KILL + k - 1, 127), KnobKeyDown(String(k))
    } else if isDown[k] {
        isDown[k] := 0
        if !eqTurned[k]   ; knob turned while held: keep the level it set (as FX amounts)
            VdjSend(VDJ_EQ_KILL + k - 1, 1)
    }
}
EqHoldActive(k) => keysOn && eqKeys && SubStr(eqHoldModes, k, 1) = "1" && WinActive("ahk_exe virtualdj.exe")
EqHoldFlip(k) {
    global eqHoldModes
    eqHoldModes := SubStr(eqHoldModes, 1, k - 1) (SubStr(eqHoldModes, k, 1) = "1" ? "0" : "1") SubStr(eqHoldModes, k + 1)
    SaveIni("eqHold", eqHoldModes)
    Log("eq " k " key: " (SubStr(eqHoldModes, k, 1) = "1" ? "hold" : "toggle"))
    DiscOverlay()
}

; --- FX keys and the 1 2 3 mode (VirtualDJ) ---
; Q W E R T Y = effects 1-6 of the selected deck. Each key is Hold (on while
; held) or Toggle (a press switches it); Shift + the key flips that one
; (user 2026-12-04: "make the held option toggle able", "the effects should
; be individually selected"). Kept in knob.ini as fxHold, one digit a key.
; While an FX key is held the knob sets that effect's amount (its first
; slider, VDJ_FX_STEP a click) instead of moving the record.
; Backspace flips 1 2 3 between EQ kills and stems (pads 1-3); the script
; owns that mode now so the overlay can show it, and sets VirtualDJ's
; $eqkeys itself (the keyboard mapper's BACK row was removed).
global VDJ_EQKEYS := 0x3B   ; 0-JOG59      set '$eqkeys': 127 = EQ kills, 1 = stems
global VDJ_FX_ON := 0x3C    ; 0-JOG60..65  effect_active 1-6: 127 on, 1 off
global VDJ_FX_TOG := 0x42   ; 0-JOG66..71  toggle: "effect_active N on ? ... off : ... on" (a bare
                            ;   "effect_active N" read the jog value 1 as "on": never off, 2026-12-04)
global VDJ_FX_AMT := 0x48   ; 0-JOG72..77  effect_slider 1-6 1, only if that effect is on: 1 = up 2%, 127 = down
; 0-JOG78..91 (KNOB_KEYS): eq_high/mid/low, stem Vocal/Instru/Bass, filter,
; deck 1 / deck 2 / selected level, pitch, key_move, rhythmZoom, beatjump.
global fxHoldModes := IniRead(INI, "knob", "fxHold", "111111")
global eqKeys := IniRead(INI, "knob", "eqKeys", "1") = "1"
; 1 2 3 in EQ mode: each key Hold (kill while held) or Toggle, one digit each,
; Shift+1/2/3 flips (user 2026-12-07: "make eq knobs also toggle and hold").
global eqHoldModes := IniRead(INI, "knob", "eqHold", "000")
global VDJ_EQ_KILL := 0x5C   ; 0-JOG92..94  eq_high / eq_mid / eq_low: 127 = 0% (kill), 1 = 50%
global fxHeld := 0          ; FX key held now (1-6), 0 = none
; Changed keys (Key map window: click a key, press a new one). The new key
; sends the old one at SendLevel 1, so the script's hotkeys and VirtualDJ's
; keyboard mapper both act on it. knob.ini remap=new=old,...
global keyRemap := Map()
global REMAP_USED := " 1 2 3 4 5 7 8 9 0 q w e r t y u i o p a s d f g h l z b n . , - = `` `; ' [ ] \ space backspace delete end up down left right pgup pgdn enter tab escape f1 f2 f3 f4 f5 f6 f7 f8 f9 f10 f11 f12 "
for pair in StrSplit(IniRead(INI, "knob", "remap", ""), ",")
    if (p := InStr(pair, "=")) && GetKeySC(SubStr(pair, 1, p - 1))
        RemapHotkey(SubStr(pair, 1, p - 1), SubStr(pair, p + 1), true)
global keyOff := Map(), remapSending := false   ; unbound keys (scan code -> name): knob.ini unbind=q,l,...
for k in StrSplit(IniRead(INI, "knob", "unbind", ""), ",")
    if GetKeySC(k)
        UnbindKey(k, true)

FxKey(i, down) {
    global fxHeld, fxHoldModes, VDJ_FX_ON, VDJ_FX_TOG, VDJ_FX_AMT
    static isDown := [0, 0, 0, 0, 0, 0]
    hold := SubStr(fxHoldModes, i, 1) = "1"
    if down {
        if isDown[i]
            return   ; keyboard repeat
        isDown[i] := 1, fxHeld := i
        hold ? VdjSend(VDJ_FX_ON + i - 1, 127) : VdjSend(VDJ_FX_TOG + i - 1, 1)
        Log("fx " i (hold ? " on (hold)" : " toggled"))
    } else {
        if !isDown[i]
            return   ; the up hotkey fires in every app: only a press seen in VirtualDJ counts
        isDown[i] := 0
        if (fxHeld = i)
            fxHeld := 0
        if hold   ; let go: off; the amount stays where the knob left it (user 2026-12-07: "dont make the fx go back 0 when unheld")
            VdjSend(VDJ_FX_ON + i - 1, 1)
    }
    DiscOverlay()
}

FxModeFlip(i) {
    global fxHoldModes, INI
    fxHoldModes := SubStr(fxHoldModes, 1, i - 1) (SubStr(fxHoldModes, i, 1) = "1" ? "0" : "1") SubStr(fxHoldModes, i + 1)
    SaveIni("fxHold", fxHoldModes)
    Log("fx " i " key: " (SubStr(fxHoldModes, i, 1) = "1" ? "hold" : "toggle"))
    DiscOverlay()
}

; dir as VdjTurn's: -1 = forward (clockwise) = more. Only the held key's
; effect moves (sending to all six moved the whole FX rack: "why is one knob
; moving the whole fx deck", 2026-12-04).
VdjFxAmount(dir) {
    global fxHeld, VDJ_FX_AMT
    if !fxHeld
        return
    Loop KnobSpeed()
        VdjSend(VDJ_FX_AMT + fxHeld - 1, dir < 0 ? 1 : 127)
}

; Sends per click: 1 for slow, separate clicks (fine), up to 4 when the
; knob turns fast, so a quick quarter turn sweeps a whole range (2% a click
; was "very slow", 2026-12-04).
KnobSpeed() {
    static lastT := 0
    gap := A_TickCount - lastT, lastT := A_TickCount
    return gap < 40 ? 4 : gap < 70 ? 3 : gap < 120 ? 2 : 1
}

; --- hold a key + turn the knob = that key's level (VirtualDJ) ---
; (user 2026-12-04: "add the amplitude controller on every thing"). The key
; still does its normal press in VirtualDJ (~); the knob then moves the level
; from there, so 1 + knob = kill the high EQ and bring it back up. Keys that
; repeat while held in VirtualDJ (arrows, PgUp/PgDn, ; ', F11/F12) get a
; release sent at the first knob click, so their repeat stops and only the
; knob moves the level. Each send = one step of the deck mapper row.
global KNOB_KEYS := Map(   ; key -> [cc, name, stem cc (1 2 3 in stems mode)]
    "1", [0x4E, "HIGH EQ", 0x51], "2", [0x4F, "MID EQ", 0x52], "3", [0x50, "LOW EQ", 0x53],
    "SC027", [0x54, "FILTER"], "SC028", [0x54, "FILTER"],
    "b", [0x55, "DECK A VOLUME"], "n", [0x56, "DECK B VOLUME"],
    "PgUp", [0x57, "VOLUME"], "PgDn", [0x57, "VOLUME"],
    "Up", [0x58, "TEMPO"], "Down", [0x58, "TEMPO"],
    "F2", [0x59, "KEY"], "F3", [0x59, "KEY"],
    "F11", [0x5A, "ZOOM"], "F12", [0x5A, "ZOOM"],
    "SC01A", [0x5B, "BEAT JUMP"], "SC01B", [0x5B, "BEAT JUMP"])
global KNOB_REPEATS := "Up Down PgUp PgDn SC027 SC028 F11 F12"
global KNOB_LEVELS := false   ; true once the JOG78-91 rows are in the deck mapper
global knobKey := ""      ; key held now whose level the knob sets
global knobKeyHushed := false

KnobKeyDown(k) {
    global knobKey, knobKeyHushed, KNOB_LEVELS, eqTurned
    global eqKeys
    if (!KNOB_LEVELS && k != "disc" && !(eqKeys && k ~= "^[123]$"))   ; EQ keys: rows JOG78-80 are in (2026-12-07 "eq kills doesnt work with knob")
        return   ; their deck mapper rows (JOG78-91) aren't installed yet
    if (knobKey = k)
        return   ; keyboard repeat
    knobKey := k, knobKeyHushed := false
    if (k ~= "^[123]$")
        eqTurned[Integer(k)] := 0
    DiscOverlay()
}
KnobKeyUp(k) {
    global knobKey, knobKeyHushed
    if (knobKey = k)
        knobKey := "", knobKeyHushed := false, DiscOverlay()
}
KnobKeyName(k) {
    global KNOB_KEYS, eqKeys
    if (k = "disc")
        return "DISC"
    stems := ["VOCAL", "INSTRU", "BASS"]
    return (!eqKeys && k ~= "^[123]$") ? stems[Integer(k)] " STEM" : KNOB_KEYS[k][2]
}
; dir as VdjTurn's: -1 = forward (clockwise) = more.
KnobLevel(dir) {
    global knobKey, knobKeyHushed, KNOB_KEYS, KNOB_REPEATS, eqKeys, discTurns, eqTurned, VDJ_EQ_KILL
    k := knobKey, n := KnobSpeed()
    if (k = "disc") {   ; Delete / End held: fine DISC steps, 2% a send
        discTurns := Round(Max(0.25, Min(8, discTurns * 1.02 ** (dir < 0 ? n : -n))), 3)
        return DiscOverlay()
    }
    if (!knobKeyHushed && InStr(" " KNOB_REPEATS " ", " " k " ")) {
        knobKeyHushed := true
        SendEvent "{" k " up}"   ; stop VirtualDJ's own repeat for this key
    }
    e := KNOB_KEYS[k]
    cc := (!eqKeys && e.Length > 2) ? e[3] : e[1]
    if (eqKeys && k ~= "^[123]$" && !eqTurned[Integer(k)]) {
        ; the key press killed the band: the knob starts from the middle, not
        ; from 0 (user 2026-12-07: "dont make eq start from 0 when held")
        eqTurned[Integer(k)] := 1
        VdjSend(VDJ_EQ_KILL + Integer(k) - 1, 1)
    }
    if (k ~= "^(F2|F3|SC01A|SC01B)$")
        n := 1   ; key and beat jump: one step a click
    Loop n
        VdjSend(cc, dir < 0 ? 1 : 127)
}

EqKeysFlip() {
    global eqKeys, INI
    eqKeys := !eqKeys
    EqKeysSend()   ; VirtualDJ first; the save comes after
    SaveIni("eqKeys", eqKeys ? 1 : 0)
    Log("1 2 3 = " (eqKeys ? "EQ kills" : "stems"))
    DiscOverlay()
}
EqKeysSend() {
    global eqKeys, VDJ_EQKEYS
    VdjSend(VDJ_EQKEYS, eqKeys ? 127 : 1)
}

VdjBrowse(dir) {
    global VDJ_DOWN, VDJ_UP
    ; Ctrl+knob is browser-only. Cancel both the pending glide and platter
    ; touch, otherwise the Drain loop can continue moving the waveform while
    ; the browse message is being sent.
    GlideStop()
    ReleaseTouch()
    if (dir > 0) {
        VdjSend(VDJ_DOWN, 65)
    } else {
        VdjSend(VDJ_UP, 0x7F)
        VdjSend(VDJ_UP, 0x00)
    }
}

; Listen on the same port for what rekordbox sends back (Vinyl LED).
OpenInput(portName) {
    global hMidiIn, inGui
    inGui := Gui()   ; hidden window that receives MIDI-in messages
    caps := Buffer(76, 0)
    Loop DllCall("winmm\midiInGetNumDevs", "UInt") {
        DllCall("winmm\midiInGetDevCapsW", "UPtr", A_Index - 1, "Ptr", caps, "UInt", 76)
        if InStr(StrGet(caps.Ptr + 8, 32, "UTF-16"), portName) {
            OnMessage(0x3C3, MidiIn)   ; MM_MIM_DATA
            r := DllCall("winmm\midiInOpen", "Ptr*", &hMidiIn, "UInt", A_Index - 1, "Ptr", inGui.Hwnd, "Ptr", 0, "UInt", 0x10000)
            if (r = 0)
                DllCall("winmm\midiInStart", "Ptr", hMidiIn)
            Log("MIDI in open " r)
            return
        }
    }
    Log("MIDI in port not found")
}

MidiIn(wParam, lParam, *) {
    global vinylOn, headCue, masterOn, syncOn, loopOn
    global NOTE_VINYL_LED, NOTE_HEADCUE_LED, NOTE_MASTER_LED, NOTE_SYNC_LED, NOTE_LOOP_LED
    global fxOn, NOTE_FX_LED
    status := lParam & 0xFF, d1 := (lParam >> 8) & 0xFF, d2 := (lParam >> 16) & 0xFF
    if ((status = 0x94 || status = 0x95) && d1 >= NOTE_FX_LED && d1 <= NOTE_FX_LED + 2) {
        i := (status - 0x94) * 3 + d1 - NOTE_FX_LED + 1
        fxOn[i] := d2 > 0
        TraceLine("FX LED " i " = " d2)
        return
    }
    if (status < 0x90 || status > 0x91)
        return
    n := status - 0x90 + 1
    on := d2 > 0
    if (d1 = NOTE_HEADCUE_LED) {
        headCue[n] := on
        TraceLine("headphone cue LED deck " n " = " d2)
        return
    }
    if (d1 = NOTE_MASTER_LED) {
        masterOn[n] := on
        TraceLine("master LED deck " n " = " d2)
        return
    }
    if (d1 = NOTE_SYNC_LED) {
        syncOn[n] := on
        TraceLine("sync LED deck " n " = " d2)
        return
    }
    if (d1 = NOTE_LOOP_LED) {
        loopOn[n] := on
        TraceLine("loop LED deck " n " = " d2)
        return
    }
    if (d1 != NOTE_VINYL_LED)
        return
    TraceLine("vinyl LED deck " n " = " d2)
    if (vinylOn[n] !== on) {
        vinylOn[n] := on
        Say("rekordbox", "Deck " n " Vinyl " (on ? "ON - knob scratches" : "OFF - press Ctrl+Alt+V"))
    }
}

; Ask for Vinyl ON on decks 1 and 2 through VinylState, the message a
; real DDJ-SX uses to report its own vinyl buttons. The LED feedback
; above shows whether rekordbox took it.
VinylOnAtStart() {
    global NOTE_VINYL_STATE
    Loop 2
        SendMidi(0x90 + A_Index - 1, NOTE_VINYL_STATE, 0x7F)
}

SendMidi(status, data1, data2) {
    global hMidi, DEBUG
    msg := status | (data1 << 8) | (data2 << 16)
    r := DllCall("winmm\midiOutShortMsg", "UPtr", hMidi, "UInt", msg)
    TraceLine("MIDI " Format("{:02X} {:02X} {:02X}", status, data1, data2) (r ? "  ERROR " r : ""))
    if (DEBUG) {
        ToolTip "status " Format("{:02X}", status) "  data1 " data1 "  value " data2
        SetTimer(() => ToolTip(), -600)
    }
}

; 14-bit control: MSB on the CC, LSB on CC + 32.
SendHiRes(status, cc, value) {
    value := Max(0, Min(16383, Round(value)))
    SendMidi(status, cc, value >> 7)
    SendMidi(status, cc + 0x20, value & 0x7F)
    return value
}

; The wheel speaks through whichever CC matches the touch state.
; That is how rekordbox tells scratching from nudging.
JogSend(value) {
    global touching, deck, CC_SCRATCH, CC_BEND
    SendMidi(0xB0 + deck, touching ? CC_SCRATCH : CC_BEND, value)
}

; While the jog moves (and IDLE_MS after), send every ~2 ms. AutoHotkey's own Sleep and
; SetTimer can't wait less than ~16 ms (measured 15.6), so this waits
; with the Windows Sleep (1 ms timer period: measured 1.9 ms a loop)
; and then Sleep -1, which lets hotkeys run, so new clicks feed the
; same glide.
Drain() {
    global glideApp, glidePlayV, touching, VDJ_ROT, IDLE_MS
    static moved := 0   ; A_TickCount of the last motion
    loop {
        if (touching && glidePlayV > 0 && !GlideMoving())
            ReleaseTouch()   ; playing: no hand left on the record
        units := 0
        if GlideMoving() {
            moved := A_TickCount
            units := GlideTick()
            if (units != 0) {
                if (glideApp = "vdj")
                    VdjSend(VDJ_ROT, units & 0x7F)   ; two's complement: 1 = +1, 127 = -1 (measured)
                else
                    JogSend(64 + units)
            }
        } else if (A_TickCount - moved > IDLE_MS) {
            return   ; idle: give the thread back at once (an idle loop here
                     ; stalled the start-up section, so JOG_DIR was unset)
        }
        if (glideApp = "vdj")
            CutTick(units)
        DllCall("Sleep", "UInt", 1)
        Sleep -1
    }
}

; --- jog glide ---
; Disc: the platter covers exactly the distance the knob turned,
; gliding between clicks at the click rhythm. Slow moves stop when the
; knob stops; fast spins are throws that spin on and slow down like a
; released platter until the next click grabs it.

NowMs() {
    static f := 0
    if !f
        DllCall("QueryPerformanceFrequency", "Int64*", &f)
    DllCall("QueryPerformanceCounter", "Int64*", &c := 0)
    return c * 1000 / f
}

; scale: this click's distance as a multiple of SUBSTEPS (zoom, gain)
Push(dir, scale, target, now := NowMs()) {
    global glideV, glideCap, glideAcc, glideApp, glideRem, glideGap, glideT, glideN, glideCoast
    global V_MAX, SEND_CAP, VDJ_SEND_CAP, RATE_WINDOW, SUBSTEPS, FIRST_GAP, GAP_MAX, MIN_GAP, ARRIVE, glidePlayV, JOG_RAW, rawQ, REGRIP_MS
    if (target != glideApp)
        GlideStop()
    if JOG_RAW {
        rawQ += dir * SUBSTEPS * scale, glideT := now, glideApp := target
        return
    }
    if (target = "vdj" && !GlideMoving())
        SmoothStart(now)
    GlideAdvance(now)
    gap := now - glideT
    if (gap > RATE_WINDOW)
        glideN := 0
    glideN += 1
    glideGap := glideN = 1 ? FIRST_GAP : Max(MIN_GAP, Min(GAP_MAX, glideN = 2 ? gap : (glideGap + gap) / 2))
    ; A pause (re-grip) restarts the rhythm: averaged in, it kept the next
    ; fast burst from counting as a spin for 4+ clicks, so each burst stopped
    ; dead ~50 ms after its last click (log 2026-12-07 10:59, 22 ms bursts).
    if (gap > GAP_MAX && glideN > 1)
        glideN := 1
    glideCap := Min(V_MAX * scale, target = "vdj" ? VDJ_SEND_CAP : SEND_CAP)
    reach := glideCap * glideGap * ARRIVE
    ; Reload: a fast spin needs the hand to re-grip the knob, and the first
    ; click after that pause read as slow, so it grabbed the spinning platter
    ; and the spin died at every re-grip (user 2026-12-07: "keep the reloading
    ; glide continuously"). A same-way click while the throw still spins keeps
    ; it spinning at its speed or the knob's, whichever is faster (a REGRIP_MS
    ; limit here still grabbed it after 570 ms pauses: 25 -> 5.6, a stutter).
    spinOn := glideCoast && glideV * dir > 0
    isThrow := (1 / glideGap >= THROW_RATE) || spinOn   ; fast spin: knob speed, not arrive-slowed
    if (glideV * dir < 0 || glideRem * dir < 0)
        glideRem := 0.0, glideCoast := false   ; reversed: brake, keep the rhythm
    else if glideCoast && !isThrow
        glideRem := 0.0, glideCoast := false   ; the hand grabs the spinning platter
    if isThrow
        glideRem := 0.0, glideCoast := true   ; throw: the coast moves it at knob speed; nothing is owed
    else
        glideRem := Max(-reach, Min(reach, glideRem + dir * SUBSTEPS * scale))
    if isThrow
        glideV := dir * Max(spinOn ? Abs(glideV) : 0, SUBSTEPS * scale / glideGap)   ; throw: move at knob speed at once
    else
        glideV := dir * Abs(glideRem) / (glideGap * ARRIVE)
    ; a playing record pushed forward never slows below play speed (a floor:
    ; it used to replace the throw speed, so a fast forward spin on a playing
    ; deck moved 2 units instead of ~80, tests 2026-11-14)
    if (glidePlayV > 0 && dir > 0)
        glideV := Max(glideV, glidePlayV)
    glideT := now, glideApp := target
}

; Move the platter up to now, adding the distance to glideAcc.
GlideAdvance(now) {
    global glideV, glideCap, glideAcc, glideLast, glideRem, glideGap, glideCoast, glidePlayV, SPINDOWN_MS, THROW_RATE, glideT, REGRIP_MS
    dt := now - glideLast
    glideLast := now
    if (dt <= 0 || glideV = 0)
        return
    sign := glideV > 0 ? 1 : -1, sp := Abs(glideV)
    if !glideCoast {   ; following the knob, never past it
        d := Min(sp * dt, Abs(glideRem))
        glideAcc += sign * d, glideRem -= sign * d, dt -= d / sp
        if (Abs(glideRem) > 1e-9)
            return
        glideRem := 0.0
        ; slow: the hand holds the record. A fast flick throws the platter and
        ; it coasts down like a released record, even while playing; the hand
        ; opening returns it to play speed once the throw dies out.
        if (1 / glideGap < THROW_RATE) {
            glideV := 0.0
            return
        }
        glideCoast := true   ; thrown
    }
    ; A thrown record slows down to rest; on a playing deck a forward throw
    ; only slows to play speed (the motor), then the hand lets go. It used to
    ; slow to a stop first, so every fast forward gesture sagged to near
    ; silence before snapping back to 1x (measured 2026-11-14).
    floor := glidePlayV > 0 && sign > 0 ? glidePlayV : 0.0
    ; Reload: full speed for REGRIP_MS after the last click, then the spin-down.
    ; A 20 ms spin died in ~250 ms, before the hand had re-gripped the knob.
    hold := Max(0, Min(dt, glideT + REGRIP_MS - (now - dt)))
    glideAcc += sign * sp * hold, dt -= hold
    decel := glideCap / SPINDOWN_MS, d := Min(dt, Max(0, sp - floor) / decel)
    glideAcc += sign * (sp * d - decel * d * d / 2)
    sp -= decel * d
    glideV := sp > floor + 1e-9 ? sign * sp : 0.0
}

; Whole units to send now (at most 63 a message; the rest waits).
GlideTick(now := NowMs()) {
    global glideAcc, glideApp, JOG_RAW, rawQ, VDJ_RAW_CHUNK
    if JOG_RAW {
        lim := glideApp = "vdj" ? VDJ_RAW_CHUNK : 63
        units := Max(-lim, Min(lim, Integer(rawQ)))
        rawQ -= units
        return units
    }
    GlideAdvance(now)
    if (glideApp = "vdj")
        return SmoothTick(now)
    units := Max(-63, Min(63, Integer(glideAcc)))
    glideAcc := Max(-1, Min(1, glideAcc - units))   ; no backlog: drop what can't be sent
    return units
}

; Filter at rest. VirtualDJ stops a touched deck at once, so the filter starts
; still too; starting it at play speed sent a forward bump (+0.4x) right as
; a back pull grabbed a playing record (measured 2026-11-14).
SmoothStart(now) {
    global glideAcc, glideY1, glideY2, glideSmLast
    glideAcc := 0.0, glideY1 := 0.0, glideY2 := 0.0, glideSmLast := now
}

; glideAcc is the platter's position, the filter follows it; all relative to what was sent.
SmoothTick(now) {
    global glideAcc, glideY1, glideY2, glideSmLast, glideV, glidePlayV, VDJ_SMOOTH_MS, VDJ_MAX_V, touching
    dt := Min(now - glideSmLast, 20)
    glideSmLast := now
    if (dt <= 0)
        return 0
    if (glideV = 0 && glidePlayV > 0 && touching)
        glideAcc += glidePlayV * dt   ; the hand opens: back to play speed, not through a stop
    a := 1 - Exp(-dt / VDJ_SMOOTH_MS)
    glideY1 += (glideAcc - glideY1) * a
    glideY2 += (glideY1 - glideY2) * a
    units := Integer(glideY2)
    lim := Min(63, Max(4, Integer(VDJ_MAX_V * dt)))
    if (Abs(units) > lim) {   ; no backlog: drop what's over the limit, or it would run on after the knob stops
        over := units - (units > 0 ? lim : -lim)
        glideAcc -= over, glideY1 -= over, glideY2 -= over
        units -= over
    }
    glideAcc -= units, glideY1 -= units, glideY2 -= units
    return units
}

GlideMoving() {
    global glideV, glideAcc, glideApp, glideY1, glideY2, glidePlayV, VDJ_SMOOTH_MS, JOG_RAW, rawQ, touching
    if JOG_RAW
        return Abs(rawQ) >= 1
    if (glideV != 0)
        return true
    ; Easing back to play speed is only for a hand still on the record. With
    ; the hand lifted (Ctrl+knob browse, app switch) that feed ran on untouched,
    ; where VirtualDJ adds it to play speed: the waveform raced while browsing
    ; (log 2026-11-27).
    if (glideApp != "vdj" || glidePlayV = 0 || !touching)
        return Abs(glideAcc) >= 1
    lag := glidePlayV * VDJ_SMOOTH_MS   ; playing: done when back at play speed, ready to lift the hand
    return Abs(glideAcc - glideY1 - lag) > lag / 4 || Abs(glideY1 - glideY2 - lag) > lag / 4
}

GlideStop() {
    global glideV, glideAcc, glideRem, glideCoast, glideT, glideN, glideLast, glideApp, rawQ
    glideV := 0.0, glideAcc := 0.0, glideRem := 0.0, glideCoast := false, glideT := -1e9, glideN := 0, rawQ := 0.0
    if (glideApp = "vdj")
        SmoothStart(glideLast)
}
; --- end jog glide ---

; --- scratch fader (VirtualDJ) ---
; Hold Space: the script works the crossfader (deck fader) with the record,
; as a scratch DJ's other hand does. Shift+Space picks the cut. Everything
; slides, nothing jumps (user 2026-12-04: "gradually go with the knob"):
;   The selected deck is the one being scratched, so it is the one cut:
;   Space down  the fader slides from the middle to the OTHER deck's end
;   follow      scratching (either way) slides it toward the scratched deck,
;               CUT_TRAVEL of the way after CUT_CLICKS clicks ("only a
;               percentage")
;   chirp       open as each stroke starts, cut CHIRP_MS into it
;   transformer open / cut every TRANS_MS while the record moves
;   knob still  the fader eases back to the other deck's end (CUT_RETURN_MS)
;   Space up    the fader slides back to the middle
; (2026-12-04 first version had it the wrong way round: the user said "THE
; SELECTED DECK IS THE ONE BEING SCRATCHED, NOT THE DECK THAT IS FULL FADERED")
; How much a part-way fader silences depends on VirtualDJ's crossfader curve.
global CUT_TRAVEL := 0.3    ; open = this far from the other deck's end toward the scratched deck
global CUT_CLICKS := 2       ; knob clicks of scratching from cut to fully open
global CUT_RETURN_MS := 50  ; knob still: back from open to the other deck's end in this time
global CUT_STILL_MS := 50   ; ...once the record has been still this long (not between two clicks)
global XF_SLIDE_MS := 250    ; Space down / up: middle <-> deck end in this time
global CUT_MODES := ["follow", "chirp", "transformer"]
global CHIRP_MS := 150
global TRANS_MS := 45
global cutMode := Max(1, Min(3, Integer(IniRead(INI, "knob", "cutMode", 1)))), cutHeld := false   ; kept in knob.ini
global cutDeck := 0       ; deck being cut, captured when Space goes down
global cutP := 0.0        ; 0 = cut (other deck's end) .. 1 = open (CUT_TRAVEL toward the scratched deck)
global xfPos := 64.0, xfSlide := false   ; fader position sent; sliding to a new end

; On the send loop: the record's motion sets cutP. Still: XfadeStep eases it back.
CutTick(units) {
    global cutHeld, cutMode, cutP, CHIRP_MS, TRANS_MS, CUT_CLICKS, SUBSTEPS
    static dir := 0, strokeT := 0.0
    if (!cutHeld || !GlideMoving())
        return dir := 0
    now := NowMs()
    if (units != 0 && (units > 0 ? 1 : -1) != dir)
        dir := units > 0 ? 1 : -1, strokeT := now   ; a new stroke
    switch cutMode {
        case 1: cutP := Min(1.0, cutP + Abs(units) / (CUT_CLICKS * SUBSTEPS * VdjStepScale()))
        case 2: cutP := now - strokeT < CHIRP_MS ? 1.0 : 0.0
        default: cutP := Mod(Floor((now - strokeT) / TRANS_MS), 2) = 0 ? 1.0 : 0.0
    }
}

; Timer while Space is held and until the fader is back in the middle.
XfadeStep() {
    global cutHeld, cutP, cutDeck, CUT_TRAVEL, CUT_RETURN_MS, CUT_STILL_MS, XF_SLIDE_MS, xfPos, xfSlide, VDJ_XFADER
    static t := 0.0, last := -1, movedT := 0.0
    now := NowMs(), dt := t ? Min(50, now - t) : 0, t := now
    if GlideMoving()
        movedT := now
    else if (cutHeld && cutP > 0 && now - movedT > CUT_STILL_MS)
        cutP := Max(0.0, cutP - dt / CUT_RETURN_MS)
    target := !cutHeld ? 64 : cutDeck = 2 ? 127 * CUT_TRAVEL * cutP : 127 - 127 * CUT_TRAVEL * cutP
    if xfSlide {
        d := 64 * dt / XF_SLIDE_MS
        xfPos += Max(-d, Min(d, target - xfPos))
        xfSlide := xfPos != target
    } else
        xfPos := target
    if (Round(xfPos) != last)
        VdjSend(VDJ_XFADER, last := Round(xfPos))
    if (!cutHeld && !xfSlide)
        SetTimer(XfadeStep, 0), t := 0.0
}

CutHold(down) {
    global cutHeld, cutDeck, cutP, vdjSel, xfPos, xfSlide, VDJ_XMID, VDJ_XFADER
    if (down = cutHeld)
        return   ; keyboard repeat
    cutHeld := down, xfSlide := true
    if down {
        cutDeck := vdjSel
        if (!cutDeck)   ; frozen or unknown: read the deck labels once
            cutDeck := VdjReadSelectedDeck()
        if (!cutDeck)
            cutDeck := 1   ; fall back to deck 1
        Log("space: deck " cutDeck)
        ; VirtualDJ's Pickup takeover ignores the slider until it matches the
        ; fader: put the fader in the middle, then say "middle" on the slider.
        VdjSend(VDJ_XMID, 1), VdjSend(VDJ_XFADER, 64)
        cutP := 0.0, xfPos := 64.0
    }
    SetTimer(XfadeStep, 10)
}

; Which deck is selected: the lit A / B label. Runs on the hotkey thread, so
; one ~6 ms pixel read here won't stall jog sends.
VdjReadSelectedDeck() {
    a := VdjDeckPixel(1), b := VdjDeckPixel(2)
    return (a = "?" || b = "?" || a = b) ? 0 : (a = "lit" ? 1 : 2)
}

; A deck's A / B box, read at two heights: on the PC (1920 x 1040) the
; Laptop's point (330/1528) lands just above the box, so every stem went to
; deck 1 (2026-12-07); 0.26 of the height is inside it on both screens.
VdjDeckPixel(i) {
    global VDJ_DECK_PTS
    p := VdjPixel(VDJ_DECK_PTS[i])
    if (p = "lit")
        return p
    q := VdjPixel([VDJ_DECK_PTS[i][1], 0.26])
    return q = "lit" ? q : (p = "dark" || q = "dark") ? "dark" : "?"
}

CutModeNext() {
    global cutMode, CUT_MODES, INI
    cutMode := Mod(cutMode, CUT_MODES.Length) + 1
    SaveIni("cutMode", cutMode)
    Say("Scratch fader (hold Space): " CUT_MODES[cutMode])
    SetTimer(() => ToolTip(), -1500)
}

; --- settings window and mapping sync (user 2026-12-07: "a really ui/ux
; friendly config controller ... change the mappings DIRECTLY on the app ...
; then automatically updating it") ---
; Ctrl+Alt+S or the tray icon opens it. Every control applies at once and saves
; to knob.ini, the same as its key (shown beside it); the window follows changes
; made with the keys.
; Mappings: edit them in VirtualDJ (Settings > Controllers). The sync remembers
; each file as it was at the last sync and copies only the side that changed:
; the app's edit into the kit, or a newer kit copy (from another PC) into the
; app while the app is closed (open, it would overwrite it). Both changed: it
; asks (Sync now = the app's copy wins). The file replaced is kept as .bak.
; rekordbox's live mapping is the Program Files one (its own MIDI screen can't
; save DDJ-SX edits: that path is blocked on purpose, see AGENTS), so it only
; copies into the kit.
global SYNC_FILES := [   ; [name, app's file, kit file, app exe, kit may update the app]
    ["VirtualDJ keyboard", EnvGet("LOCALAPPDATA") "\VirtualDJ\Mappers\KEYBOARD - Hozk.xml",
        A_ScriptDir "\..\virtualdj\Mappers\KEYBOARD - Hozk.xml", "virtualdj.exe", true],
    ["VirtualDJ knob / deck", EnvGet("LOCALAPPDATA") "\VirtualDJ\Mappers\SIMPLE_MIDI_0_0 - Hozk Deck.xml",
        A_ScriptDir "\..\virtualdj\Mappers\SIMPLE_MIDI_0_0 - Hozk Deck.xml", "virtualdj.exe", true],
    ["rekordbox MIDI", RekordboxMapping(), A_ScriptDir "\..\rekordbox\PIONEER DDJ-SX.midi.csv", "rekordbox.exe", false]]
global syncNote := ["", "", ""]
; A newer kit mapping waiting for its app to close. Checked every 500 ms, so a
; quick close + reopen still gets it: at 10 s the user's 12:48 restart was missed
; and VirtualDJ started with the old map (user: "the stem still ... doesn't play").
global syncWaitExe := ""
SetTimer(SyncWatch, 500)
SyncWatch() {
    global syncWaitExe
    if (syncWaitExe != "" && !ProcessExist(syncWaitExe))
        syncWaitExe := "", MapSync(), DiscOverlay()
}
global setGui := 0, setCtl := Map()
SetTimer(MapSync, 10000)
SetTimer(() => MapSync(), -3000)
A_TrayMenu.Insert("1&", "DJ Kit settings", (*) => SettingsShow())
A_TrayMenu.Insert("2&")
A_TrayMenu.Default := "DJ Kit settings"

^!s:: SettingsShow()

RekordboxMapping() {
    Loop Files EnvGet("ProgramFiles") "\Pioneer\rekordbox*", "D"
        if FileExist(p := A_LoopFilePath "\MidiMappings\PIONEER DDJ-SX.midi.csv")
            return p
    return ""
}

FileCrc(path) {
    b := FileRead(path, "RAW")
    return DllCall("ntdll\RtlComputeCrc32", "UInt", 0, "Ptr", b, "UInt", b.Size, "UInt")
}

; Copy src over dst, keeping dst as dst.djkit-<stamp>.bak.
SyncCopy(src, dst) {
    if FileExist(dst)
        FileCopy(dst, dst ".djkit-" FormatTime(, "yyyyMMdd-HHmmss") "-" A_MSec ".bak")   ; ms: two syncs in one second kept only one backup
    FileCopy(src, dst, true)
}

; force: the user pressed Sync now (both changed -> the app's copy wins).
MapSync(force := false) {
    global SYNC_FILES, syncNote, INI
    for i, f in SYNC_FILES {
        try syncNote[i] := MapSyncOne(i, f, force)
        catch as e
            syncNote[i] := "could not sync: " e.Message
    }
    SettingsRefresh()
}

MapSyncOne(i, f, force) {
    global INI
    name := f[1], live := f[2], kit := f[3], exe := f[4], pushOk := f[5]
    if (live = "" || !FileExist(live))
        return "not installed on this PC"
    if !FileExist(kit)
        return "kit copy missing (kit not reachable?)"
    global iniPending
    hL := FileCrc(live), hK := FileCrc(kit)
    ; Per PC: each PC's VirtualDJ has its own file, but knob.ini travels on the USB. A shared
    ; record made the Laptop's old mapping look like a fresh edit (2026-12-07). Old shared key = first look.
    key := A_ComputerName "-file" i
    base := iniPending.Has("sync`n" key) ? iniPending["sync`n" key] : IniRead(INI, "sync", key, IniRead(INI, "sync", "file" i, ""))
    if (hL = hK) {
        if (base != hL)
            SaveIni(key, hL, "sync")
        return "in sync"
    }
    if (hK = base || force) {   ; changed in the app (or the user chose the app's copy)
        SyncCopy(live, kit), SaveIni(key, hL, "sync")
        Log("sync: " name " -> kit")
        return "your change was copied to the kit  (" FormatTime(, "HH:mm") ")"
    }
    if (hL = base && pushOk) {   ; changed in the kit (another PC)
        if ProcessExist(exe) {
            global syncWaitExe
            syncWaitExe := exe
            return "newer in the kit: close " StrReplace(exe, ".exe") " to update it"
        }
        SyncCopy(kit, live), SaveIni(key, hK, "sync")
        Log("sync: kit -> " name)
        return "updated from the kit  (" FormatTime(, "HH:mm") ")"
    }
    return hL = base ? "newer in the kit (update it in Program Files by hand)"
        : "app and kit both changed: press Sync now to keep the app's"
}

SettingsShow() {
    global setGui, ctrlLatched
    if GetKeyState("Ctrl", "P")
        ctrlLatched := true
    if !setGui
        SettingsBuild()
    SettingsRefresh()
    setGui.Show("AutoSize")
    SetTimer(SettingsRefresh, 300)
}

SettingsHide(*) {
    global setGui
    SetTimer(SettingsRefresh, 0)
    setGui.Hide()
}

SettingsBuild() {
    global setGui, setCtl, CUT_MODES, SYNC_FILES
    g := setGui := Gui("+AlwaysOnTop -MinimizeBox", "DJ Kit settings")
    g.BackColor := "15171B", g.MarginX := 22, g.MarginY := 18
    g.OnEvent("Close", SettingsHide), g.OnEvent("Escape", SettingsHide)
    Font(opt := "") => g.SetFont("s10 norm cE6E6E6 " opt, "Segoe UI")
    Head(t, first := false) {
        g.SetFont("s9 bold c1E9FD0", "Segoe UI")
        g.Add("Text", "xm " (first ? "" : "y+22"), t)
        Font()
    }
    Label(t) => g.Add("Text", "xm y+12 w200", t)
    Hint(t) {
        g.SetFont("s9 norm c7D8590", "Segoe UI")
        g.Add("Text", "x+14 yp+4", t)
        Font()
    }
    Stepper(name, fn, keys) {   ; (not "hint": AutoHotkey names ignore case, it hid Hint())
        g.Add("Button", "x+0 yp-4 w32 h28", "-").OnEvent("Click", (*) => fn(-1))
        setCtl[name] := g.Add("Text", "x+6 yp+4 w60 Center", "")
        g.Add("Button", "x+6 yp-4 w32 h28", "+").OnEvent("Click", (*) => fn(1))
        Hint(keys)
    }
    Font()
    Head("KNOB", true)
    Label("Disc speed  (VirtualDJ)"), Stepper("disc", SetDisc, "Delete / End")
    Label("Scratch speed  (rekordbox)"), Stepper("gain", ScratchSpeed, "Ctrl+Alt+Up / Down")
    Label("Knob clicks per turn")
    setCtl["steps"] := g.Add("Text", "x+38 w60 Center", "")
    g.Add("Button", "x+6 yp-4 h28", "  Set up knob  ").OnEvent("Click", (*) => CalibStart())
    Hint("Ctrl+Alt+C: turn once, press")

    Head("SPACE  -  SCRATCH FADER  (VirtualDJ)")
    Label("Cut while Space is held")
    for i, m in CUT_MODES
        (setCtl["cut" i] := g.Add("Radio", (i = 1 ? "x+0 Group" : "x+14") " -Theme", m)).OnEvent("Click", CutPick.Bind(i))
    Hint("Shift+Space")

    Head("KEYS")
    Label("1 2 3 keys")
    (setCtl["eq1"] := g.Add("Radio", "x+0 Group -Theme", "EQ kills")).OnEvent("Click", (*) => EqPick(1))
    (setCtl["eq0"] := g.Add("Radio", "x+14 -Theme", "Stems")).OnEvent("Click", (*) => EqPick(0))
    Hint("Backspace")
    Label("EQ kills: hold or toggle")
    Loop 3 {
        g.Add("Text", (A_Index = 1 ? "x+0" : "x+16") " w16", A_Index)
        (setCtl["eqh" A_Index] := g.Add("DropDownList", "x+2 yp-3 w80", ["Hold", "Toggle"])).OnEvent("Change", EqHoldPick.Bind(A_Index))
    }
    Hint("Shift+1 / 2 / 3")
    Label("Effects: hold or toggle")
    Loop 6 {
        g.Add("Text", (A_Index = 1 ? "x+0" : A_Index = 4 ? "xm+200 y+10" : "x+16") " w16", SubStr("QWERTY", A_Index, 1))
        (setCtl["fx" A_Index] := g.Add("DropDownList", "x+2 yp-3 w80", ["Hold", "Toggle"])).OnEvent("Change", FxPick.Bind(A_Index))
    }
    Hint("Shift+key")

    Head("MAPPINGS  -  edit them in VirtualDJ: Settings > Controllers")
    for i, f in SYNC_FILES {
        Label(f[1])
        g.SetFont("s10 norm c9AD29A", "Segoe UI")
        setCtl["sync" i] := g.Add("Text", "x+0 w420", "")
        Font()
    }
    g.Add("Button", "xm y+18 h30", "  Sync now  ").OnEvent("Click", (*) => MapSync(true))
    g.Add("Button", "x+10 h30", "  Key map  ").OnEvent("Click", (*) => KeymapShow())
    g.Add("Button", "x+10 h30", "  Close  ").OnEvent("Click", SettingsHide)
    g.SetFont("s9 norm c7D8590", "Segoe UI")
    g.Add("Text", "x+14 yp+6", "Changes save by themselves. Mappings sync every 10 s.")
}

RemapLive(*) => keysOn && (WinActive("ahk_exe virtualdj.exe") || WinActive("ahk_exe rekordbox.exe"))
RemapSend(k, ud, *) {
    global remapSending
    SendLevel 1
    remapSending := true   ; an unbound key still works when a new key sends it
    SendEvent("{Blind}{" Format("sc{:03X}", GetKeySC(k)) " " ud "}")
    remapSending := false
}
; In every key #HotIf: the script's own hotkey stands down for an unbound key
; (Alt / Ctrl combos keep working), and UnbindKey's blocker below catches it.
KeyGate() => keyOff.Count && !remapSending && !InStr(A_ThisHotkey, "!") && !InStr(A_ThisHotkey, "^")
    && keyOff.Has(GetKeySC(RegExReplace(A_ThisHotkey, "i)^[~*$+#<>]+| up$")))
UnbindKey(k, on) {   ; the key (and Shift+key) does nothing in VirtualDJ / rekordbox
    global keyOff
    HotIf(RemapLive)
    for h in [k, "+" k, k " up", "+" k " up"]
        on ? Hotkey(h, (*) => 0, "On I1") : Hotkey(h, "Off")
    HotIf()
    if on
        keyOff[GetKeySC(k)] := k
    else
        keyOff.Delete(GetKeySC(k))
}
RemapHotkey(newK, oldK, on) {
    global keyRemap
    HotIf(RemapLive)
    if on {   ; I1: the key it sends (level 1) can't fire this hotkey again
        Hotkey("*" newK, RemapSend.Bind(oldK, "down"), "On I1")
        Hotkey("*" newK " up", RemapSend.Bind(oldK, "up"), "On I1")
        keyRemap[newK] := oldK
    } else {
        Hotkey("*" newK, "Off"), Hotkey("*" newK " up", "Off")
        keyRemap.Delete(newK)
    }
    HotIf()
}
KeyLabel(k) => StrUpper(SubStr(k, 1, 1)) SubStr(k, 2)
; newK takes over oldK's job; Backspace unbinds oldK. Returns what to tell the user; "" = cancelled.
RemapPick(oldK, newK) {
    global keyRemap, keyOff, REMAP_USED
    if (newK = "escape")
        return ""
    unbind := newK = "backspace"
    if (!unbind && newK != oldK) {
        if !GetKeySC(newK) || InStr(REMAP_USED, " " newK " ") || keyRemap.Has(newK) && keyRemap[newK] != oldK
            return KeyLabel(newK) " already has a job: pick another key"
    }
    for n, o in keyRemap.Clone()
        if (o = oldK)
            RemapHotkey(n, o, false)   ; one new key per button
    off := keyOff.Has(GetKeySC(oldK))
    if (unbind || newK = oldK) && unbind != off
        UnbindKey(oldK, unbind), off := unbind
    if (!unbind && newK != oldK)
        RemapHotkey(newK, oldK, true)
    s := "", u := ""
    for n, o in keyRemap
        s .= (s = "" ? "" : ",") n "=" o
    for , o in keyOff
        u .= (u = "" ? "" : ",") o
    SaveIni("remap", s), SaveIni("unbind", u)
    return unbind ? KeyLabel(oldK) " is unbound: it does nothing now"
        : newK = oldK ? KeyLabel(oldK) " is back to normal"
        : KeyLabel(newK) " now does " KeyLabel(oldK) "  (VirtualDJ and rekordbox)" (off ? ",  " KeyLabel(oldK) " stays unbound" : "")
}

KeymapShow() {   ; every key of both apps: app\keymap.png / keymap_rb.png (the keys on the buttons) + app\keymap.txt
    static k := 0, pic := 0, status := 0, hits := Map("vdj", [], "rb", []), labels := Map(), imgW := 1920, cur := "", pw := 0, tabs := Map()
    if !k {
        k := Gui("+AlwaysOnTop +Owner" setGui.Hwnd, "DJ Kit key map")
        k.BackColor := "15171B", k.MarginX := 16, k.MarginY := 14
        k.OnEvent("Escape", (g) => g.Hide())
        pw := Min(1440, Round(A_ScreenWidth * 0.94 * 96 / A_ScreenDPI))   ; fits a 125% laptop screen too
        k.SetFont("s10 cE6E6E6", "Tahoma")
        for at in [["vdj", "VirtualDJ"], ["rb", "rekordbox"]]   ; (a Map would list rb first)
            (tabs[at[1]] := k.Add("Button", (A_Index = 1 ? "xm" : "x+6") " w120 h28", at[2])).OnEvent("Click", ShowApp.Bind(at[1]))
        for a, f in Map("vdj", "keymap", "rb", "keymap_rb")   ; both pictures 1920 x 710
            if FileExist(A_ScriptDir "\" f "_keys.txt")
                Loop Read A_ScriptDir "\" f "_keys.txt" {
                    f5 := StrSplit(A_LoopReadLine, " ")
                    if (f5.Length = 3 && f5[1] = "size")
                        imgW := f5[2]
                    else if (f5.Length = 5)
                        hits[a].Push(f5)
                }
        if FileExist(A_ScriptDir "\keymap.png") {
            pic := k.Add("Picture", "xm y+8 w" pw " h-1 +0x4000000", A_ScriptDir "\keymap.png")   ; clip siblings: the changed-key labels stay on top
            pic.OnEvent("Click", Clicked)
        }
        k.SetFont("s10 cE6E6E6", "Tahoma")
        status := k.Add("Text", "xm y+8 w" pw - 130, "Click a yellow key to change it, then press the new key (Backspace = unbind).")
        k.Add("Button", "x+10 yp-5 w120 h28", "Reset keys").OnEvent("Click", Reset)
        k.SetFont("s10 cE6E6E6", "Consolas")
        t := FileExist(A_ScriptDir "\keymap.txt") ? FileRead(A_ScriptDir "\keymap.txt", "UTF-8") : "keymap.txt is missing from the app folder."
        k.Add("Edit", "xm y+10 ReadOnly -WantReturn VScroll Background15171B w" pw " h" Round(A_ScreenHeight * 0.26 * 96 / A_ScreenDPI), t)
    }
    ; the app in use: the one running, else the one the knob last drove
    ShowApp(ProcessExist("virtualdj.exe") && !ProcessExist("rekordbox.exe") ? "vdj"
        : ProcessExist("rekordbox.exe") && !ProcessExist("virtualdj.exe") ? "rb" : app = "vdj" ? "vdj" : "rb")
    k.Show()

    ShowApp(a, *) {
        if (a = cur)
            return
        cur := a
        f := A_ScriptDir (a = "vdj" ? "\keymap.png" : "\keymap_rb.png")
        if pic && FileExist(f)
            pic.Value := "*w" pw " *h-1 " f
        for b, t in tabs
            t.Opt(b = a ? "+Default" : "-Default")
        ShowLabels()
    }

    Clicked(*) {
        CoordMode("Mouse", "Client")
        MouseGetPos(&mx, &my)
        pic.GetPos(&px, &py, &w)   ; GUI units; the mouse is in pixels
        r := imgW / w, ix := (mx * 96 / A_ScreenDPI - px) * r, iy := (my * 96 / A_ScreenDPI - py) * r
        for f in hits[cur]
            if (ix >= f[2] - 4 && ix <= f[4] + 4 && iy >= f[3] - 4 && iy <= f[5] + 4)
                return Capture(f[1])
        status.Text := "Click a yellow key with one letter or number on it."
    }
    Capture(oldK) {
        status.Text := "Press the new key for " KeyLabel(oldK) "   (Esc = cancel,  Backspace = unbind,  " KeyLabel(oldK) " = back to normal)"
        ih := InputHook("L0 T10")
        ih.KeyOpt("{All}", "ES")
        ih.KeyOpt("{LCtrl}{RCtrl}{LAlt}{RAlt}{LShift}{RShift}{LWin}{RWin}", "-E")
        ih.Start(), ih.Wait()
        status.Text := ih.EndReason != "EndKey" ? "No key pressed: nothing changed."
            : (RemapPick(oldK, StrLower(ih.EndKey)) || "Cancelled: nothing changed.")
        ShowLabels()
    }
    Reset(*) {
        global keyRemap, keyOff
        for n, o in keyRemap.Clone()
            RemapHotkey(n, o, false)
        for , o in keyOff.Clone()
            UnbindKey(o, false)
        SaveIni("remap", ""), SaveIni("unbind", ""), ShowLabels()
        status.Text := "All keys are back to normal."
    }
    ShowLabels() {   ; a green label with the new key over each changed button
        global keyRemap, keyOff
        if !pic
            return
        pic.GetPos(&px, &py, &w)
        r := w / imgW
        for key, l in labels   ; the other picture's labels go
            if (SubStr(key, 1, StrLen(cur) + 1) != cur " ")
                l.Visible := false
        for i, f in hits[cur] {
            i := cur " " i
            nk := ""
            for n, o in keyRemap
                if (o = f[1])
                    nk := n
            off := keyOff.Has(GetKeySC(f[1]))
            if (nk = "" && !off) {
                if labels.Has(i)
                    labels[i].Visible := false
                continue
            }
            if !labels.Has(i) {
                k.SetFont("s8 bold c000000", "Tahoma")
                labels[i] := k.Add("Text", Format("x{} y{} w{} h{} Center +0x200 BackgroundA8E07A"
                    , px + (f[2] - 8) * r, py + f[3] * r, (f[4] - f[2] + 16) * r, (f[5] - f[3]) * r), "")
                DllCall("SetWindowPos", "Ptr", labels[i].Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 3)   ; on top of the picture
            }
            labels[i].Opt("Background" (nk = "" ? "E07A7A" : "A8E07A"))   ; red = unbound, green = new key
            labels[i].Text := nk = "" ? "off" : KeyLabel(nk), labels[i].Visible := true
        }
    }
}

SettingsRefresh() {
    global setGui, setCtl, discTurns, scratchGain, KNOB_STEPS, calib, cutMode, eqKeys, fxHoldModes, eqHoldModes, syncNote
    if !setGui
        return
    Put(name, v) {
        if (setCtl[name].Text != v)
            setCtl[name].Text := v
    }
    Val(name, v) {
        if (setCtl[name].Value != v)
            setCtl[name].Value := v
    }
    Put("disc", Format("{:.2f}", discTurns)), Put("gain", scratchGain)
    Put("steps", calib >= 0 ? calib "..." : KNOB_STEPS)
    Loop 3
        Val("cut" A_Index, A_Index = cutMode)
    Val("eq1", eqKeys ? 1 : 0), Val("eq0", eqKeys ? 0 : 1)
    Loop 6
        Val("fx" A_Index, SubStr(fxHoldModes, A_Index, 1) = "1" ? 1 : 2)
    Loop 3
        Val("eqh" A_Index, SubStr(eqHoldModes, A_Index, 1) = "1" ? 1 : 2)
    for i, n in syncNote
        if (setCtl["sync" i].Text != n) {   ; green: fine, amber: needs you, grey: nothing to sync
            setCtl["sync" i].SetFont(n ~= "^(in sync|your change|updated)" ? "c9AD29A" : n ~= "^not installed" ? "c7D8590" : "cE8B04B")
            setCtl["sync" i].Text := n
        }
}

SetDisc(dir) {
    global discTurns, DISC_STEP, INI
    discTurns := Round(Max(0.25, Min(8, discTurns * DISC_STEP ** dir)), 3)
    SaveIni("discTurns", discTurns)
    DiscOverlay()
}
CutPick(i, *) {
    global cutMode, INI
    cutMode := i, SaveIni("cutMode", i)
    DiscOverlay()
}
EqPick(v) {
    global eqKeys
    if (eqKeys != v)
        EqKeysFlip()
}
EqHoldPick(k, ctl, *) {
    global eqHoldModes
    if ((ctl.Value = 1) != (SubStr(eqHoldModes, k, 1) = "1"))
        EqHoldFlip(k)
}
FxPick(i, ctl, *) {
    global fxHoldModes
    if ((ctl.Value = 1) != (SubStr(fxHoldModes, i, 1) = "1"))
        FxModeFlip(i)
}
; --- end settings ---

; rekordbox jog direction: -1 flips it, 1 is the original.
global JOG_DIR := -1

Turn(dir) {
    global SUBSTEPS, scratchMode, scratchGain, JOG_DIR, ZOOM_JOG, zoomLevel, glidePlayV, KNOB_STEPS
    dir *= JOG_DIR
    glidePlayV := 0.0

    if scratchMode
        TouchOn()

    scale := scratchMode ? Max(1 / SUBSTEPS, scratchGain * ZOOM_JOG ** zoomLevel * 46 / KNOB_STEPS) : 1   ; same platter per knob turn on any knob
    Push(dir, scale, "rb")
}

; Hand on the platter while the knob moves, lifted once it stops.
TouchOn() {
    global touching, touchApp, app, deck, NOTE_TOUCH, TOUCH_HOLD_MS, VDJ_TCH
    if !touching {
        touching := true, touchApp := app
        if (app = "vdj")
            VdjSend(VDJ_TCH, 0x7F)
        else
            SendMidi(0x90 + deck, NOTE_TOUCH, 0x7F)
    }
    SetTimer(TouchOff, -TOUCH_HOLD_MS)
}

TouchOff() {
    global TOUCH_HOLD_MS
    if GlideMoving() {    ; still gliding: keep the hand down
        SetTimer(TouchOff, -TOUCH_HOLD_MS)
        return
    }
    ReleaseTouch()
}

ReleaseTouch() {
    global touching, touchApp, deck, NOTE_TOUCH, VDJ_TCH
    SetTimer(TouchOff, 0)
    if touching {
        touching := false
        if (touchApp = "vdj")
            VdjSend(VDJ_TCH, 0x01)
        else
            SendMidi(0x90 + deck, NOTE_TOUCH, 0x00)
    }
}

BrowseHeld() {
    global ctrlLatched
    if ctrlLatched {
        if GetKeyState("Ctrl", "P")
            return false
        ctrlLatched := false
    }
    return CtrlHeld()
}

; Ctrl turns the knob into library browse: the hand comes off the record at
; once. A thrown disc coasts up to SPINDOWN_MS, and it kept moving the
; waveform while Ctrl was held until the first browse step (2026-11-27).
~*LCtrl::
~*RCtrl:: {
    global touching
    if (GlideMoving() || touching) {
        GlideStop()
        ReleaseTouch()
        TraceLine("ctrl: disc stopped")
    }
}

; Ctrl+knob with the real keyboard still pushed the playing deck to ~1.3x
; while the browser scrolled (video 2026-11-27 20:39): some knob steps arrived
; with Ctrl momentarily up (the 2.4 GHz receiver drops it between reports), so
; they went to the jog. Ctrl counts as held for CTRL_GRACE_MS after a release.
global CTRL_GRACE_MS := 250
global ctrlUpT := -100000
~*LCtrl up::
~*RCtrl up:: {
    global ctrlUpT
    ctrlUpT := A_TickCount
    TraceLine("ctrl up")
}

CtrlHeld() {
    global ctrlUpT, CTRL_GRACE_MS
    return GetKeyState("Ctrl") || A_TickCount - ctrlUpT < CTRL_GRACE_MS
}

; turn trace: which key fired, Ctrl logical / physical, ms since Ctrl went up
TurnTrace(label) {
    global TRACE, ctrlUpT
    if TRACE
        Log(label " [" A_ThisHotkey " ctrl=" GetKeyState("Ctrl") "/" GetKeyState("Ctrl", "P")
            " up=" (A_TickCount - ctrlUpT) "ms]")
}

; Knob setup, any keyboard: Ctrl+Alt+C, turn the knob one full turn, press it.
; The clicks counted become knobSteps (knob.ini); the label counts along.
global calib := -1   ; clicks counted so far, -1 = not setting up
^!c:: CalibStart()
CalibStart() {
    global calib, ctrlLatched
    if GetKeyState("Ctrl", "P")
        ctrlLatched := true
    calib := 0, DiscOverlay()
}
CalibEnd() {
    global calib, KNOB_STEPS, THROW_RATE, INI
    ok := calib >= 8   ; fewer is a slip, not a turn
    if ok
        THROW_RATE *= calib / KNOB_STEPS, KNOB_STEPS := calib, SaveIni("knobSteps", calib)
    Log("knob setup: " calib " clicks a turn" (ok ? ", saved" : " - too few, not saved"))
    calib := -1, DiscOverlay()
}

*F13::
*Volume_Down:: {
    global calib
    TurnTrace("F13 turn +")
    if (calib >= 0)
        return (calib += 1, DiscOverlay())
    if (CurrentApp() = "vdj")
        return fxHeld ? VdjFxAmount(1) : knobKey ? KnobLevel(1) : CtrlHeld() ? VdjBrowse(1) : VdjTurn(1)
    if rbFx
        return RbFxAmount(1)
    if rbEqBand
        return RbEqAmount(1)
    if BrowseHeld()
        Browse(1)
    else
        Turn(1)
}

*F14::
*Volume_Up:: {
    global calib
    TurnTrace("F14 turn -")
    if (calib >= 0)
        return (calib += 1, DiscOverlay())
    if (CurrentApp() = "vdj")
        return fxHeld ? VdjFxAmount(-1) : knobKey ? KnobLevel(-1) : CtrlHeld() ? VdjBrowse(-1) : VdjTurn(-1)
    if rbFx
        return RbFxAmount(-1)
    if rbEqBand
        return RbEqAmount(-1)
    if BrowseHeld()
        Browse(-1)
    else
        Turn(-1)
}

; Press = back to SCRATCH mode. It used to toggle SCRATCH / NUDGE, but
; the knob gets pressed by accident while turning, and each accident
; silently flipped the jog to NUDGE. Ctrl+Alt+N now switches modes.
; The release is its own hotkey: a KeyWait here held up the jog send loop for
; as long as the knob was down. The AULA sends down+up in one ms, but most
; other keyboards send a real hold (2026-12-07, "ALL keyboards").
global knobDown := ""   ; knob press held: "touch" = VirtualDJ platter held, "other", "" = up
*F15::
*Volume_Mute:: {
    global scratchMode, ST_NOTE7, NOTE_BROWSE_PRESS, VDJ_TCH, VDJ_WINDOW, knobDown
    if (knobDown != "")
        return   ; a held press repeating
    knobDown := "other"
    TraceLine("F15 press")
    if (calib >= 0)
        return CalibEnd()

    ; VirtualDJ: as the old knob_to_midi.ahk, press = touch
    if (CurrentApp() = "vdj") {
        if CtrlHeld()
            VdjSend(VDJ_WINDOW, 65)
        else
            VdjSend(VDJ_TCH, 0x7F), knobDown := "touch"
        return
    }

    if BrowseHeld() {
        SendMidi(ST_NOTE7, NOTE_BROWSE_PRESS, 0x7F)
        SendMidi(ST_NOTE7, NOTE_BROWSE_PRESS, 0x00)
        return
    }

    if !scratchMode {
        scratchMode := true
        Say("Knob", "SCRATCH mode")
    }
}
*F15 up::
*Volume_Mute up:: {
    global knobDown, VDJ_TCH
    if (knobDown = "touch")
        VdjSend(VDJ_TCH, 0x01)
    knobDown := ""
}

^!n:: {
    global scratchMode, ctrlLatched
    ctrlLatched := true
    scratchMode := !scratchMode
    if !scratchMode
        ReleaseTouch()
    Say("Knob", scratchMode ? "SCRATCH mode (needs Vinyl ON)" : "NUDGE mode (pitch bend)")
}

; Browse is one rotary on channel 7, the same for every deck.
Browse(dir) {
    global CC_BROWSE, ST_CC7, BROWSE_DIVIDE, browseCount

    GlideStop()

    if ((browseCount > 0 && dir < 0) || (browseCount < 0 && dir > 0))
        browseCount := 0

    browseCount += dir
    if (Abs(browseCount) < BROWSE_DIVIDE)
        return

    browseCount := 0
    SendMidi(ST_CC7, CC_BROWSE, (dir > 0) ? 65 : 63)
}

; --- deck select ----------------------------------------------------

SelectDeck(n) {
    global deck, ctrlLatched
    if GetKeyState("Ctrl", "P")   ; only a Ctrl+Alt shortcut leaves Ctrl down
        ctrlLatched := true
    GlideStop()
    ReleaseTouch()
    deck := n
    Say("Knob", "Deck " (n + 1))
}

^!1:: SelectDeck(0)
^!2:: SelectDeck(1)

; --- vinyl mode, required before the jog will scratch ---------------

^!v:: {
    global deck, NOTE_VINYL, vinylOn, ctrlLatched
    ctrlLatched := true
    d := deck
    SendMidi(0x90 + d, NOTE_VINYL, 0x7F)
    SendMidi(0x90 + d, NOTE_VINYL, 0x00)
    ; rekordbox answers with the Vinyl LED and MidiIn shows the state;
    ; say so here only if no answer came.
    was := vinylOn[d + 1]
    SetTimer(() => (vinylOn[d + 1] == was && was == "unknown")
        ? Say("Knob", "Vinyl toggled on deck " (d + 1) " (rekordbox did not report the state)")
        : 0, -400)
}

; --- scratch speed -------------------------------------------------

ScratchSpeed(delta) {
    global scratchGain, ctrlLatched, INI
    ctrlLatched := true
    scratchGain := Max(1, Min(30, scratchGain + delta))
    SaveIni("scratchGain", scratchGain)
    Say("Knob", "Scratch speed " scratchGain)
}

^!Up:: ScratchSpeed(1)
^!Down:: ScratchSpeed(-1)

; --- keyboard layer on/off, so you can type a search ---------------

^!k:: {
    global keysOn, ctrlLatched
    ctrlLatched := true
    keysOn := !keysOn
    Say("Keyboard", keysOn ? "VirtualDJ keys ON" : "VirtualDJ keys OFF (typing)")
}

; --- quit -----------------------------------------------------------

^!q:: ExitApp   ; Windows closes the ports and the timer period with the process

; Quit or restart (#SingleInstance Force) mid-gesture left VirtualDJ holding the
; platter (deck stopped), the fader cut and a Hold FX on. Let go of all of it.
OnExit(ExitTidy)
ExitTidy(*) {
    global cutHeld, fxHeld, VDJ_XFADER, iniPending, INI, stemOff, stemBraking, VDJ_STEM_MUTE, VDJ_STEM_BRAKE
    for d, offs in stemOff   ; stems this script cut: back on, so a restart starts in step with VirtualDJ
        for k, off in offs
            if stemBraking[d][k]
                VdjSend(VDJ_STEM_BRAKE[d] + k - 1, 127)
            else if off
                VdjSend(VDJ_STEM_MUTE[d] + k - 1, 1)
    for k, v in iniPending   ; unsaved settings: write them now (here a wait is fine)
        p := StrSplit(k, "`n"), IniWrite(v, INI, p[1], p[2])
    ReleaseTouch()
    if cutHeld
        VdjSend(VDJ_XFADER, 64)
    if fxHeld
        FxKey(fxHeld, false)
}

; ===================================================================
; VirtualDJ keyboard -> DDJ-SX messages
; ===================================================================

; The key that fired the running hotkey, without its modifiers,
; so a button can be held for as long as the key is.
HeldKey() => RegExReplace(A_ThisHotkey, "^[~*$!^+#<>]+")

DeckBtn(d, note) => HoldBtn(0x90 + d, note)

; A button: pressed while the key is down, released with it (holding CUE
; previews, as on the hardware). A timer watches for the release: a KeyWait
; froze the jog while the key was held, and kept an earlier key "pressed"
; until a later one came up. Key repeat is ignored.
global held := Map()

HoldBtn(status, note) {
    global held
    key := HeldKey()
    if held.Has(key)
        return
    held[key] := true
    SendMidi(status, note, 0x7F)
    SetTimer(Release, 20)

    Release() {
        global held
        if GetKeyState(key, "P")
            return
        SetTimer(Release, 0)
        held.Delete(key)
        SendMidi(status, note, 0x00)
    }
}

; Hot cue n: set it, or jump to it; held on a paused deck, plays from it
; until let go. The Hot Cue pad bank, whatever pad mode the deck shows;
; its Shift half (+8) deletes.
HotCue(d, n, del := false) => HoldBtn(0x97 + d, n - 1 + (del ? 8 : 0))

Pad(d, n, shift := false) {
    global PAD_MODES, padMode
    note := PAD_MODES[padMode[d + 1]].first + (n - 1) + (shift ? 8 : 0)
    HoldBtn(0x97 + d, note)
}

; VirtualDJ pad_page +1: step to the next mode, and press the mode
; button too so rekordbox's pad panel follows.
PadPage(d) {
    global PAD_MODES, padMode
    padMode[d + 1] := Mod(padMode[d + 1], PAD_MODES.Length) + 1
    m := PAD_MODES[padMode[d + 1]]
    SendMidi(0x90 + d, m.button, 0x7F)
    SendMidi(0x90 + d, m.button, 0x00)
    Say("Pads deck " (d + 1), m.name)
}

; Beat jump pads: 1/2 = back/forward by the smallest jump,
; 7/8 = back/forward by the largest. Sizes follow rekordbox's
; beat jump range, whatever pad mode the deck shows.
BeatJump(d, pad) => HoldBtn(0x97 + d, PAD_BEATJUMP + pad - 1)

; pitch_bend +/-2% 200ms: 200 ms of jog nudging, one at a time per deck.
Nudge(d, dir) {
    static busy := [false, false]
    if busy[d + 1]
        return
    busy[d + 1] := true, n := 0
    Step(), SetTimer(Step, 20)
    Step() {
        global CC_BEND
        SendMidi(0xB0 + d, CC_BEND, 64 + dir * 4)
        if (++n >= 10)
            SetTimer(Step, 0), busy[d + 1] := false
    }
}

; fn now and every ms while the key that fired stays held, then done().
WhileHeld(fn, ms, done := 0) {
    key := HeldKey()
    if !FirstPress(key)
        return
    fn(), SetTimer(Tick, ms)
    Tick() {
        if GetKeyState(key, "P")
            return fn()
        SetTimer(Tick, 0)
        if done
            done()
    }
}

; false for a held key's auto-repeat; the key is forgotten once it is up.
FirstPress(key) {
    global held
    if held.Has(key)
        return false
    held[key] := true
    SetTimer(Forget, 20)
    return true
    Forget() {
        if !GetKeyState(key, "P")
            SetTimer(Forget, 0), held.Delete(key)
    }
}

; pitch +/-0.2%
Pitch(d, dir) {
    global tempo, TEMPO_RANGE, TEMPO_DIR, CC_TEMPO
    stepSize := 8192 * 0.2 / TEMPO_RANGE
    tempo[d + 1] := SendHiRes(0xB0 + d, CC_TEMPO, tempo[d + 1] + dir * TEMPO_DIR * stepSize)
}

; Tempo back to 0% gradually: a glide over TEMPO_GLIDE_MS, from the
; tempo this script last set (it cannot read changes made elsewhere),
; finished with rekordbox's own Tempo Reset so it always lands on 0%.
global TEMPO_GLIDE_MS := 2000
global glide := [0, 0]

; rekordbox's Tempo Reset button. A tempo slider message is not enough:
; after a mouse or Beat Sync change rekordbox ignores the fake slider.
TempoReset(d) {
    global tempo, N_TEMPO_RESET
    SendMidi(0x90 + d, N_TEMPO_RESET, 0x7F)
    SendMidi(0x90 + d, N_TEMPO_RESET, 0x00)
    tempo[d + 1] := 8192
}

PitchReset(d) {
    global tempo, glide, TEMPO_GLIDE_MS
    from := tempo[d + 1]
    ; 0% as far as this script knows: the tempo was moved elsewhere
    ; (mouse, Beat Sync), so there is no start point to glide from. Snap.
    if (from = 8192) {
        if glide[d + 1]
            SetTimer(glide[d + 1], 0), glide[d + 1] := 0
        TempoReset(d)
        return
    }
    steps := TEMPO_GLIDE_MS // 40
    n := 0
    if glide[d + 1]
        SetTimer(glide[d + 1], 0)
    glide[d + 1] := GlideStep
    SetTimer(GlideStep, 40)

    GlideStep() {
        global tempo, glide, CC_TEMPO
        n += 1
        v := from + (8192 - from) * n / steps
        tempo[d + 1] := SendHiRes(0xB0 + d, CC_TEMPO, n >= steps ? 8192 : v)
        if (n >= steps) {
            SetTimer(GlideStep, 0)
            glide[d + 1] := 0
            TempoReset(d)
        }
    }
}

; crossfader +/-10%
Xfade(dir) {
    global xfader, ST_CC7, CC_XFADER
    xfader := SendHiRes(ST_CC7, CC_XFADER, xfader + dir * 1638)
}

; - / = : knob and plain keys to that deck, headphone CUE on that deck
; only, that deck as master, and toggle its FX unit (- : FX1 on CH1,
; = : FX2 on CH2).
SelectDeckAndFX(d) {
    SelectDeck(d)
    SetHeadCue(d, true)
    SetHeadCue(1 - d, false)
    SetMaster(d)
    Say("Deck " (d + 1), "Knob, cue, master and Q W E -> FX" (d + 1))
}

; Master may toggle off if pressed on the master deck, so press only when
; rekordbox's Master light says this deck is not master. Unknown: press,
; then press again 250 ms later only if the light reports it landed off
; (no light at all, e.g. an older mapping: one press, never two).
SetMaster(d) {
    global masterOn
    if (masterOn[d + 1] == true)
        return
    TapMaster(d)
    SetTimer(Check, -250)

    Check() {
        global masterOn
        if (masterOn[d + 1] == false)
            TapMaster(d)
    }
}

TapMaster(d) {
    global N_MASTER
    SendMidi(0x90 + d, N_MASTER, 0x7F)
    SendMidi(0x90 + d, N_MASTER, 0x00)
}

; One-shot sync, as in VirtualDJ: deck d takes the other deck's BPM and
; beat once, then Beat Sync goes off again so the deck stays free (F1,
; tempo keys, knob). rekordbox syncs to the master deck, so the other
; deck is master while it happens; if d was master it gets it back.
global SYNC_HOLD_MS := 300
global syncBusy := [false, false]

OneShotSync(d) {
    global masterOn, syncBusy
    if (syncBusy[d + 1] || !FirstPress(HeldKey()))
        return
    syncBusy[d + 1] := true
    back := masterOn[d + 1] == true
    ; other deck already master: go now; else let SetMaster's check land
    wait := masterOn[2 - d] == true ? 1 : 350
    SetMaster(1 - d)
    SetTimer(SyncOn, -wait)

    SyncOn() {
        global syncOn, SYNC_HOLD_MS
        if (syncOn[d + 1] != true)
            TapSync(d)
        SetTimer(SyncOff, -SYNC_HOLD_MS)
    }

    ; off unless the light says it already is; no light at all: press
    SyncOff() {
        global syncOn, syncBusy
        if (syncOn[d + 1] != false)
            TapSync(d)
        syncBusy[d + 1] := false
        if back
            SetTimer(() => SetMaster(d), -150)
    }
}

TapSync(d) {
    global N_SYNC
    SendMidi(0x90 + d, N_SYNC, 0x7F)
    SendMidi(0x90 + d, N_SYNC, 0x00)
}

; Loop In / Loop Out, or Reloop/Exit while that deck's loop is playing
; (rekordbox's Loop Out light), so a second press exits the loop.
LoopKey(d, note) {
    global loopOn, N_RELOOP_EXIT
    DeckBtn(d, loopOn[d + 1] == true ? N_RELOOP_EXIT : note)
}

; Headphone CUE is a toggle. Press only when the reported state differs;
; if the state is not known yet, press, then check the LED 250 ms later
; and press again if it landed wrong.
SetHeadCue(d, want) {
    global headCue
    if (headCue[d + 1] == want)
        return
    TapHeadCue(d)
    SetTimer(Check, -250)

    Check() {
        global headCue
        if (headCue[d + 1] !== want)
            TapHeadCue(d)
    }
}

TapHeadCue(d) {
    global N_HEADCUE
    SendMidi(0x90 + d, N_HEADCUE, 0x7F)
    SendMidi(0x90 + d, N_HEADCUE, 0x00)
}

; deck N level 0% ? 100% : 0%
LevelToggle(d) {
    global level, CC_LEVEL
    level[d + 1] := SendHiRes(0xB0 + d, CC_LEVEL, level[d + 1] = 0 ? 16383 : 0)
}

; selected deck's volume fader +/-1%, repeating every 20 ms while held
Fade(dir) {
    WhileHeld(Step, 20)
    Step() {
        global deck, level, CC_LEVEL
        level[deck + 1] := SendHiRes(0xB0 + deck, CC_LEVEL, level[deck + 1] + dir * 164)
    }
}

; EQ kill: band 1 low, 2 mid, 3 high. All the way down, or back to the
; middle (unity) if it is already down.
EqKill(d, band) {
    global eq, CC_EQ
    eq[d + 1][band] := SendHiRes(0xB0 + d, CC_EQ[band], eq[d + 1][band] = 0 ? 8192 : 0)
}

; Key k (1-3) = band: Toggle as EqKill, or Hold (kill while held, middle on release), as in VirtualDJ.
; While the key is held the knob sets that band (rbEqBand), as in VirtualDJ.
global rbEqBand := 0, rbEqStart := 8192, rbEqTurned := false
RbEqKey(k, band) {
    global deck, eqHoldModes, rbEqBand
    key := HeldKey(), d := deck, hold := SubStr(eqHoldModes, k, 1) = "1"
    if !FirstPress(key)
        return
    global eq, rbEqStart, rbEqTurned
    prev := eq[d + 1][band]
    hold ? SetEq(0) : EqKill(d, band)
    cur := eq[d + 1][band]
    ; the knob starts from the level before the kill, not from 0 (as in VirtualDJ)
    rbEqBand := band, rbEqTurned := false, rbEqStart := cur != 0 ? cur : prev != 0 ? prev : 8192
    SetTimer(Up, 20)
    SetEq(v) {
        global eq, CC_EQ
        eq[d + 1][band] := SendHiRes(0xB0 + d, CC_EQ[band], v)
    }
    Up() {
        global rbEqBand, rbEqTurned
        if GetKeyState(key, "P")
            return
        SetTimer(Up, 0)
        if (rbEqBand = band)
            rbEqBand := 0
        if (hold && !rbEqTurned)   ; knob turned while held: keep its level
            SetEq(8192)
    }
}
; dir as Turn's input: -1 (Volume_Up, clockwise) = more, 2% a send.
RbEqAmount(dir) {
    global deck, eq, CC_EQ, rbEqBand, rbEqStart, rbEqTurned
    b := rbEqBand
    from := rbEqTurned ? eq[deck + 1][b] : rbEqStart
    rbEqTurned := true
    eq[deck + 1][b] := SendHiRes(0xB0 + deck, CC_EQ[b], from - dir * KnobSpeed() * 328)
}

; filter +/-1%, repeating every 20 ms while the key is held
Filter(dir) {
    WhileHeld(Step, 20)
    Step() {
        global deck, cfx, ST_CC7, CC_CFX
        cfx[deck + 1] := SendHiRes(ST_CC7, CC_CFX + deck, cfx[deck + 1] + dir * 164)
    }
}

; rhythmZoom +/-, repeating every 30 ms while held
; Jog speed follows the waveform zoom: each zoom-in step makes the jog
; ZOOM_JOG times as fast (slower, finer cueing), each zoom-out step the
; inverse. rekordbox cannot report its zoom, so the script counts the
; steps it sends itself (clamped, since rekordbox stops at its limits).
; F11 (65) zooms OUT in rekordbox, so jog faster; F12 zooms in, jog slower.
global ZOOM_JOG := 0.85
global ZOOM_IN_DIR := -1
global zoomLevel := 0
global ZOOM_LIMIT := 12

Zoom(dir) {
    WhileHeld(Step, 30, () => Log("zoom level " zoomLevel))
    Step() {
        global ST_CC7, CC_ZOOM, zoomLevel, ZOOM_IN_DIR, ZOOM_LIMIT
        SendMidi(ST_CC7, CC_ZOOM, dir > 0 ? 65 : 63)
        zoomLevel := Max(-ZOOM_LIMIT, Min(ZOOM_LIMIT, zoomLevel + dir * ZOOM_IN_DIR))
    }
}

; Effect n (FX1 1-3, FX2 4-6), as in VirtualDJ: each key is Hold (on while
; held) or Toggle (a press switches it), from the same knob.ini fxHold digit of
; its letter (Shift+key flips it, both apps). While the key is held the knob
; sets that effect's Depth; letting go of a Hold key turns it off, Depth kept
; (user 2026-12-07: "how about the rekordbox fx toggle and hold stuff?").
; rekordbox's FX buttons toggle, so Hold presses on the way down and up unless
; the FX light shows that state already. A timer watches for the release, so
; letting go in any order, or after leaving rekordbox, works. Repeat is ignored.
global rbFx := 0                      ; effect whose key is held now (the knob sets its Depth)
global rbDepth := [0, 0, 0, 0, 0, 0]  ; Depth this script last set (rekordbox can't report it)
FX(n) {
    global fxOn, rbFxHeld, fxHoldModes, rbFx
    key := HeldKey()
    if rbFxHeld.Has(key)
        return
    rbFxHeld[key] := true, rbFx := n
    hold := SubStr(fxHoldModes, InStr("qwerty", key), 1) = "1"
    pressed := !hold || fxOn[n] != true
    if pressed
        TapFX(n)
    SetTimer(Release, 20)

    Release() {
        global fxOn, rbFxHeld, rbFx
        if GetKeyState(key, "P")
            return
        SetTimer(Release, 0)
        rbFxHeld.Delete(key)
        if (rbFx = n)
            rbFx := 0
        if !hold
            return
        ; the light may still be on its way after a quick tap, so an
        ; effect this key turned on is always turned off
        if (pressed || fxOn[n] == true)
            TapFX(n)   ; the Depth stays, as in VirtualDJ
    }
}

; Depth: FXn-m KnobSliderHiRes rows, CC 02 / 04 / 06 on the FX unit's channel.
FxDepth(n, v) {
    global rbDepth
    rbDepth[n] := SendHiRes(n <= 3 ? 0xB4 : 0xB5, 2 + 2 * Mod(n - 1, 3), v)
}

; dir as Turn's input: -1 (Volume_Up, clockwise) = more, 2% a send, faster turns send more.
RbFxAmount(dir) {
    global rbFx, rbDepth
    FxDepth(rbFx, rbDepth[rbFx] - dir * KnobSpeed() * 328)
}

TapFX(n) {
    global ST_FX1, ST_FX2, N_FX_ON
    st := n <= 3 ? ST_FX1 : ST_FX2
    SendMidi(st, N_FX_ON + Mod(n - 1, 3), 0x7F)
    SendMidi(st, N_FX_ON + Mod(n - 1, 3), 0x00)
}

; Q W E: effect 1-3 of the selected deck's FX unit. FX1 stays on
; deck 1 and FX2 on deck 2; - / = choose which one Q W E play.
DeckFX(slot) {
    global deck
    FX(deck * 3 + slot)
}

KeysLive() => keysOn && WinActive("ahk_exe rekordbox.exe")

; Punctuation keys are written as scan codes so AutoHotkey cannot
; misread them:  SC00C -   SC00D =   SC01A [   SC01B ]   SC027 ;
;                SC028 '   SC029 `   SC02B \   SC033 ,   SC034 .   SC035 /

#HotIf KeysLive() && !KeyGate()

; --- left deck ---
!2:: DeckBtn(0, N_CUE)
!3:: DeckBtn(0, N_CUE)          ; stop: rekordbox has no stop; CUE while playing returns and stops
!4:: DeckBtn(0, N_AUTOLOOP)
!5:: DeckBtn(0, N_LOOPHALF)
!6:: DeckBtn(0, N_LOOPDOUBLE)
!q:: OneShotSync(0)
!w:: Nudge(0, 1)
!e:: Nudge(0, -1)
!r:: Pitch(0, -1)
!t:: Pitch(0, 1)
!y:: PitchReset(0)
!a:: LoopKey(0, N_LOOPIN)
!s:: LoopKey(0, N_LOOPOUT)
!b:: DeckBtn(0, N_PLAY)
!g:: PadPage(0)
!z:: Pad(0, 5)
!x:: Pad(0, 6)
!c:: Pad(0, 7)
!v:: Pad(0, 8)
!+a:: Pad(0, 1, true)
!+s:: Pad(0, 2, true)
!+d:: Pad(0, 3, true)
!+f:: Pad(0, 4, true)
!+z:: Pad(0, 5, true)
!+x:: Pad(0, 6, true)
!+c:: Pad(0, 7, true)
!+v:: Pad(0, 8, true)
!SC00C:: SelectDeck(0)          ; ALT+-

; --- right deck ---
!8:: DeckBtn(1, N_CUE)
!9:: DeckBtn(1, N_CUE)          ; stop, as above
!0:: DeckBtn(1, N_AUTOLOOP)
!u:: OneShotSync(1)
!i:: Nudge(1, 1)
!o:: Nudge(1, -1)
!p:: Pitch(1, -1)
!d:: LoopKey(1, N_LOOPIN)
!f:: LoopKey(1, N_LOOPOUT)
!n:: DeckBtn(1, N_PLAY)
!j:: Pad(1, 1)
!k:: Pad(1, 2)
!l:: Pad(1, 3)
!SC027:: Pad(1, 4)              ; ALT+;
!SC028:: PadPage(1)             ; ALT+'
!m:: Pad(1, 5)
!SC033:: Pad(1, 6)              ; ALT+,
!SC035:: Pad(1, 8)              ; ALT+/
!+j:: Pad(1, 1, true)
!+k:: Pad(1, 2, true)
!+l:: Pad(1, 3, true)
!+SC027:: Pad(1, 4, true)
!+m:: Pad(1, 5, true)
!+SC033:: Pad(1, 6, true)
!+SC034:: Pad(1, 7, true)
!+SC035:: Pad(1, 8, true)
!SC00D:: SelectDeck(1)          ; ALT+=

; --- mixer ---
!Left:: Xfade(-1)
!Right:: Xfade(1)
SC033:: LevelToggle(0)          ; ,  deck 1 volume on/off (B does it too)
PgUp:: Fade(1)                  ; selected deck volume up while held
PgDn:: Fade(-1)                 ; down
l:: HoldBtn(0x90 + deck, N_CUE)   ; CUE button, selected deck; held on the cue point, plays
SC027:: Filter(-1)              ; ;
SC028:: Filter(1)               ; '

; SHIFT alone: crossfader hard left while held, back on release.
; Skipped when Alt or Ctrl is already down (ALT+SHIFT pads).
global shiftSaved := ""   ; crossfader before SHIFT pulled it left
~LShift:: {
    global xfader, ST_CC7, CC_XFADER, shiftSaved
    if (GetKeyState("Alt") || GetKeyState("Ctrl") || shiftSaved != "")
        return   ; ALT+SHIFT pads, or the key repeating
    shiftSaved := xfader
    SendHiRes(ST_CC7, CC_XFADER, 0)
}

; --- library ---
^Left:: HoldBtn(ST_NOTE7, N_LOAD)
^Right:: HoldBtn(ST_NOTE7, N_LOAD + 1)
^Enter:: HoldBtn(ST_NOTE7, NOTE_BROWSE_PRESS)
^Backspace:: HoldBtn(ST_NOTE7, N_BACK)
^Up:: SendMidi(ST_CC7, CC_BROWSE, 63)
^Down:: SendMidi(ST_CC7, CC_BROWSE, 65)
F11:: Zoom(1)
F12:: Zoom(-1)

; --- plain keys, both decks ---
z:: DeckBtn(0, N_PLAY)           ; deck 1 play
SC034:: DeckBtn(1, N_PLAY)       ; .  deck 2 play
b:: LevelToggle(0)              ; deck 1 volume on/off
n:: LevelToggle(1)              ; deck 2 volume on/off
a:: LoopKey(0, N_LOOPIN)
s:: LoopKey(0, N_LOOPOUT)
d:: LoopKey(1, N_LOOPIN)
f:: LoopKey(1, N_LOOPOUT)
SC00C:: SelectDeckAndFX(0)      ; -  deck 1: jog, cue, FX1 toggle
SC00D:: SelectDeckAndFX(1)      ; =  deck 2: jog, cue, FX2 toggle

; --- plain keys, selected deck ---
1:: RbEqKey(1, 3)                ; high down / back to middle (Hold: while held)
2:: RbEqKey(2, 2)                ; mid
3:: RbEqKey(3, 1)                ; low
+1:: EqHoldFlip(1)               ; SHIFT: that key Hold <-> Toggle (shared with VirtualDJ)
+2:: EqHoldFlip(2)
+3:: EqHoldFlip(3)
4:: Pad(deck, 5)
5:: Pad(deck, 6)
SC02B:: PadPage(deck)           ; \
o:: OneShotSync(deck)
SC029:: OneShotSync(deck)   ; `
F1:: PitchReset(deck)
F2:: DeckBtn(deck, N_KEY_DOWN)  ; key -1 semitone
F3:: DeckBtn(deck, N_KEY_UP)    ; key +1 semitone
F5:: HotCue(deck, 1)            ; hot cue 1-4
F6:: HotCue(deck, 2)
F7:: HotCue(deck, 3)
F8:: HotCue(deck, 4)
^F5:: HotCue(deck, 1, true)     ; CTRL: delete hot cue 1-4
^F6:: HotCue(deck, 2, true)
^F7:: HotCue(deck, 3, true)
^F8:: HotCue(deck, 4, true)
SC01A:: BeatJump(deck, 7)       ; [  beatjump -8
SC01B:: BeatJump(deck, 8)       ; ]  beatjump +8
!SC01A:: BeatJump(deck, 1)      ; ALT+[  beatjump -1
!SC01B:: BeatJump(deck, 2)      ; ALT+]  beatjump +1

; --- effects, on while held: Q W E = selected deck's FX unit;
;     R Y = FX2 effect 1 / 3; T = the selected unit's Release FX ---
q:: DeckFX(1)                   ; selected deck's FX, effect 1
w:: DeckFX(2)                   ; effect 2
e:: DeckFX(3)                   ; effect 3
r:: FX(4)
t:: HoldBtn(deck = 0 ? ST_FX1 : ST_FX2, N_RELEASE_FX)   ; selected deck's Release FX
y:: FX(6)
+q:: FxModeFlip(1)              ; SHIFT: that key Hold <-> Toggle (shared with VirtualDJ)
+w:: FxModeFlip(2)
+e:: FxModeFlip(3)
+r:: FxModeFlip(4)
+y:: FxModeFlip(6)

#HotIf

SetTimer(DiscOverlay, 200)   ; after every global the label reads

#HotIf keysOn && WinActive("ahk_exe virtualdj.exe") && !KeyGate()   ; keysOn: Ctrl+Alt+K lets them type in the search
; F11 / F12 only zoom (VirtualDJ's own mapper); the disc has its own keys.
Delete:: DiscSens(1)   ; disc faster
End:: DiscSens(-1)     ; disc slower, finer (takes End from VirtualDJ's "reverse")
Space:: CutHold(true)
+Space:: CutModeNext()
#HotIf
; Key-ups fire in any window and with any modifier: let go after Alt+Tab or
; with Shift down left the knob on DISC / an FX amount or the fader cut.
~*Delete up::
~*End up:: DiscSens(0)
~*Space up:: CutHold(false)
~*LShift up:: {   ; rekordbox SHIFT: fader back where it was (any window, as above)
    global xfader, ST_CC7, CC_XFADER, shiftSaved
    if (shiftSaved != "")
        xfader := SendHiRes(ST_CC7, CC_XFADER, shiftSaved), shiftSaved := ""
}

; While the knob sets a repeating key's level, swallow that key's
; auto-repeat: VirtualDJ would take each repeat after the release KnobLevel
; sent as a new press and start its own ramp again. (Before the ~ variants:
; the earliest eligible variant of a hotkey fires.)
#HotIf knobKeyHushed && WinActive("ahk_exe virtualdj.exe") && !KeyGate()
Up::
Down::
PgUp::
PgDn::
F11::
F12::
SC027::
SC028:: return
#HotIf

; FX keys and Backspace: off with Ctrl+Alt+K, to type them into the search.
#HotIf EqHoldActive(1) && !KeyGate()
1:: EqHoldKey(1, true)
#HotIf EqHoldActive(2) && !KeyGate()
2:: EqHoldKey(2, true)
#HotIf EqHoldActive(3) && !KeyGate()
3:: EqHoldKey(3, true)
#HotIf keysOn && WinActive("ahk_exe virtualdj.exe") && !KeyGate()
+1:: EqHoldFlip(1)
+2:: EqHoldFlip(2)
+3:: EqHoldFlip(3)
q:: FxKey(1, true)
w:: FxKey(2, true)
e:: FxKey(3, true)
r:: FxKey(4, true)
t:: FxKey(5, true)
y:: FxKey(6, true)
+q:: FxModeFlip(1)
+w:: FxModeFlip(2)
+e:: FxModeFlip(3)
+r:: FxModeFlip(4)
+t:: FxModeFlip(5)
+y:: FxModeFlip(6)
~Backspace:: EqKeysFlip()
~1::
~2::
~3::
~b::
~n::
~PgUp::
~PgDn::
~Up::
~Down::
~F2::
~F3::
~F11::
~F12::
~SC027::
~SC028::
~SC01A::
~SC01B:: {
    k := RegExReplace(A_ThisHotkey, "^~")
    if (k ~= "^[123]$")
        StemPress(Integer(k))
    KnobKeyDown(k)
}
~4:: StemPress(4)
~5:: StemPress(5)
#HotIf
; Their key-ups fire in any window (see Space): a held key let go after Alt+Tab still counts.
~*q up:: FxKey(1, false)
~*w up:: FxKey(2, false)
~*e up:: FxKey(3, false)
~*r up:: FxKey(4, false)
~*t up:: FxKey(5, false)
~*y up:: FxKey(6, false)
~*1 up::
~*2 up::
~*3 up::
~*b up::
~*n up::
~*PgUp up::
~*PgDn up::
~*Up up::
~*Down up::
~*F2 up::
~*F3 up::
~*F11 up::
~*F12 up::
~*SC027 up::
~*SC028 up::
~*SC01A up::
~*SC01B up:: {
    k := RegExReplace(A_ThisHotkey, "^~\*|\s+up$")
    KnobKeyUp(k)
    if (k ~= "^[123]$")
        EqHoldKey(Integer(k), false), StemPress(-Integer(k))   ; an EQ Hold key let go / a stem key up
}
~*4 up:: StemPress(-4)
~*5 up:: StemPress(-5)

