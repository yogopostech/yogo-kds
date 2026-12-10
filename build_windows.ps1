# =====================================================================
#  YOGO KDS - Windows build + installer script
#
#  Usage (from the project root):
#     .\build_windows.ps1 -Label Y1
#     .\build_windows.ps1 -Label Y1-DUAL
#
#  Output name: YOGOKDS-<LABEL>-<MMM_DD>-x86_64-<version>-Installer.exe
#               (e.g. YOGOKDS-Y1-SEP_24-X86_64-1.0.0+1-INSTALLER.exe)
# =====================================================================

param(
    [Parameter(Mandatory = $true)]
    [string]$Label
)

$ErrorActionPreference = 'Stop'

# ---------- Paths ----------
$ProjectRoot  = $PSScriptRoot
$InstallerDir = Join-Path $ProjectRoot 'installer'
$IssFile      = Join-Path $InstallerDir 'main.iss'
$DropboxRoot  = 'C:\Users\Zubair\Dropbox\YOGO- A1\Zee\APP\Windows'

# ---------- Date (e.g. SEP_24) - always English month ----------
$En      = [System.Globalization.CultureInfo]::GetCultureInfo('en-US')
$DateTag = (Get-Date).ToString('MMM_dd', $En).ToUpper()

# ---------- Version from pubspec.yaml (quotes stripped) ----------
$Version = (Select-String -Path (Join-Path $ProjectRoot 'pubspec.yaml') -Pattern '^version:\s*["'']?([^"''\s]+)').Matches[0].Groups[1].Value

$OutName = "YOGOKDS-$Label-$DateTag-x86_64-$Version-Installer".ToUpper()

# ---------- Find Inno Setup compiler ----------
$ISCC = @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $ISCC) { throw 'ISCC.exe not found. Install Inno Setup 6.' }

function Step($n, $msg) { Write-Host "`n[$n/7] $msg" -ForegroundColor Cyan }
function Run($cmd) {
    Invoke-Expression $cmd
    if ($LASTEXITCODE -ne 0) { throw "Failed: $cmd" }
}

Write-Host "Label   : $Label"
Write-Host "Date    : $DateTag"
Write-Host "Version : $Version"
Write-Host "Output  : $OutName.exe"

Push-Location $ProjectRoot
try {
    # 1. flutter clean
    Step 1 'flutter clean'
    Run 'flutter clean'

    # 2. flutter pub get
    Step 2 'flutter pub get'
    Run 'flutter pub get'

    # 3. flutter build windows --release
    Step 3 'flutter build windows --release'
    Run 'flutter build windows --release'

    # 4. Remove old .exe files from installer folder
    Step 4 'Removing old installers from installer\'
    Get-ChildItem -Path $InstallerDir -Filter '*.exe' -File | ForEach-Object {
        Write-Host "   deleted $($_.Name)"
        Remove-Item $_.FullName -Force
    }

    # 5. Update OutputBaseFilename + AppVersion in main.iss
    Step 5 'Updating OutputBaseFilename and AppVersion in main.iss'
    $iss = [System.IO.File]::ReadAllText($IssFile)
    $iss = $iss -replace '(?m)^OutputBaseFilename=[^\r\n]*', "OutputBaseFilename=$OutName"
    $iss = $iss -replace '(?m)^AppVersion=[^\r\n]*', "AppVersion=$Version"
    [System.IO.File]::WriteAllText($IssFile, $iss, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "   OutputBaseFilename=$OutName"
    Write-Host "   AppVersion=$Version"

    # 6. Build installer into installer\ folder
    Step 6 'Compiling installer (Inno Setup)'
    # main.iss expects VC++ runtime DLLs in %TEMP%\YOGOKDSInstaller\Release - make sure they exist
    $VcDir = Join-Path $env:TEMP 'YOGOKDSInstaller\Release'
    $Sys   = if ([Environment]::Is64BitProcess) { "$env:windir\System32" } else { "$env:windir\Sysnative" }
    New-Item -ItemType Directory -Force -Path $VcDir | Out-Null
    foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
        if (-not (Test-Path (Join-Path $VcDir $dll))) { Copy-Item (Join-Path $Sys $dll) $VcDir -Force }
    }
    & $ISCC $IssFile
    if ($LASTEXITCODE -ne 0) { throw 'Inno Setup compile failed' }

    $Installer = Join-Path $InstallerDir "$OutName.exe"
    if (-not (Test-Path $Installer)) { throw "Installer not found: $Installer" }

    # 7. Copy installer to Dropbox\<DATE>
    Step 7 "Copying to Dropbox\$DateTag"
    $DropDir = Join-Path $DropboxRoot $DateTag
    if (-not (Test-Path $DropDir)) {
        New-Item -ItemType Directory -Path $DropDir | Out-Null
        Write-Host "   created folder $DropDir"
    }
    Copy-Item $Installer $DropDir -Force
    Write-Host "   copied to $DropDir"
}
finally {
    Pop-Location
}

Write-Host "`nDONE: $OutName.exe" -ForegroundColor Green

# Open installer folder in File Explorer with the new installer selected (drag to Slack)
Start-Process explorer.exe -ArgumentList "/select,`"$Installer`""
