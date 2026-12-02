@echo off
chcp 65001 >nul
setlocal EnableExtensions

set "SCRIPT_DIR=%~dp0"
set "SERVER_PY=%SCRIPT_DIR%balatro_coop_server.py"
set "CHECKPOINT_DB=%SCRIPT_DIR%checkpoints.sqlite3"

echo ==================================================
echo   小丑牌双人联机 · 独立房间服 一键启动 (Windows)
echo ==================================================
echo 说明：适用于需要异地联机（配合公网/穿透）或局域网独立挂机的场景。
echo 同一 Wi-Fi / 热点下，也可直接在手机游戏内点「创建房间」，无需开服。
echo.

if not exist "%SERVER_PY%" (
    echo [错误] 未找到 %SERVER_PY%！请不要单独把本脚本移出 scripts 文件夹。
    pause
    exit /b 1
)

set "PY_CMD="
where python >nul 2>nul && set "PY_CMD=python"
if not defined PY_CMD (
    where py >nul 2>nul && set "PY_CMD=py -3"
)

if not defined PY_CMD (
    echo [错误] 未检测到 Python！
    echo 请先到 https://www.python.org/downloads/ 下载安装 Python 3.10 或更高版本
    echo （安装时记得勾选 "Add Python to PATH"）。
    echo.
    pause
    exit /b 1
)

%PY_CMD% -c "import sys; assert sys.version_info >= (3, 10)" >nul 2>nul
if errorlevel 1 (
    echo [错误] 当前 Python 版本低于 3.10，请升级到 Python 3.10+ 后重试。
    %PY_CMD% --version
    echo.
    pause
    exit /b 1
)

set "PORT=47291"
set /p "INPUT_PORT=请输入监听端口（直接回车默认 47291）: "
if not "%INPUT_PORT%"=="" set "PORT=%INPUT_PORT%"

echo.
echo [本机局域网 IP 参考]（同一 Wi-Fi 下队友输入「IP:%PORT%」即可加入）：
powershell -NoProfile -Command "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { Write-Host ('  -> ' + $_.IPAddress + ':%PORT%') }"
echo.
echo [存档检查点文件] %CHECKPOINT_DB%
echo [提示] 首次运行如弹出 Windows 防火墙提示，请勾选允许访问！
echo [提示] 保持此窗口不要关闭，按 Ctrl+C 可停止房间服。
echo ==================================================
echo.

%PY_CMD% "%SERVER_PY%" --host 0.0.0.0 --port %PORT% --checkpoint-file "%CHECKPOINT_DB%"

echo.
echo 房间服已退出。
pause
