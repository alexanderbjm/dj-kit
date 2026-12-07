# DJ Kit setup. Dot-source for the functions; run with -Start or -Stop.
param([switch]$Start, [switch]$Stop)

$KitRoot  = Split-Path $PSScriptRoot -Parent
$PortsKey = 'HKCU:\Software\Tobias Erichsen\loopMIDI\Ports'
$PortNames = @('PIONEER DDJ-SX', 'VDJ Port')
$Engine    = 'ahk'      # 'ahk' = the AutoHotkey script (proven); 'native' = knob_native.exe (experimental)

function Find-LoopMidi {
    $candidates = @(
        ${env:ProgramFiles(x86)},
        $env:ProgramFiles,
        'C:\Program Files (x86)',
        'C:\Program Files'
    )
    foreach ($base in $candidates) {
        if (-not $base) { continue }
        $p = Join-Path $base 'Tobias Erichsen\loopMIDI\loopMIDI.exe'
        if (Test-Path $p) { return $p }
    }
    return $null
}

function Add-LoopMidiPorts([string]$Key, [string[]]$Names) {
    if (-not (Test-Path $Key)) { New-Item $Key -Force | Out-Null }
    $have = (Get-Item $Key).GetValueNames()
    $added = @()
    foreach ($n in $Names) {
        if ($have -notcontains $n) {
            New-ItemProperty $Key -Name $n -Value 1 -PropertyType DWord | Out-Null
            $added += $n
        }
    }
    return ,$added
}

function Get-VdjHome {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    foreach ($d in @((Join-Path $env:LOCALAPPDATA 'VirtualDJ'), (Join-Path $docs 'VirtualDJ'))) {
        if (Test-Path (Join-Path $d 'settings.xml')) { return $d }
    }
    return $null
}

function Copy-VdjMappers([string]$Source, [string]$Dest) {
    if (-not (Test-Path $Dest)) { New-Item -ItemType Directory $Dest | Out-Null }
    $copied = @()
    foreach ($f in Get-ChildItem $Source -Filter '*.xml') {
        $target = Join-Path $Dest $f.Name
        if (-not (Test-Path $target)) {
            Copy-Item $f.FullName $target
            $copied += $f.Name
        }
    }
    return ,$copied
}

