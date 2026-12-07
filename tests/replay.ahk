#Requires AutoHotkey v2
#Include glide_block.ahk
OnError((e, *) => (FileAppend("ERROR " e.Message " line " e.Line " " e.What "`n", "*"), ExitApp(3)))
; Replays logged knob clicks through the live glide, with Drain's touch rules (VirtualDJ, playing deck).
JOG_RAW := false
global touching := false, VDJ_PLAY_V := 2.24
scale := A_Args.Length > 1 ? Number(A_Args[2]) : 8 * 1800 * 2.24 / 46 / 4
clicks := []
for line in StrSplit(FileRead(A_Args[1]), "`n", "`r")
    if (line != "")
        p := StrSplit(line, ","), clicks.Push([Number(p[1]), Number(p[2])])
GlideStop(), glideApp := "vdj"
t := 0.0, k := 1, lastClick := -1e9, out := "", endT := clicks[clicks.Length][1] + 2000, sent := 0
while (t < endT) {
    while (k <= clicks.Length && clicks[k][1] <= t) {
        dir := clicks[k][2], c := clicks[k][1]
        glidePlayV := VDJ_PLAY_V            ; VdjTurn, grab path (back pull on a playing deck)
        if !touching
            SmoothStart(c)
        touching := true, lastClick := c
        Push(-dir, scale, "vdj", c), k++
        out .= Format("{:6.0f} CLICK  v={:.2f} coast={}`n", c, glideV, glideCoast)
    }
    if (touching && !GlideMoving() && (glidePlayV > 0 || t - lastClick > 120))
        touching := false, out .= Format("{:6.0f} touch off`n", t)
    u := GlideMoving() ? GlideTick(t) : 0
    sent += u
    if (Mod(Round(t), 10) = 0)
        out .= Format("{:6.0f}   v={:7.2f} u={:4} coast={} touch={}`n", t, glideV, u, glideCoast, touching)
    t += 2
}
FileAppend out, "*"
