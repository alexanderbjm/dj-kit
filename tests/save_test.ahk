#Requires AutoHotkey v2
#Include save_block.ahk
; The background saver: merged, one at a time, nothing lost. Run mk_block.py first.
OnError((e, *) => (FileAppend("ERROR " e.Message " line " e.Line "`n", "*"), ExitApp(3)))
global INI := A_Temp "\djkit_save_test.ini", fails := 0, out := ""
Check(name, ok, info := "") {
    global fails, out
    out .= (ok ? "PASS " : "FAIL ") name (info != "" ? "  [" info "]" : "") "`n"
    fails += !ok
}
try FileDelete INI
IniWrite("30", INI, "knob", "scratchGain")
SaveIni("eqKeys", 0), SaveIni("eqKeys", 1), SaveIni("fxHold", "001011"), SaveIni("file1", 123, "sync")
t := A_TickCount, FlushIni(), cost := A_TickCount - t
SaveIni("eqHold", "101"), FlushIni()   ; a second save while the first still runs: waits, not lost
Sleep 2500
Check("the script's own cost is small", cost < 100, cost " ms")
Check("last value wins", IniRead(INI, "knob", "eqKeys", "?") = "1")
Check("all keys written", IniRead(INI, "knob", "fxHold", "?") = "001011" && IniRead(INI, "sync", "file1", "?") = "123")
Check("second save not lost", IniRead(INI, "knob", "eqHold", "?") = "101")
Check("untouched keys kept", IniRead(INI, "knob", "scratchGain", "?") = "30")
FileDelete INI
FileAppend(out "fails=" fails "`n", "*")
ExitApp(fails ? 1 : 0)
