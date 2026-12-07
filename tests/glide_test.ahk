#Requires AutoHotkey v2
#Include glide_block.ahk
JOG_RAW := false   ; the glide tests; raw is tested at the end
fails := 0, out := ""
Check(name, ok, info := "") {
    global fails, out
    out .= (ok ? "PASS " : "FAIL ") name (info != "" ? "  [" info "]" : "") "`n"
    fails += !ok
}
; clicks: [time, dir, scale?]; tick every dt ms. minV = slowest speed from the 2nd click to the last.
Sim(clicks, dt := 2, endT := 30000) {
    GlideStop()
    total := 0, t := 0.0, k := 1, minV := 1e9, stopT := "", last := clicks[clicks.Length][1]
    while (t < endT) {
        while (k <= clicks.Length && clicks[k][1] <= t) {
            total += GlideTick(clicks[k][1])
            Push(clicks[k][2], clicks[k].Has(3) ? clicks[k][3] : 1, "rb", clicks[k][1]), k++
        }
        total += GlideTick(t)
        if (clicks.Length > 1 && t > clicks[2][1] && t < last)
            minV := Min(minV, Abs(glideV))
        if (k > clicks.Length && t > last && !GlideMoving()) {
            stopT := t - last
            break
        }
        t += dt
    }
    return {dist: total + glideAcc, minV: minV, stop: stopT}
}
Even(n, iv, dir := 1, scale := 1) {
    c := []
    loop n
        c.Push([(A_Index - 1) * iv, dir, scale])
    return c
}
D := SUBSTEPS
one := Sim([[0, 1]])
Check("lone click moves exactly one click", Abs(one.dist - D) < 1e-6, Round(one.dist, 3))
Check("lone click done in FIRST_GAP x ARRIVE", Abs(one.stop - FIRST_GAP * ARRIVE) <= 2, one.stop)
GlideStop(), Push(1, 1, "rb", 0), t := 0, still := 0
while (t < 400)
    GlideTick(t += 2), still := Max(still, glideV = 0 ? t : 0)
Check("first click still gliding (hand down) when a 400 ms second click comes", still = 0 || still > 400 - 120 - 2, still)
GlideStop(), Push(1, 1, "rb", 0), early := GlideTick(10) + glideAcc
Check("moves over time, not at once", early > 0.1 && early < D / 2, Round(early, 2))
for iv in [650, 450, 400, 200, 130, 60] {
    st := Sim(Even(8, iv))
    Check("slow " iv " ms clicks: exact distance", Abs(st.dist - 8 * D) < 1e-6, Round(st.dist, 3))
    if (iv <= GAP_MAX)
        Check("slow " iv " ms clicks: never stops between clicks", st.minV > 0, Round(st.minV, 4))
    else
        Check("slow " iv " ms clicks: each step done in GAP_MAX x ARRIVE, then still", st.minV = 0 && st.stop <= GAP_MAX * ARRIVE + 2, st.stop)
    Check("slow " iv " ms clicks: stops with the knob (no throw)", st.stop <= iv * ARRIVE + 2, st.stop)
}
j := [], t := 0
loop 12
    j.Push([t, 1]), t += (Mod(A_Index, 2) ? 75 : 85)   ; +-5 ms jitter around 80 (ARRIVE allows 25% late)
r := Sim(j)
Check("jittery 75/85 ms clicks: no stop between clicks", r.minV > 0, Round(r.minV, 4))
Scratch(cycles) {
    sc := [], t := 0
    loop cycles {
        loop 4
            sc.Push([t, 1]), t += 130
        loop 4
            sc.Push([t, -1]), t += 130
    }
    return Sim(sc)
}
r3 := Scratch(3), r12 := Scratch(12)
Check("back-and-forth returns to the start within a third of a click, no drift", Abs(r3.dist) < D / 3 && Abs(r12.dist - r3.dist) < 1e-6, Round(r3.dist, 3) " / " Round(r12.dist, 3))
GlideStop()
for c in [[0, 1], [130, 1], [260, 1], [390, -1]]
    GlideTick(c[1]), Push(c[2], 1, "rb", c[1])
