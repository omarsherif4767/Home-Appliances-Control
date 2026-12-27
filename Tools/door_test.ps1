param([string]$Port = "COM6", [int]$Rounds = 2, [int]$Seconds = 8, [switch]$Wire, [string]$Before = '', [string]$After = '', [switch]$Silent)
# DOOR SENSOR TEST. It never switches a relay, so run it with the 220 V plug OUT.
# Shows what the board reports while the magnet is moved:
#   magnet AWAY from the reed switch -> one DOOR:OPEN, and STATUS? says OPEN
#   magnet BACK at the reed switch   -> one DOOR:CLOSED, and STATUS? says CLOSED
# The laptop says "Magnet away" / "Magnet back" at each step.
#   -Wire : instead of the magnet, pull the reed wire off PA4 and put it back.
#           With the wire off, the pull-up alone must give DOOR:OPEN. If it
#           does, the board is fine and the reed switch side holds PA4 low.
#   -Before "..." : something to do before the rounds (said aloud, then 12 s)
#   -After  "..." : something to do after the rounds (said aloud)
# The phone must be disconnected from the HC-05 (only one connection at a time).
$ErrorActionPreference = 'Stop'
$voice = $null
if (-not $Silent) { try { Add-Type -AssemblyName System.Speech; $voice = New-Object System.Speech.Synthesis.SpeechSynthesizer } catch { } }
function Say([string]$t, [string]$spoken = '') { Write-Host ("{0:HH:mm:ss}  {1}" -f (Get-Date), $t); if ($voice -and $spoken) { $voice.Speak($spoken) } }

$sp = New-Object System.IO.Ports.SerialPort $Port, 9600, 'None', 8, 'One'
$script:rest = ''      # the unfinished line
$script:door = ''      # last DOOR line seen
$script:temps = 0
if ($Wire) {
    $away = @('PULL the reed wire off PA4 (let its end touch nothing)', 'Pull the wire off')
    $back = @('PUT the reed wire back on PA4', 'Put the wire back')
} else {
    $away = @('MAGNET AWAY from the reed switch', 'Magnet away')
    $back = @('MAGNET BACK at the reed switch', 'Magnet back')
}

# Reads for the given time and shows every line except TEMP (only counted).
# Returns the DOOR lines that arrived.
function Listen([double]$seconds) {
    $seen = @(); $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        $script:rest += $sp.ReadExisting()
        while (($i = $script:rest.IndexOf("`n")) -ge 0) {
            $line = $script:rest.Substring(0, $i).Trim(); $script:rest = $script:rest.Substring($i + 1)
            if ($line -like 'TEMP:*') { $script:temps++ }
            elseif ($line -and $line -ne 'ERR:') { Write-Host ("{0:HH:mm:ss.fff}     <- {1}" -f (Get-Date), $line) }
            if ($line -like 'DOOR:*') { $seen += $line; $script:door = $line }
        }
        Start-Sleep -Milliseconds 20
    }
    return ,$seen
}

# Asks the board for its state; returns the DOOR line of the answer.
function Status {
    $sp.Write("`n"); Start-Sleep -Milliseconds 100; $sp.Write("STATUS?`n")
    $lines = Listen 1.5
    if ($lines.Count -gt 0) { return $lines[-1] } else { return '(no DOOR line)' }
}

for ($t = 1; $t -le 3 -and -not $sp.IsOpen; $t++) { try { $sp.Open() } catch { Say "Could not open $Port (try $t)" } }
if (-not $sp.IsOpen) { Say "No connection. Is the phone disconnected from the HC-05? Is the board powered?"; exit 2 }
try {
    [void](Listen 1.5)
    Say "Start: the board says $(Status)"
    if ($Before) {
        Say "FIRST: $Before" $Before
        [void](Listen 12)
        Say "    now the board says $(Status)"
    }
    $good = 0
    for ($r = 1; $r -le $Rounds; $r++) {
        Say "ROUND $r - $($away[0]) now" $away[1]
        $got = Listen $Seconds
        $now = Status
        $ok = ($got -contains 'DOOR:OPEN') -and ($now -eq 'DOOR:OPEN')
        Say ("    sent by itself: {0}   STATUS? says: {1}   {2}" -f ($(if ($got.Count) { $got -join ', ' } else { 'nothing' })), $now, $(if ($ok) { 'OK' } else { 'WRONG' }))
        if ($ok) { $good++ }

        Say "ROUND $r - $($back[0]) now" $back[1]
        $got = Listen $Seconds
        $now = Status
        $ok = ($got -contains 'DOOR:CLOSED') -and ($now -eq 'DOOR:CLOSED')
        Say ("    sent by itself: {0}   STATUS? says: {1}   {2}" -f ($(if ($got.Count) { $got -join ', ' } else { 'nothing' })), $now, $(if ($ok) { 'OK' } else { 'WRONG' }))
        if ($ok) { $good++ }
    }
    Say "RESULT: $good of $(2 * $Rounds) steps right; $($script:temps) temperatures received" "Finished. $good of $(2 * $Rounds) right"
    if ($After) { Say "LAST: $After" $After }
}
finally { if ($sp.IsOpen) { $sp.Close() } }
