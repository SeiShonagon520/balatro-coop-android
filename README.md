<div align="center">

# 🃏 Balatro Co-op · Android Port

### 《小丑牌》安卓免 Root Mod 与双人合作联机移植版

<p>
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Windows-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Platform"/>
  <img src="https://img.shields.io/badge/Balatro-1.0.1o--FULL-E63946?style=for-the-badge" alt="Balatro"/>
  <img src="https://img.shields.io/badge/Steamodded-26.829.0-457B9D?style=for-the-badge" alt="Steamodded"/>
  <img src="https://img.shields.io/badge/Lovely-0.10.0-FF6B6B?style=for-the-badge" alt="Lovely"/>
  <img src="https://img.shields.io/badge/Protocol-BCOOP__2-F4A261?style=for-the-badge" alt="Protocol"/>
</p>

<p>
  <b>简体中文</b> &nbsp;|&nbsp; <a href="README_EN.md">English</a>
</p>

<p>
  在完整保留 PC 端 <code>BalatroCoop 0.2.2</code> 全部合作玩法与 <code>BCOOP_2</code> 协议的基础上，深度适配 <b>Android 手机端</b>。<br/>
  支持 <b>手机 ↔ 手机</b>、<b>手机 ↔ PC</b> 跨平台联机，免 Root 单 APK 自动释放 Mod，内置中文界面、触屏小键盘、后台断线自动重连、联机存档与 MVP 战绩榜。
</p>

<br/>

<img src="docs/images/01-main-menu.png" alt="Balatro Co-op Android 主界面" width="88%"/>

</div>

---

> [!IMPORTANT]
> **版权与合规声明**：本公开仓库**仅包含开源 Mod 移植源码、一键构建脚本与图文教程**，**不包含**任何商业游戏《Balatro》本体文件或编译后的 APK。请使用你合法购买的正版 PC 版 `Balatro (1.0.1o-FULL)` 自行打包体验，支持正版！

---

## ✨ 核心特性一览

| 特性 | 说明 |
| :--- | :--- |
| 🚀 **真正免 Root · 单 APK 自动释放** | 构建脚本将 `Steamodded` + `BalatroCoop` 内置进 APK，首次启动通过 `love.filesystem` 自动解压到应用私有目录，彻底绕过 Android 14~16 权限锁死与国产 ROM 隐藏 SAF 入口问题 |
| 🤝 **跨平台双人合作（手机 ↔ 手机 / PC）** | 完整兼容 `BCOOP_2` 协议：双人共享大商店、独立资金、优惠券双方生效、盲注分数实时合并，支持 Wi-Fi / 手机热点 / Tailscale / ZeroTier |
| ⌨️ **内置 3×4 触屏数字小键盘** | 解决 PC 版小丑牌在安卓触屏下无法弹出系统键盘的痛点，自带大按钮 `0-9`、`.`、`:`、`粘贴`、`删除`、`清空` + 直接加入房间 |
| 🔄 **后台断线静默自动重连** | 内置 `COOP_PING/PONG` 心跳保活与前后台切换监听；切后台或网络波动断连后静默自动重试（每 2 秒一次，最多 30 秒），顶部悬浮进度条提示，重连成功无缝续玩 |
| 💾 **联机自动/手动存档与读档续玩** | 每次盲注开始/通关自动同步保存双方进度，暂停菜单支持一键「保存联机存档」；主界面一键「读取存档建房」，双方重聚自动加载各自存档继续打 |
| 🎲 **自定义共享种子** | 房主在房间内可直接输入/粘贴自定义种子（留空随机），实时同步给队友，双人同种开局 |
| 🏆 **双人战绩结算面板（MVP / 贡献榜）** | 实时统计双方累计总分与占比、最高单手得分与牌型、出牌次数与单轮 MVP；整局通关/失败自动弹出完整 MVP 结算面板，局中暂停菜单随时可查 |
| 🌐 **中英双语自适应 UI** | 随游戏语言自动切换全中文 / 英文操作界面（大厅、环境检测、数字键盘、暂停菜单、战绩榜、错误提示全覆盖） |
| 🛠️ **修复提前准备被吞 Bug** | 服务端新增早到 `READY|BLIND` 上下文缓存与商店 `shopready` 保护，彻底解决先点准备被重置的竞态问题 |

---

## 📸 实机与模拟器界面预览

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/02-env-check.png" alt="环境检测"/>
      <br/><sub><b>① 环境检测</b>：LuaSocket / LuaJIT arm64 / Lovely 0.10.0 全绿通过</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/03-lobby.png" alt="中文联机大厅"/>
      <br/><sub><b>② 全中文联机大厅</b>：自动探测局域网 / 热点 / VPN 本机 IP</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/04-keypad.png" alt="触屏数字键盘"/>
      <br/><sub><b>③ 内置触屏数字小键盘</b>：专为手机单手输入 IP / 端口设计</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/05-room-connected.png" alt="建房与共享种子"/>
      <br/><sub><b>④ 建房与共享种子</b>：P1/P2 实时握手、赌注选择与自定义种子</sub>
    </td>
  </tr>
</table>

---

## 🏗️ 联机与免 Root 架构概览