Check("reverse click moves back at once at the stroke's rhythm", glideV < 0 && Abs(Abs(glideV) - D / (Min(130, GAP_MAX) * ARRIVE)) < 1e-6, Round(glideV, 4))
; speed is proportional to click rate (a disc), measured mid-run
prev := 0, ok := true, info := ""
for iv in [200, 100, 50, 25, 12] {
    GlideStop()
    loop 6
        GlideTick((A_Index - 1) * iv), Push(1, 1, "rb", (A_Index - 1) * iv)
    v := glideV * iv / D, info .= iv ":" Round(v, 2) " ", ok := ok && Abs(v - Max(1, iv / (GAP_MAX * ARRIVE))) < 0.05
}
Check("speed = click distance / click gap (capped at GAP_MAX)", ok, Trim(info))
fast := Sim(Even(20, 15))
Check("fast spin (15 ms) is a throw: spins on after the knob stops", fast.dist > 20 * D && fast.stop > 300, Round(fast.dist) " / " fast.stop)
GlideStop()
loop 20
    GlideTick((A_Index - 1) * 15), Push(1, 1, "rb", (A_Index - 1) * 15)
t := 285 + REGRIP_MS, vs := []
while (!glideCoast)
    GlideTick(t += 1)
loop 4
    GlideTick(t += 50), vs.Push(Abs(glideV))
Check("throw slows in a straight line", Abs((vs[1] - vs[2]) - (vs[2] - vs[3])) < 1e-6 && vs[3] > vs[4], Round(vs[1] - vs[2], 5))
Check("throw slowdown = cap / SPINDOWN_MS", Abs((vs[1] - vs[2]) / 50 - glideCap / SPINDOWN_MS) < 1e-9)
GlideStop()
loop 20
    GlideTick((A_Index - 1) * 15), Push(1, 1, "rb", (A_Index - 1) * 15)
GlideTick(300), v1 := Abs(glideV), GlideTick(285 + REGRIP_MS - 5), v0 := Abs(glideV)
Check("reload: a throw holds full speed through the re-grip pause", v1 > 0 && Abs(v0 - v1) < 1e-9, Round(v1, 3) " -> " Round(v0, 3))
Push(1, 1, "rb", 285 + REGRIP_MS - 5)
Check("reload: same-way click after a re-grip pause keeps the spin", glideCoast && Abs(glideV) >= v0, Round(v0, 3) " -> " Round(Abs(glideV), 3))
GlideStop()
loop 20
    GlideTick((A_Index - 1) * 15), Push(1, 1, "rb", (A_Index - 1) * 15)
t := 285 + REGRIP_MS + 50
GlideTick(t), v0 := Abs(glideV), Push(1, 1, "rb", t)
Check("same-way click later in the spin-down keeps it spinning (no grab stutter)", v0 > 0 && glideCoast && Abs(glideV) >= v0, Round(v0, 3) " -> " Round(Abs(glideV), 3))
GlideStop()
loop 20
    GlideTick((A_Index - 1) * 15), Push(1, 1, "rb", (A_Index - 1) * 15)
GlideTick(330), Push(-1, 1, "rb", 330)
Check("reverse click still turns a spin round at once", glideV < 0, Round(glideV, 3))
; the user's own reload (log 2026-12-07 10:59): bursts of 4 clicks 34/22/22 ms
; apart, 500-570 ms between bursts. Averaging the pause into the rhythm kept
; each burst from counting as a spin: it stopped dead after every burst.
c := [], t := 0
loop 5 {
    for g in [0, 34, 22, 22]
        c.Push([t += g, -1])
    t += 540
}
rl := Sim(c)
Check("reload: 4-click bursts with 540 ms re-grips, never stops", rl.minV > 0 && rl.stop > 300, Round(rl.minV, 3) " / " rl.stop)
; reload: fast bursts with re-grip pauses in between never stop the platter
c := [], t := 0
loop 4 {
    loop 8
        c.Push([t, -1]), t += 20
    t += 230
}
rl := Sim(c)
Check("reload: 4 fast bursts with 250 ms re-grips, never stops", rl.minV > 0 && rl.stop > 300, Round(rl.minV, 3) " / " rl.stop)
GlideStop()
loop 20
    GlideTick((A_Index - 1) * 15), Push(1, 1, "rb", (A_Index - 1) * 15)
