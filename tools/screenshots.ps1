# Screenshots of kleulir's main pages, for the README and other project pages.
#
# Each page is one run of the app with the screenshot hook (KLEULIR_SCREENSHOT): it
# opens the page through a --demo-* option, waits for it to load, saves the window and
# exits. It uses the everyday sign-in and library, and leaves the saved queue as it was.
#
#   .\tools\screenshots.ps1 -Artist <artist id> -Song <song id> -Search castlevania
#
# Without -Artist / -Song / -Search those pages are left out; -Pages takes only the
# named ones (-Pages album,search). The graph and the variations need an eos server.
# The pictures go to docs/screenshots.

param(
    [string]$Exe = "$PSScriptRoot\..\dist\kleulir-win64\kleulir.exe",
    [string]$Out = "$PSScriptRoot\..\docs\screenshots",
    [string]$Artist = "",
    [string]$Song = "",
    [string]$Search = "",
    [string[]]$Pages = @(),
    [int]$Delay = 8000
)

$ErrorActionPreference = "Stop"
if (-not (Test-Path $Exe)) {
    throw "No kleulir.exe at $Exe. Build and install it first (see README), or pass -Exe."
}
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Out = (Resolve-Path $Out).Path

# name -> the app's arguments
$scenes = [ordered]@{
    "albums"   = @()
    "album"    = @("--demo-album")
    "artists"  = @("--demo-page=artists")
    "starred"  = @("--demo-page=starred")
    "settings" = @("--demo-settings")
}
if ($Artist) { $scenes["artist"] = @("--demo-artist=$Artist") }
if ($Search) { $scenes["search"] = @("--demo-search=$Search") }
if ($Song) {
    $scenes["song"] = @("--demo-song=$Song")
    $scenes["variations"] = @("--demo-variations=$Song")
    $scenes["graph"] = @("--demo-graph=song:$Song")
}

# "album,search" arrives as one string when run with -File.
$Pages = @($Pages | ForEach-Object { $_ -split "," } | Where-Object { $_ })
if ($Pages.Count -gt 0) {
    foreach ($name in @($scenes.Keys)) {
        if ($Pages -notcontains $name) { $scenes.Remove($name) }
    }
}

$env:KLEULIR_SCREENSHOT_DELAY = "$Delay"
try {
    foreach ($name in $scenes.Keys) {
        $file = Join-Path $Out "$name.png"
        $env:KLEULIR_SCREENSHOT = $file
        $arguments = $scenes[$name]
        Write-Host "$name ..."
        if ($arguments.Count -gt 0) {
            Start-Process -FilePath $Exe -ArgumentList $arguments -Wait
        } else {
            Start-Process -FilePath $Exe -Wait
        }
        if (-not (Test-Path $file)) { Write-Warning "$name was not saved" }
    }
} finally {
    Remove-Item Env:KLEULIR_SCREENSHOT -ErrorAction SilentlyContinue
    Remove-Item Env:KLEULIR_SCREENSHOT_DELAY -ErrorAction SilentlyContinue
}
Write-Host "Saved to $Out"
