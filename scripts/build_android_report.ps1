
param(
    [Parameter(Mandatory = $true)][string]$OutDir,
    [string]$AndroidNdk = "$env:LOCALAPPDATA\Android\Sdk\ndk\30.0.15729638"
)

$ErrorActionPreference = "Stop"
$driver = Join-Path $AndroidNdk 'toolchains\llvm\prebuilt\windows-x86_64\bin\clang.exe'
if (-not (Test-Path -LiteralPath $driver -PathType Leaf)) {
    throw "Android NDK clang was not found. Set -AndroidNdk to the installed Android NDK directory."
}
$src = Join-Path $PSScriptRoot 'android_report_export.c'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
foreach ($abi in @{ arm64 = "aarch64-linux-android21"; arm = "armv7a-linux-androideabi21" }.GetEnumerator()) {
    $library = Join-Path $OutDir ($abi.Key + '.so')
    $clangArgs = @(
        "--target=$($abi.Value)", '-std=c11', '-fvisibility=hidden', '-shared', '-Os', '-Wall', '-Wextra', '-Werror',
        '-Wl,-z,max-page-size=16384', '-Wl,--no-undefined', $src, '-ldl', '-o', $library
    )
    & $driver @clangArgs
    if ($LASTEXITCODE -ne 0) { throw "Unable to build Android report exporter for $($abi.Key)." }
}
