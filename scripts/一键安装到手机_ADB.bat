@echo off
chcp 65001 >nul
setlocal EnableExtensions

set "DIR=%~dp0"
set "APK=%DIR%Balatro-Lovely-Android.apk"
set "ADB=adb"

where adb >nul 2>nul
if errorlevel 1 (
    if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" (
        set "ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
    ) else (
        echo [错误] 未找到 adb.exe ！直接把 Balatro-Lovely-Android.apk 发到手机安装即可。
        pause
        exit /b 1
    )
)

echo ==================================================
echo   Balatro 安卓免 Root 整合联机版 一键安装 (ADB)
echo ==================================================
echo 说明：已将 Steamodded + BalatroCoop 内置进 APK，
echo 无需 Root、无需质感文件/MT 管理器，装完即可使用！
echo.
"%ADB%" devices
echo.
pause

echo [1/2] 正在安装 Balatro-Lovely-Android.apk ...
"%ADB%" install -r "%APK%"
if errorlevel 1 (
    echo [错误] 安装失败！若之前装过不同签名版本，请先卸载手机上的 Lovely Mobile Maker 再重试。
    pause
    exit /b 1
)

echo [2/2] 正在启动并自动释放内置 Mod ...
"%ADB%" shell am start -n systems.shorty.lmm/org.love2d.android.GameActivity >nul
timeout /t 4 /nobreak >nul
"%ADB%" shell am start -n systems.shorty.lmm/org.love2d.android.GameActivity >nul

echo.
echo [完成！]
echo 请在手机屏幕上解锁并打开【Lovely Mobile Maker】：
echo - 首次打开会自动解压内置 Mod 并自动关闭一次（正常现象，约 1-2 秒）；
echo - 再次点开即可直接看到【CO-OP / LAN】与【MODS】按钮！
echo.
pause
