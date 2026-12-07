$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\app\setup.ps1"
$script:fail = 0
function Assert($cond, $msg) {
    if ($cond) { Write-Host "PASS $msg" } else { Write-Host "FAIL $msg" -ForegroundColor Red; $script:fail++ }
}

# --- Add-LoopMidiPorts (temp key, never the real one) ---
$key = 'HKCU:\Software\DJKitTest\Ports'
Remove-Item 'HKCU:\Software\DJKitTest' -Recurse -ErrorAction SilentlyContinue
$added = Add-LoopMidiPorts $key @('PIONEER DDJ-SX', 'VDJ Port')
Assert ($added.Count -eq 2) 'ports: both added on empty key'
Assert ((Get-ItemProperty $key).'VDJ Port' -eq 1) 'ports: DWORD value 1'
Assert ((Get-Item $key).GetValueKind('VDJ Port') -eq 'DWord') 'ports: kind DWord'
New-ItemProperty $key -Name 'Other' -Value 1 -PropertyType DWord | Out-Null
$added = Add-LoopMidiPorts $key @('PIONEER DDJ-SX', 'VDJ Port')
Assert ($added.Count -eq 0) 'ports: second run adds nothing'
Assert ((Get-ItemProperty $key).Other -eq 1) 'ports: foreign port kept'
Remove-Item 'HKCU:\Software\DJKitTest' -Recurse

# --- Update-VdjSettingsText ---
$nl = "`r`n"
$base = "<a>$nl`t<controllers>$nl`t`t<controllersCustomization>$nl`t`t`t<controller name=`"KEYBOARD`" mapper=`"KEYBOARD - Hozk`" />$nl`t`t</controllersCustomization>$nl`t</controllers>$nl</a>$nl"
$out = Update-VdjSettingsText $base
Assert ($out -match '<controller name="DDJSX" mapper="ignore" />') 'vdj: DDJSX inserted'
Assert ($out -match '<controller name="SIMPLE_MIDI_0_0" mapper="SIMPLE_MIDI_0_0 - Hozk Deck" deck="default" midiclockoutput="no" />') 'vdj: SIMPLE_MIDI inserted'
Assert ($out.Contains('<controller name="KEYBOARD" mapper="KEYBOARD - Hozk" />')) 'vdj: keyboard entry kept'
Assert ((Update-VdjSettingsText $out) -ceq $out) 'vdj: idempotent'

$attr = $base.Replace('<controller name="KEYBOARD"', '<controller name="SIMPLE_MIDI_0_0" mapper="SIMPLE_MIDI_0_0 - " deck="default" midiclockoutput="yes" />' + $nl + "`t`t`t" + '<controller name="DDJSX" mapper="DDJ-SX" miditoeffect="1835103092" />' + $nl + "`t`t`t" + '<controller name="KEYBOARD"')
$out = Update-VdjSettingsText $attr
Assert ($out -match '<controller name="SIMPLE_MIDI_0_0" mapper="SIMPLE_MIDI_0_0 - Hozk Deck" deck="default" midiclockoutput="no" />') 'vdj: SIMPLE_MIDI attrs fixed in place'
Assert ($out -match '<controller name="DDJSX" mapper="ignore" miditoeffect="1835103092" />') 'vdj: DDJSX mapper fixed, extra attr kept'
Assert (([regex]::Matches($out, 'name="DDJSX"')).Count -eq 1) 'vdj: no duplicate DDJSX'

$self = "<a>$nl`t<controllers>$nl`t`t<controllersCustomization />$nl`t</controllers>$nl</a>$nl"
$out = Update-VdjSettingsText $self
# each insert goes right after the opening tag, so SIMPLE_MIDI (inserted last) ends up first
Assert ($out -match '<controllersCustomization>\r\n\t\t\t<controller name="SIMPLE_MIDI_0_0"') 'vdj: self-closing expanded'
Assert ($out -match '<controller name="DDJSX" mapper="ignore" />') 'vdj: self-closing gets DDJSX'
Assert ($out -match '</controllersCustomization>') 'vdj: self-closing gets end tag'

# open tag sharing a line with its first child (I1)
$same = "<a>$nl`t`t<controllersCustomization><controller name=`"KEYBOARD`" mapper=`"K`" />$nl`t`t</controllersCustomization>$nl</a>$nl"
$out = Update-VdjSettingsText $same
Assert ($out -match '<controller name="DDJSX" mapper="ignore" />') 'vdj: same-line open tag still gets DDJSX'
Assert ($out.Contains('<controller name="KEYBOARD" mapper="K" />')) 'vdj: same-line keyboard entry kept'

