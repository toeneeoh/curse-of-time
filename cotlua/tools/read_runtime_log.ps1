param(
    [ValidateRange(1, 6)]
    [int] $PlayerSlot = 1,
    [string] $MapName = 'CoT Nevermore',
    [string] $Path,
    [ValidateRange(1, 10000)]
    [int] $Tail = 40
)

$ErrorActionPreference = 'Stop'
if (-not $Path) {
    $documents = [Environment]::GetFolderPath('MyDocuments')
    $Path = Join-Path $documents "Warcraft III\CustomMapData\$MapName\dev\runtime-player-$PlayerSlot.pld"
}

$file = Get-Item -LiteralPath $Path
$raw = Get-Content -LiteralPath $file.FullName -Raw
$chunks = [regex]::Matches($raw, '(?s)call Preload\( "\]\]i\(\[\[(.*?)\]\]\)--\[\[" \)')
if ($chunks.Count -eq 0) {
    throw "No FileIO log payload found in $($file.FullName)"
}

$log = ($chunks | ForEach-Object { $_.Groups[1].Value }) -join ''
Write-Host "$($file.FullName) (last write $($file.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')))"
$log.TrimEnd("`r", "`n") -split '\r?\n' | Select-Object -Last $Tail