t := 285
while (!glideCoast)
    GlideTick(t += 1)
GlideTick(t + 200), Push(-1, 1, "rb", t + 200)
Check("reverse click stops a throw and goes back", glideV < 0 && !glideCoast, Round(glideV, 4))
neg := Sim(Even(20, 15, -1))
Check("backwards mirrors forwards", Abs(neg.dist + fast.dist) < 1e-6, Round(neg.dist))
c16 := Sim(Even(20, 15), 16)
Check("16 ms ticks, same distance", Abs(c16.dist - fast.dist) < 0.02 * fast.dist, Round(c16.dist))
s10 := Sim([[0, 1, 10]])
Check("scale 10 = 10 x lone click", Abs(s10.dist - 10 * D) < 1e-6, Round(s10.dist, 2))
; the video case: VirtualDJ zoom 1.0 (8x) x VDJ_JOG_RES 4 = scale 32
GlideStop()
loop 30
    GlideTick(A_Index * 10), Push(1, 32, "rb", A_Index * 10)
Check("speed never above SEND_CAP", Abs(glideV) <= SEND_CAP + 1e-9, Round(glideV, 2))
mx := 0, t := 300
loop 300
    u := GlideTick(t += 2), mx := Max(mx, Abs(u))
Check("max 63 per message", mx <= 63, mx)
Check("no backlog: nothing over 1 step left unsent", Abs(glideAcc) <= 1, Round(glideAcc, 2))
Check("owed distance bounded by one rhythm at the cap", Abs(glideRem) <= glideCap * glideGap * ARRIVE + 1e-9)
GlideStop()
loop 30
    GlideTick(A_Index * 10), Push(1, 32, "rb", A_Index * 10)
t := 300, after := 0, endT := 300 + 10 * ARRIVE + SPINDOWN_MS + 60
loop 400
    u := GlideTick(t += 30), after += (t > endT ? Abs(u) : 0)
Check("no run-on after the spin-down ends", after = 0, after)
GlideStop(), Push(1, 1, "rb", 0), Push(1, 1, "vdj", 1)
Check("app change restarts", glideApp = "vdj" && glideN = 1)
GlideStop(), Push(1, 1, "rb", 0), Push(1, 1, "rb", 0.5)
Check("two clicks in one report: gap floored at MIN_GAP", glideGap = MIN_GAP && Abs(glideV) <= glideCap)
; playing deck (VirtualDJ): forward never below play speed, no throw
glidePlayV := 0.145
p1 := Sim([[0, 1]])
Check("playing: lone forward click moves exactly one click", Abs(p1.dist - D) < 1e-6, Round(p1.dist, 3))
GlideStop(), Push(1, 1, "rb", 0)
Check("playing: forward click starts at play speed or faster", glideV >= glidePlayV - 1e-9, Round(glideV, 3))
Check("playing: lone click done quickly (no crawl)", p1.stop <= D / glidePlayV + 4, p1.stop)
pf := Sim(Even(20, 15))
Check("playing: fast flick moves its turn, then eases back to play speed", pf.dist >= 20 * D && pf.stop < SPINDOWN_MS, Round(pf.dist) " / " pf.stop)
GlideStop(), Push(-1, 1, "rb", 0)
Check("playing: backward click is not floored (hand pulls back)", glideV < 0 && Abs(glideV) < glidePlayV, Round(glideV, 4))
glidePlayV := 0.0
; VirtualDJ's filtered send (SmoothTick). Ticks every 2 ms, as Drain does.
SimV(clicks) {
    GlideStop()
    t := 0.0, k := 1, sum := 0, peak := 0, first := "", sends := [], last := clicks[clicks.Length][1]
    while (t < 5000) {
        while (k <= clicks.Length && clicks[k][1] <= t)
            Push(clicks[k][2], clicks[k][3], "vdj", clicks[k][1]), k++
        if (k > 1 && GlideMoving()) {
            u := GlideTick(t), sum += u, peak := Max(peak, Abs(u)), sends.Push(u)
            if (u != 0 && first = "")
                first := u
        } else if (k > clicks.Length)
            break
        t += 2
    }
    return {sum: sum, peak: peak, first: first, sends: sends, end: t - last}
}
S := 9.6, one := SUBSTEPS * S
v := SimV(Even(20, 60, 1, S))
Check("vdj: slow clicks move the exact distance", Abs(v.sum - 20 * one) <= 1, Round(v.sum) " / " Round(20 * one))
Check("vdj: speed curves up, no jump on the first send", Abs(v.first) <= 2, v.first)
sc := []
loop 6 {
    i := A_Index - 1
    loop 4
        sc.Push([(i * 8 + A_Index - 1) * 60, 1, S])
    loop 4
        sc.Push([(i * 8 + 4 + A_Index - 1) * 60, -1, S])
}
v := SimV(sc)
Check("vdj: back and forth returns to the start within a third of a click", Abs(v.sum) <= one / 3, v.sum)
v := SimV(Even(40, 5, 1, 100))
Check("vdj: speed limit holds on a violent spin", v.peak <= VDJ_MAX_V * 2 + 1, v.peak)
glidePlayV := VDJ_PLAY_V := 0.56, touching := true   ; a back pull on a playing record: hand on it
v := SimV([[0, -1, S]])
head := 0
loop 5
    head += v.sends[A_Index]
