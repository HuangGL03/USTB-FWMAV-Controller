# Windows x64. Recreate project-local tools without changing the machine PATH.
[CmdletBinding()]
param(
    [switch]$SkipEditor,
    [string]$PackageDir
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$tools = Join-Path $root '.tools'
if (!$PackageDir) { $PackageDir = Join-Path $tools 'packages' }

function Install-Stm32Archive {
    param($Name, $Url, $Sha256, $Marker, [int]$Strip, $Member)
    $dest = Join-Path $tools $Name
    $installed = Join-Path $dest $Marker
    if (Test-Path -LiteralPath $installed) {
        Write-Host "Found $Name"
        return
    }

    New-Item -ItemType Directory -Force -Path $PackageDir | Out-Null
    $archive = Join-Path $PackageDir ([IO.Path]::GetFileName($Url))
    if (!(Test-Path -LiteralPath $archive)) {
        Write-Host "Downloading $Name"
        & curl.exe --fail --location --show-error --retry 3 --connect-timeout 30 --output "$archive.part" $Url
        if ($LASTEXITCODE) { throw "Download failed for $Name" }
        if ((Get-FileHash -LiteralPath "$archive.part").Hash -ne $Sha256) {
            throw "SHA-256 mismatch for $Name"
        }
        Move-Item -LiteralPath "$archive.part" -Destination $archive
    } elseif ((Get-FileHash -LiteralPath $archive).Hash -ne $Sha256) {
        throw "Check the cached file $archive (SHA-256 mismatch)"
    }

    Write-Host "Unpacking $Name"
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $tarArgs = @('-xf', $archive, '-C', $dest, '--strip-components', $Strip)
    if ($Member) { $tarArgs += $Member }
    & tar.exe @tarArgs
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $installed)) {
        throw "Incomplete extraction in $dest"
    }
}

Push-Location -LiteralPath $root
try {
    Install-Stm32Archive arm 'https://developer.arm.com/-/media/Files/downloads/gnu/14.3.rel1/binrel/arm-gnu-toolchain-14.3.rel1-mingw-w64-x86_64-arm-none-eabi.zip' '864c0c8815857d68a1bbba2e5e2782255bb922845c71c97636004a3d74f60986' 'bin/arm-none-eabi-gcc.exe' 0
    Install-Stm32Archive cmake 'https://github.com/Kitware/CMake/releases/download/v3.31.8/cmake-3.31.8-windows-x86_64.zip' '81aa9964dbabd71fe02e7ec50472fd3ad56138c49944515ece9001efbff8d719' 'share/cmake-3.31/Modules/CMake.cmake' 1
    Install-Stm32Archive ninja 'https://github.com/ninja-build/ninja/releases/download/v1.13.1/ninja-win.zip' '26a40fa8595694dec2fad4911e62d29e10525d2133c9a4230b66397774ae25bf' 'ninja.exe' 0
    Install-Stm32Archive clangd 'https://github.com/clangd/clangd/releases/download/21.1.8/clangd-windows-21.1.8.zip' 'aeb5a68414c4d10b0867a479c9f21593043cc6d122e39de61b3801c89ebd57fc' 'bin/clangd.exe' 1
    Install-Stm32Archive openocd 'https://github.com/xpack-dev-tools/openocd-xpack/releases/download/v0.12.0-7/xpack-openocd-0.12.0-7-win32-x64.zip' '6bfd3c97135aafef8affc9af1acf34fd0e2b9ca26044506f6abd7f95b7630052' 'openocd/scripts/target/stm32h7x_dual_bank.cfg' 1
    Install-Stm32Archive svd 'https://www.keil.com/pack/Keil.STM32H7xx_DFP.3.0.0.pack' '04b7948cf8cfaf5eb1653cd717d214cb64693c5a25e79be891f6a5c459803895' 'STM32H743.svd' 2 'CMSIS/SVD/STM32H743.svd'

    & "$tools\cmake\bin\cmake.exe" --preset Debug
    if ($LASTEXITCODE) { throw 'CMake configuration failed' }
    & "$tools\cmake\bin\cmake.exe" --build --preset Debug --parallel
    if ($LASTEXITCODE) { throw 'Firmware build failed' }

    if (!$SkipEditor) {
        # Opening the folder first also creates the profile on a new PC.
        & code.cmd --profile STM32 $root
        if ($LASTEXITCODE) { throw 'Cannot open VS Code' }
        for ($i = 0; $i -lt 10; $i++) {
            $installed = & code.cmd --profile STM32 --list-extensions
            if ($LASTEXITCODE -eq 0 -and !($installed -match "^Profile 'STM32' not found")) { break }
            Start-Sleep -Seconds 1
        }
        $extensions = (Get-Content -Raw -LiteralPath '.vscode\extensions.json' | ConvertFrom-Json).recommendations
        $options = @('--profile', 'STM32')
        foreach ($id in $extensions) {
            if ($installed -notcontains $id) { $options += @('--install-extension', $id) }
        }
        if ($options.Count -gt 2) {
            & code.cmd @options
            if ($LASTEXITCODE) { throw 'Extension installation failed' }
        }
        $installed = & code.cmd --profile STM32 --list-extensions
        foreach ($id in $extensions) {
            if ($installed -notcontains $id) { throw "Extension missing in STM32 profile: $id" }
        }
    }
} finally {
    Pop-Location
}
