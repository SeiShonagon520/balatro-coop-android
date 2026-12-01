# Balatro Co-op Android Port（《小丑牌》安卓 Mod 与双人合作联机移植）

> 在保留 PC 端 `BalatroCoop 0.2.2` 全部原有功能与联机协议（`BCOOP_2`）的基础上，完成 **Android 手机端跨平台移植**，支持 **手机 ↔ 手机**、**手机 ↔ PC** 局域网 / 热点 / 异地组网（Tailscale / ZeroTier）双人合作游玩。

> **版权声明**：本公开仓库**仅包含开源 Mod 移植代码、构建脚本与图文教程**，**不包含**商业游戏《Balatro》本体文件或编译后的 APK。请使用你合法购买的正版 PC 版 `Balatro (1.0.1o-FULL)` 自行构建。

---

## 一、实机与模拟器运行效果

### 1. 主界面成功加载 Steamodded + BalatroCoop
右上角显示 `1.0.1o-FULL` / `Steamodded v26.829.0`，底部出现 `CO-OP / LAN` 与 `MODS` 按钮：

![主界面加载 Mod 成功](docs/images/01-main-menu.png)

### 2. Environment check（环境与依赖检测全通过）
完整通过 `LuaSocket 3.0-rc1`、`LuaJIT 2.1 / arm64 / Android`、`Lovely 0.10.0`、`Steamodded 26.829.0` 校验，显示 **`Ready for LAN co-op`**：

![Environment check 全项通过](docs/images/02-env-check.png)

### 3. 联机大厅 & 自动探测局域网 IP
自动探测手机 Wi-Fi / 热点 / VPN 出口 IPv4 地址，多网卡环境支持一键切换（`Show all addresses`）：

![联机大厅与自动探测 IP](docs/images/03-lobby.png)

### 4. 新增内置触屏数字键盘（Keypad）
由于 PC 版 `Balatro 1.0.1o-FULL` 在安卓触屏下不会自动弹出系统输入法或手柄键盘，我们在联机大厅新增了专属 **3×4 触屏数字小键盘**（`0-9`、`.`、`:`、`Paste`、`Del`、`Clear` + 直接 `Join room`），彻底解决手机手输 IP 难题：

![内置触屏数字键盘](docs/images/04-keypad.png)

### 5. 真实 TCP 联机建房 & 双人加入验证（`BCOOP_2` 协议）
安卓端点击 `Create room` 监听 `TCP 22122`，成功完成 `WELCOME|2` → `COOP_PROTOCOL|BCOOP_2` → `LOBBY_STATE` 握手，P1 与 P2 同步就绪，支持共享商店与双人回合分数合并：

![安卓端建房且 P2 成功加入](docs/images/05-room-connected.png)

---

## 二、核心移植改动说明

| 模块 | 路径 | 改动内容 |
| --- | --- | --- |
| 运行时校验 | [`Mods/BalatroCoop/src/runtime.lua`](Mods/BalatroCoop/src/runtime.lua) | 允许 `Windows x64` 与 `Android (arm64/arm/x64/x86)`（Lua 5.1 ABI）通过环境检测 |
| 局域网 IP 探测 | [`Mods/BalatroCoop/src/lan.lua`](Mods/BalatroCoop/src/lan.lua) | 保留 Windows IP Helper 逻辑；新增 `L.read_android()`，通过 LuaSocket UDP 多网段探测（Wi-Fi、手机热点 `192.168.43.x`/`192.168.137.x`、Tailscale `100.64.x.x` 等）自动展示本机 IP |
| 触屏联机大厅 | [`Mods/BalatroCoop/src/lobby.lua`](Mods/BalatroCoop/src/lobby.lua) | 新增独立 `C.show_ip_keypad()` 触屏数字小键盘、`Paste IP` 一键粘贴、`love.textinput` 输入法钩子、多网卡切换按钮与 POSIX `EINPROGRESS` 非阻塞连接兼容 |
| 网络提示 | [`Mods/BalatroCoop/src/network.lua`](Mods/BalatroCoop/src/network.lua) | 将连接超时提示调整为通用 Wi-Fi / 热点 / 组网 / 防火墙提示 |
| 免 Root 自动释放 | [`scripts/build_android_apk.ps1`](scripts/build_android_apk.ps1) | 将 `smods` 与 `BalatroCoop` 内置进 APK `assets/`，首次启动通过 `love.filesystem` 自动解压到应用内部 `ASET/Mods/`，彻底绕过 Android 14~16 私有目录限制与国产 ROM 隐藏 SAF 入口问题 |

