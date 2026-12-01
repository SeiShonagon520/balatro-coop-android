<div align="center">

# 🃏 Balatro Co-op · Android Port

### Zero-Root Android Mod & 2-Player Co-op Multiplayer Port for Balatro

<p>
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Windows-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Platform"/>
  <img src="https://img.shields.io/badge/Balatro-1.0.1o--FULL-E63946?style=for-the-badge" alt="Balatro"/>
  <img src="https://img.shields.io/badge/Steamodded-26.829.0-457B9D?style=for-the-badge" alt="Steamodded"/>
  <img src="https://img.shields.io/badge/Lovely-0.10.0-FF6B6B?style=for-the-badge" alt="Lovely"/>
  <img src="https://img.shields.io/badge/Protocol-BCOOP__2-F4A261?style=for-the-badge" alt="Protocol"/>
</p>

<p>
  <a href="README.md">简体中文</a> &nbsp;|&nbsp; <b>English</b>
</p>

<p>
  A full cross-platform Android port of <code>BalatroCoop 0.2.2</code> keeping 100% compatibility with the <code>BCOOP_2</code> protocol.<br/>
  Play <b>Android ↔ Android</b> or <b>Android ↔ Windows PC</b> co-op with a zero-root self-extracting APK builder, built-in touch IP keypad, silent background auto-reconnect, co-op save/resume, custom shared seeds, and an MVP stats board.
</p>

<br/>

<img src="docs/images/01-main-menu.png" alt="Balatro Co-op Android Main Menu" width="88%"/>

</div>

---

> [!IMPORTANT]
> **Copyright Notice**: This public repository contains **only open-source mod code, build scripts, and documentation**. It does **NOT** include copyrighted `Balatro` game assets or pre-built APKs. Please supply your own legally purchased PC copy of `Balatro (1.0.1o-FULL)` to build your APK locally.

---

## ✨ Key Features

| Feature | Description |
| :--- | :--- |
| 🚀 **Zero-Root Self-Extracting APK** | Bundles `Steamodded` + `BalatroCoop` inside the APK and extracts them automatically on first launch via `love.filesystem`, bypassing Android 14–16 private storage locks and OEM SAF restrictions |
| 🤝 **Cross-Platform Co-op (Phone ↔ Phone / PC)** | Full `BCOOP_2` protocol parity: shared grand market, independent funds, shared vouchers, and combined blind scoring over Wi-Fi, mobile hotspot, Tailscale, or ZeroTier |
| ⌨️ **Built-in 3×4 Touch Keypad** | Solves the missing soft keyboard issue in PC Balatro on Android touchscreens with thumb-friendly `0–9`, `.`, `:`, `Paste`, `Del`, `Clear`, and direct `Join room` controls |
| 🔄 **Silent Background Auto-Reconnect** | Heartbeat (`COOP_PING/PONG`) + `love.focus` resume detection; automatically retries every 2s (up to 30s) with a non-blocking top status pill before falling back to manual reconnect |
| 💾 **Co-op Save & Resume** | Auto-saves co-op state alongside Balatro's native `save.jkr` on blind start/win, plus manual **Save co-op** in-run and **Resume saved room** from the main lobby |
| 🎲 **Custom Shared Seed** | Host can enter or paste a custom alphanumeric seed in the lobby (synced via `LOBBY_SEED`), or leave blank for a random seed |
| 🏆 **Co-op Stats & MVP Summary** | Tracks both players' total score, contribution %, best hand & score, hands played, and round MVPs; pops up automatically on victory/game-over and is accessible anytime from the Pause menu |
| 🌐 **Adaptive Bilingual UI (EN / ZH)** | Automatically switches between English and Simplified/Traditional Chinese based on Balatro's in-game language setting |
| 🛠️ **Early-Ready Race Fix** | Caches early `READY\|BLIND` clicks before host `BLIND_FOCUS` arrives and preserves `shopready` on `MARKET_OPEN` so ready clicks are never silently dropped |

---

## 📸 Screenshots (Android Verified)

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/02-env-check.png" alt="Environment Check"/>
      <br/><sub><b>1. Environment Check</b>: LuaSocket / LuaJIT arm64 / Lovely 0.10.0 verified</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/03-lobby.png" alt="Co-op Lobby"/>
      <br/><sub><b>2. Co-op Lobby</b>: Auto-detects Wi-Fi / Hotspot / VPN LAN IPv4</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/04-keypad.png" alt="Touch Keypad"/>
      <br/><sub><b>3. Built-in Touch Keypad</b>: Effortless one-hand IP:port entry on mobile</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/05-room-connected.png" alt="Connected Room"/>
      <br/><sub><b>4. Room & Shared Seed</b>: Live P1/P2 handshake, stake picker & custom seed</sub>
    </td>
  </tr>
</table>

---

## 🏗️ Architecture Overview

