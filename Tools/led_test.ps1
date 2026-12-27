param([string]$Port = "COM6", [int]$Rounds = 3, [int]$HoldSeconds = 5, [switch]$CheckOnly, [switch]$Silent)
# RELAY LED TEST. First run it with the 220 V plug OUT. If it passes, run it again
# with 220 V in (the fan and lamp make noise only then) and hands off the wiring.
# An ACK only proves that the board understood the command. The relay LEDs show
# what the relay really does, so a person has to watch them.
# The laptop says every step aloud: "Lamp on", "All off", ...
#   -CheckOnly : only asks the board for its state, switches nothing
$ErrorActionPreference = 'Stop'
$voice = $null
if (-not $Silent -and -not $CheckOnly) { try { Add-Type -AssemblyName System.Speech; $voice = New-Object System.Speech.Synthesis.SpeechSynthesizer } catch { } }
function Say([string]$t, [string]$spoken = '') { Write-Host ("{0:HH:mm:ss}  {1}" -f (Get-Date), $t); if ($voice -and $spoken) { $voice.Speak($spoken) } }

$sp = New-Object System.IO.Ports.SerialPort $Port, 9600, 'None', 8, 'One'
function Ask([string]$cmd, [string]$want) {
    for ($a = 1; $a -le 4; $a++) {
        [void]$sp.ReadExisting()
        $sp.Write("`n"); Start-Sleep -Milliseconds 100      # empty line first, then the command
        $sp.Write("$cmd`n")
        $got = ''; $end = (Get-Date).AddMilliseconds(1200)
        while ((Get-Date) -lt $end) { $got += $sp.ReadExisting(); if ($got -match $want) { return $got }; Start-Sleep -Milliseconds 20 }
    }
    return $null
}
function Set-Both([int]$lamp, [int]$plug) {
    $a = Ask "LAMP:$lamp" "ACK:LAMP:$lamp"; $b = Ask "PLUG:$plug" "ACK:PLUG:$plug"
    if (-not $a -or -not $b) { Say "      NO ANSWER from the board for this step" "No answer" }
}

for ($t = 1; $t -le 3 -and -not $sp.IsOpen; $t++) { try { $sp.Open() } catch { Say "Could not open $Port (try $t)" } }
if (-not $sp.IsOpen) { Say "No connection. Is the phone's Bluetooth off?"; exit 2 }
try {
    Start-Sleep -Milliseconds 1500
    $s = Ask 'STATUS?' 'ALARM:[01]'
    if (-not $s) { Say "The board does not answer."; exit 3 }
    Say ("Board says: " + (($s -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^(LAMP|PLUG|DOOR|TEMP|ALARM):' }) -join '  '))
    if ($CheckOnly) { exit 0 }
    $steps = @(
        @(1, 0, 'LAMP on          -> only the lamp LED lit', 'Lamp on'),
        @(0, 0, 'ALL OFF          -> both LEDs fully dark', 'All off'),
        @(0, 1, 'PLUG on          -> only the plug LED lit', 'Plug on'),
        @(0, 0, 'ALL OFF          -> both LEDs fully dark', 'All off'),
        @(1, 1, 'LAMP and PLUG on -> both LEDs lit', 'Both on'),
        @(0, 0, 'ALL OFF          -> both LEDs fully dark', 'All off')
    )
    for ($r = 1; $r -le $Rounds; $r++) {
        Say "--- Round $r of $Rounds ---" "Round $r"
        foreach ($x in $steps) { Set-Both $x[0] $x[1]; Say $x[2] $x[3]; Start-Sleep -Seconds $HoldSeconds }
    }
}
finally {
    if ($sp.IsOpen) {
        if (-not $CheckOnly) { Set-Both 0 0; Say "Both relays were told OFF. Watch 20 s more: nothing may switch on by itself." "All off. Keep watching"; Start-Sleep -Seconds 20; Say "Finished." "Finished" }
        $sp.Close()
    }
}
