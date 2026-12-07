DJ KIT - keyboard knob + keyboard for rekordbox and VirtualDJ
=============================================================

EVERY TIME
  Double-click START.cmd. Wait for "Ready!". Open rekordbox or VirtualDJ.
  The knob follows whichever of the two is in front.
  STOP.cmd (or Ctrl+Alt+Q) quits the knob script.

FIRST TIME ON A NEW PC
  1. START.cmd - if loopMIDI is missing it installs it (click Yes on the
     admin prompt), then run START.cmd again if it asks.
  2. rekordbox: Preferences > MIDI > (device) PIONEER DDJ-SX > Import >
     rekordbox\PIONEER DDJ-SX.midi.csv
  3. VirtualDJ: close it before START so START can set it up.
     Then Settings > Controllers > KEYBOARD > choose "KEYBOARD - Hozk"
     (only on your own PC - it replaces the owner's keyboard shortcuts).
  4. Own PC only, optional: copy virtualdj\settings.xml over
     %LOCALAPPDATA%\VirtualDJ\settings.xml (with VirtualDJ closed) to get
     all your VirtualDJ preferences. Then run START once more.

WHAT START CHANGES ON A PC
  - loopMIDI ports "PIONEER DDJ-SX" and "VDJ Port" (added, never removed)
  - VirtualDJ (only while it is closed; a .djkit-*.bak backup is saved):
    DDJ-SX controller set to "ignore", knob mapper "Hozk Deck", MIDI clock
    off. Missing mappers are copied in; existing files are never replaced.
  Nothing else. The knob script runs from this USB.

RULES
  - Don't run old knob scripts (knob_to_midi.ahk etc.). START stops them.
  - PowerToys is not needed. With or without it, the knob works.
  - While the script runs, the knob does not change Windows volume.
      - Two knob engines ship:
      app\knob_to_rekordbox.ahk  (AutoHotkey v2, the one START runs - use this)
      app\knob_native.exe        (experimental native port, NOT finished)
    START uses the AHK script. Do not switch to native: it is not at feature
    parity yet (no keyboard keymap, no Vinyl/LED feedback).
    CAREFUL on a laptop: its own volume keys (Fn+volume) now act like the
    knob too - pressing them scratches/moves the selected deck.

EQ HOLD (both apps, 1 2 3 in EQ mode)
  Each key is Toggle (press = kill, again = back) or Hold (killed while held,
  back to the middle on release). Shift+1 / 2 / 3 flips it; the settings
  window shows it too.

STEMS (VirtualDJ, 1 2 3 in STEMS mode: Vocal / Instru / Bass)
  Cutting a stem brakes only that stem to a stop over one beat, like a vinyl
  brake, then mutes it; the other stems and the track keep playing. Pressing
  it again brings the stem back at once. EQ mode is unchanged.
  4 (Acapella) brakes everything but the vocal, 5 (Instrumental) brakes the
  vocal; again = back.

SETTINGS WINDOW
  Ctrl+Alt+S, or double-click the green H tray icon. Disc / scratch speed,
  knob setup, Space cut mode, 1 2 3 EQ or stems, each FX key Hold or Toggle.
  Every change works at once and saves itself; the keys beside each setting
  still work and the window follows them.
  Key map: the keys drawn on VirtualDJ's and rekordbox's buttons (the
  VirtualDJ / rekordbox buttons switch; it opens on the app in use), and
  every key of both apps side by side below (app\keymap.txt).
  Change a key: in Key map, click a yellow key on the picture, then press
  the new key (Esc = cancel, Backspace = unbind: the key does nothing,
  the same key = back to normal). The new key
  does the old one in VirtualDJ and rekordbox and shows in green; an
  unbound key shows "off" in red (Alt / Ctrl + that key still work).
  Keys that already have a job are refused. Reset keys undoes all.
  Mappings: change them right in VirtualDJ (Settings > Controllers). Within
  10 s the kit copies your change into its own folder; a newer kit copy (from
  another PC) goes into VirtualDJ next time it is closed. If both changed,
  the window asks: Sync now keeps VirtualDJ's. Every replaced file is kept
  as a .djkit-*.bak. rekordbox: its MIDI screen can't save DDJ-SX edits (on
  purpose: a user mapping broke the knob), so only rekordbox's installed
  mapping is copied into the kit.

OTHER KEYBOARDS
  Any keyboard knob that changes the Windows volume works (it sends Volume
  Up / Down when turned, Mute when pressed). If the knob's own app has dial
  modes, pick the one that sends the volume keys.
  Set it up once, in VirtualDJ or rekordbox:
    1. Press Ctrl+Alt+C. A label shows "KNOB SETUP" and counts the clicks.
    2. Turn the knob one full turn, slowly.
    3. Press the knob. Saved (knobSteps in app\knob.ini) - the record now
       moves the same per turn, and fast spins glide, as on the AULA.
  Fine-tune: Delete / End in VirtualDJ, Ctrl+Alt+Up / Down in rekordbox.

KNOB
  turn             scratch / move track (rekordbox: needs Vinyl mode ON)
  press            back to SCRATCH mode (VirtualDJ: touch)
  Ctrl + turn      browse library        Ctrl + press   open folder
  Ctrl+Alt+N       SCRATCH / NUDGE       Ctrl+Alt+1/2   knob to deck 1/2
  Ctrl+Alt+V       Vinyl mode on/off     Ctrl+Alt+Up/Down  scratch speed
  Ctrl+Alt+C       knob setup (another keyboard; see OTHER KEYBOARDS)
  Ctrl+Alt+S       settings window (see SETTINGS WINDOW)
  Ctrl+Alt+K       keyboard keys off/on (to type a search)
  Ctrl+Alt+Q       quit