```mermaid
flowchart LR
    subgraph Android["Android Device · LOVE 11.5 + Lovely 0.10.0"]
        A1["First Launch main.lua"] -->|"Auto-extracts Mods"| A2["Internal Storage ASET/Mods"]
        A2 --> A3["Steamodded 26.829.0 + BalatroCoop 0.2.2"]
        A3 --> A4["Bilingual Lobby / Touch Keypad / MVP Stats / Save"]
    end
    subgraph Net["TCP 22122 · BCOOP_2 Protocol"]
        N1["Heartbeat COOP_PING & PONG<br/>Silent Auto-Reconnect REJOIN_STATE<br/>Shared Seed LOBBY_SEED & Stats STATS_SYNC"]
    end
    subgraph Peer["Partner Device · Android or Windows PC"]
        P1["Balatro 1.0.1o-FULL + Matching BalatroCoop"]
    end
    A4 <--> N1
    N1 <--> P1
```

---

## 🛠️ Build Your Own Zero-Root APK

### Prerequisites
1. **Legally purchased PC `Balatro` (`1.0.1o-FULL`)** (`Balatro.exe`)
2. **`base.apk`** from [`WilsontheWolf/lovely-mobile-maker`](https://github.com/WilsontheWolf/lovely-mobile-maker) (LÖVE `11.5` + Lovely `0.10.0` + `LuaSocket`)
3. **Steamodded (`smods`)** `26.829.0` (or `26.829.0`–`26.1002.0`), extracted
4. **Android SDK Build-Tools** (`zipalign`, `apksigner`) and JDK `keytool`

### One-Command Build (Windows PowerShell)

```powershell
.\scripts\build_android_apk.ps1 `
    -BaseApk "D:\path\to\base.apk" `
    -BalatroDir "C:\Program Files (x86)\Steam\steamapps\common\Balatro" `
    -SmodsDir "D:\path\to\smods" `
    -OutApk ".\Balatro-Lovely-Android.apk"
```

### Install & First Launch (No Root / No File Manager Needed)
1. Install the generated `Balatro-Lovely-Android.apk` on your Android phone (or run [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) over USB).
2. **First launch** (`Lovely Mobile Maker`): automatically extracts the bundled mods into internal storage and exits cleanly after ~1–2 seconds (**normal one-time setup, not a crash**).
3. **Second launch**: boots straight into Balatro with **Steamodded** and **BalatroCoop** ready to play!

---

## 🎮 How to Play Co-op

> [!TIP]
> For **Android ↔ PC** co-op, install the same [`Mods/BalatroCoop`](Mods/BalatroCoop) folder on your PC so both sides share reconnect, save/resume, custom seed, and MVP stats support.

1. Connect both devices to the same Wi-Fi, mobile hotspot, or **Tailscale / ZeroTier** virtual LAN.
2. **Host**: Tap **`CO-OP / LAN`** → **`Create room`** → share the displayed IP (and optionally enter/paste a custom **Shared Seed**).
3. **Partner**: Tap **`CO-OP / LAN`** → tap the orange **`Keypad`** button to enter the host IP (or **`Paste IP`**) → **`Join room`**.
4. Both players pick their deck and tap **`Ready`**, then Host taps **`Start together`**!

---

## 📂 Key Modules

| File | Purpose |
| :--- | :--- |
| [`Mods/BalatroCoop/src/i18n.lua`](Mods/BalatroCoop/src/i18n.lua) | Adaptive English / Chinese localization layer |
| [`Mods/BalatroCoop/src/coop_save.lua`](Mods/BalatroCoop/src/coop_save.lua) | Co-op session persistence, native `save.jkr` sync & rejoin state restore |
| [`Mods/BalatroCoop/src/stats.lua`](Mods/BalatroCoop/src/stats.lua) | Authoritative co-op stats sync & MVP / contribution panel |
| [`Mods/BalatroCoop/src/lan.lua`](Mods/BalatroCoop/src/lan.lua) | Windows IP Helper + Android LuaSocket UDP multi-subnet IP probing |
| [`Mods/BalatroCoop/src/lobby.lua`](Mods/BalatroCoop/src/lobby.lua) | Lobby UI, 3×4 touch keypad, shared seed input & reconnect/resume flows |
| [`Mods/BalatroCoop/src/network.lua`](Mods/BalatroCoop/src/network.lua) | Non-blocking TCP, heartbeat, silent auto-reconnect & top status toast |
| [`Mods/BalatroCoop/src/server.lua`](Mods/BalatroCoop/src/server.lua) | Host server: P2 mid-run rejoin, early-ready cache, custom seed & stats |
| [`scripts/build_android_apk.ps1`](scripts/build_android_apk.ps1) | Reproducible zero-root all-in-one APK builder |

---

## 🙏 Credits

* Original Co-op Mod: [BalatroCoop](Mods/BalatroCoop/README.md) by MAVU (see [`LICENSE`](Mods/BalatroCoop/LICENSE))
* Modding Framework: [Steamodded (smods)](https://github.com/Steamodded/smods) & [lovely-injector](https://github.com/ethangreen-dev/lovely-injector)
* Android LÖVE + Lovely Base: [WilsontheWolf/lovely-mobile-maker](https://github.com/WilsontheWolf/lovely-mobile-maker)
* Base Game: Balatro by LocalThunk
