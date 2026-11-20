param(
    [ValidateRange(1, 6)]
    [int] $PlayerSlot = 1,
    [string] $MapName = 'CoT Nevermore',
    [string] $Path,
    [ValidateRange(1, 10000)]
    [int] $Tail = 40,
    [ValidateNotNullOrEmpty()]
    [string] $WaitFor,
    [ValidateRange(1, 180)]
    [int] $TimeoutSeconds = 10,
    [datetime] $WrittenAfter = [datetime]::MinValue
)

$ErrorActionPreference = 'Stop'
if (-not $Path) {
    $documents = [Environment]::GetFolderPath('MyDocuments')
    $Path = Join-Path $documents "Warcraft III\CustomMapData\$MapName\dev\runtime-player-$PlayerSlot.pld"
}

function Read-LogLines {
    param([switch] $CompleteOnly)

    $raw = Get-Content -LiteralPath $Path -Raw
    $chunks = [regex]::Matches([string]$raw, '(?s)call Preload\( "\]\]i\(\[\[(.*?)\]\]\)--\[\[" \)')
    if ($chunks.Count -eq 0) {
        throw "No FileIO log payload found in $Path"
    }

    $log = ($chunks | ForEach-Object { $_.Groups[1].Value }) -join ''
    if ($CompleteOnly) {
        $log = $log.Substring(0, $log.LastIndexOf("`n") + 1)
    }
    $log.TrimEnd("`r", "`n") -split '\r?\n'
}

if (-not $WaitFor) {
    $file = Get-Item -LiteralPath $Path
    Write-Host "$($file.FullName) (last write $($file.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')))"
    Read-LogLines | Select-Object -Last $Tail
    return
}

$clock = [Diagnostics.Stopwatch]::StartNew()
$writtenAfterUtc = $WrittenAfter.ToUniversalTime()
$lastReadTime = [datetime]::MinValue
$lastReadLength = -1
do {
    try {
        $file = Get-Item -LiteralPath $Path
        if ($file.LastWriteTimeUtc -gt $writtenAfterUtc -and
            ($file.LastWriteTimeUtc -ne $lastReadTime -or $file.Length -ne $lastReadLength)) {
            $lines = Read-LogLines -CompleteOnly
            $lastReadTime = $file.LastWriteTimeUtc
            $lastReadLength = $file.Length
            $match = $lines | Where-Object { $_.Contains($WaitFor) } | Select-Object -Last 1
            if ($match) { return $match }
        }
        $readError = $null
    } catch {
        # Warcraft can replace the preload file while we are reading it.
        $readError = $_.Exception.Message
    }
    Start-Sleep -Milliseconds 100
} while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds)

$message = "Timed out after $TimeoutSeconds seconds waiting for '$WaitFor' in $Path"
if ($readError) { $message += ". Last read error: $readError" }
throw $message
