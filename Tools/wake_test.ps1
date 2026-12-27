param([string]$Port = "COM6", [int]$Rounds = 3)
# 220 V TEST: switches the lamp and the plug. Hands off the wiring.
# Question: is the FIRST command after a relay switch the one that gets lost, and
# does an empty line sent just before it ("wake-up") save it?
#   direct : 3 s quiet, then the command
#   wake-up: 3 s quiet, then an empty line, 60 ms pause, then the command
$ErrorActionPreference = 'Stop'
$log = Join-Path $PSScriptRoot ("wake_test_{0:yyyyMMdd_HHmm}.txt" -f (Get-Date))
function Say([string]$t) { $l = "{0:HH:mm:ss.fff}  {1}" -f (Get-Date), $t; Write-Host $l; Add-Content -Path $log -Value $l }

$sp = New-Object System.IO.Ports.SerialPort $Port, 9600, 'None', 8, 'One'
$script:buf = ''
$script:lines = New-Object System.Collections.ArrayList
function Pump {
    $script:buf += $sp.ReadExisting()
    while (($i = $script:buf.IndexOf("`n")) -ge 0) {
        $l = $script:buf.Substring(0, $i).TrimEnd("`r")
        $script:buf = $script:buf.Substring($i + 1)
        [void]$script:lines.Add($l)
        if ($l -notmatch '^(TEMP:-?\d+\.\d|LAMP:[01]|PLUG:[01]|DOOR:(OPEN|CLOSED)|ALARM:[01])$') { Say "      <- $l" }
    }
}
function Listen([int]$ms) { $end = (Get-Date).AddMilliseconds($ms); while ((Get-Date) -lt $end) { Pump; Start-Sleep -Milliseconds 10 } }
function Try-Send([string]$cmd) {
    $script:lines.Clear()
    $sp.Write("$cmd`n")
    $end = (Get-Date).AddMilliseconds(1200)
    while ((Get-Date) -lt $end) { Pump; if ($script:lines -contains "ACK:$cmd") { return $true }; Start-Sleep -Milliseconds 10 }
    return $false
}
function Send-Sure([string]$cmd) { for ($a = 1; $a -le 5; $a++) { if (Try-Send $cmd) { return $a } }; return 0 }

$score = @{ 'direct' = @(0, 0); 'wake-up' = @(0, 0) }
$resendOk = 0; $resends = 0
for ($t = 1; $t -le 3 -and -not $sp.IsOpen; $t++) { try { $sp.Open() } catch { Say "Could not open $Port (try $t)" } }
if (-not $sp.IsOpen) { Say "RESULT: no connection. Is the phone's Bluetooth off?"; exit 2 }
try {
    Listen 1500
    $sp.Write("`n"); Listen 500
    [void](Send-Sure 'LAMP:0'); [void](Send-Sure 'PLUG:0')
    for ($r = 1; $r -le $Rounds; $r++) {
        foreach ($mode in @('direct', 'wake-up')) {
            Say "--- Round $r, $mode ---"
            foreach ($cmd in @('LAMP:1', 'LAMP:0', 'PLUG:1', 'PLUG:0')) {
                Listen 3000
                if ($mode -eq 'wake-up') { $sp.Write("`n"); Listen 60 }
                $ok = Try-Send $cmd
                $score[$mode][1]++
                if ($ok) { $score[$mode][0]++; Say "$cmd  OK" }
                else {
                    $resends++
                    $again = Try-Send $cmd
                    if ($again) { $resendOk++ }
                    Say "$cmd  LOST, sent again: $(if ($again) { 'OK' } else { 'LOST' })"
                    if (-not $again) { [void](Send-Sure $cmd) }
                }
            }
        }
    }
}
finally {
    Say "--- Both OFF ---"
    $a = Send-Sure 'LAMP:0'; $b = Send-Sure 'PLUG:0'
    if ($a -eq 0 -or $b -eq 0) { Say "WARNING: OFF was not confirmed. Pull the 220 V plug out." }
    $script:lines.Clear(); $sp.Write("STATUS?`n"); Listen 800
    Say ("Final: " + (($script:lines | Where-Object { $_ -match '^(LAMP|PLUG):' }) -join ' '))
    $sp.Close()
}
foreach ($m in @('direct', 'wake-up')) { Say ("RESULT {0,-8}: {1} of {2} worked the first time" -f $m, $score[$m][0], $score[$m][1]) }
Say "RESULT resend  : $resendOk of $resends lost commands worked when sent once more"
