# DJ Kit

Turn a keyboard with a volume knob into a DJ controller for **VirtualDJ** and **rekordbox**.
The knob scratches and moves the track like a jog wheel, and the keys handle EQ kills,
stems, effects, hot cues, loops and the crossfader. Runs on Windows from a folder or a
USB stick. Nothing is installed except two virtual MIDI ports.

Made for the AULA F75, and works with any keyboard whose knob changes the Windows volume.

## Start in 3 steps

1. **Double-click `START.cmd`** and wait for `Ready!`.
   The first time on a PC it needs loopMIDI: the USB kit installs it (click **Yes** on the admin prompt);
   a copy downloaded from GitHub opens [loopMIDI's download page](https://www.tobias-erichsen.de/software/loopmidi.html) instead.
   Install it, then run START again.
2. **Open VirtualDJ or rekordbox.** The knob follows whichever one is in front.
3. **First time only, in the app:**
   - **VirtualDJ:** close it before START so START can set it up. Then
     *Settings > Controllers > KEYBOARD*, choose **KEYBOARD - Hozk**
     (on your own PC only: it replaces that PC's VirtualDJ keyboard shortcuts).
   - **rekordbox:** *Preferences > MIDI > PIONEER DDJ-SX > Import*, pick
     `rekordbox\PIONEER DDJ-SX.midi.csv`, then press **Ctrl+Alt+V** for Vinyl mode (the knob needs it).

To stop, run `STOP.cmd` or press **Ctrl+Alt+Q**.

## The keys

Press **Ctrl+Alt+S** (or double-click the green **H** tray icon), then **Key map**:

![VirtualDJ keys](app/keymap.png)
![rekordbox keys](app/keymap_rb.png)

- **Change a key:** click a yellow key in the picture, then press the new key.
- **Unbind a key:** click it, then press **Backspace**.
- **Undo:** press the button's own key, or **Reset keys** for all of them.

| You want to | Do this |
|---|---|
| Scratch / move the track | turn the knob |
| Browse the library | Ctrl + turn the knob |
| Kill an EQ band (or cut a stem in VirtualDJ) | 1 / 2 / 3 (Backspace switches EQ ↔ stems in VirtualDJ) |
| Effect on while held, or toggle | Q W E R T Y (Shift + key flips hold/toggle) |
| Effect amount | hold the effect key + turn the knob |
| Crossfader cut while scratching | hold Space (Shift+Space picks the cut style) |
| Type in the search box | Ctrl+Alt+K turns the keys off / on |
| Another keyboard's knob | Ctrl+Alt+C, turn once slowly, press the knob |

All the keys, the settings window and the details are in **[README.txt](README.txt)**.

## When something's wrong

| Problem | Fix |
|---|---|
| Knob does nothing | Is the green **H** in the tray? Run `START.cmd`. Another remapper may be grabbing the volume keys. |
| BPM goes crazy in VirtualDJ | Close VirtualDJ and run START (it sets the fake DDJ-SX port to "ignore"). |
| Keys type into VirtualDJ's search | Ctrl+Alt+K turns them back on after a search. |
| A mapping change didn't arrive | Close VirtualDJ for a moment: the kit copies newer mappings in while it's closed. |

## What's in the folder

| Folder | What |
|---|---|
| `START.cmd`, `STOP.cmd` | start / stop the knob script |
| `app/` | the script (`knob_to_rekordbox.ahk`), AutoHotkey, setup, key-map pictures |
| `virtualdj/` | VirtualDJ keyboard + knob mappings |
| `rekordbox/` | the DDJ-SX mapping for rekordbox |
| `tests/` | automated checks (see below) |
| `rust/` | an unfinished native port, not used |

Your own settings live in `app\knob.ini`, created on first run and not in the repo.

## For developers

The script is AutoHotkey v2. Run `python tests\mk_block.py`, then each `tests\*_test.ahk`
with AutoHotkey; each prints `PASS` / `FAIL` lines. `AGENTS.md` is the change log, with what
was measured and why.
