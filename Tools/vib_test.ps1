param([string]$Port = "COM6", [int]$Knocks = 5, [int]$CalmSeconds = 20, [switch]$CalmOnly, [switch]$Silent)
# VIBRATION SENSOR TEST. It never switches a relay, so run it with the 220 V plug OUT.
# 1. Calm: nobody touches the panel. No VIB:1 may arrive.
# 2. Knocks: the laptop says "Knock" each time. Every knock must give one VIB:1.
#   -CalmOnly : only part 1
$ErrorActionPreference = 'Stop'
$voice = $null
if (-not $Silent) { try { Add-Type -AssemblyName System.Speech; $voice = New-Object System.Speech.Synthesis.SpeechSynthesizer } catch { } }
function Say([string]$t, [string]$spoken = '') { Write-Host ("{0:HH:mm:ss}  {1}" -f (Get-Date), $t); if ($voice -and $spoken) { $voice.Speak($spoken) } }

$sp = New-Object System.IO.Ports.SerialPort $Port, 9600, 'None', 8, 'One'
$script:rest = ''          # the unfinished line
$script:temps = 0

# Reads for the given time. Returns how many VIB:1 lines arrived, and shows
# every line except TEMP (those are only counted: one per second = link is fine).
function Listen([double]$seconds) {
    $vib = 0; $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        $script:rest += $sp.ReadExisting()
        while (($i = $script:rest.IndexOf("`n")) -ge 0) {
            $line = $script:rest.Substring(0, $i).Trim(); $script:rest = $script:rest.Substring($i + 1)
            if ($line -like 'TEMP:*') { $script:temps++ }
            elseif ($line -and $line -ne 'ERR:') { Write-Host ("{0:HH:mm:ss.fff}     <- {1}" -f (Get-Date), $line) }
            if ($line -eq 'VIB:1') { $vib++ }
        }
        Start-Sleep -Milliseconds 20
    }
    return $vib
}

for ($t = 1; $t -le 3 -and -not $sp.IsOpen; $t++) { try { $sp.Open() } catch { Say "Could not open $Port (try $t)" } }
if (-not $sp.IsOpen) { Say "No connection. Is the phone's Bluetooth off? Is the 5 V supply on?"; exit 2 }
try {
    [void](Listen 1.5)
    $sp.Write("`n"); Start-Sleep -Milliseconds 100; $sp.Write("STATUS?`n")
    [void](Listen 1.5)

    Say "CALM: nobody touches the panel for $CalmSeconds s" "Do not touch the panel"
    [void](Listen 4)                      # let the last movement die out
    $script:temps = 0
    $calm = Listen $CalmSeconds
    Say "Calm result: $calm false alarms (must be 0), $($script:temps) temperatures in $CalmSeconds s"
    if ($CalmOnly) { exit 0 }

    $good = 0
    for ($k = 1; $k -le $Knocks; $k++) {
        Say "KNOCK $k of $Knocks now, once" "Knock"
        $n = Listen 3
        if ($n -eq 1) { $good++ }
        Say "    VIB:1 received: $n (should be 1)" "Wait"
        $n = Listen 5                     # more than 3 s calm, so the board is ready again
        if ($n -gt 0) { Say "    $n more while waiting" }
    }
    Say "RESULT: $good of $Knocks knocks gave exactly one alert" "Finished. $good of $Knocks"
}
finally { if ($sp.IsOpen) { $sp.Close() } }
