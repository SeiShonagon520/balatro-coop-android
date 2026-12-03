@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion

set "SCRIPT_DIR=%~dp0"
set "REPO_DIR=%SCRIPT_DIR%..\"
set "BALATRO_DATA=%APPDATA%\Balatro"
set "MODS_DIR=%BALATRO_DATA%\Mods"
set "TARGET_DIR=%MODS_DIR%\BalatroCoop"
set "SRC_ZIP="
set "SRC_DIR="

echo ==================================================
echo   小丑牌 PC 端 BalatroCoop Mod 一键安装/更新工具
echo ==================================================
echo 说明：自动备份旧版 Mod 与存档，并将最新 BalatroCoop 安装到游戏目录。
echo 请先确保《Balatro》游戏已经完全关闭！
echo.

rem 1. 如果用户拖放了 Mod 更新包 (.zip) 或目录
if not "%~1"=="" (
    if /i "%~x1"==".zip" if exist "%~1" set "SRC_ZIP=%~1"
    if exist "%~1\main.lua" set "SRC_DIR=%~1"
)

rem 2. 在脚本和仓库目录中按版本号选择最新发行包
if not defined SRC_ZIP if not defined SRC_DIR (
    for /f "delims=" %%F in ('powershell -NoProfile -Command "[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false); Get-ChildItem -LiteralPath $env:SCRIPT_DIR,$env:REPO_DIR -Filter 'BalatroCoop-*-Mod.zip' -File | Where-Object Name -Match '^BalatroCoop-\d+\.\d+\.\d+-Mod\.zip$' | Sort-Object { [version]($_.Name.Split('-')[1]) } -Descending | Select-Object -First 1 -ExpandProperty FullName"') do set "SRC_ZIP=%%F"
)

rem 3. 再退回到仓库自带的 Mods\BalatroCoop 目录
if not defined SRC_ZIP if not defined SRC_DIR (
    if exist "%REPO_DIR%Mods\BalatroCoop\main.lua" (
        set "SRC_DIR=%REPO_DIR%Mods\BalatroCoop"
    )
)

if not defined SRC_ZIP if not defined SRC_DIR (
    echo [错误] 未找到 BalatroCoop Mod 文件！
    echo 请把下载好的 BalatroCoop Mod 更新包 放到本脚本旁边，或直接拖到本脚本上运行。
    echo.
    pause
    exit /b 1
)

if defined SRC_ZIP (
    echo [所选更新包] "%SRC_ZIP%"
) else (
    echo [安装来源] 本地源码目录 "%SRC_DIR%"
)
echo [目标目录] %TARGET_DIR%
echo.

if not exist "%MODS_DIR%" (
    echo [提示] 未检测到 %MODS_DIR%，将自动创建 Mods 文件夹。
    mkdir "%MODS_DIR%"
)

if not exist "%MODS_DIR%\smods" if not exist "%MODS_DIR%\Steamodded" (
    echo [警告] 未在 Mods 目录检测到 Steamodded (smods)！
    echo        PC 端运行联机 Mod 需要先安装 Lovely 注入器和 Steamodded。
    echo        现在仍可继续复制 BalatroCoop，装完 Steamodded 后即可生效。
    echo.
)

echo 按任意键开始备份并安装...
pause >nul

for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "TS=%%T"
set "BACKUP_DIR=%BALATRO_DATA%\BalatroCoop_Backup_%TS%"

if exist "%TARGET_DIR%" (
    echo [1/3] 正在备份旧版 BalatroCoop 到:
    echo       %BACKUP_DIR%\BalatroCoop
    mkdir "%BACKUP_DIR%" 2>nul
    xcopy /E /I /Y /Q "%TARGET_DIR%" "%BACKUP_DIR%\BalatroCoop\" >nul
) else (
    echo [1/3] 未发现旧版 BalatroCoop，跳过旧 Mod 备份。
)

if exist "%BALATRO_DATA%\1" (
    echo [2/3] 正在备份 1 号存档槽到:
    echo       %BACKUP_DIR%\Profile_1
    mkdir "%BACKUP_DIR%" 2>nul
    xcopy /E /I /Y /Q "%BALATRO_DATA%\1" "%BACKUP_DIR%\Profile_1\" >nul
) else (
    echo [2/3] 未发现 1 号存档槽，跳过存档备份。
)

echo [3/3] 正在写入新版 BalatroCoop ...
if exist "%TARGET_DIR%" rmdir /S /Q "%TARGET_DIR%"

if defined SRC_ZIP (
    powershell -NoProfile -ExecutionPolicy Bypass -Command ^
        "$ErrorActionPreference='Stop';" ^
        "$tmp = Join-Path $env:TEMP ('bcoop_zip_' + [guid]::NewGuid().ToString('N'));" ^
        "Expand-Archive -LiteralPath $env:SRC_ZIP -DestinationPath $tmp -Force;" ^
        "$main = Get-ChildItem -Path $tmp -Filter 'main.lua' -Recurse | Where-Object { Test-Path (Join-Path $_.DirectoryName 'BalatroCoop.json') } | Select-Object -First 1;" ^
        "if (-not $main) { throw '压缩包内未找到 BalatroCoop.json / main.lua' };" ^
        "Copy-Item -LiteralPath $main.DirectoryName -Destination $env:TARGET_DIR -Recurse -Force;" ^
        "Remove-Item -LiteralPath $tmp -Recurse -Force"
    if errorlevel 1 (
        echo [错误] 解压安装失败！旧文件已保留在备份目录。
        pause
        exit /b 1
    )
) else (
    xcopy /E /I /Y /Q "%SRC_DIR%" "%TARGET_DIR%\" >nul
    if errorlevel 1 (
        echo [错误] 复制文件失败！请确认游戏已关闭，且目标目录没有被占用。
        pause
        exit /b 1
    )
)

echo.
echo ==================================================
echo   [PC 端安装完成！]
echo ==================================================
echo 下一步：
echo   1. 打开 PC 版《Balatro》；
echo   2. 在主菜单点击【双人联机】，与安卓或另一台 PC 联机即可；
echo   3. 联机双方请使用相同的 BalatroCoop 版本。
echo.
pause
