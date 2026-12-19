<#
.SYNOPSIS
  Hides the Gaze Highlighter bubble in AMD Privacy View while the feature stays enabled.

.DESCRIPTION
  AMD Privacy View is a Nuitka-compiled Python app. The gaze bubble is drawn by an OpenGL
  shader whose source is stored as text in the exe's constants resource. This script
  rewrites the shader's final line so every pixel is transparent, then updates the CRC32
  that Nuitka checks over that resource. Tracking and the Gaze Highlighter keep working.

  The original exe is saved next to it as AMDPrivacyView.exe.bak (only once, so the backup
  is always the unmodified file). If the shader line is not found, for example after an
  AMD update changed it, nothing is written.

.EXAMPLE
  Patch (run from an Administrator PowerShell):
    powershell -ExecutionPolicy Bypass -File .\PrivacyView-HideGazeBubble.ps1

.EXAMPLE
  Undo:
    powershell -ExecutionPolicy Bypass -File .\PrivacyView-HideGazeBubble.ps1 -Restore
#>
[CmdletBinding()]
param(
    [string]$Path = 'C:\Program Files\AMD\AMD Privacy View\AMDPrivacyView.exe',
    [switch]$Restore
)
$ErrorActionPreference = 'Stop'

if (-not ('PvPatch' -as [type])) {
    Add-Type -TypeDefinition @'
public static class PvPatch {
    public static int IndexOf(byte[] h, byte[] n, int start, int end) {
        for (int i = start; i <= end - n.Length; i++) {
            int j = 0;
            while (j < n.Length && h[i + j] == n[j]) j++;
            if (j == n.Length) return i;
        }
        return -1;
    }
    public static uint Crc32(byte[] d, int off, int len) {
        uint[] t = new uint[256];
        for (uint i = 0; i < 256; i++) {
            uint c = i;
            for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1;
            t[i] = c;
        }
        uint crc = 0xFFFFFFFFu;
        for (int i = off; i < off + len; i++) crc = t[(crc ^ d[i]) & 0xFF] ^ (crc >> 8);
        return crc ^ 0xFFFFFFFFu;
    }
}
'@
}

if (-not (Test-Path -LiteralPath $Path)) { throw "AMD Privacy View not found at '$Path'. Pass the exe location with -Path." }
$Path = (Resolve-Path -LiteralPath $Path).Path
$bak = "$Path.bak"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if ($Path -like "$env:ProgramFiles*" -and -not $isAdmin) {
    throw 'Run PowerShell as Administrator: the exe is under Program Files.'
}

# Closes Privacy View if it runs from $Path; returns $true if it was running.
function Stop-PrivacyView {
    $procs = @(Get-Process AMDPrivacyView -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $Path })
    if ($procs.Count -eq 0) { return $false }
    Write-Host 'Closing AMD Privacy View...'
    $procs | Stop-Process -Force
    $procs | Wait-Process -Timeout 15 -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1
    return $true
}

if ($Restore) {
    if (-not (Test-Path -LiteralPath $bak)) { throw "No backup found at '$bak'." }
    $wasRunning = Stop-PrivacyView
    Copy-Item -LiteralPath $bak -Destination $Path -Force
    Write-Host 'Original AMDPrivacyView.exe restored.' -ForegroundColor Green
    if ($wasRunning) { Start-Process -FilePath $Path }
    return
}

$bytes = [IO.File]::ReadAllBytes($Path)
$ascii = [Text.Encoding]::ASCII
$oldLine = 'fragColor = vec4(R*A, G*A, B*A, A);'
$old = $ascii.GetBytes($oldLine)
$new = $ascii.GetBytes('fragColor = vec4(0.0);'.PadRight($oldLine.Length))   # same length keeps every offset

function Get-U16([int]$o) { [BitConverter]::ToUInt16($bytes, $o) }
function Get-U32([int]$o) { [BitConverter]::ToUInt32($bytes, $o) }

