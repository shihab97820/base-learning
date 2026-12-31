# Link Preview PC Helper (portable, no install)
# Waits for download jobs from your Telegram bot and starts them in IDM.
# If IDM is not installed on this PC, the helper downloads the file itself.
# Keep this whole folder together (pendrive is fine) and run
# "Start Helper.bat" on any Windows PC.

$HelperVersion = "1.1.1"
$UpdateBase = "https://raw.githubusercontent.com/shihab97820/base-learning/main/pc-helper"

$ErrorActionPreference = "Continue"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $Here

# --- Auto-update from GitHub ---------------------------------------------- #
# config.txt is never touched: it holds this helper's private code.
try {
    $remoteVersion = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 15 `
        -Uri "$UpdateBase/version.txt").Content.Trim()
    if ($remoteVersion -and $remoteVersion -ne $HelperVersion) {
        foreach ($name in @("helper.ps1", "Start Helper (Background).bat",
                            "Stop Helper.bat", "README.txt", "version.txt")) {
            $content = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 `
                -Uri "$UpdateBase/$([uri]::EscapeDataString($name))").Content
            Set-Content -Path (Join-Path $Here $name) -Value $content -Encoding UTF8
        }
        Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @(
            "-NoProfile", "-ExecutionPolicy", "Bypass",
            "-File", "`"" + (Join-Path $Here "helper.ps1") + "`"")
        exit
    }
} catch {
    # No connection or update failed: keep running this version.
}


# --- Settings ------------------------------------------------------------- #
$Config = @{}
foreach ($line in Get-Content (Join-Path $Here "config.txt")) {
    if ($line -match "^\s*([^#=]+)=(.*)$") {
        $Config[$matches[1].Trim()] = $matches[2].Trim()
    }
}
$Topic = $Config["topic"]
$Key = $Config["key"]
$DownloadFolder = $Config["folder"]
if (-not $DownloadFolder) { $DownloadFolder = Join-Path $env:USERPROFILE "Downloads" }
New-Item -ItemType Directory -Force -Path $DownloadFolder | Out-Null

$YtDlp = Join-Path $Here "yt-dlp.exe"

if (-not (Test-Path $YtDlp)) {
    Write-Host "yt-dlp.exe missing, downloading it..."
    try {
        Invoke-WebRequest -UseBasicParsing -TimeoutSec 300 `
            -Uri "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" `
            -OutFile $YtDlp
    } catch {
        Write-Host "Could not download yt-dlp.exe: $($_.Exception.Message)"
    }
}
$DoneFile = Join-Path $Here "done.txt"
if (-not (Test-Path $DoneFile)) { New-Item -ItemType File -Path $DoneFile | Out-Null }
$Done = @(Get-Content $DoneFile)

function Log($text) {
    $stamp = Get-Date -Format "HH:mm:ss"
    Write-Host "[$stamp] $text"
    Add-Content (Join-Path $Here "helper.log") "[$stamp] $text"
}

function Find-Idm {
    $paths = @(
        (Get-ItemProperty "HKCU:\Software\DownloadManager" -ErrorAction SilentlyContinue).ExePath,
        "$env:ProgramFiles\Internet Download Manager\IDMan.exe",
        "${env:ProgramFiles(x86)}\Internet Download Manager\IDMan.exe"
    )
    foreach ($p in $paths) {
        if ($p -and (Test-Path $p)) { return $p }
    }
    return $null
}

function Safe-Name($name) {
    $clean = $name -replace '[\\/:*?"<>|]', " "
    $clean = $clean.Trim()
    if ($clean.Length -gt 120) { $clean = $clean.Substring(0, 120).Trim() }
    if (-not $clean) { $clean = "video" }
    return $clean
}

function Start-Job($job) {
    $height = $job.height
    $title = Safe-Name $job.title
    Log "Job: $($job.label) - $title"

    if ($job.kind -eq "audio") {
        $format = "ba/b"
        $fileName = "$title.mp3"
    } elseif ($height) {
        # Single file with sound, so IDM can download it directly
        # Prefer a plain MP4 file IDM can take directly over an HLS stream
        $format = "b[height<=$height][ext=mp4][protocol^=http][acodec!=none][vcodec!=none]/b[height<=$height][protocol^=http][acodec!=none][vcodec!=none]/b[height<=$height][acodec!=none][vcodec!=none]/b[height<=$height]/b"
        $fileName = "$title $($job.label).mp4"
    } else {
        $format = "b"
        $fileName = "$title.mp4"
    }

    $idm = Find-Idm
    $directUrl = $null
    if ($idm -and $job.kind -ne "audio") {
        $urls = @(& $YtDlp -f $format --get-url --no-playlist --no-warnings $job.url 2>$null)
        if ($urls.Count -eq 1 -and $urls[0] -match "^https?://") {
            $directUrl = $urls[0]
        }
    }

    if ($directUrl) {
        Log "Starting IDM download: $fileName"
        # Quote every argument: titles contain spaces and commas, and
        # Start-Process does not quote array arguments by itself.
        $idmArgs = "/d `"$directUrl`" /p `"$DownloadFolder`" /f `"$fileName`""
        Start-Process $idm -ArgumentList $idmArgs
    } else {
        if ($idm) { Log "No single direct link, downloading with the helper instead." }
        else { Log "IDM not found on this PC, downloading with the helper." }
        $outTemplate = Join-Path $DownloadFolder ($title + " $($job.label).%(ext)s")
        if ($job.kind -eq "audio") {
            & $YtDlp -f $format --no-playlist -o $outTemplate $job.url
        } else {
            & $YtDlp -f $format --no-playlist --merge-output-format mp4 -o $outTemplate $job.url
        }
        Log "Finished: $title"
    }
}

# --- Main loop: MQTT subscription ---------------------------------------- #
function Send-MqttPacket($stream, [byte[]]$packet) {
    $stream.Write($packet, 0, $packet.Length)
    $stream.Flush()
}

function New-MqttPacket([int]$type, [byte[]]$body) {
    $length = @()
    $n = $body.Length
    do {
        $digit = $n % 128
        $n = [math]::Floor($n / 128)
        if ($n -gt 0) { $digit = $digit -bor 0x80 }
        $length += [byte]$digit
    } while ($n -gt 0)
    return [byte[]](@([byte]$type) + $length + $body)
}

function Read-Exact($stream, [int]$count) {
    $buffer = New-Object byte[] $count
    $read = 0
    while ($read -lt $count) {
        $chunk = $stream.Read($buffer, $read, $count - $read)
        if ($chunk -le 0) { throw "Connection closed" }
        $read += $chunk
    }
    return $buffer
}

function Test-JobSignature($job) {
    $hmac = New-Object System.Security.Cryptography.HMACSHA256
    $hmac.Key = [System.Text.Encoding]::UTF8.GetBytes($Key)
    $data = [System.Text.Encoding]::UTF8.GetBytes("$($job.id)|$($job.url)|$($job.label)")
    $hash = $hmac.ComputeHash($data)
    $hex = ($hash | ForEach-Object { $_.ToString("x2") }) -join ""
    return $hex -eq $job.sig
}

# Remember our process id so "Stop Helper.bat" can stop us, and make
# Windows start the helper in the background at every logon.
Set-Content (Join-Path $Here "helper.pid") $PID
if ($Config["autostart"] -ne "no") {
    try {
        $startup = [Environment]::GetFolderPath("Startup")
        $shortcutPath = Join-Path $startup "Link Preview PC Helper.lnk"
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut($shortcutPath)
        $shortcut.TargetPath = "powershell.exe"
        $shortcut.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"" + (Join-Path $Here "helper.ps1") + "`""
        $shortcut.WorkingDirectory = $Here
        $shortcut.Save()
    } catch {
        Log "Could not set up auto-start: $($_.Exception.Message)"
    }
}

