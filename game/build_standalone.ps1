# Standalone multi-platform builder for PUCK POP!
# Stamps device-local build_info.cfg (git branch@SHA + local timestamp) and exports:
#   - Windows x86_64:    game/exports/PUCK_POP.exe
#   - Steam Deck (Linux): game/exports/PUCK_POP.x86_64 (+ PUCK_POP_SteamDeck.tar.gz with +x permissions preserved)
param(
	[string]$GodotExe = "G:\My Drive\Creative\Game Development\Godot_console.exe",
	[string]$Channel = "standalone",
	[string[]]$Targets = @("windows", "steamdeck")
)

$ErrorActionPreference = "Stop"
$GameDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoDir = Split-Path -Parent $GameDir
$ExportDir = Join-Path $GameDir "exports"
$OutWinExe = Join-Path $ExportDir "PUCK_POP.exe"
$OutLinuxBin = Join-Path $ExportDir "PUCK_POP.x86_64"
$OutDeckTar = Join-Path $ExportDir "PUCK_POP_SteamDeck.tar.gz"
$BuildInfoPath = Join-Path $GameDir "build_info.cfg"

if (-not (Test-Path $GodotExe)) {
	throw "Godot executable not found at: $GodotExe"
}

New-Item -ItemType Directory -Force -Path $ExportDir | Out-Null

# Helper: package PUCK_POP.x86_64 into a .tar.gz with Unix mode 0755 so it is immediately executable on Steam Deck!
function New-SteamDeckTarGz([string]$SourceFile, [string]$OutTarGz) {
	Add-Type -AssemblyName System.IO.Compression
	$fileBytes = [System.IO.File]::ReadAllBytes($SourceFile)
	$entryName = Split-Path -Leaf $SourceFile
	$size = [int64]$fileBytes.Length
	$mtime = [int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())

	$hdr = New-Object byte[] 512
	$ascii = [System.Text.Encoding]::ASCII

	[Array]::Copy($ascii.GetBytes($entryName), 0, $hdr, 0, [Math]::Min(100, $entryName.Length))
	[Array]::Copy($ascii.GetBytes("0000755`0"), 0, $hdr, 100, 8)
	[Array]::Copy($ascii.GetBytes("0001750`0"), 0, $hdr, 108, 8)
	[Array]::Copy($ascii.GetBytes("0001750`0"), 0, $hdr, 116, 8)
	$sizeOct = [Convert]::ToString($size, 8).PadLeft(11, '0') + "`0"
	[Array]::Copy($ascii.GetBytes($sizeOct), 0, $hdr, 124, 12)
	$mtimeOct = [Convert]::ToString($mtime, 8).PadLeft(11, '0') + "`0"
	[Array]::Copy($ascii.GetBytes($mtimeOct), 0, $hdr, 136, 12)
	for ($i = 148; $i -lt 156; $i++) { $hdr[$i] = 32 } # spaces while computing checksum
	$hdr[156] = [byte][char]'0'
	[Array]::Copy($ascii.GetBytes("ustar`0"), 0, $hdr, 257, 6)
	[Array]::Copy($ascii.GetBytes("00"), 0, $hdr, 263, 2)
	[Array]::Copy($ascii.GetBytes("deck`0"), 0, $hdr, 265, 5)
	[Array]::Copy($ascii.GetBytes("deck`0"), 0, $hdr, 297, 5)

	[int]$chksum = 0
	for ($i = 0; $i -lt 512; $i++) { $chksum += $hdr[$i] }
	$chkOct = [Convert]::ToString($chksum, 8).PadLeft(6, '0') + "`0 "
	[Array]::Copy($ascii.GetBytes($chkOct), 0, $hdr, 148, 8)

	$fs = [System.IO.File]::Create($OutTarGz)
	try {
		$gz = New-Object System.IO.Compression.GZipStream($fs, [System.IO.Compression.CompressionLevel]::Optimal)
		try {
			$gz.Write($hdr, 0, 512)
			$gz.Write($fileBytes, 0, $fileBytes.Length)
			$pad = (512 - ($fileBytes.Length % 512)) % 512
			if ($pad -gt 0) {
				$padBytes = New-Object byte[] $pad
				$gz.Write($padBytes, 0, $pad)
			}
			# Two 512-byte zero blocks terminate the tar archive
			$eofBytes = New-Object byte[] 1024
			$gz.Write($eofBytes, 0, 1024)
		} finally {
			$gz.Dispose()
		}
	} finally {
		$fs.Dispose()
	}
}

