<#
  send.ps1
  Sends one or more commands to the Home Appliances board through the HC-05,
  shows what the board answers, then asks STATUS? so you see the final state.

  Run (in this folder):
        powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 PLUG:1
        powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 LAMP:1,WAIT:10,LAMP:0
        powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 STATUS? -Port COM6

  WAIT:<seconds> is not sent to the board. The script just waits that long.
  Only one device can use the HC-05 at a time: turn the phone's Bluetooth off first.
#>
param(
    [Parameter(Mandatory)][string[]]$Cmd,
    [string]$Port = "",
    [switch]$ShowAll    # also show the bare "ERR:" lines (useful to spot noise)
)

# "A,B,C" arrives as one string when run with -File, so split it into commands.
$Cmd = @($Cmd | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToUpper() } | Where-Object { $_ -ne '' })

# Finds the outgoing COM port Windows made when the HC-05 was paired
# (same method as bt_terminal.ps1).
function Find-HC05Port {
    $address = $null
    foreach ($dev in Get-PnpDevice -Class Bluetooth -ErrorAction SilentlyContinue) {
        if ($dev.FriendlyName -match 'HC-0[56]' -and $dev.InstanceId -match 'DEV_([0-9A-F]{12})') {
            $address = $Matches[1]
            break
        }
    }
    if (-not $address) { return $null }
    foreach ($p in Get-PnpDevice -Class Ports -ErrorAction SilentlyContinue) {
        if ($p.InstanceId -match $address -and $p.FriendlyName -match '\((COM\d+)\)') {
            return $Matches[1]
        }
    }
    return $null
}

if (-not $Port) { $Port = Find-HC05Port }
if (-not $Port) { Write-Host "No paired HC-05 found. Pair it in Windows Bluetooth settings first." -ForegroundColor Red; exit 1 }

$serial = New-Object System.IO.Ports.SerialPort $Port, 9600, 'None', 8, 'One'
$serial.NewLine = "`n"
$serial.ReadTimeout = 500
try {
    $serial.Open()
} catch {
    Write-Host "Could not open $Port." -ForegroundColor Red
    Write-Host "Is the phone still connected to the HC-05? Turn its Bluetooth off. Is the board powered?"
    exit 1
}
Write-Host "Connected on $Port" -ForegroundColor Green

# Shows every line the board sends for the given time.
function Read-For([int]$ms) {
    $end = (Get-Date).AddMilliseconds($ms)
    while ((Get-Date) -lt $end) {
        try {
            $line = $serial.ReadLine().Trim()
            # A bare "ERR:" is the board's answer to the empty line sent on
            # connect. It is expected and means nothing, so it is not shown.
            if ($line -eq 'ERR:' -and -not $ShowAll) { continue }
            if ($line -like 'ACK:*')     { Write-Host "  <- $line" -ForegroundColor Green }
            elseif ($line -like 'ERR:*') { Write-Host "  <- $line" -ForegroundColor Magenta }
            else                         { Write-Host "  <- $line" }
        } catch [System.TimeoutException] { }
    }
}

try {
    Read-For 1500
    $serial.WriteLine('')      # ends any half line left on the board from connecting
    Read-For 700
    # End with STATUS? to show the final state, unless it is already the last command.
    $all = $Cmd
    if ($Cmd[-1] -ne 'STATUS?') { $all = $Cmd + 'STATUS?' }
    foreach ($c in $all) {
        if ($c -match '^WAIT:(\d+)$') {
            Write-Host ("   (waiting " + $Matches[1] + " s)")
            Read-For ([int]$Matches[1] * 1000)
            continue
        }
        Write-Host ("-> " + $c + "   " + (Get-Date -Format 'HH:mm:ss')) -ForegroundColor Cyan
        $serial.WriteLine($c)
        Read-For 1500
    }
} finally {
    $serial.Close()
}