---

## 三、如何自行构建免 Root 单 APK 整合版

### 准备依赖
1. **正版 PC《Balatro》**（版本 `1.0.1o-FULL`，需要游戏目录下的 `Balatro.exe`）
2. **Lovely Mobile Maker 底包**：从 [`WilsontheWolf/lovely-mobile-maker`](https://github.com/WilsontheWolf/lovely-mobile-maker) 获取 `base.apk`（内置 LÖVE `11.5` + Lovely `0.10.0` + `LuaSocket`）
3. **Steamodded (`smods`)**：下载 `26.829.0`（或 `26.829.0 ~ 26.1002.0` 之间版本）并解压
4. **Android SDK Build-Tools**（提供 `zipalign` 与 `apksigner`）及 JDK `keytool`

### 一键打包命令（Windows PowerShell）

```powershell
.\scripts\build_android_apk.ps1 `
    -BaseApk "D:\path\to\base.apk" `
    -BalatroDir "C:\Program Files (x86)\Steam\steamapps\common\Balatro" `
    -SmodsDir "D:\path\to\smods" `
    -OutApk ".\Balatro-Lovely-Android.apk"
```

### 手机端安装与首次启动（无需 Root / 无需文件管理器）
1. 将生成的 `Balatro-Lovely-Android.apk` 安装到安卓手机（桌面图标名为 **Lovely Mobile Maker**），也可使用 [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) 通过 USB 安装。
2. **第 1 次打开**：游戏会在后台自动把内置的 `smods` 与 `BalatroCoop` 释放到内部 `ASET/Mods/` 目录，约 1~2 秒后自动退出（**正常初始化现象，不是闪退**）。
3. **第 2 次打开**：直接进入带 **`Steamodded`**、**`CO-OP / LAN`** 和 **`MODS`** 按钮的完整 Mod 联机版！（主界面右下角 `English` 可切换简体中文）

---

## 四、双人联机步骤（手机 ↔ 手机 / 手机 ↔ PC）

> **注意**：PC 端与手机端需使用**同一份跨平台版 `Mods/BalatroCoop`**（协议版本 `BCOOP_2` / Mod 版本 `0.2.2`）。

1. **同一网络**：两台设备连接同一个 Wi-Fi，或其中一台开手机热点给另一台连（异地联机可使用手机/PC 端 **Tailscale** 或 **ZeroTier** 虚拟局域网）。
2. **房主建房**：主界面点 `CO-OP / LAN` → 点 `Create room` → 将界面显示的 IP（如 `192.168.43.1`）发给队友。
3. **队友加入**：主界面点 `CO-OP / LAN` → 点橙色 **`Keypad`** 用内置数字键盘输入房主 IP（或复制后点 **`Paste IP`**）→ 点 **`Join room`**。
4. **共同开始**：双方选择牌组（房主同时选赌注 Stake）→ 双方点 **`Ready / Cancel ready`** → 房主点 **`Start together`** 即可开玩！

---

## 五、致谢与协议

* 原版双人合作 Mod：[BalatroCoop](Mods/BalatroCoop/README.md) by MAVU（详见 [`Mods/BalatroCoop/LICENSE`](Mods/BalatroCoop/LICENSE)）
* Mod 框架：[Steamodded (smods)](https://github.com/Steamodded/smods) & [lovely-injector](https://github.com/ethangreen-dev/lovely-injector)
* 安卓 LÖVE + Lovely 运行时底包：[WilsontheWolf/lovely-mobile-maker](https://github.com/WilsontheWolf/lovely-mobile-maker)
* 游戏本体：Balatro by LocalThunk（请支持正版）
