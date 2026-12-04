<div align="center">

# Balatro Co-op for Android

**Play blinds together across Android and Windows, share a shop, reconnect mid-run, and resume from a shared checkpoint.**

<p>
  <a href="https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.4.7/BalatroCoop-0.4.7-Android.apk"><img src="https://img.shields.io/badge/GitHub-Android_APK-238636?style=for-the-badge&logo=android&logoColor=white" alt="Download Android APK"></a>
  <a href="https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.4.7/BalatroCoop-0.4.7-Mod.zip"><img src="https://img.shields.io/badge/GitHub-PC_/_Mod_Update-1f6feb?style=for-the-badge" alt="Download Mod Update"></a>
</p>

<p>
  <a href="https://github.com/SeiShonagon520/balatro-coop-android/releases/latest"><img src="https://img.shields.io/github/v/release/SeiShonagon520/balatro-coop-android?label=Release&color=8957e5&style=flat-square" alt="Latest Release"></a>
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Windows-0ea5e9?style=flat-square" alt="Platform">
  <img src="https://img.shields.io/badge/Protocol-BCOOP__3-10b981?style=flat-square" alt="Protocol">
  <a href="https://github.com/SeiShonagon520/balatro-coop-android/stargazers"><img src="https://img.shields.io/github/stars/SeiShonagon520/balatro-coop-android?style=flat-square&color=f59e0b" alt="GitHub Stars"></a>
  <a href="Mods/BalatroCoop/LICENSE"><img src="https://img.shields.io/badge/License-MIT-64748b?style=flat-square" alt="License"></a>
</p>

<p>
  <a href="README.md">简体中文</a> · <b>English</b>
</p>

<p>
  <a href="#highlights">Highlights</a> ·
  <a href="#in-game-mod-manager">Mod Manager</a> ·
  <a href="#download">Download</a> ·
  <a href="#quick-start">Quick Start</a> ·
  <a href="#helper-scripts">Helper Scripts</a> ·
  <a href="#reconnect-and-restore">Reconnect &amp; Restore</a> ·
  <a href="#faq">FAQ</a>
</p>

<img src="docs/images/01-main-menu.png" alt="Balatro Android main menu with a co-op entry" width="860">

</div>

---

## Highlights

- **Zero-root all-in-one Android APK**: Bundles Lovely, Steamodded, and BalatroCoop inside one APK—no root or external file manager required.
- **Android × Windows cross-play**: Host directly over the same Wi-Fi / mobile hotspot, or play remotely through a self-hosted dedicated room server.
- **Built for touchscreens**: On-screen IPv4/port keypad, clipboard paste support, and drag-to-sell onto the right-hand sell zone.
- **Co-op scoring & shared shop**: Combine scores to clear blinds while shopping from shared stock with separate wallets and inventories.
- **Reconnect & shared checkpoints**: Auto-rejoin brief drops, resume from the latest dual-confirmed checkpoint, or start co-op from a solo save.
- **One-click helper scripts**: Ready-to-use scripts for USB ADB installation, Windows PC mod backup/install, and dedicated server launch.

## In-game Mod Manager

On Android, open **Mods → Discover & manage** to browse Thunderstore. Search by package name or author. With the game set to Chinese, translated summaries appear where available and the search field accepts Chinese keywords. Choose a version and select **Install this version**. Android shows download progress and the amount transferred. Archives up to 96 MiB are supported. Restart the game after installation. The text size control offers three sizes.

<table>
<tr>
<td width="50%" align="center"><a href="docs/images/07-mod-menu.png"><img src="docs/images/07-mod-menu.png" alt="The native Steamodded Mods list with the Discover and manage entry"></a><br><b>Open from the native Mods list</b><br>Enable or disable installed mods here</td>
<td width="50%" align="center"><a href="docs/images/08-mod-discovery.png"><img src="docs/images/08-mod-discovery.png" alt="Thunderstore search and package list in the Android game"></a><br><b>Discover and manage</b><br>Search, download, remove, and restore</td>
</tr>
</table>

- **Install and restore**: Supports Steamodded JSON manifests (including nested `main_file` paths such as `src/main.lua`, multi-manifest folders, and non-alphanumeric IDs), legacy `--- STEAMODDED HEADER` `.lua` mods, and Lovely-only (`lovely.toml` / `lovely/*.toml`) mods, as well as wildcard, `>>`/`<<`, `|` alternatives, and `provided_mods` constraints. The details screen shows missing dependencies, version requirements, and download size limits before installation. Deleted packages can be restored as disabled. The two menus use the same enable state.
- **Compatibility**: Downloading, loading, and managing Cartomancer 4.17.9 were tested in the Android emulator. Android-verified versions are shown first. Card text and settings follow each mod's own language files. Third-party mods still need individual co-op testing.

## Download

