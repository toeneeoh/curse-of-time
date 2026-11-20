param(
    [string] $Directory = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Warcraft III\ScreenShots'),
    [datetime] $WrittenAfter = [datetime]::MinValue,
    [ValidateRange(1, 30)]
    [int] $TimeoutSeconds = 5
)

$ErrorActionPreference = 'Stop'
$writtenAfterUtc = $WrittenAfter.ToUniversalTime()
$clock = [Diagnostics.Stopwatch]::StartNew()

do {
    $capture = Get-ChildItem -LiteralPath $Directory -Filter 'WC3ScrnShot_*.png' -File -ErrorAction SilentlyContinue |
        Where-Object LastWriteTimeUtc -GT $writtenAfterUtc |
        Sort-Object LastWriteTimeUtc, Name -Descending |
        Select-Object -First 1

    if ($capture) {
        try {
            $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
            $file = [IO.File]::Open($capture.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
            try {
                # The fixed PNG IEND chunk appears after the complete image data.
                $trailer = [byte[]]::new(12)
                if ($file.Length -ge 20) {
                    [void] $file.Seek(-$trailer.Length, [IO.SeekOrigin]::End)
                    if ($file.Read($trailer, 0, $trailer.Length) -eq $trailer.Length -and
                        [BitConverter]::ToString($trailer) -eq '00-00-00-00-49-45-4E-44-AE-42-60-82') {
                        return $capture.FullName
                    }
                }
            } finally {
                $file.Dispose()
            }
        } catch [IO.IOException] {
            # Warcraft may still be writing the capture or hold the file open.
        }
    }

    Start-Sleep -Milliseconds 100
} while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds)

throw "Timed out waiting for a complete Warcraft screenshot newer than $writtenAfterUtc (UTC) in $Directory."
