<#
.SYNOPSIS
    Build a zero-root all-in-one Android APK for Balatro + Lovely 0.10.0 + Steamodded + BalatroCoop.
.DESCRIPTION
    Requires your own legally purchased PC copy of Balatro (1.0.1o-FULL),
    a lovely-mobile-maker base.apk (LÖVE 11.5 + Lovely 0.10.0),
    Steamodded (smods >= 26.829.0), and Android SDK build-tools (zipalign + apksigner).
.EXAMPLE
    .\scripts\build_android_apk.ps1 `
        -BaseApk ".\base.apk" `
        -BalatroDir "C:\Program Files (x86)\Steam\steamapps\common\Balatro" `
        -SmodsDir ".\smods" `
        -OutApk ".\Balatro-Lovely-Android.apk"
#>
param(
    [Parameter(Mandatory = $true)][string]$BaseApk,
    [Parameter(Mandatory = $true)][string]$BalatroDir,
    [Parameter(Mandatory = $true)][string]$SmodsDir,
    [string]$CoopDir = (Join-Path $PSScriptRoot "..\Mods\BalatroCoop"),
    [string]$OutApk = (Join-Path (Get-Location) "Balatro-Lovely-Android.apk"),
    [string]$AndroidBuildTools = "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0",
    [string]$AndroidNdk = "$env:LOCALAPPDATA\Android\Sdk\ndk\30.0.15729638",
    [string]$KeystorePath = (Join-Path $env:TEMP "balatro_local_debug.keystore"),
    [string]$KeystorePass = "balatro123",
    [string]$LauncherIcon,
    [int]$AndroidVersionCode
)

$ErrorActionPreference = "Stop"
$coopVersion = (Get-Content -LiteralPath (Join-Path $CoopDir "BalatroCoop.json") -Raw | ConvertFrom-Json).version
if ($coopVersion -notmatch '^[0-9A-Za-z.-]+$') { throw "Invalid BalatroCoop version" }
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$zipalign = Join-Path $AndroidBuildTools "zipalign.exe"
$apksigner = Join-Path $AndroidBuildTools "apksigner.bat"
if (-not (Test-Path $zipalign) -or -not (Test-Path $apksigner)) {
    throw "Android SDK build-tools not found at $AndroidBuildTools. Pass -AndroidBuildTools."
}