# --- Locate the RCDATA resources in the PE file ---
$pe = [int](Get-U32 0x3C)
if ((Get-U32 $pe) -ne 0x4550) { throw 'Not a valid Windows executable.' }
$nsec = Get-U16 ($pe + 6)
$opt = $pe + 24
$secTab = $opt + (Get-U16 ($pe + 20))
$dataDirs = if ((Get-U16 $opt) -eq 0x20B) { $opt + 112 } else { $opt + 96 }
$rsrcRva = [int64](Get-U32 ($dataDirs + 16))

function ConvertTo-Offset([int64]$rva) {
    for ($i = 0; $i -lt $nsec; $i++) {
        $s = $secTab + 40 * $i
        $va = [int64](Get-U32 ($s + 12))
        $size = [Math]::Max([int64](Get-U32 ($s + 8)), [int64](Get-U32 ($s + 16)))
        if ($rva -ge $va -and $rva -lt $va + $size) { return [int]($rva - $va + (Get-U32 ($s + 20))) }
    }
    throw 'Corrupt resource table.'
}

$hiBit = [int64]0x80000000L
function Get-DirEntries([int64]$dirRva) {
    $o = ConvertTo-Offset $dirRva
    $n = (Get-U16 ($o + 12)) + (Get-U16 ($o + 14))
    for ($i = 0; $i -lt $n; $i++) {
        [pscustomobject]@{ Id = [int64](Get-U32 ($o + 16 + 8 * $i)); Ptr = [int64](Get-U32 ($o + 20 + 8 * $i)) }
    }
}

# --- Find the constants blob that holds the shader ---
$blobOff = $null; $blobLen = 0; $iOld = -1; $iNew = -1
$rcdata = Get-DirEntries $rsrcRva | Where-Object { $_.Id -eq 10 -and ($_.Ptr -band $hiBit) }
if ($rcdata) {
    :search foreach ($name in Get-DirEntries ($rsrcRva + ($rcdata.Ptr -band 0x7FFFFFFF))) {
        if (-not ($name.Ptr -band $hiBit)) { continue }
        foreach ($lang in Get-DirEntries ($rsrcRva + ($name.Ptr -band 0x7FFFFFFF))) {
            if ($lang.Ptr -band $hiBit) { continue }
            $entry = ConvertTo-Offset ($rsrcRva + $lang.Ptr)
            $off = ConvertTo-Offset (Get-U32 $entry)
            $len = [int](Get-U32 ($entry + 4))
            $iOld = [PvPatch]::IndexOf($bytes, $old, $off, $off + $len)
            $iNew = [PvPatch]::IndexOf($bytes, $new, $off, $off + $len)
            if ($iOld -ge 0 -or $iNew -ge 0) { $blobOff = $off; $blobLen = $len; break search }
        }
    }
}

if ($null -eq $blobOff) { throw 'Gaze bubble shader not found: this Privacy View version is not supported. Nothing was changed.' }
if ($iOld -lt 0) { Write-Host 'Already patched. Nothing to do.' -ForegroundColor Yellow; return }
if ([PvPatch]::IndexOf($bytes, $old, $iOld + 1, $blobOff + $blobLen) -ge 0) {
    throw 'Shader line found more than once: unexpected build. Nothing was changed.'
}
# Nuitka stores CRC32(blob[8..]) in the first 4 bytes; make sure that holds before touching anything.
if ([PvPatch]::Crc32($bytes, $blobOff + 8, $blobLen - 8) -ne (Get-U32 $blobOff)) {
    throw 'Constants checksum is not in the expected format. Nothing was changed.'
}

# --- Patch ---
[Array]::Copy($new, 0, $bytes, $iOld, $new.Length)
$crc = [PvPatch]::Crc32($bytes, $blobOff + 8, $blobLen - 8)
[Array]::Copy([BitConverter]::GetBytes($crc), 0, $bytes, $blobOff, 4)

$wasRunning = Stop-PrivacyView
if (-not (Test-Path -LiteralPath $bak)) {
    Copy-Item -LiteralPath $Path -Destination $bak
    Write-Host "Backup saved: $bak"
}
[IO.File]::WriteAllBytes($Path, $bytes)
Write-Host 'Patched: the Gaze Highlighter bubble is now invisible.' -ForegroundColor Green
if ($wasRunning) { Start-Process -FilePath $Path }
