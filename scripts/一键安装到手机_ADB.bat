@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion

set "SCRIPT_DIR=%~dp0"
set "REPO_DIR=%SCRIPT_DIR%..\"
set "APK="

rem 1. 优先使用拖放到脚本上的 APK 文件
if not "%~1"=="" (
    if /i "%~x1"==".apk" if exist "%~1" set "APK=%~f1"
)

rem 2. 在脚本和仓库目录中按版本号选择最新发行包
if not defined APK (
    for /f "delims=" %%F in ('powershell -NoProfile -Command "[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false); Get-ChildItem -LiteralPath $env:SCRIPT_DIR,$env:REPO_DIR -Filter 'BalatroCoop-*-Android.apk' -File | Where-Object Name -Match '^BalatroCoop-\d+\.\d+\.\d+-Android\.apk$' | Sort-Object { [version]($_.Name.Split('-')[1]) } -Descending | Select-Object -First 1 -ExpandProperty FullName"') do set "APK=%%F"
)
if not defined APK (
    for %%F in ("%SCRIPT_DIR%Balatro-Lovely-Android.apk" "%REPO_DIR%Balatro-Lovely-Android.apk") do (
        if not defined APK if exist "%%~fF" set "APK=%%~fF"
    )
)

echo ==================================================
echo   小丑牌安卓联机版 (Balatro Co-op) 一键安装 (ADB)
echo ==================================================
echo 说明：本安装包已内置 Steamodded + BalatroCoop，
echo 免 Root、无需第三方文件管理器，安装后即可联机！
echo.

if not defined APK (
    echo [提示] 未在脚本目录找到 APK 安装包。
    echo.
    echo 使用方法（任选其一）：
    echo   1. 把下载好的 BalatroCoop 安卓发行包 放到本脚本同一文件夹，再双击运行；
    echo   2. 直接把 APK 文件拖动到本脚本图标上松手；
    echo   3. 最简单：直接把 APK 发到手机上，点开安装即可（无需电脑）。
    echo.
    pause
    exit /b 1
)

echo [所选安装包] "%APK%"
echo.

set "ADB=adb"
where adb >nul 2>nul
if errorlevel 1 (
    if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" (
        set "ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
    ) else (
        echo [错误] 电脑未安装 ADB 工具。
        echo 小白推荐：直接把下面的 APK 文件发送到手机（微信/QQ/数据线）点击安装即可：
        echo   "%APK%"
        echo.
        pause
        exit /b 1
    )
)

echo 请用数据线连接手机，并在手机上开启「开发者选项 - USB 调试」，
echo 弹窗询问「允许 USB 调试吗？」时请点【允许】。
echo.
"%ADB%" devices
echo.

set "HAS_DEVICE="
for /f "skip=1 tokens=1,2" %%A in ('"%ADB%" devices') do (
    if "%%B"=="device" set "HAS_DEVICE=1"
)

if not defined HAS_DEVICE (
    echo [错误] 未检测到已授权的安卓设备！
    echo 请检查：1) 数据线已插好  2) 已开启 USB 调试  3) 手机上已点「允许调试」。
    echo.
    pause
    exit /b 1
)

echo 按任意键开始安装到手机...
pause >nul

echo.
echo [1/2] 正在安装 APK 到手机，请稍候...
"%ADB%" install -r "%APK%"
if errorlevel 1 (
    echo.
    echo [错误] 安装失败！
    echo 常见原因：手机上已装过「不同签名」的旧版整合包。
    echo 解决方法：先备份存档，卸载手机上旧版游戏后再重新运行本脚本。
    echo.
    pause
    exit /b 1
)

echo.
echo [2/2] 正在自动启动游戏以释放内置 Mod...
"%ADB%" shell am start -n systems.shorty.lmm/org.love2d.android.GameActivity >nul 2>nul
timeout /t 4 /nobreak >nul
"%ADB%" shell am start -n systems.shorty.lmm/org.love2d.android.GameActivity >nul 2>nul

echo.
echo ==================================================
echo   [安装完成！]
echo ==================================================
echo 首次打开注意事项：
echo   1. 第一次启动会自动释放内置 Mod 并自动闪退/关闭一次（正常现象，约 1-2 秒）；
echo   2. 再次点击桌面图标打开游戏，即可在主菜单看到【双人联机】和【模组】按钮！
echo.
pause