| Goal | File | Links |
| --- | --- | --- |
| **Install or upgrade on Android** (no root) | `BalatroCoop-0.4.7-Android.apk` | [GitHub](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.4.7/BalatroCoop-0.4.7-Android.apk) |
| **Update existing install / join from Windows** | `BalatroCoop-0.4.7-Mod.zip` | [GitHub](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.4.7/BalatroCoop-0.4.7-Mod.zip) |

> [!IMPORTANT]
> - **In-place upgrade**: 0.4.7 uses the official signing certificate and can be installed over older builds with the same signature. The Android installer reports version 0.4.7. Keep the old installation and back up saves if it was signed with a different key.
> - **Version and credits**: Android app info and the in-game watermark both show `0.4.7`. The main menu credits 诺子小姐 for the Android port, and tapping the top-right version badge opens the GitHub repository page.
> - **Page-size compatibility**: Tested on **4 KB page-size** Android environments; the base package's native libraries failed to load in **16 KB page-size** test environments.

**Version matrix**: `Balatro 1.0.1o-FULL` · `BalatroCoop 0.4.7` · `Steamodded 26.829.0` · `Lovely 0.10.0` (Android) · Protocol **`BCOOP_3`** (must match across both players and any dedicated server).

See the [v0.4.7 release notes](https://github.com/SeiShonagon520/balatro-coop-android/releases/tag/v0.4.7) for expanded expansion-mod support, reconnect resilience, and dedicated-server hardening.

For the older 0.3.0 build, use the [GitHub archive](https://github.com/SeiShonagon520/balatro-coop-android/releases/tag/v0.3.0) or the [older Quark mirror](https://pan.quark.cn/s/6b6262d9fd8d).

## Quick Start

### 1. Install on Android or Windows

- **Android (phone only)**: Install `BalatroCoop-0.4.7-Android.apk`. On first launch it extracts bundled mods and exits once (1–2s)—open the app a second time to start playing.
- **Android (PC USB one-click)**: Enable USB debugging, connect your phone, and drag the APK onto [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat).
- **Windows PC**: Close Balatro (requires Lovely + Steamodded) and drag `BalatroCoop-0.4.7-Mod.zip` onto [`scripts/一键安装PC端Mod.bat`](scripts/一键安装PC端Mod.bat) to auto-backup and install.

### 2. Start a co-op run

1. **Same Wi-Fi / mobile hotspot (easiest)**: P1 opens **Co-op / LAN → Create room** and shares the displayed `IP:port`. P2 enters or pastes the address and selects **Join room**.
2. **Remote play (optional dedicated server)**: Launch `scripts/一键启动房间服.bat` (Windows) or `bash scripts/start_server.sh` (Linux/macOS), expose TCP port `47291`, and have **both** players choose **Join room** with the server's `IP:47291`. Upgrade existing dedicated servers to the latest [server script](scripts/balatro_coop_server.py) for half-open rejoin eviction, idle timeout cleanup, and market payload validation.
3. Pick your decks, ready up, and let P1 select **Start together**. Select an owned card to use or sell it with the large buttons on the middle-right. Dragging a Tarot or Planet card into the sell zone also asks for confirmation.

### Play co-op with additional mods

- **Without extra mods**: 0.4.7 keeps `BCOOP_3` and can still use the 0.3.0 dedicated server.
- **With extra mods**: Both players use 0.4.7 and the same enabled mod and framework versions. Host a LAN room or an updated dedicated server. Readiness checks the two profiles. Each third-party gameplay mod still needs co-op testing.
- **Saves**: Each mod profile has its own co-op checkpoints. Enable the run's original mod set before resuming.

### Screenshots

<table>
<tr>
<td width="50%" align="center"><img src="docs/images/04-keypad.png" alt="Touch keypad for the IPv4 address and port"><br><b>Touch keypad</b> · Enter or paste IPv4 &amp; port</td>
<td width="50%" align="center"><img src="docs/images/06-shared-shop.png" alt="Shared co-op shop and separate card inventories"><br><b>Shared shop</b> · Shared stock, separate wallets</td>
</tr>
</table>

<details>
<summary><b>More screenshots (Lobby / Room Ready / Environment Check)</b></summary>
<br>
<table>
<tr>
<td width="33%" align="center"><img src="docs/images/03-lobby.png" alt="Co-op lobby"><br>Co-op lobby</td>
<td width="33%" align="center"><img src="docs/images/05-room-connected.png" alt="Room ready screen"><br>Room &amp; custom seed</td>
<td width="33%" align="center"><img src="docs/images/02-env-check.png" alt="Built-in environment diagnostics"><br>Environment check</td>
</tr>
</table>
</details>

## Helper Scripts

| Script | Platform | Purpose |
| --- | --- | --- |
| [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) | Windows | Install the APK over USB via ADB. The script picks the newest local version or uses the APK dropped onto it. |
| [`scripts/一键安装PC端Mod.bat`](scripts/一键安装PC端Mod.bat) | Windows | Back up the PC mod and Profile 1 save, then install the newest local Mod ZIP or the ZIP dropped onto the script. |
| [`scripts/一键启动房间服.bat`](scripts/一键启动房间服.bat) | Windows | Check Python 3.10+, print local LAN IPv4 addresses, and launch the dedicated room server |
| [`scripts/start_server.sh`](scripts/start_server.sh) | Linux / macOS | One-command launcher for the dedicated room server (defaults to TCP port `47291`) |

## Export a Match Report

[Open the full sample report](https://seishonagon520.github.io/balatro-coop-android/report-example.html)

[![Sample co-op report showing player balances, Joker lineups, and performance charts](docs/images/10-report-example.png)](https://seishonagon520.github.io/balatro-coop-android/report-example.html)


Open the scoreboard from the pause menu, results screen, or co-op history, then select **Export HTML report**. Jump to P1 or P2 to review their recorded balance, Joker lineup, and editions. The report includes a round-by-round balance table and the values behind the radar chart. Older records show where data is unavailable. The file opens offline.

- Android 10 and later save the report to **Downloads → BalatroCoop** by default. Older Android versions can find reports through the game's directory in the system Files app.
- Windows saves to the `reports` folder in the game save directory and opens the file in the default browser.

## Reconnect and Restore

| Scenario | How it works |
| --- | --- |
| **Brief disconnection** | If the game and room are still running, the client automatically attempts to rejoin the active run. |
| **After leaving or restarting** | Both players return to the lobby; P1 chooses **Resume co-op save**, both ready up, and P1 selects **Resume together** to load the newest common checkpoint. |
| **Start co-op from a solo save** | P1 selects **Import solo save** (supported at blind selection, shop, or hand selection on the same game version). Each player gets a copy; the solo save remains intact. |
| **Dedicated-server recovery** | Choose **Recover from a shared checkpoint** if a run stalls. The confirmation shows the saved ante and stage when available. Checkpoints are recorded after both clients confirm disk writes; decks, items, and money remain local. |

## FAQ

<details>
<summary><b>1. The app closed immediately on the very first launch—is that a crash?</b></summary>
<br>
No, that is expected. First launch extracts the bundled Steamodded and BalatroCoop mods into app storage and exits once. Open the app again to play.
</details>

<details>
<summary><b>2. Android says the package conflicts with an existing signature.</b></summary>
<br>
Back up your saves, uninstall the older differently signed build, and install this APK—or update <code>Mods/BalatroCoop</code> directly using the Mod ZIP.
</details>

<details>
<summary><b>3. My partner cannot connect to my room.</b></summary>
<br>
Verify that (1) both devices are on the same Wi-Fi without AP isolation (try a phone hotspot), (2) both sides run <code>v0.4.7</code> / <code>BCOOP_3</code>, and (3) TCP port <code>47291</code> is allowed through the firewall when using a dedicated server.
</details>

<details>
<summary><b>4. Advanced: Architecture, Building the APK, and Manual Dedicated Server</b></summary>
<br>

### Architecture

<p align="center">
  <img src="docs/images/architecture-en.svg" alt="Balatro Co-op Architecture Diagram" width="820">
</p>

### Build the APK

Follow the [MuMu release checks](docs/releasing.md) before publishing an APK.

Use your legally purchased `Balatro.exe`, a [Lovely Mobile Maker base APK](https://github.com/WilsontheWolf/lovely-mobile-maker), [Steamodded](https://github.com/Steamodded/smods), Python 3, Android SDK Build-Tools, and the Android NDK. In Windows PowerShell:

```powershell
.\scripts\build_android_apk.ps1 -BaseApk ".\base.apk" -BalatroDir "D:\Balatro" -SmodsDir "D:\smods" -OutApk ".\BalatroCoop.apk"
```

### Run a dedicated server manually

```bash
python3 scripts/balatro_coop_server.py --port 47291 --checkpoint-file /your/persistent/path/checkpoints.sqlite3
```

Requires Python 3.10 or later. Reuse the same SQLite file across restarts. See [`tests/test_dedicated.py`](tests/test_dedicated.py) for protocol integration tests.

</details>

## Credits and License

**MAVU** created the original BalatroCoop mod. **诺子小姐** maintains this repository's Android port, touch controls, Chinese localization, and dedicated server. Balatro belongs to its respective rights holders.

[Mod license (MIT)](Mods/BalatroCoop/LICENSE) · [Third-party notices](Mods/BalatroCoop/THIRD_PARTY_NOTICES.md) · [Changelog](https://github.com/SeiShonagon520/balatro-coop-android/releases) · [Report an issue](https://github.com/SeiShonagon520/balatro-coop-android/issues)

[Main-menu port credits (v0.4.0 screenshot)](docs/images/09-release-watermark.png)
