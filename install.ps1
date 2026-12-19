# One-line installer for GazePatch.
#   Patch: irm https://raw.githubusercontent.com/sinnafuls/gaze-patch/master/install.ps1 | iex
#   Undo:  & ([scriptblock]::Create((irm https://raw.githubusercontent.com/sinnafuls/gaze-patch/master/install.ps1))) -Restore
param(
    [switch]$Restore,
    [string]$Path = 'C:\Program Files\AMD\AMD Privacy View\AMDPrivacyView.exe'
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$repo = 'https://raw.githubusercontent.com/sinnafuls/gaze-patch/master'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

# Program Files needs admin: relaunch this installer elevated and keep the window open for the result.
if ($Path -like "$env:ProgramFiles*" -and -not $isAdmin) {
    Write-Host 'Asking for administrator rights...'
    $flag = if ($Restore) { '-Restore' } else { '' }
    $cmd = "& ([scriptblock]::Create((irm '$repo/install.ps1'))) $flag -Path '$Path'; Read-Host 'Press Enter to close'"
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
    Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $enc
    return
}

$script = Join-Path $env:TEMP 'GazePatch.ps1'
Invoke-WebRequest -UseBasicParsing "$repo/GazePatch.ps1" -OutFile $script
try {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script, '-Path', $Path)
    if ($Restore) { $argList += '-Restore' }
    & powershell @argList
    if ($LASTEXITCODE -ne 0) { Write-Host 'GazePatch failed; see the message above.' -ForegroundColor Red }
} finally {
    Remove-Item $script -ErrorAction SilentlyContinue
}