# --- Invoke-VdjStep: never throws, reports plainly (I1, I2) ---
$tmp2 = Join-Path $env:TEMP ("djkit-" + [guid]::NewGuid())
New-Item -ItemType Directory $tmp2, (Join-Path $tmp2 'Mappers') | Out-Null
[IO.File]::WriteAllText((Join-Path $tmp2 'settings.xml'), "<a>$nl</a>$nl", (New-Object Text.UTF8Encoding $false))
$msg = $null; $threw = $false
try { $msg = Invoke-VdjStep $tmp2 } catch { $threw = $true }
Assert (-not $threw) 'vdjstep: unrecognised settings does not throw'
Assert ($msg -match 'not recognised') 'vdjstep: unrecognised settings reported'
$ro = Join-Path $tmp2 'settings.xml'
[IO.File]::WriteAllText($ro, $base, (New-Object Text.UTF8Encoding $false))
Set-ItemProperty $ro -Name IsReadOnly -Value $true
$msg = $null; $threw = $false
try { $msg = Invoke-VdjStep $tmp2 } catch { $threw = $true }
Assert (-not $threw) 'vdjstep: read-only settings does not throw'
Assert ($msg -notmatch 'backup saved') 'vdjstep: no false success on write failure'
Assert ($msg -match 'could not') 'vdjstep: write failure reported'
Set-ItemProperty $ro -Name IsReadOnly -Value $false
Remove-Item $tmp2 -Recurse -Force

# --- Update-VdjSettings (file, backup only on change) ---
$tmp = Join-Path $env:TEMP ("djkit-" + [guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
$f = Join-Path $tmp 'settings.xml'
[IO.File]::WriteAllText($f, $base, (New-Object Text.UTF8Encoding $false))
Assert ((Update-VdjSettings $f) -eq $true) 'vdjfile: changed first time'
Assert ((Get-ChildItem $tmp -Filter 'settings.xml.djkit-*.bak').Count -eq 1) 'vdjfile: one backup'
$bytes = [IO.File]::ReadAllBytes($f)
Assert (-not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB)) 'vdjfile: no BOM added'
Assert ((Update-VdjSettings $f) -eq $false) 'vdjfile: unchanged second time'
Assert ((Get-ChildItem $tmp -Filter 'settings.xml.djkit-*.bak').Count -eq 1) 'vdjfile: still one backup'

# --- Copy-VdjMappers ---
$src = Join-Path $tmp 'src'; $dst = Join-Path $tmp 'dst'
New-Item -ItemType Directory $src, $dst | Out-Null
Set-Content (Join-Path $src 'A.xml') 'new'
Set-Content (Join-Path $src 'B.xml') 'new'
Set-Content (Join-Path $dst 'B.xml') 'mine'
$copied = Copy-VdjMappers $src $dst
Assert (($copied -join ',') -eq 'A.xml') 'mappers: only missing copied'
Assert ((Get-Content (Join-Path $dst 'B.xml')) -eq 'mine') 'mappers: existing not overwritten'
Remove-Item $tmp -Recurse

# --- Test-IsKnobScript ---
Assert (Test-IsKnobScript '"C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" /restart /script "E:\VDJ Setup\knob_to_midi.ahk"') 'knob: old VDJ script'
Assert (Test-IsKnobScript '"E:\DJ Kit\app\AutoHotkey64.exe" "E:\DJ Kit\app\knob_to_rekordbox.ahk"') 'knob: kit script'
Assert (-not (Test-IsKnobScript '"C:\x\AutoHotkey64.exe" "C:\x\other.ahk"')) 'knob: unrelated script ignored'
Assert (-not (Test-IsKnobScript $null)) 'knob: null safe'

if ($script:fail) { Write-Host "$script:fail FAILED" -ForegroundColor Red; exit 1 } else { Write-Host 'ALL PASS'; exit 0 }
