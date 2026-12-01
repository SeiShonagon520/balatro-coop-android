# BalatroCoop — 2-player LAN cooperative Balatro

**ALPHA** · **Windows/Steam** · **Both players need the same version**

Release candidate: clean Windows, mod-manager and multi-Ante acceptance tests are still pending. This is not yet a verified public release.

## Install

Choose **one** installation method. Close Balatro before installing or updating. Do not combine a mod manager and the standalone installer for the same copy.

- **GitHub / new players:** download `BalatroCoop-Setup-Windows.exe` from the author's release. Run it, review the detected Steam folder and click OK. Setup installs the mod and downloads missing pinned dependencies from their official GitHub sources. It leaves saves and other mods alone. Start Balatro through Steam. The installer is currently unsigned; do not turn off Defender or other protection if Windows blocks it.
- **Nexus / Vortex (recommended manager route once QA passes):** manage Balatro with the Balatro extension **1.0.1**, which recognizes Lovely `winmm.dll` and installs Lovely/Steamodded. Use **Download with Mod Manager → Install → Enable → Deploy → Launch**. Let Vortex manage shared dependencies; do not run standalone Setup on that deployment. This candidate is **PENDING_CLEAN_PROFILE_QA**; successful installation and launch have not yet been verified here.
- **Thunderstore / r2modman:** Balatro has **Install with App** and formal Steamodded/Lovely dependency packages. Use **Install with App → Download with dependencies → Launch**. The package declares Steamodded, which brings Lovely. This candidate is **PENDING_CLEAN_PROFILE_QA**; its final directory layout and dependency versions still need an actual clean-profile launch test.
- **Manual fallback / experienced users:** with the matching Steamodded and Lovely already installed, extract `BalatroCoop-vX.Y.Z.zip` into `%AppData%\Balatro\Mods`. The result must be `Mods\BalatroCoop\main.lua` plus `src` and `lovely` in that same folder. Remove the old mod copy first. Do not copy only `main.lua`.

There is **no separate LuaSocket installation**. Networking uses the LuaSocket built into Balatro's LÖVE runtime. Open **CO-OP / LAN → Environment check** to see installed versions. If networking is unavailable, verify Balatro files using Steam and reinstall the mod. Do not download random Lua DLLs.

To update, close the game and run the new Setup. If you installed through a manager, update through that manager. To uninstall Setup's copy, open Windows **Settings → Apps → BalatroCoop → Uninstall**. Only the mod is removed from Mods; a recoverable backup is kept under `%LocalAppData%\BalatroCoop`. Saves and shared dependencies are kept.

## Host

1. Connect both PCs to the same trusted Wi-Fi or Ethernet LAN.
2. Start Balatro and select **CO-OP / LAN**. Review **Environment check**.
3. The home page shows **Your LAN IP**, chosen from your physical Wi-Fi/Ethernet default route. If no unique address can be chosen, use **Show all addresses** to select the network shared with your partner. Loopback, link-local and known virtual adapters are excluded.
4. Click **Create room**. Share the address under **Give this IP to the other player**; **Copy IP** copies exactly that address. The port is **TCP 22122**.
5. Choose decks, both click Ready, then the Host clicks Start together.

## Join

1. Open **CO-OP / LAN** and enter the other player's IP in the empty **Enter host LAN IP** box, for example `192.168.1.20`. **Your LAN IP** above it is your own address, for sharing if you host.
2. Click **Join room**, choose a deck and click Ready.
3. For two game instances on one PC, use `127.0.0.1`. This does not test a real LAN or firewall.

Invalid IP, timeout, unreachable Host, full room, version mismatch and network/dependency errors have separate messages. A timeout can mean a wrong IP, blocked firewall or disconnected Host; the mod cannot reliably distinguish those causes from a TCP timeout alone.

Remote tunnel connections can use `public IPv4:port` in the Join field. For example, an external port of 14908 must be included after the address. Without a port, Join uses 22122. Configure the host's TCP tunnel to forward to `127.0.0.1:22122`; the displayed LAN IP does not automatically change to the tunnel's public endpoint.

## Windows Firewall

When Windows asks, allow **Balatro** on the **Private** network you trust. Both PCs must be on that LAN; guest Wi-Fi may isolate clients. The mod and installer never disable Defender and never add firewall rules silently. No router port forwarding is required for LAN. Do not expose TCP 22122 to the public internet; this alpha has no authentication or encryption.

## Known issues

- ALPHA: back up saves before play. No reconnect or mid-run recovery; after a disconnect both leave and create a fresh room.
- Clean Windows installation and full gameplay QA remain pending for this release candidate.
- Vortex and Thunderstore/r2modman clean-profile installation and launch remain untested for this candidate.
- The unsigned installer has not been tested against SmartScreen on a clean Windows account.
- Shared shop animations, Voucher/Pack timing and simultaneous scoring still need real two-PC regression testing.

## Compatibility

Scope: **Windows 10/11 x64, Steam Balatro, two players on a LAN**. Mac, Linux, Epic, Xbox and internet matchmaking are not supported by this alpha.

Game target: **Balatro 1.0.1o-FULL**, **LÖVE 11.5 / LuaJIT x64 (Lua 5.1 ABI)**.

| Status | Steamodded / Lovely | Co-op |
| --- | --- | --- |
| **Verified** | 26.829.0 + 0.9.0; recorded user game sessions | Allowed |
| **Supported** | Steamodded 26.829.0–26.1002.0 and Lovely 0.9.0–0.10.0, including mixed combinations | Allowed; not every combination has been individually tested |
| **Unverified** | Newer versions (or an unrecognized/custom version label) | Allowed with a compatibility notice |
| **Incompatible** | Below either minimum, or an explicitly recorded known incompatibility | Blocked with a reason |

Newer versions show **Newer version detected — compatibility not yet verified**. They do not require a new BalatroCoop release just to pass a version whitelist. The known-incompatible list is currently empty. Missing dependencies or an unavailable networking backend still require repair.

Verified records actual user game use, not completion of this release's clean-machine, mod-manager or full gameplay acceptance tests. Setup keeps compatible installed versions; missing frameworks use the pinned recommendation. Its separate unknown-DLL integrity protection remains in place and does not determine the in-game compatibility status.

Both players must use the same BalatroCoop release. Gameplay/content mods are not certified; test this mod with only its required dependencies first.

## Bug report

Use the release page's issue tracker or Nexus bug-report tab. Include:

- **Environment check → Copy diagnostics** from both players.
- Your installation method, Windows version and whether both PCs share a LAN.
- Which player performed each action, steps to reproduce, and a screenshot or short video.
- The relevant Lovely log from `%AppData%\Balatro\Mods\lovely\log` (a manager may use a profile-specific Mods folder). Remove personal paths and IPs before posting publicly. Do not upload your entire save folder.
