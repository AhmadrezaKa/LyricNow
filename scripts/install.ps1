<#
.SYNOPSIS
    Builds LyricNow and installs it for the current user.

.DESCRIPTION
    - Publishes a single LyricNow.exe to %LOCALAPPDATA%\Programs\LyricNow (outside the repo, so rebuilding
      or moving the repo doesn't break anything).
    - Adds a Start menu and a desktop shortcut, to start it by hand (skip the desktop one with -NoDesktopShortcut).
    - Turns on "start hidden with Windows, show when Spotify opens" (skip with -NoAutostart).
      You can change this later from the widget's right-click menu.

    Run it again after pulling changes to update. Uninstall with -Uninstall.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\install.ps1
#>
param(
    [switch]$NoAutostart,
    [switch]$NoDesktopShortcut,
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'

$repo        = Split-Path -Parent $PSScriptRoot
$installDir  = Join-Path $env:LOCALAPPDATA 'Programs\LyricNow'
$exe         = Join-Path $installDir 'LyricNow.exe'
$shortcut    = Join-Path ([Environment]::GetFolderPath('Programs')) 'LyricNow.lnk'
$desktopLink = Join-Path ([Environment]::GetFolderPath('Desktop')) 'LyricNow.lnk'
$runKey      = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

# The running widget locks its exe, so close it first. It saves its settings as it goes.
Get-Process LyricNow -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 500

if ($Uninstall) {
    Remove-ItemProperty -Path $runKey -Name LyricNow -ErrorAction SilentlyContinue
    Remove-Item $shortcut, $desktopLink -ErrorAction SilentlyContinue
    Remove-Item $installDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "LyricNow removed. Settings and lyrics cache are kept in $env:LOCALAPPDATA\LyricNow."
    return
}

Write-Host 'Building LyricNow...'
dotnet publish (Join-Path $repo 'src\LyricNow') -c Release -r win-x64 --self-contained false `
    -p:PublishSingleFile=true -p:DebugType=none -o $installDir --nologo -v q
if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }

$shell = New-Object -ComObject WScript.Shell
$links = @($shortcut)
if ($NoDesktopShortcut) { Remove-Item $desktopLink -ErrorAction SilentlyContinue } else { $links += $desktopLink }
foreach ($path in $links) {
    $link = $shell.CreateShortcut($path)
    $link.TargetPath = $exe
    $link.WorkingDirectory = $installDir
    $link.IconLocation = "$exe,0"
    $link.Description = 'Spotify lyrics widget'
    $link.Save()
}

if ($NoAutostart) {
    Remove-ItemProperty -Path $runKey -Name LyricNow -ErrorAction SilentlyContinue
} else {
    # Same value the app writes itself (see Autostart.cs).
    Set-ItemProperty -Path $runKey -Name LyricNow -Value "`"$exe`" --background"
}

Start-Process $exe
Write-Host "Installed to $installDir"
Write-Host ("Shortcuts: Start menu" + $(if ($NoDesktopShortcut) { '' } else { ', desktop' }))
Write-Host ("Starts with Spotify: " + $(if ($NoAutostart) { 'off' } else { 'on' }))
