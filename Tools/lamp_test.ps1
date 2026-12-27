param([string]$Port = "COM6", [int]$IdleMs = 4000, [string]$Tag = "")
# Phone-like test: the link sits idle (only TEMP flows), then ONE command is sent,
# like a tap in the app. Every received line is logged with its time after the send.
$ErrorActionPreference = 'Stop'
$stamp = Get-Date -Format 'yyyyMMdd_HHmm'
$log = "$PSScriptRoot\lamp_test_$stamp$Tag.txt"
function Log([string]$t) { $line = "{0:HH:mm:ss.fff}  {1}" -f (Get-Date), $t; Write-Host $line; Add-Content -Path $log -Value $line }

$sp = New-Object System.IO.Ports.SerialPort $Port, 9600, 'None', 8, 'One'
$script:buf = ''
$script:rx = New-Object System.Collections.ArrayList
$script:t0 = Get-Date

function Pump([bool]$show) {
    $s = $sp.ReadExisting()
    if ($s) { $script:buf += $s }
    while (($i = $script:buf.IndexOf("`n")) -ge 0) {
        $l = $script:buf.Substring(0, $i).Trim("`r")
        $script:buf = $script:buf.Substring($i + 1)
        $ms = [int]((Get-Date) - $script:t0).TotalMilliseconds
        [void]$script:rx.Add([pscustomobject]@{ Ms = $ms; L = $l })
        if ($show -or $l -notmatch '^TEMP:\d+\.\d$') { Log ("   <- +{0,5} ms  {1}" -f $ms, $l) }
    }
}
function Wait-Pump([int]$ms, [bool]$show) { $end = (Get-Date).AddMilliseconds($ms); while ((Get-Date) -lt $end) { Pump $show; Start-Sleep -Milliseconds 10 } }

function Send-Once([string]$cmd) {
    $script:rx.Clear()
    $script:t0 = Get-Date
    $sp.Write("$cmd`n")
    Log "-> $cmd"
    Wait-Pump 3000 $true
    $ack = $script:rx | Where-Object { $_.L -eq "ACK:$cmd" } | Select-Object -First 1
    if ($ack) { Log ("   RESULT: ACK after {0} ms" -f $ack.Ms); return $ack.Ms }
    Log "   RESULT: NO ACK within 3 s"
    return -1
}

$res = @()
try {
    $sp.Open()
    Log "Phone-like test on ${Port}: idle $IdleMs ms, then one command, 3 s to answer. $Tag"
    Wait-Pump 1500 $false
    $sp.Write("`n"); Wait-Pump 500 $false
    foreach ($cmd in @('LAMP:1', 'LAMP:0', 'LAMP:1', 'LAMP:0', 'LAMP:1', 'LAMP:0', 'PLUG:1', 'PLUG:0', 'PLUG:1', 'PLUG:0')) {
        Wait-Pump $IdleMs $false
        $ms = Send-Once $cmd
        $res += [pscustomobject]@{ Cmd = $cmd; Ms = $ms }
    }
}
finally {
    if ($sp.IsOpen) {
        Log "--- Safety: both OFF ---"
        foreach ($c in @('LAMP:0', 'PLUG:0')) {
            for ($a = 1; $a -le 4; $a++) {
                $script:rx.Clear(); $script:t0 = Get-Date
                $sp.Write("$c`n"); Wait-Pump 1200 $false
                if ($script:rx | Where-Object { $_.L -eq "ACK:$c" }) { break }
            }
        }
        $script:rx.Clear(); $sp.Write("STATUS?`n"); Wait-Pump 1000 $false
        Log ("Final: " + (($script:rx | Where-Object { $_.L -match '^(LAMP|PLUG|DOOR|ALARM):' } | ForEach-Object { $_.L }) -join ' '))
        $sp.Close()
    }
}
Log "=========== SUMMARY ==========="
foreach ($r in $res) { if ($r.Ms -ge 0) { Log ("{0,-7} ACK in {1} ms" -f $r.Cmd, $r.Ms) } else { Log ("{0,-7} NO ACK" -f $r.Cmd) } }
Log ("ACKs received: {0} of {1}" -f @($res | Where-Object { $_.Ms -ge 0 }).Count, $res.Count)
Log "Log saved to $log"