$tempRoot = (Resolve-Path -LiteralPath $env:TEMP).Path
$work = Join-Path $tempRoot ("balatro_apk_build_" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Path $work -Force | Out-Null

$gameZip = $null
$apkZip = $null
try {
    # 1. Pack smods + BalatroCoop into BalatroCoop_Android_Mods.zip (POSIX '/' paths)
    $modsZip = Join-Path $work "BalatroCoop_Android_Mods.zip"
    $mz = [System.IO.Compression.ZipFile]::Open($modsZip, [System.IO.Compression.ZipArchiveMode]::Create)
    foreach ($pair in @(@{ Root = (Resolve-Path $SmodsDir).Path; Prefix = "smods" }, @{ Root = (Resolve-Path $CoopDir).Path; Prefix = "BalatroCoop" })) {
        Get-ChildItem -LiteralPath $pair.Root -Recurse -File | ForEach-Object {
            $rel = $pair.Prefix + "/" + $_.FullName.Substring($pair.Root.Length + 1).Replace('\', '/')
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($mz, $_.FullName, $rel, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    }
    $mz.Dispose()

    # 2. Extract game assets from Balatro.exe (or game.love)
    $gameArchive = Join-Path $BalatroDir "Balatro.exe"
    if (-not (Test-Path $gameArchive)) { $gameArchive = Join-Path $BalatroDir "game.love" }
    if (-not (Test-Path $gameArchive)) { throw "Balatro.exe or game.love not found in $BalatroDir" }

    # The Windows executable prepends LÖVE to the ZIP. ZipArchive expects ZIP-relative offsets.
    if ([IO.Path]::GetExtension($gameArchive) -eq ".exe") {
        $bytes = [IO.File]::ReadAllBytes($gameArchive)
        $end = $bytes.Length - 22
        $min = [Math]::Max(0, $end - 65535)
        while ($end -ge $min -and (
            [BitConverter]::ToUInt32($bytes, $end) -ne 0x06054b50 -or
            $end + 22 + [BitConverter]::ToUInt16($bytes, $end + 20) -ne $bytes.Length
        )) { $end-- }
        if ($end -lt $min) { throw "No ZIP directory in Balatro.exe" }
        $offset = $end - [long][BitConverter]::ToUInt32($bytes, $end + 12) -
            [long][BitConverter]::ToUInt32($bytes, $end + 16)
        if ($offset -lt 0 -or [BitConverter]::ToUInt32($bytes, $offset) -ne 0x04034b50) {
            throw "Invalid ZIP offset in Balatro.exe"
        }
        $gameArchive = Join-Path $work "game.love"
        $innerZip = [IO.File]::Create($gameArchive)
        try { $innerZip.Write($bytes, $offset, $bytes.Length - $offset) }
        finally { $innerZip.Dispose() }
    }

    $unsignedApk = Join-Path $work "unsigned.apk"
    Copy-Item -LiteralPath $BaseApk -Destination $unsignedApk -Force

    $apkZip = [System.IO.Compression.ZipFile]::Open($unsignedApk, [System.IO.Compression.ZipArchiveMode]::Update)
    # Remove old signatures
    @($apkZip.Entries | Where-Object { $_.FullName -match '^META-INF/.*\.(SF|RSA|DSA)$|^META-INF/MANIFEST\.MF$' }) | ForEach-Object { $_.Delete() }

    # Keep Android's displayed version aligned with the bundled mod release.
    $manifest = $apkZip.GetEntry("AndroidManifest.xml")
    if (-not $manifest) { throw "Base APK is missing AndroidManifest.xml" }
    $manifestPath = Join-Path $work "AndroidManifest.xml"
    [System.IO.Compression.ZipFileExtensions]::ExtractToFile($manifest, $manifestPath, $true)
    $versionArgs = @($manifestPath, $coopVersion, "--label", "Balatro")
    if ($PSBoundParameters.ContainsKey("AndroidVersionCode")) { $versionArgs += @("--build", $AndroidVersionCode) }
    & python (Join-Path $PSScriptRoot "set_android_version.py") @versionArgs
    if ($LASTEXITCODE -ne 0) { throw "Cannot set the Android package version" }
    $manifest.Delete()
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($apkZip, $manifestPath, "AndroidManifest.xml") | Out-Null

    $launcherSource = $LauncherIcon
    $originalGame = Join-Path $BalatroDir "Balatro.exe"
    if (-not $launcherSource -and (Test-Path -LiteralPath $originalGame -PathType Leaf)) {
        $launcherSource = $originalGame
    }
    if ($launcherSource) {
        $launcherDir = Join-Path $work "launcher"
        & python (Join-Path $PSScriptRoot "prepare_android_launcher.py") $launcherSource $launcherDir
        if ($LASTEXITCODE -ne 0) { throw "Cannot prepare the original launcher icon" }
        foreach ($density in @("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi")) {
            $resource = "res/drawable-$density-v4/love.png"
            $iconEntry = $apkZip.GetEntry($resource)
            if (-not $iconEntry) { throw "Base APK is missing launcher drawable $resource" }
            $iconEntry.Delete()
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $apkZip, (Join-Path $launcherDir "$density.png"), $resource
            ) | Out-Null
        }
    }

    # Copy game files into assets/
    $gameZip = [System.IO.Compression.ZipFile]::OpenRead($gameArchive)
    foreach ($entry in $gameZip.Entries) {
        if ($entry.FullName.EndsWith("/")) { continue }
        $targetName = "assets/" + $entry.FullName.Replace('\', '/')
        $existing = $apkZip.GetEntry($targetName)
        if ($existing) { $existing.Delete() }
        $newEntry = $apkZip.CreateEntry($targetName, [System.IO.Compression.CompressionLevel]::Optimal)
        $srcStream = $entry.Open()
        $dstStream = $newEntry.Open()
        $srcStream.CopyTo($dstStream)
        $dstStream.Dispose()
        $srcStream.Dispose()
    }
    $gameZip.Dispose()

    # Refresh the installed Mods when the same version is rebuilt with new files.
    $bundleFingerprint = (Get-FileHash -LiteralPath $modsZip -Algorithm SHA256).Hash.ToLowerInvariant()

    # 3. Patch assets/main.lua to auto-extract bundled Mods on first Android launch
    $mainEntry = $apkZip.GetEntry("assets/main.lua")
    if (-not $mainEntry) { throw "Game archive is missing main.lua" }
    $reader = New-Object System.IO.StreamReader($mainEntry.Open(), [System.Text.Encoding]::UTF8)
    $mainText = $reader.ReadToEnd()
    $reader.Dispose()

    $autoBlock = @'
-- BEGIN_BALATRO_AUTO_MODS
do
    local ok, err = pcall(function()
        if love and love.system and love.system.getOS() == "Android" then
            local recovery = love.filesystem.load("Mods/BalatroCoop/src/mod_boot.lua")
            if recovery and recovery()().boot() then os.exit(0) end
            local marker = "Mods/.bundled_bcoop___COOP_VERSION__"
            if love.filesystem.read(marker) ~= "__BUNDLE_FINGERPRINT__" or not love.filesystem.getInfo("Mods/BalatroCoop/main.lua") or not love.filesystem.getInfo("Mods/smods/version.lua") then
                local zip_data = love.filesystem.read("BalatroCoop_Android_Mods.zip")
                if zip_data then
                    assert(love.filesystem.write("__bundled_mods.zip", zip_data))
                    if love.filesystem.mount("__bundled_mods.zip", "__bundled_mods__") then
                        local function rm_tree(target)
                            local info = love.filesystem.getInfo(target)
                            if not info then return end
                            if info.type == "directory" then
                                for _, item in ipairs(love.filesystem.getDirectoryItems(target)) do
                                    rm_tree(target .. "/" .. item)
                                end
                            end
                            love.filesystem.remove(target)
                        end
                        local function copy_tree(src, dst)
                            assert(love.filesystem.createDirectory(dst))
                            for _, item in ipairs(love.filesystem.getDirectoryItems(src)) do
                                local sp = src .. "/" .. item
                                local dp = dst .. "/" .. item
                                local info = love.filesystem.getInfo(sp)
                                if info and info.type == "directory" then
                                    copy_tree(sp, dp)
                                elseif info then
                                    local content = love.filesystem.read(sp)
                                    assert(content and love.filesystem.write(dp, content))
                                end
                            end
                        end
                        rm_tree("Mods/BalatroCoop")
                        rm_tree("Mods/smods")
                        copy_tree("__bundled_mods__", "Mods")
                        love.filesystem.unmount("__bundled_mods.zip")
                    else
                        error("Cannot mount bundled Mods")
                    end
                    love.filesystem.remove("__bundled_mods.zip")
                    assert(love.filesystem.write(marker, "__BUNDLE_FINGERPRINT__"))
                    os.exit(0)
                end
            end
        end
    end)
    if not ok then print("[BalatroAutoMods] " .. tostring(err)) end
end
-- END_BALATRO_AUTO_MODS
'@ -replace "`r`n", "`n" -replace "__COOP_VERSION__", $coopVersion -replace "__BUNDLE_FINGERPRINT__", $bundleFingerprint

    $nlIdx = $mainText.IndexOf("`n")
    $newMain = $mainText.Substring(0, $nlIdx + 1) + $autoBlock + "`n" + $mainText.Substring($nlIdx + 1)
    $mainEntry.Delete()
    $newMainEntry = $apkZip.CreateEntry("assets/main.lua", [System.IO.Compression.CompressionLevel]::Optimal)
    $writer = New-Object System.IO.StreamWriter($newMainEntry.Open(), (New-Object System.Text.UTF8Encoding($false)))
    $writer.Write($newMain)
    $writer.Dispose()

    # The Android loader only resolves extracted libraries named lib*.so.
    # Retain the base package's HTTPS module as an app-local asset for Lua.
    foreach ($entry in @{ 'arm64-v8a' = 'arm64'; 'armeabi-v7a' = 'arm' }.GetEnumerator()) {
        $nativeHttp = $apkZip.GetEntry("lib/$($entry.Key)/https.so")
        if (-not $nativeHttp) { throw "Base APK is missing HTTPS for $($entry.Key)" }
        $httpAsset = $apkZip.CreateEntry("assets/mod-center-native/https-$($entry.Value).so", [System.IO.Compression.CompressionLevel]::Optimal)
        $inputStream = $nativeHttp.Open()
        $httpBytes = [IO.MemoryStream]::new()
        try { $inputStream.CopyTo($httpBytes) } finally { $inputStream.Dispose() }
        $outputStream = $httpAsset.Open()
        try { $httpBytes.WriteTo($outputStream) } finally { $outputStream.Dispose(); $httpBytes.Dispose() }
    }

    # Add the Android report exporter compiled for the APK's supported ABIs.
    $reportLibs = Join-Path $work "report-native"
    & (Join-Path $PSScriptRoot "build_android_report.ps1") -OutDir $reportLibs -AndroidNdk $AndroidNdk
    foreach ($library in Get-ChildItem -LiteralPath $reportLibs -Filter "*.so" -File) {
        $asset = "assets/bcoop-report-native/" + $library.Name
        $existing = $apkZip.GetEntry($asset)
        if ($existing) { $existing.Delete() }
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $apkZip, $library.FullName, $asset, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
    }

    # Bundle BalatroCoop_Android_Mods.zip inside assets/
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($apkZip, $modsZip, "assets/BalatroCoop_Android_Mods.zip", [System.IO.Compression.CompressionLevel]::NoCompression) | Out-Null
    $apkZip.Dispose()

    # 4. zipalign & sign
    $alignedApk = Join-Path $work "aligned.apk"
    & $zipalign -f -P 16 4 $unsignedApk $alignedApk
    if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }

    if (-not (Test-Path $KeystorePath)) {
        cmd /c "keytool -genkeypair -keystore `"$KeystorePath`" -storepass $KeystorePass -keypass $KeystorePass -alias balatro -keyalg RSA -keysize 2048 -validity 10000 -dname `"CN=Balatro,OU=Coop,O=Local,L=CN,ST=CN,C=CN`" >nul 2>&1"
    }
    & $apksigner sign --ks $KeystorePath --ks-pass "pass:$KeystorePass" --key-pass "pass:$KeystorePass" --out $OutApk $alignedApk
    if ($LASTEXITCODE -ne 0) { throw "APK signing failed" }
    & $apksigner verify $OutApk
    if ($LASTEXITCODE -ne 0) { throw "APK signature verification failed" }
    Write-Host "Build succeeded: $OutApk"
} finally {
    if ($gameZip) { $gameZip.Dispose() }
    if ($apkZip) { $apkZip.Dispose() }
    if (Test-Path -LiteralPath $work) {
        $resolvedWork = (Resolve-Path -LiteralPath $work).Path
        if ($resolvedWork -eq $work -and (Split-Path -Parent $resolvedWork) -eq $tempRoot) {
            Remove-Item -LiteralPath $resolvedWork -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