```mermaid
flowchart LR
    subgraph Android["Android 手机 · LOVE 11.5 + Lovely 0.10.0"]
        A1["首次启动 main.lua"] -->|"自动解压内置 Mods"| A2["内部存储 ASET/Mods"]
        A2 --> A3["Steamodded 26.829.0 + BalatroCoop 0.2.2"]
        A3 --> A4["中文大厅 / 触屏小键盘 / 战绩榜 / 联机存档"]
    end
    subgraph Net["TCP 22122 · BCOOP_2 协议"]
        N1["心跳保活 COOP_PING & PONG<br/>静默自动重连 REJOIN_STATE<br/>共享种子 LOBBY_SEED & 战绩 STATS_SYNC"]
    end
    subgraph Peer["队友设备 · Android 或 Windows PC"]
        P1["Balatro 1.0.1o-FULL + 同版本 BalatroCoop"]
    end
    A4 <--> N1
    N1 <--> P1
```

---

## 🛠️ 如何自行构建免 Root 单 APK 整合版

### 1. 准备依赖
* **正版 PC《Balatro》**（版本 `1.0.1o-FULL`，需要游戏目录下的 `Balatro.exe`）
* **Lovely Mobile Maker 底包**：前往 [`WilsontheWolf/lovely-mobile-maker`](https://github.com/WilsontheWolf/lovely-mobile-maker) 下载 `base.apk`
* **Steamodded (`smods`)**：下载 `26.829.0`（或 `26.829.0 ~ 26.1002.0`）并解压
* **Android SDK Build-Tools**（`zipalign`、`apksigner`）及 JDK `keytool`

### 2. 一键构建（Windows PowerShell）

```powershell
.\scripts\build_android_apk.ps1 `
    -BaseApk "D:\path\to\base.apk" `
    -BalatroDir "C:\Program Files (x86)\Steam\steamapps\common\Balatro" `
    -SmodsDir "D:\path\to\smods" `
    -OutApk ".\Balatro-Lovely-Android.apk"
```

### 3. 安装与首次启动（无需 Root / 无需文件管理器）
1. 将生成的 `Balatro-Lovely-Android.apk` 安装到手机（或使用 [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) 通过 USB 安装）。
2. **第 1 次打开**（桌面图标 `Lovely Mobile Maker`）：后台自动释放内置 Mod 到内部存储，约 1~2 秒后自动退出（**正常初始化现象，并非闪退**）。
3. **第 2 次打开**：直接进入完整 Mod 联机版！主界面右下角可切换 `简体中文`。

---

## 🎮 双人联机指南

> [!TIP]
> 手机 ↔ PC 联机时，请确保 PC 端也使用本仓库的 [`Mods/BalatroCoop`](Mods/BalatroCoop)（保持双方 Mod 与协议完全一致，支持断线重连、共享种子与战绩榜）。

1. **同一网络**：两台设备连同一个 Wi-Fi 或一方开手机热点（异地联机推荐使用 **Tailscale** 或 **ZeroTier**）。
2. **房主建房**：主界面点击 **`双人联机`** → **`创建房间`** → 复制 IP 发给队友（可选填自定义共享种子）。
3. **队友加入**：主界面点击 **`双人联机`** → 点橙色 **`数字键盘`** 输入房主 IP（或点 **`粘贴 IP`**）→ **`加入房间`**。
4. **共同开局**：双方选好牌组、房主选好赌注 → 双方点击 **`准备 / 取消准备`** → 房主点 **`共同开始`**！
5. **局中实用功能**：
   * 切后台/短暂断网无需慌张，回到游戏会自动静默重连；
   * 暂停菜单 → **`联机房间`** 可随时点 **`保存联机存档`**，下次在主界面点 **`读取存档建房`** 继续游玩；
   * 暂停菜单 → **`战绩榜`** 随时查看双人贡献占比与 MVP 排行。

---

## 📂 核心模块清单

| 文件 | 作用 |
| :--- | :--- |
| [`Mods/BalatroCoop/src/i18n.lua`](Mods/BalatroCoop/src/i18n.lua) | 中英双语自适应词库与动态状态翻译 |
| [`Mods/BalatroCoop/src/coop_save.lua`](Mods/BalatroCoop/src/coop_save.lua) | 联机存档读写、原生 `save.jkr` 联动与断线状态恢复 |
| [`Mods/BalatroCoop/src/stats.lua`](Mods/BalatroCoop/src/stats.lua) | 双人战绩同步与 MVP / 贡献榜结算面板 |
| [`Mods/BalatroCoop/src/lan.lua`](Mods/BalatroCoop/src/lan.lua) | Windows IP Helper + Android LuaSocket UDP 多网段 IP 探测 |
| [`Mods/BalatroCoop/src/lobby.lua`](Mods/BalatroCoop/src/lobby.lua) | 联机大厅、3×4 触屏数字小键盘、共享种子与重连/读档入口 |
| [`Mods/BalatroCoop/src/network.lua`](Mods/BalatroCoop/src/network.lua) | 非阻塞 TCP、`COOP_PING/PONG` 心跳、静默自动重连与顶部提示条 |
| [`Mods/BalatroCoop/src/server.lua`](Mods/BalatroCoop/src/server.lua) | 房间服务端：支持 P2 断线重连、早到准备缓存、自定义种子与权威战绩统计 |
| [`scripts/build_android_apk.ps1`](scripts/build_android_apk.ps1) | 免 Root 单 APK 整合包一键构建脚本 |

---

## 🙏 致谢

* 原版双人合作 Mod：[BalatroCoop](Mods/BalatroCoop/README.md) by MAVU（详见 [`LICENSE`](Mods/BalatroCoop/LICENSE)）
* Mod 框架：[Steamodded (smods)](https://github.com/Steamodded/smods) & [lovely-injector](https://github.com/ethangreen-dev/lovely-injector)
* 安卓 LÖVE + Lovely 底包：[WilsontheWolf/lovely-mobile-maker](https://github.com/WilsontheWolf/lovely-mobile-maker)
* 游戏本体：Balatro by LocalThunk