KEYS IN REKORDBOX (selected deck unless noted)
  - / =    select deck 1 / 2 (knob, keys, headphone CUE, master deck)
  1 2 3    EQ HIGH / MID / LOW all the way down; again = back to middle
           (moved that EQ with the mouse? it may take 2 presses)
  4 5      pads 5 / 6
  Q W E    FX 1-3 of the selected deck's FX unit   T  Release FX
  R Y      FX2 effect 1 / 3
           Each of Q W E R Y is Hold (on while held) or Toggle (a press
           switches it), the same setting as in VirtualDJ; Shift + the key
           flips it. Hold the key + turn the knob = that effect's amount.
           Letting go of a Hold key: effect off, amount kept.
  O or `   sync once to the other deck, like VirtualDJ (Sync does not
           stay on)   Alt+Q / Alt+U  the same for deck 1 / deck 2
  A S      deck 1 loop in / out        D F   deck 2 loop in / out
           (while a loop plays, any of the deck's two = exit the loop)
  F1       tempo back to 0%            F2 / F3  key -1 / +1 semitone
  F5-F8    hot cue 1-4: set, or jump   Ctrl+F5-F8  delete hot cue 1-4
  [ ]      beat jump -8 / +8           Alt+[ ]  beat jump -1 / +1
  Z .      deck 1 / 2 play / pause
  B N      deck 1 / 2 volume on/off (, also does deck 1)
  PgUp PgDn selected deck volume fader up / down while held
  L        CUE (paused: hold = play from the cue, let go = back to it)
  F11/F12  zoom out / zoom in; the jog gets faster / slower with it
  Alt+R/T  deck 1 tempo -/+0.2%        Alt+Y  deck 1 tempo to 0%
  Alt+P    deck 2 tempo -0.2%
  In VirtualDJ your keys come from the "KEYBOARD - Hozk" mapper.
  VirtualDJ Backspace: switches 1 2 3 between stems and EQ kills (as above).
  VirtualDJ F2 / F3: key -1 / +1 semitone, as in rekordbox.
  VirtualDJ F5-F8, Ctrl+F5-F8 and L: hot cues and CUE, as in rekordbox
  (a VirtualDJ hot cue starts playing; it does not stop when let go).
  VirtualDJ Up / Down arrows (hold): selected deck tempo up / down, about
  1% a second. F1 resets it.
  VirtualDJ F11/F12: zoom out / in (zoom only).
  VirtualDJ Delete / End: the knob's disc faster / slower (End no longer
  reverses). The setting is kept, and shown as "DISC 2.00" in the bottom-left
  corner of the waveform while VirtualDJ is in front (2 = default; higher =
  faster scratches, lower = finer). (The script shows no messages on screen;
  set SHOW_MESSAGES := true in app\knob_to_rekordbox.ahk to see them.)
  VirtualDJ Space (hold): the script works the crossfader (deck fader) while
  you scratch the selected deck. Everything slides, nothing jumps: press
  Space and the fader slides from the middle to the OTHER deck (the
  scratched deck is cut); scratch and it slides toward the scratched deck
  (at most 35% of the way, after 6 clicks); stop the knob and it slides
  back to the other deck; let go of Space and it slides back to the middle. (CUT_TRAVEL, CUT_CLICKS,
  CUT_RETURN_MS, XF_SLIDE_MS in app\knob_to_rekordbox.ahk.)
  VirtualDJ Q W E R T Y: effects 1-6 of the selected deck. Each key is
  Hold (on while held) or Toggle (a press switches it); Shift + the key
  flips that one key (kept). While an FX key is held, the knob sets that
  effect's amount (2% a slow click, up to 8% turning fast). Letting go of
  a Hold key turns the effect off (its amount stays). Ctrl+Alt+K turns these keys (and Backspace)
  off so you can type them into the search.
  VirtualDJ Backspace: 1 2 3 switch between EQ kills and stems (Vocal,
  Instru, Bass pads). Kept, and sent to VirtualDJ by the script.
  The label in the bottom-left of the waveform shows all of it: DISC, CUT
  mode, 1 2 3 EQ/STEMS, which FX keys hold or toggle, and KNOB = FXn
  AMOUNT while an FX key is held.
  Shift+Space picks the cut: follow (opens while you scratch), chirp (each stroke starts open, then cuts),
  transformer (fast open / cut chops).

TROUBLESHOOTING
  Knob does nothing      Is the script running (green H tray icon)? Run
                         START. Another remapper may be grabbing the volume
                         keys.
  BPM goes crazy in      VirtualDJ is using the fake DDJ-SX port. Close
  VirtualDJ              VirtualDJ, run START (it sets DDJ-SX to "ignore").
  F1 doesn't reset       Beat Sync left on (e.g. clicked with the mouse)?
                         Turn it off. F1 uses rekordbox's Tempo Reset,
                         which needs this kit's DDJ-SX mapping (TempoReset
                         9078; lights: Master 9073, Sync 9070, Loop 9071).
                         After Alt+R/T/P it glides back over 2 s.
  "Unplug/replug DDJ-SX" popup in VirtualDJ: harmless; START fixes it.
