#Requires AutoHotkey v2
#Include stem_block.ahk
; Stems: brake -> mute after STEM_BRAKE_MS, per deck, cancel during the brake. Run mk_block.py first.
OnError((e, *) => (FileAppend("ERROR " e.Message " line " e.Line "`n", "*"), ExitApp(3)))
global vdjSel := 1, vdjSelLast := 1, eqKeys := false, sent := "", fails := 0, out := ""
VdjSend(cc, v) {
    global sent
    sent .= cc "=" v " "
}
Log(t) => 0
DiscOverlay() => 0
VdjReadSelectedDeck() => 0
Check(name, ok, info := "") {
    global fails, out
    out .= (ok ? "PASS " : "FAIL ") name (info != "" ? "  [" info "]" : "") "`n"
    fails += !ok
}
Press(k) => (StemPress(k), StemPress(-k))
Take() {
    global sent
    s := Trim(sent), sent := ""
    return s
}
Press(1)
Check("deck A cut: brake at once", Take() = "95=127")
Sleep 600
Check("deck A cut: mute + brake off after the brake", Take() = "100=127 95=127" && stemOff[1][1] = 1)
vdjSel := 2, Press(1), Sleep(600)
Check("deck B cut uses deck B rows", Take() = "105=127 110=127 105=127")
Check("overlay lists both decks", StemsOffText() = "  OFF: A VOCAL  B VOCAL", StemsOffText())
Press(1)
Check("deck B back: unmute deck B only", Take() = "110=1" && stemOff[2][1] = 0 && stemOff[1][1] = 1)
vdjSel := 1, Press(1)
Check("deck A back", Take() = "100=1" && stemOff[1][1] = 0)
Press(3), Sleep(100), vdjSel := 2, Sleep(500)
Check("selection changes during the brake: the mute still goes to deck A", Take() = "97=127 102=127 97=127")
vdjSel := 1, Press(3), Take()
Press(4), Sleep(100), Press(4), Sleep(600)
Check("press during the brake cancels it, no mute", Take() = "98=127 98=127" && stemOff[1][4] = 0)
StemPress(2), StemPress(2)
Check("key repeat ignored", Take() = "96=127", sent), StemPress(-2), Sleep(600), Take()
vdjSel := 0, vdjSelLast := 2, Press(1), Sleep(600)
Check("deck can't be read: the last deck seen (B), not deck 1", Take() = "105=127 110=127 105=127")
Press(1), Take(), vdjSel := 1
eqKeys := true, Press(5)
Check("EQ mode: stems ignored", Take() = "")
FileAppend(out "fails=" fails "`n", "*")
ExitApp(fails ? 1 : 0)
