"""Cuts the jog glide out of the live script into glide_block.ahk for glide_test.ahk."""
import os, re
here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "..", "app", "knob_to_rekordbox.ahk"), encoding="utf-8-sig").read()
head = re.search(r"^; Jog glide \(see.*?^global glidePlayV.*?\n(?:.*?\n)*?(?=^\S*$)", src, re.M | re.S)[0]
body = re.search(r"^; --- jog glide ---\n.*?^; --- end jog glide ---\n", src, re.M | re.S)[0]
extra = "global SUBSTEPS := 4\n"
for name in ("VDJ_SMOOTH_MS", "VDJ_MAX_V", "VDJ_SEND_CAP", "glideY1", "glideApp"):
    if not re.search(rf"^global {name}\b", head, re.M):
        raise SystemExit(f"{name} is not in the cut")
open(os.path.join(here, "glide_block.ahk"), "w", encoding="utf-8").write(extra + head + body)
print("ok", len(head), len(body))


# the mapping sync, for sync_test.ahk
def fn(name):
    return re.search(r"^" + name + r"\(.*?\n\}\n", src, re.M | re.S)[0]
open(os.path.join(here, "sync_block.ahk"), "w", encoding="utf-8").write(
    '#Requires AutoHotkey v2\nglobal INI := A_Temp "\synctest\k.ini"\nLog(t) => 0\n'
    + 'global iniPending := Map()\nSaveIni(k, v, s := "knob") => iniPending[s "`n" k] := v\n'
    + "".join(fn(n) for n in ("FileCrc", "SyncCopy", "MapSyncOne")))
print("ok sync")

# the stems (per deck) and the background saver, for stem_test.ahk / save_test.ahk
stem = re.search(r"^global stemOff := .*?^StemsOffText\(\) \{.*?\n\}\n", src, re.M | re.S)[0]
open(os.path.join(here, "stem_block.ahk"), "w", encoding="utf-8").write("#Requires AutoHotkey v2\n" + stem)
save = "global iniPending := Map()\n" + fn("SaveIni") + fn("FlushIni")
save = save.replace(r"A_ScriptDir '\save_ini.ahk" + '"', r"A_ScriptDir '\..\app\save_ini.ahk" + '"')
assert r"..\app\save_ini.ahk" in save
open(os.path.join(here, "save_block.ahk"), "w", encoding="utf-8").write("#Requires AutoHotkey v2\n" + save)
print("ok stem + save")

# the key remap (Key map window), for remap_test.ahk
one = lambda name: re.search(r"^" + name + r"\(.*\n", src, re.M)[0]
used = re.search(r"^global REMAP_USED := .*\n", src, re.M)[0]
open(os.path.join(here, "remap_block.ahk"), "w", encoding="utf-8").write(
    "#Requires AutoHotkey v2\nglobal keyRemap := Map(), keyOff := Map(), remapSending := false, keysOn := true, saved := Map()\n"
    + "SaveIni(k, v, s := 'knob') => saved[k] := v\n" + used
    + one("RemapLive") + one("KeyLabel") + "".join(fn(n) for n in ("RemapSend", "RemapHotkey", "UnbindKey", "RemapPick")))
print("ok remap")