# Read version from project.godot
$BaseVer = "v0.2.0"
$ProjFile = Join-Path $GameDir "project.godot"
if (Test-Path $ProjFile) {
	$verMatch = Select-String -Path $ProjFile -Pattern 'config/version="([^"]+)"' | Select-Object -First 1
	if ($verMatch) {
		$BaseVer = "v" + $verMatch.Matches[0].Groups[1].Value.TrimStart("v")
	}
}

# Read git branch + short SHA if available
$GitTag = ""
try {
	$branch = (git -C $RepoDir rev-parse --abbrev-ref HEAD 2>$null).Trim()
	$sha = (git -C $RepoDir rev-parse --short HEAD 2>$null).Trim()
	if ($branch -and $sha) {
		$GitTag = "$branch@$sha"
	}
} catch {}

$NowUnix = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$NowLocal = (Get-Date).ToString("yyyy-MM-dd HH:mm")
$FullTag = if ($GitTag) { "$BaseVer ($GitTag)" } else { $BaseVer }

$BuildInfoContent = @"
[build]
tag="$FullTag"
channel="$Channel"
built_unix=$NowUnix
built_at="$NowLocal"
"@
Set-Content -Path $BuildInfoPath -Value $BuildInfoContent -Encoding UTF8
Write-Host "Stamped build_info.cfg: $FullTag [$Channel] built $NowLocal" -ForegroundColor Cyan

$NormalizedTargets = $Targets | ForEach-Object { $_.ToLowerInvariant() }
$BuiltOutputs = @()

try {
	if ($NormalizedTargets -contains "windows") {
		Write-Host "Exporting Windows standalone executable to: $OutWinExe" -ForegroundColor Yellow
		& $GodotExe --headless --path $GameDir --export-release "Windows Desktop" $OutWinExe
		if ($LASTEXITCODE -ne 0) {
			throw "Windows export failed with exit code $LASTEXITCODE"
		}
		$fi = Get-Item $OutWinExe
		$sz = [Math]::Round($fi.Length / 1MB, 1)
		Write-Host "SUCCESS (Windows)! Built $OutWinExe ($sz MB) at $($fi.LastWriteTime)" -ForegroundColor Green
		$BuiltOutputs += $OutWinExe
	}

	if ($NormalizedTargets -contains "steamdeck" -or $NormalizedTargets -contains "linux") {
		Write-Host "Exporting Steam Deck (Linux x86_64) standalone executable to: $OutLinuxBin" -ForegroundColor Yellow
		& $GodotExe --headless --path $GameDir --export-release "Steam Deck (Linux)" $OutLinuxBin
		if ($LASTEXITCODE -ne 0) {
			throw "Steam Deck (Linux) export failed with exit code $LASTEXITCODE"
		}
		$fi = Get-Item $OutLinuxBin
		$sz = [Math]::Round($fi.Length / 1MB, 1)
		Write-Host "SUCCESS (Steam Deck / Linux)! Built $OutLinuxBin ($sz MB) at $($fi.LastWriteTime)" -ForegroundColor Green
		$BuiltOutputs += $OutLinuxBin

		Write-Host "Packaging Steam Deck archive (with executable +x bit set): $OutDeckTar" -ForegroundColor Yellow
		New-SteamDeckTarGz -SourceFile $OutLinuxBin -OutTarGz $OutDeckTar
		$tfi = Get-Item $OutDeckTar
		$tsz = [Math]::Round($tfi.Length / 1MB, 1)
		Write-Host "SUCCESS (Steam Deck Archive)! Built $OutDeckTar ($tsz MB)" -ForegroundColor Green
		$BuiltOutputs += $OutDeckTar
	}
} finally {
	# Remove temporary build_info.cfg from workspace so dev runs continue showing live git/file mtimes
	if (Test-Path $BuildInfoPath) {
		Remove-Item -Force $BuildInfoPath
	}
}

Write-Host ""
Write-Host "All requested exports complete:" -ForegroundColor Cyan
foreach ($out in $BuiltOutputs) {
	Write-Host "  - $out" -ForegroundColor White
}
