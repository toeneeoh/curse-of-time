param(
    [string] $GameExe,
    [string] $Archive,
    [string] $BuilderRoot = (Join-Path $PSScriptRoot '../../../builder'),
    [string] $MapsDirectory = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Warcraft III\Maps\Test'),
    [ValidateRange(1, 180)]
    [int] $ReadyTimeoutSeconds = 120
)

$ErrorActionPreference = 'Stop'
if ($GameExe) {
    $GameExe = (Get-Item -LiteralPath $GameExe).FullName
    if (Get-Process -Name 'Warcraft III' -ErrorAction SilentlyContinue) {
        throw 'Close the current Warcraft III game before launching a smoke test.'
    }
}

if (-not $Archive) {
    $packScript = Join-Path $BuilderRoot 'tools/package-beta.js'
    $pack = 'const build = require(process.argv[1]).packageBeta(); console.log(JSON.stringify(build.file));'
    Write-Host 'Building the current Lua source into a local test map.'
    $buildOutput = @(node -e $pack (Resolve-Path -LiteralPath $packScript).Path)
    if ($LASTEXITCODE -ne 0 -or $buildOutput.Count -eq 0) {
        throw 'The Warcraft builder failed to produce a test archive.'
    }
    $Archive = $buildOutput[-1] | ConvertFrom-Json
}

$source = Get-Item -LiteralPath $Archive
if ($source.PSIsContainer -or $source.Extension -ne '.w3x') {
    throw 'The smoke map must be a packed .w3x archive.'
}
$digest = (Get-FileHash -LiteralPath $source.FullName -Algorithm SHA256).Hash
[void][IO.Directory]::CreateDirectory($MapsDirectory)
$stagedMap = [IO.Path]::GetFullPath((Join-Path $MapsDirectory "CoTN-smoke-$($digest.Substring(0, 12).ToLowerInvariant()).w3x"))
if (-not (Test-Path -LiteralPath $stagedMap)) {
    [IO.File]::Copy($source.FullName, $stagedMap, $false)
}
if ((Get-FileHash -LiteralPath $stagedMap -Algorithm SHA256).Hash -ne $digest) {
    throw "The staged map does not match the build: $stagedMap"
}
Write-Host "Staged test map $stagedMap"

if ($GameExe) {
    if (Get-Process -Name 'Warcraft III' -ErrorAction SilentlyContinue) {
        throw 'Warcraft III opened during staging. Close it before launching the staged map.'
    }
    $launchTime = [datetime]::UtcNow
    $retailDirectory = Split-Path -Parent (Split-Path -Parent $GameExe)
    Start-Process -FilePath $GameExe -WorkingDirectory $retailDirectory -WindowStyle Normal -ArgumentList @(
        '-launch', '-windowmode', 'windowed', '-loadfile', ('"' + $stagedMap + '"'))
    Write-Host 'Waiting for Warcraft to start the map. Complete sign-in if Warcraft prompts for it.'
    & (Join-Path $PSScriptRoot 'read_runtime_log.ps1') -WaitFor '[RUN] start player=1 ' -WrittenAfter $launchTime -TimeoutSeconds $ReadyTimeoutSeconds |
        ForEach-Object { $_ -replace ' name=.*$', '' }
}
