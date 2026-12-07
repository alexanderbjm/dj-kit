#Requires AutoHotkey v2
#Include sync_block.ahk
OnError((e, *) => (FileAppend("ERROR " e.Message " line " e.Line "`n", "*"), ExitApp(3)))
; The mapping sync: only the side that changed since the last sync is copied.
d := A_Temp "\synctest"
try DirDelete(d, true)
DirCreate(d)
live := d "\live.xml", kit := d "\kit.xml"
fails := 0, out := ""
Check(name, ok, info := "") {
    global fails, out
    out .= (ok ? "PASS " : "FAIL ") name (info != "" ? "  [" info "]" : "") "`n"
    fails += !ok
}
Put(p, t) => (FileExist(p) && FileDelete(p), FileAppend(t, p))
Baks() {
    global d
    n := 0
    Loop Files d "\*.bak"
        n++
    return n
}
f := ["test", live, kit, "nope_not_running.exe", true]
Put(live, "A"), Put(kit, "B")
r := MapSyncOne(1, f, false)
Check("first look, files differ: nothing copied, asks", InStr(r, "both changed") && FileRead(kit) = "B" && FileRead(live) = "A", r)
r := MapSyncOne(1, f, true)
Check("Sync now: the app's copy wins, kit backed up", FileRead(kit) = "A" && Baks() = 1, r)
Check("then in sync", MapSyncOne(1, f, false) = "in sync")
Put(live, "A2")
r := MapSyncOne(1, f, false)
Check("edited in the app: copied to the kit", FileRead(kit) = "A2" && Baks() = 2, r)
Put(kit, "K3")
r := MapSyncOne(1, f, false)
Check("changed in the kit, app closed: the app gets it", FileRead(live) = "K3" && Baks() = 3, r)
f2 := ["test", live, kit, "explorer.exe", true]
Put(kit, "K4")
r := MapSyncOne(1, f2, false)
Check("changed in the kit, app open: waits", InStr(r, "close explorer") && FileRead(live) = "K3", r)
f3 := ["rb", live, kit, "nope.exe", false]
r := MapSyncOne(1, f3, false)
Check("rekordbox: never writes the app's file", FileRead(live) = "K3" && InStr(r, "by hand"), r)
Put(live, "L5")
r := MapSyncOne(1, f, false)
Check("both changed: nothing copied", FileRead(live) = "L5" && FileRead(kit) = "K4" && InStr(r, "both changed"), r)
; Two PCs share knob.ini on the USB, each with its own VirtualDJ file (2026-12-07 bug).
Put(live, "OLD"), Put(kit, "OLD"), MapSyncOne(1, f, false)                ; this PC: in sync with OLD
Put(kit, "NEW"), iniPending["sync`nOTHERPC-file1"] := FileCrc(kit)       ; the other PC synced NEW
r := MapSyncOne(1, f, false)
Check("other PC's record ignored: the kit's new file comes in, the old one never goes out", FileRead(live) = "NEW" && FileRead(kit) = "NEW", r)
Put(live, "OLD"), Put(kit, "NEW"), IniWrite(FileCrc(live), INI, "sync", "file2")   ; only the old shared record, in knob.ini
r := MapSyncOne(2, f, false)
Check("old shared record still read once (upgrade)", FileRead(live) = "NEW", r)
Check("app file missing: says so", InStr(MapSyncOne(1, ["x", d "\none.xml", kit, "a.exe", true], false), "not installed"))
DirDelete(d, true)
FileAppend(out "fails=" fails "`n", "*")
ExitApp(fails ? 1 : 0)