# Set attribute $name="$value" on one element string; add it if missing.
function Set-XmlAttr([string]$el, [string]$name, [string]$value) {
    $re = '\b' + $name + '="[^"]*"'
    if ($el -match $re) { return [regex]::Replace($el, $re, "$name=`"$value`"") }
    return $el -replace '\s*/>$', " $name=`"$value`" />"
}

function Update-VdjSettingsText([string]$Text) {
    # Fresh installs may have a self-closing block; expand it.
    $m = [regex]::Match($Text, '(?m)^([ \t]*)<controllersCustomization\s*/>')
    if ($m.Success) {
        $ind = $m.Groups[1].Value
        $Text = $Text.Remove($m.Index, $m.Length).Insert($m.Index, "$ind<controllersCustomization>`r`n$ind</controllersCustomization>")
    }
    $wanted = [ordered]@{
        'DDJSX'           = @{ mapper = 'ignore' }
        'SIMPLE_MIDI_0_0' = [ordered]@{ mapper = 'SIMPLE_MIDI_0_0 - Hozk Deck'; midiclockoutput = 'no' }
    }
    $fresh = @{
        'DDJSX'           = '<controller name="DDJSX" mapper="ignore" />'
        'SIMPLE_MIDI_0_0' = '<controller name="SIMPLE_MIDI_0_0" mapper="SIMPLE_MIDI_0_0 - Hozk Deck" deck="default" midiclockoutput="no" />'
    }
    foreach ($name in $wanted.Keys) {
        $em = [regex]::Match($Text, '<controller name="' + [regex]::Escape($name) + '"[^>]*/>')
        if ($em.Success) {
            $el = $em.Value
            foreach ($a in $wanted[$name].Keys) { $el = Set-XmlAttr $el $a $wanted[$name][$a] }
            $Text = $Text.Remove($em.Index, $em.Length).Insert($em.Index, $el)
        } else {
            $open = [regex]::Match($Text, '(?m)^([ \t]*)<controllersCustomization>')
            if (-not $open.Success) { throw 'controllersCustomization not found in settings.xml' }
            $ind = $open.Groups[1].Value + "`t"
            $at = $open.Index + $open.Length
            $Text = $Text.Insert($at, "`r`n$ind$($fresh[$name])")
        }
    }
    return $Text
}

function Update-VdjSettings([string]$Path) {
    $old = [IO.File]::ReadAllText($Path)
    $new = Update-VdjSettingsText $old
    if ($new -ceq $old) { return $false }
    Copy-Item $Path ($Path + '.djkit-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bak') -ErrorAction Stop
    [IO.File]::WriteAllText($Path, $new, (New-Object Text.UTF8Encoding $false))
    return $true
}

# The VirtualDJ step of START, as one plain-language line. Never throws:
# a VirtualDJ problem must not stop the knob script from starting.
function Invoke-VdjStep([string]$VdjHome) {
    try {
        $c = Copy-VdjMappers (Join-Path $KitRoot 'virtualdj\Mappers') (Join-Path $VdjHome 'Mappers')
        $note = ''
        if ($c.Count) { $note = ' Mappers added: ' + ($c -join ', ') + '.' }
    } catch {
        return 'VirtualDJ: could not copy the mappers (' + $_.Exception.Message + ').'
    }
    $f = Join-Path $VdjHome 'settings.xml'
    try { $text = [IO.File]::ReadAllText($f); [void](Update-VdjSettingsText $text) }
    catch { return 'VirtualDJ settings not recognised, left unchanged.' + $note }
    try {
        if (Update-VdjSettings $f) { return 'VirtualDJ: DDJ-SX ignored, knob mapper set, MIDI clock off (backup saved).' + $note }
        return 'VirtualDJ ready.' + $note
    } catch {
        return 'VirtualDJ: could not save settings (' + $_.Exception.Message + '), left unchanged.' + $note
    }
}

function Test-IsKnobScript([string]$CommandLine) {
    if (-not $CommandLine) { return $false }
    return $CommandLine -match 'knob_to_(rekordbox|midi)\.ahk'
}

function Stop-KnobScripts {
    $n = 0
    foreach ($p in Get-CimInstance Win32_Process -Filter "Name LIKE 'AutoHotkey%'") {
        if (Test-IsKnobScript $p.CommandLine) {
            # Close it politely first: the script's OnExit lets go of VirtualDJ (platter,
            # crossfader, stems) and writes unsaved settings. -Force skipped all of that.
            & taskkill.exe /pid $p.ProcessId 2>$null | Out-Null
            try { Wait-Process -Id $p.ProcessId -Timeout 3 -ErrorAction Stop }
            catch { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
            $n++
        }
    }
    foreach ($p in Get-Process knob_native -ErrorAction SilentlyContinue) {
        Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
        $n++
    }
    return $n
}

function Say([string]$m, [string]$c = 'Gray') { Write-Host $m -ForegroundColor $c }

function Get-MidiOutNames {
    if (-not ('DJKit.Midi' -as [type])) {
        Add-Type -Namespace DJKit -Name Midi -MemberDefinition @'
[DllImport("winmm.dll")] public static extern int midiOutGetNumDevs();
[DllImport("winmm.dll", CharSet = CharSet.Unicode)] public static extern int midiOutGetDevCapsW(IntPtr id, byte[] caps, int size);
'@
    }
    $names = @()
    for ($i = 0; $i -lt [DJKit.Midi]::midiOutGetNumDevs(); $i++) {
        $buf = New-Object byte[] 84
        for ($z = 0; $z -lt $buf.Length; $z++) { $buf[$z] = 0 }
        [void][DJKit.Midi]::midiOutGetDevCapsW([IntPtr]$i, $buf, 84)
        $raw = [Text.Encoding]::Unicode.GetString($buf, 8, 64)
        $name = ($raw -split [char]0)[0]
        $names += $name.Trim()
    }
    return $names
}

function Invoke-Start {
    Say '== DJ Kit ==' 'Cyan'
    # 1. loopMIDI
    $exe = Find-LoopMidi
    if (-not $exe) {
        Say 'loopMIDI is not installed. Installing (Windows will ask for admin)...' 'Yellow'
        $setup = Join-Path $KitRoot 'installers\loopMIDISetup.exe'
        if (-not (Test-Path $setup)) {   # not in the GitHub copy: get it from its maker
            Say 'loopMIDI is needed. Opening its download page: install it, then run START again.' 'Yellow'
            Start-Process 'https://www.tobias-erichsen.de/software/loopmidi.html'
            return 1
        }
        try { Start-Process $setup -Wait } catch {}
        $exe = Find-LoopMidi
        if (-not $exe) { Say 'loopMIDI install cancelled or failed - run START again.' 'Red'; return 1 }
    }
    # 2. ports
    $added = Add-LoopMidiPorts $PortsKey $PortNames
    if ($added.Count) { Say ('Added loopMIDI ports: ' + ($added -join ', ')) }
    # 3. loopMIDI running, ports visible
    # Always restart loopMIDI so ports registered in HKCU are loaded.
    # (Ports may exist in the registry but not as MIDI devices if loopMIDI
    #  was running before they were added.)
    $running = Get-Process loopMIDI -ErrorAction SilentlyContinue
    if ($running) {
        Say 'Restarting loopMIDI to load the ports...'
        $running | Stop-Process -Force; Start-Sleep -Seconds 2; $running = $null
    }
    if (-not $running) { Start-Process $exe -WindowStyle Minimized }
    $ok = $false
    for ($i = 0; $i -lt 20; $i++) {
        $outs = Get-MidiOutNames
        $missing = @($PortNames | Where-Object { $n = $_; -not ($outs | Where-Object { $_ -eq $n }) })
        if ($missing.Count -eq 0) { $ok = $true; break }
        Start-Sleep -Milliseconds 500
    }
    if (-not $ok) { 
        Say 'loopMIDI ports did not appear within 10 s.' 'Red'
        Say 'loopMIDI needs ports added manually: open loopMIDI, type "PIONEER DDJ-SX", click +, then "VDJ Port", click +.' 'Yellow'
        Say 'Or run setup manually: loopMIDI.exe -> add ports -> restart START.cmd.' 'Yellow'
        return 1 
    }
    Say 'loopMIDI ports ready.' 'Green'
    # 4. VirtualDJ
    $vdj = Get-VdjHome
    if ($vdj) {
        if (Get-Process virtualdj, virtualdj8 -ErrorAction SilentlyContinue) {
            Say 'VirtualDJ is open: close it and run START again to set it up (continuing).' 'Yellow'
        } else {
            $m = Invoke-VdjStep $vdj
            $color = 'Green'
            if ($m -match 'could not|not recognised') { $color = 'Yellow' }
            Say $m $color
        }
    }
    # 5-6. knob engine. knob_native.exe by default (faster, no AHK dependency
    # on the host PC); $Engine = 'ahk' at the top switches to the AHK script.
    $n = Stop-KnobScripts
    if ($n) { Say "Stopped $n old knob script(s)." }
    if ($Engine -eq 'ahk') {
        Start-Process (Join-Path $PSScriptRoot 'AutoHotkey64.exe') -ArgumentList ('"' + (Join-Path $PSScriptRoot 'knob_to_rekordbox.ahk') + '"') -WorkingDirectory $PSScriptRoot
    } else {
        Start-Process (Join-Path $PSScriptRoot 'knob_native.exe') -WorkingDirectory $PSScriptRoot
    }
    $engineName = if ($Engine -eq 'ahk') { 'ahk' } else { 'native' }
    Say ("Knob engine '" + $engineName + "' running. Ready!") 'Green'
    Say 'First time on this PC? See README.txt (rekordbox MIDI import).'
    return 0
}

if ($Start) { exit (Invoke-Start) }
if ($Stop)  { $n = Stop-KnobScripts; Say "Stopped $n knob script(s)."; exit 0 }



