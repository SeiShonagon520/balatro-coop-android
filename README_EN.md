<div align="center">

# Balatro Co-op for Android

**Play blinds together across Android and Windows, share a shop, and resume from a common checkpoint.**

[![Quark Netdisk Mirror](https://img.shields.io/badge/Quark_Netdisk-CN_Mirror-FF6A00?style=for-the-badge)](https://pan.quark.cn/s/6b6262d9fd8d)
[![Download Android APK](https://img.shields.io/badge/GitHub-Android_APK-238636?style=for-the-badge&logo=android&logoColor=white)](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Android.apk)
[![Download Mod](https://img.shields.io/badge/GitHub-Mod_Update-1f6feb?style=for-the-badge)](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Mod.zip)
[![Release v0.3.0](https://img.shields.io/badge/Release-v0.3.0-8957e5?style=for-the-badge)](https://github.com/SeiShonagon520/balatro-coop-android/releases/tag/v0.3.0)

[简体中文](README.md) · English

<img src="docs/images/01-main-menu.png" alt="Balatro Android main menu with a co-op entry" width="860">

</div>

## Download and install

- **GitHub Releases**: [Android APK](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Android.apk) · [Mod update ZIP](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Mod.zip)
- **Quark Netdisk (Fast mirror in China)**: [Download from Quark](https://pan.quark.cn/s/6b6262d9fd8d) (Quark App share code: `/~292c3chkCA~:/`)

| What you want to do | File to use |
| --- | --- |
| Install from scratch on Android | **Android APK**. No root required. First launch extracts the bundled mods and exits once. Open the app again. |
| Update an existing install or join from Windows | **Mod update ZIP**. Back up saves, close the game, and replace the `Mods/BalatroCoop` folder. The PC game needs Steamodded and Lovely. |

> [!IMPORTANT]
> **Keep your old installation and saves until you have a backup.** This release has a new signing key, so it cannot update a build signed with a different key. Use the ZIP if you can access the installed game's `Mods` folder.
>
> The APK was tested on an Android emulator with **4 KB pages**. The base package's native libraries failed to load in the **16 KB** test environment.

**Versions**: Balatro `1.0.1o-FULL` · BalatroCoop `0.3.0` · Steamodded `26.829.0` · Lovely `0.10.0` (Android). Both players and the dedicated server must use **`BCOOP_3`**.

## Quick-start helper scripts

| Script | Platform | Purpose |
| --- | --- | --- |
| [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) | Windows | Install the APK over USB via ADB and trigger first-launch mod extraction (supports drag-and-drop APK) |
| [`scripts/一键安装PC端Mod.bat`](scripts/一键安装PC端Mod.bat) | Windows | Back up your existing PC `BalatroCoop` mod & Profile 1 save, then install/update from ZIP or repo |
| [`scripts/一键启动房间服.bat`](scripts/一键启动房间服.bat) | Windows | Check Python 3.10+, print local LAN IPv4 addresses, and launch the dedicated room server |
| [`scripts/start_server.sh`](scripts/start_server.sh) | Linux / macOS | One-command launcher for the dedicated room server (defaults to TCP port `47291`) |

## Start a co-op run

1. Connect to the same Wi-Fi or mobile hotspot. P1 opens **Co-op / LAN → Create room** and shares the displayed address.
2. P2 uses the touch keypad or pastes the address and chooses **Join room**. For a self-hosted dedicated server (launched via `scripts/一键启动房间服.bat` or `scripts/start_server.sh`), both players join its address.
3. Choose your decks and ready up. P1 selects **Start together**. You combine scores on each blind and shop from shared stock with separate wallets. To sell an eligible card, drag it into the sell box on the right.

<table>
<tr>
<td width="50%" align="center"><img src="docs/images/04-keypad.png" alt="Touch keypad for the IPv4 address and port"><br>Touch keypad</td>
<td width="50%" align="center"><img src="docs/images/06-shared-shop.png" alt="Shared co-op shop and separate card inventories"><br>Shared shop</td>
</tr>
</table>

## Reconnect and restore

- **Brief disconnection**: The client attempts to rejoin the running game if the room is still active.
- **After leaving or restarting**: Both players return to the lobby. Original P1 selects **Resume co-op save**. Both ready up, then P1 chooses **Resume together** to load the newest checkpoint both devices have. For old co-op saves, each player needs the matching `save.jkr` and `balatro_coop_save.lua`.
- **Start co-op from a solo save**: P1 can select **Import solo save**. Each player gets a copy of the same progress. Supported saves use the same game version and are at blind selection, the shop, or hand selection. The source save stays available.
- **Dedicated-server recovery**: If a run stalls or your partner is still in the old room, choose **Recover from a shared checkpoint**. Progress after that checkpoint is rolled back. The server records checkpoints only after both clients confirm their local writes. Decks, items, and money stay on each device.

<details>
<summary><b>Build your own APK or run a dedicated server manually</b></summary>

### Build the APK

Use your legally purchased `Balatro.exe`, a [Lovely Mobile Maker base APK](https://github.com/WilsontheWolf/lovely-mobile-maker), [Steamodded](https://github.com/Steamodded/smods), and Android SDK Build-Tools. In Windows PowerShell:

```powershell
.\scripts\build_android_apk.ps1 -BaseApk ".\base.apk" -BalatroDir "D:\Balatro" -SmodsDir "D:\smods" -OutApk ".\BalatroCoop.apk"
```

### Run a dedicated server

```bash
python3 scripts/balatro_coop_server.py --port 47291 --checkpoint-file /your/persistent/path/checkpoints.sqlite3
```

Requires Python 3.10 or later. Reuse the same database after restarts. Players join the address and port of the server you set up. On the same LAN, either player can also host directly.

[Architecture](docs/images/architecture-en.svg) · [Protocol integration tests](tests/test_dedicated.py)

</details>

## Credits

**MAVU** created the original BalatroCoop mod. This repository maintains the Android port, touch controls, and dedicated server. Balatro belongs to its respective rights holders.

[Mod license](Mods/BalatroCoop/LICENSE) · [Third-party notices](Mods/BalatroCoop/THIRD_PARTY_NOTICES.md) · [Changelog](Mods/BalatroCoop/CHANGELOG.md) · [Report an issue](https://github.com/SeiShonagon520/balatro-coop-android/issues)