Check("vdj playing: a back click grabs from rest, no forward bump", head <= 0, head)
tail := 0, n := v.sends.Length
loop 5
    tail += v.sends[n - A_Index + 1]
Check("vdj playing: back at play speed when the hand lifts", Abs(tail - 10 * VDJ_PLAY_V) <= 2, tail)
Check("vdj playing: the hand lifts soon after the click is covered", v.end < 500, v.end)
touching := false
glidePlayV := 0.0
; raw: each step goes out at once, VirtualDJ in chunks of VDJ_RAW_CHUNK
JOG_RAW := true
GlideStop(), Push(1, 9.6, "vdj", 0)
r := [], tot := 0
while GlideMoving()
    u := GlideTick(), r.Push(u), tot += u
Check("raw vdj: one step sent whole and at once, in chunks", tot = Integer(SUBSTEPS * 9.6) && r[1] = Min(VDJ_RAW_CHUNK, Integer(SUBSTEPS * 9.6)) && r.Length = Ceil(Integer(SUBSTEPS * 9.6) / VDJ_RAW_CHUNK), tot " in " r.Length)
GlideStop(), Push(-1, 1, "rb", 0)
Check("raw rb: one message per step", GlideTick() = -SUBSTEPS && !GlideMoving())
GlideStop(), Push(1, 9.6, "vdj", 0), Push(-1, 9.6, "vdj", 1)
Check("raw: back and forth cancels exactly", !GlideMoving())
; hand lifted (Ctrl+knob browse): a stopped playing glide must not feed play speed
glidePlayV := 0.56, touching := false
GlideStop(), Push(1, 9.6, "vdj", 0), GlideStop()
lifted := 0
loop 50
    lifted += Abs(GlideTick(A_Index * 2)) + (GlideMoving() ? 1000 : 0)
Check("hand lifted: no feed after a stop", lifted = 0, lifted)
glidePlayV := 0.0
; another keyboard: a 24-click knob turned once a second (one click every 42 ms)
; must spin on like the AULA does; with the AULA's rate it never threw
JOG_RAW := false, base := THROW_RATE
oneTurn := Sim(Even(12, 1000 / 24))
THROW_RATE := base * 24 / 46   ; what the script sets for knobSteps=24
scaled := Sim(Even(12, 1000 / 24))
THROW_RATE := base
Check("24-click knob, 1 turn/s: spins on once knobSteps is set (and not before)", scaled.stop > 300 && oneTurn.stop < 200, oneTurn.stop " -> " scaled.stop)
FileAppend(out "fails=" fails "`n", "*")
ExitApp(fails ? 1 : 0)