Log "Link Preview PC Helper is running."
Log "Downloads folder: $DownloadFolder"
$idmNow = Find-Idm
if ($idmNow) { Log "IDM found: $idmNow" } else { Log "IDM not found, helper will download files itself." }
Log "Now tap 'Download on my PC' in your Telegram bot. Keep this window open."
Log "Press Ctrl+C to stop."

while ($true) {
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $client.Connect("broker.emqx.io", 1883)
        $stream = $client.GetStream()
        $stream.ReadTimeout = 45000

        $cid = [System.Text.Encoding]::UTF8.GetBytes("lphelper-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
        $varHeader = [byte[]](0, 4) + [System.Text.Encoding]::UTF8.GetBytes("MQTT") + [byte[]](4, 2, 0, 60)
        $payload = [byte[]](0, $cid.Length) + $cid
        Send-MqttPacket $stream (New-MqttPacket 0x10 ($varHeader + $payload))
        $connack = Read-Exact $stream 4
        if ($connack[3] -ne 0) { throw "MQTT connect refused" }

        $topicBytes = [System.Text.Encoding]::UTF8.GetBytes($Topic)
        $subBody = [byte[]](0, 1, 0, $topicBytes.Length) + $topicBytes + [byte[]](0)
        Send-MqttPacket $stream (New-MqttPacket 0x82 $subBody)
        Log "Connected. Waiting for download jobs..."

        while ($true) {
            try {
                $first = $stream.ReadByte()
                if ($first -lt 0) { throw "Connection closed" }
            } catch {
                # Read timeout: send PINGREQ to keep the connection alive
                Send-MqttPacket $stream ([byte[]](0xC0, 0))
                continue
            }
            $remaining = 0
            $multiplier = 1
            do {
                $digit = $stream.ReadByte()
                $remaining += ($digit -band 0x7F) * $multiplier
                $multiplier *= 128
            } while (($digit -band 0x80) -ne 0)
            $body = if ($remaining -gt 0) { Read-Exact $stream $remaining } else { @() }

            if (($first -band 0xF0) -eq 0x30) {
                $topicLength = $body[0] * 256 + $body[1]
                $jsonText = [System.Text.Encoding]::UTF8.GetString(
                    $body, 2 + $topicLength, $body.Length - 2 - $topicLength)
                $job = $null
                try { $job = $jsonText | ConvertFrom-Json } catch { continue }
                if (-not (Test-JobSignature $job)) { continue }
                if ($Done -contains $job.id) { continue }
                Add-Content $DoneFile $job.id
                $Done += $job.id
                Start-Job $job
            }
        }
    } catch {
        Log "Connection lost, retrying in 5 seconds... ($($_.Exception.Message))"
        Start-Sleep -Seconds 5
    } finally {
        if ($client) { $client.Close() }
    }
}
