<#
.SYNOPSIS
    Build Paws SOS User & Admin apps for Android (APK) and Windows (Portable + ZIP).
.EXAMPLE
    .\scripts\build_apps.ps1 -Target android
    .\scripts\build_apps.ps1 -Target windows -Zip
    .\scripts\build_apps.ps1 -Target all -Zip
#>
param(
    [ValidateSet("all", "android", "android-user", "android-admin", "windows", "windows-user", "windows-admin")]
    [string]$Target = "all",
    [switch]$Zip
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $ProjectRoot

try {
    $DistAndroid = Join-Path $ProjectRoot "dist\android"
    $DistWindows = Join-Path $ProjectRoot "dist\windows"

    function Resolve-FlutterExe {
        $cmd = Get-Command flutter -ErrorAction SilentlyContinue
        if ($cmd) { return $cmd.Source }

        $localProps = Join-Path $ProjectRoot "android\local.properties"
        if (Test-Path $localProps) {
            $line = Get-Content $localProps | Where-Object { $_ -match "^flutter\.sdk=" } | Select-Object -First 1
            if ($line) {
                $sdkPath = ($line -replace "^flutter\.sdk=", "").Replace("\\", "\").Trim()
                $candidate = Join-Path $sdkPath "bin\flutter.bat"
                if (Test-Path $candidate) { return $candidate }
            }
        }
        throw "Khong tim thay lenh 'flutter' trong PATH hoac android\local.properties."
    }

    $FlutterExe = Resolve-FlutterExe

    function Invoke-FlutterBuild {
        param([string[]]$Arguments)
        Write-Host "`n>>> flutter $($Arguments -join ' ')" -ForegroundColor Cyan
        & $FlutterExe @Arguments
        if ($LASTEXITCODE -ne 0) {
            throw "Flutter command failed with exit code $LASTEXITCODE"
        }
    }

    function Build-AndroidFlavor {
        param(
            [string]$Flavor,
            [string]$Entrypoint,
            [string]$OutputFileName
        )
        Invoke-FlutterBuild @("build", "apk", "--release", "--flavor", $Flavor, "-t", $Entrypoint)
        $srcApk = Join-Path $ProjectRoot "build\app\outputs\flutter-apk\app-$Flavor-release.apk"
        if (-not (Test-Path $srcApk)) {
            throw "Expected APK not found at $srcApk"
        }
        New-Item -ItemType Directory -Force -Path $DistAndroid | Out-Null
        $destApk = Join-Path $DistAndroid $OutputFileName
        Copy-Item -Force $srcApk $destApk
        Write-Host "OK -> $destApk" -ForegroundColor Green
    }

    function Stop-RunningAppProcesses {
        $targets = @("paw_sos", "PawsSOS", "PawsSOS_Admin")
        $stoppedAny = $false
        foreach ($procName in $targets) {
            $procs = Get-Process -Name $procName -ErrorAction SilentlyContinue |
                Where-Object { $_.Path -and $_.Path.StartsWith($ProjectRoot, [System.StringComparison]::OrdinalIgnoreCase) }
            foreach ($p in $procs) {
                Write-Host "Dang dong tien trinh dang chay: $($p.Name) (PID $($p.Id))..." -ForegroundColor Yellow
                Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
                $stoppedAny = $true
            }
        }
        if ($stoppedAny) {
            Start-Sleep -Milliseconds 800
        }
    }

    function Build-WindowsVariant {
        param(
            [string]$Entrypoint,
            [string]$FolderName,
            [string]$ExeName
        )
        Stop-RunningAppProcesses
        Invoke-FlutterBuild @("build", "windows", "--release", "-t", $Entrypoint)
        $releaseDir = Join-Path $ProjectRoot "build\windows\x64\runner\Release"
        if (-not (Test-Path $releaseDir)) {
            throw "Expected Windows Release folder not found at $releaseDir"
        }
        $destDir = Join-Path $DistWindows $FolderName
        if (Test-Path $destDir) {
            try {
                Remove-Item -Recurse -Force $destDir
            } catch {
                throw "Khong the xoa '$destDir'. Hay dong het cua so app PawsSOS / thu muc dang mo tai duong dan nay roi thu lai. Chi tiet: $($_.Exception.Message)"
            }
        }
        New-Item -ItemType Directory -Force -Path $destDir | Out-Null
        Copy-Item -Recurse -Force "$releaseDir\*" $destDir

        $defaultExe = Join-Path $destDir "paw_sos.exe"
        $renamedExe = Join-Path $destDir $ExeName
        if ((Test-Path $defaultExe) -and ($defaultExe -ne $renamedExe)) {
            Move-Item -Force $defaultExe $renamedExe
        }
        Write-Host "OK -> $destDir ($ExeName)" -ForegroundColor Green

        if ($Zip) {
            $zipPath = Join-Path $DistWindows "$FolderName-Windows.zip"
            if (Test-Path $zipPath) {
                Remove-Item -Force $zipPath
            }
            Compress-Archive -Path "$destDir\*" -DestinationPath $zipPath
            Write-Host "ZIP -> $zipPath" -ForegroundColor Green
        }
    }

    if ($Target -in @("all", "android", "android-user")) {
        Build-AndroidFlavor -Flavor "user" -Entrypoint "lib/main.dart" -OutputFileName "PawsSOS-User.apk"
    }
    if ($Target -in @("all", "android", "android-admin")) {
        Build-AndroidFlavor -Flavor "admin" -Entrypoint "lib/admin_main.dart" -OutputFileName "PawsSOS-Admin.apk"
    }
    if ($Target -in @("all", "windows", "windows-user")) {
        Build-WindowsVariant -Entrypoint "lib/main.dart" -FolderName "PawsSOS-User" -ExeName "PawsSOS.exe"
    }
    if ($Target -in @("all", "windows", "windows-admin")) {
        Build-WindowsVariant -Entrypoint "lib/admin_main.dart" -FolderName "PawsSOS-Admin" -ExeName "PawsSOS_Admin.exe"
    }

    Write-Host "`nHoan tat! Tat ca file thanh pham nam trong thu muc: $ProjectRoot\dist" -ForegroundColor Yellow
}
finally {
    Pop-Location
}
