#Requires AutoHotkey v2
#NoTrayIcon
; Writes knob.ini for the knob script in its own process: the first write to
; the USB after it idles takes ~1.3 s (measured 2026-12-07), which froze the
; knob and delayed the 1 2 3 switch while the script waited on it.
; save_ini.ahk <ini> <section> <key> <value> [<section> <key> <value> ...]
Loop (A_Args.Length - 1) // 3
    IniWrite(A_Args[A_Index * 3 + 1], A_Args[1], A_Args[A_Index * 3 - 1], A_Args[A_Index * 3])
