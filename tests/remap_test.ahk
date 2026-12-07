#Requires AutoHotkey v2
; Key map remap: run tests\mk_block.py first. Prints PASS/FAIL lines.
OnError((e, *) => (FileAppend("ERROR " e.Message " line " e.Line "`n", "*"), ExitApp(3)))
#Include remap_block.ahk
fails := 0
Check(name, ok) {
    global fails
    FileAppend((ok ? "PASS " : "FAIL ") name "`n", "*")
    fails += !ok
}
On(k) {   ; is the remap hotkey for k registered and on?
    HotIf(RemapLive)
    try Hotkey("*" k, , "On")
    catch
        return (HotIf(), false)
    HotIf()
    return true
}
Check("k takes q", InStr(RemapPick("q", "k"), "K now does Q") && keyRemap["k"] = "q" && saved["remap"] = "k=q" && On("k"))
Check("j replaces k for q", RemapPick("q", "j") != "" && !keyRemap.Has("k") && keyRemap["j"] = "q" && saved["remap"] = "j=q")
r := RemapPick("q", "1")
Check("used key refused", InStr(r, "already has a job") && keyRemap["j"] = "q" && keyRemap.Count = 1)
Check("key taken by another button refused", InStr(RemapPick("w", "j"), "already") && keyRemap["j"] = "q")
Check("escape cancels", RemapPick("q", "escape") = "" && keyRemap["j"] = "q")
Check("f-key + numpad", InStr(RemapPick("f5", "numpad1"), "Numpad1 now does F5") && saved["remap"] ~= "j=q" && saved["remap"] ~= "numpad1=f5")
Check("same key = back to normal", InStr(RemapPick("q", "q"), "back to normal") && !keyRemap.Has("j") && saved["remap"] = "numpad1=f5")
Check("punctuation old key", InStr(RemapPick(".", "x"), "X now does .") && keyRemap["x"] = ".")
Blocked(k) {   ; is the unbind blocker for k on?
    HotIf(RemapLive)
    try Hotkey(k, , "On")
    catch
        return (HotIf(), false)
    HotIf()
    return true
}
Check("unbind q", InStr(RemapPick("q", "backspace"), "unbound") && keyOff.Has(GetKeySC("q")) && saved["unbind"] = "q" && Blocked("q") && Blocked("+q up"))
Check("new key for an unbound button: q stays off", InStr(RemapPick("q", "c"), "Q stays unbound") && keyRemap["c"] = "q" && keyOff.Has(GetKeySC("q")))
Check("unbind again drops the new key", InStr(RemapPick("q", "backspace"), "unbound") && !keyRemap.Has("c") && saved["unbind"] = "q")
Check("q = back to normal: bound again", InStr(RemapPick("q", "q"), "back to normal") && !keyOff.Count && saved["unbind"] = "")
FileAppend(fails ? fails " FAILED`n" : "ALL PASS`n", "*")
ExitApp(fails ? 1 : 0)
