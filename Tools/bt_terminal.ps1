<#
  bt_terminal.ps1
  Talks to the Home Appliances board through the HC-05 from this laptop.
  - Shows every line the board sends, with the time it arrived.
  - Sends what you type (press Enter). Commands are sent in capitals.
  - Saves everything to bt_log.txt next to this script.
  Type q and Enter to quit.

  Run (in this folder):
        powershell -NoProfile -ExecutionPolicy Bypass -File .\bt_terminal.ps1        (finds the HC-05 by itself)
        powershell -NoProfile -ExecutionPolicy Bypass -File .\bt_terminal.ps1 COM6   (or name the port)
#>
param([string]$Port = "")

$LogFile = Join-Path $PSScriptRoot "bt_log.txt"

# Finds the outgoing COM port Windows made when the HC-05 was paired.
# The paired HC-05 has its Bluetooth address in its device ID; the outgoing
# serial port's ID contains the same address.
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

# Prints one line with the time and a colour that depends on what it is.
function Show-Line([string]$direction, [string]$text) {
    $time = (Get-Date).ToString("HH:mm:ss.fff")
    $colour = "Gray"
    if ($direction -eq "->")              { $colour = "Cyan" }
    elseif ($text -like "ACK:*")          { $colour = "Green" }
    elseif ($text -like "ERR:*")          { $colour = "Magenta" }
    elseif ($text -like "DOOR:*")         { $colour = "Yellow" }
    elseif ($text -eq "ALARM:1")          { $colour = "Red" }
    elseif ($text -like "ALARM:*")        { $colour = "DarkGreen" }
    Write-Host ("{0}  {1} {2}" -f $time, $direction, $text) -ForegroundColor $colour
    Add-Content -Path $LogFile -Value ("{0}  {1} {2}" -f $time, $direction, $text)
}

if (-not $Port) { $Port = Find-HC05Port }
if (-not $Port) {
    Write-Host "No paired HC-05 found." -ForegroundColor Red
    Write-Host "Pair it first: Settings > Bluetooth & devices > Add device > Bluetooth > HC-05 (PIN 1234)."
    Write-Host "Bluetooth COM ports on this laptop:"
    Get-PnpDevice -Class Ports -PresentOnly | Where-Object { $_.FriendlyName -match 'Bluetooth' } |
        ForEach-Object { Write-Host ("  " + $_.FriendlyName) }
    exit 1
}

Add-Content -Path $LogFile -Value ("==== {0}  test started on {1} ====" -f (Get-Date), $Port)
Write-Host "Opening $Port (the HC-05). This can take up to 10 seconds..."

$serial = New-Object System.IO.Ports.SerialPort $Port, 9600, ([System.IO.Ports.Parity]::None), 8, ([System.IO.Ports.StopBits]::One)
try {
    $serial.Open()
} catch {
    Write-Host "Could not open $Port. Check the board is powered and the HC-05 LED blinks fast, then run this again." -ForegroundColor Red
    Write-Host $_.Exception.Message
    exit 1
}

Write-Host "Connected. The HC-05 LED should now blink slowly (two blinks, pause)." -ForegroundColor Green
Write-Host "Type a command and press Enter, for example STATUS?  LAMP:1  PLUG:0  LIMIT:10   (q = quit)"
Write-Host ""

$received = ""   # bytes from the board that are not a full line yet
$typed = ""      # what you are typing

try {
    while ($true) {
        # 1. Lines from the board
        if ($serial.BytesToRead -gt 0) {
            $received += $serial.ReadExisting()
            while (($end = $received.IndexOf("`n")) -ge 0) {
                $line = $received.Substring(0, $end).TrimEnd("`r")
                $received = $received.Substring($end + 1)
                if ($line.Length -gt 0) {
                    if ($typed.Length -gt 0) { Write-Host "" }   # keep your typing on its own line
                    Show-Line "<-" $line
                    if ($typed.Length -gt 0) { Write-Host -NoNewline ("> " + $typed) }
                }
            }
        }

        # 2. Your keys
        while ([Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true)
            if ($key.Key -eq "Enter") {
                Write-Host ""
                $command = $typed.Trim().ToUpper()
                $typed = ""
                if ($command -eq "Q") { return }
                if ($command.Length -gt 0) {
                    $serial.Write($command + "`n")
                    Show-Line "->" $command
                }
            } elseif ($key.Key -eq "Backspace") {
                if ($typed.Length -gt 0) {
                    $typed = $typed.Substring(0, $typed.Length - 1)
                    Write-Host -NoNewline "`b `b"
                    if ($typed.Length -eq 0) { Write-Host -NoNewline "`b`b  `b`b" }   # remove the "> " too
                }
            } elseif ($key.KeyChar -ge ' ') {
                if ($typed.Length -eq 0) { Write-Host -NoNewline "> " }
                $typed += $key.KeyChar
                Write-Host -NoNewline $key.KeyChar
            }
        }

        Start-Sleep -Milliseconds 20
    }
} finally {
    $serial.Close()
    Add-Content -Path $LogFile -Value ("==== {0}  test ended ====" -f (Get-Date))
    Write-Host "Closed $Port. Log saved in $LogFile"
}
