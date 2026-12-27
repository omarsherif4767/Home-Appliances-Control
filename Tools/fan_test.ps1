param([string]$Port = "COM6", [int]$Cycles = 5)
# Fan noise test, fine version: after each plug switch, send STATUS? every 0.25 s
# for 3 s and see exactly when the link is disturbed. Probes use STATUS? only.
$ErrorActionPreference = 'Stop'
$stamp = Get-Date -Format 'yyyyMMdd_HHmm'
$log = "$PSScriptRoot\fan_test_$stamp.txt"
function Log([string]$t) { $line = "{0:HH:mm:ss.fff}  {1}" -f (Get-Date), $t; Write-Host $line; Add-Content -Path $log -Value $line }

$known = '^(ACK:(LAMP|PLUG):[01]|ACK:LIMIT:-?\d+|TEMP:-?\d+\.\d|DOOR:(OPEN|CLOSED)|ALARM:[01]|LAMP:[01]|PLUG:[01])$'
$sp = New-Object System.IO.Ports.SerialPort $Port, 9600, 'None', 8, 'One'
$script:buf = ''
$script:rx = New-Object System.Collections.ArrayList
$script:garbled = 0
$script:errs = 0

function Pump {
    $s = $sp.ReadExisting()
    if ($s) { $script:buf += $s }
    while (($i = $script:buf.IndexOf("`n")) -ge 0) {
        $l = $script:buf.Substring(0, $i).Trim("`r")
        $script:buf = $script:buf.Substring($i + 1)
        [void]$script:rx.Add([pscustomobject]@{ T = (Get-Date); L = $l })
        if ($l -like 'ERR:*') { $script:errs++; Log "   <- $l   (board did not understand)" }
        elseif ($l -notmatch $known) { $script:garbled++; Log "   <- $l   (GARBLED)" }
        elseif ($l -like 'ACK:*') { Log "   <- $l" }
    }
}
function Wait-Pump([int]$ms) { $end = (Get-Date).AddMilliseconds($ms); while ((Get-Date) -lt $end) { Pump; Start-Sleep -Milliseconds 20 } }

function Send-Cmd([string]$cmd, [int]$tries = 3) {
    for ($a = 1; $a -le $tries; $a++) {
        $start = $script:rx.Count
        $sp.Write("$cmd`n")
        if ($a -eq 1) { Log "-> $cmd" } else { Log "-> $cmd   (try $a)" }
        $end = (Get-Date).AddMilliseconds(1500)
        while ((Get-Date) -lt $end) {
            Pump
            for ($k = $start; $k -lt $script:rx.Count; $k++) { if ($script:rx[$k].L -eq "ACK:$cmd") { return $a } }
            Start-Sleep -Milliseconds 20
        }
    }
    return 0
}

# One STATUS? in a slot. OK = LAMP, the right PLUG state and ALARM all arrive intact.
function Probe([string]$plugState, [int]$slotMs) {
    $start = $script:rx.Count
    $t0 = Get-Date
    $end = $t0.AddMilliseconds($slotMs)
    $sp.Write("STATUS?`n")
    $okL = $false; $okP = $false; $okA = $false
    while ((Get-Date) -lt $end) {
        Pump
        for ($k = $start; $k -lt $script:rx.Count; $k++) {
            $l = $script:rx[$k].L
            if ($l -match '^LAMP:[01]$') { $okL = $true }
            if ($l -eq "PLUG:$plugState") { $okP = $true }
            if ($l -match '^ALARM:[01]$') { $okA = $true }
        }
        if ($okL -and $okP -and $okA) { break }
        Start-Sleep -Milliseconds 15
    }
    while ((Get-Date) -lt $end) { Pump; Start-Sleep -Milliseconds 15 }
    return ($okL -and $okP -and $okA)
}

# Switch the plug once, then probe every 0.25 s for 3 s.
function Switch-AndWatch([string]$state) {
    $cmd = "PLUG:$state"
    $start = $script:rx.Count
    $t0 = Get-Date
    $sp.Write("$cmd`n")
    Log "-> $cmd"
    Wait-Pump 250
    $marks = ''
    for ($p = 1; $p -le 11; $p++) { if (Probe $state 250) { $marks += 'o' } else { $marks += 'X' } }
    $ackMs = -1
    for ($k = $start; $k -lt $script:rx.Count; $k++) {
        if ($script:rx[$k].L -eq "ACK:$cmd") { $ackMs = [int]($script:rx[$k].T - $t0).TotalMilliseconds; break }
    }
    if ($ackMs -ge 0) { Log ("   ACK intact after {0} ms" -f $ackMs) } else { Log "   ACK NOT received intact" }
    Log ("   STATUS? every 0.25 s from 0.25 s to 3 s: {0}   (o = OK, X = failed)" -f $marks)
    if ($ackMs -lt 0 -and $marks[-1] -ne 'o') { $a = Send-Cmd $cmd 3 }   # safety: make sure the state is right
    return [pscustomobject]@{ Cmd = $cmd; AckMs = $ackMs; Marks = $marks }
}

$res = @()
try {
    $sp.Open()
    Log "Fan noise test (fine probes) on $Port, $Cycles cycles. Firmware: line timeout + ACK before relay."
    Wait-Pump 1200
    $sp.Write("`n"); Wait-Pump 400
    $b = ''
    for ($p = 1; $p -le 8; $p++) { if (Probe '0' 250) { $b += 'o' } else { $b += 'X' } }
    Log "Baseline, nothing switching, STATUS? every 0.25 s: $b"

    for ($c = 1; $c -le $Cycles; $c++) {
        Log "--- Cycle $c of $Cycles ---"
        $res += Switch-AndWatch '1'
        Wait-Pump 1000
        $res += Switch-AndWatch '0'
        Wait-Pump 1000
    }
}
finally {
    if ($sp.IsOpen) {
        Log "--- Safety: plug OFF and final state ---"
        $a = Send-Cmd 'PLUG:0' 5
        $start = $script:rx.Count
        $sp.Write("STATUS?`n"); Wait-Pump 1000
        $final = ($script:rx | Select-Object -Skip $start | Where-Object { $_.L -match '^(LAMP|PLUG|DOOR|ALARM):' } | ForEach-Object { $_.L }) -join ' '
        Log "Final: $final"
        $sp.Close()
    }
}

$ackOk = @($res | Where-Object { $_.AckMs -ge 0 }).Count
$probeAll = ($res | ForEach-Object { $_.Marks }) -join ''
$probeOk = ($probeAll.ToCharArray() | Where-Object { $_ -eq 'o' }).Count
Log "=========== SUMMARY ==========="
Log ("Switches: {0}. ACK arrived intact: {1} of {0}." -f $res.Count, $ackOk)
Log ("STATUS? in the 3 s after a switch: {0} of {1} OK" -f $probeOk, $probeAll.Length)
Log ("Garbled lines from the board: {0}.  ERR answers: {1} (1 is the empty line sent at the start)." -f $script:garbled, $script:errs)
Log "Log saved to $log"
