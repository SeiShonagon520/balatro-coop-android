# BalatroCoop — Two-player cooperative Balatro

Play together on Android and Windows with shared blind goals and shop stock. Both players use the same BalatroCoop release.

## Install

Get the Android APK or Mod ZIP from the [latest release](https://github.com/SeiShonagon520/balatro-coop-android/releases/latest).

- **Android.** Install the APK and open the game. If the game exits after extracting the bundled mods, open it again.
- **Windows.** Close Balatro and install Lovely and Steamodded. Back up any existing BalatroCoop folder and extract the Mod ZIP to `%AppData%\Balatro\Mods`. Keep `BalatroCoop.json`, `main.lua`, `src`, and `lovely` together in a single `Mods\BalatroCoop` folder. The [Windows installation guide](https://github.com/SeiShonagon520/balatro-coop-android/blob/main/README_EN.md#quick-start) also links to the backup and installation script.

Networking uses the LuaSocket bundled with Balatro's LÖVE runtime. Open **CO-OP / LAN → Environment check** to see installed versions and network status.

## Host

1. Connect both devices to the same trusted Wi-Fi or Ethernet LAN.
2. Start Balatro and select **CO-OP / LAN**. Review **Environment check**.
3. The home page shows **Your LAN IP**, chosen from your physical Wi-Fi/Ethernet default route. If no unique address can be chosen, use **Show all addresses** to select the network shared with your partner. Loopback, link-local and known virtual adapters are excluded.
4. Click **Create room**. Share the address under **Give this IP to the other player**; **Copy IP** copies exactly that address. The port is **TCP 22122**.
5. Choose decks, both click Ready, then the Host clicks Start together.

## Join

1. Open **CO-OP / LAN** and enter the other player's IP in the empty **Enter host LAN IP** box, for example `192.168.1.20`. **Your LAN IP** above it is your own address, for sharing if you host.
2. Click **Join room**, choose a deck and click Ready.
3. For two game instances on one PC, use `127.0.0.1`. This does not test a real LAN or firewall.

Invalid IP, timeout, unreachable Host, full room, version mismatch and network/dependency errors have separate messages. A timeout can mean a wrong IP, blocked firewall or disconnected Host; the mod cannot reliably distinguish those causes from a TCP timeout alone.

Join a dedicated room by entering its `IPv4:port` on both devices. The dedicated server defaults to TCP 47291. LAN rooms default to TCP 22122. Upgrade existing dedicated servers to the v0.4.2 server script for the Boss reroll and readiness fix. See the [dedicated-server guide](https://github.com/SeiShonagon520/balatro-coop-android/blob/main/README_EN.md#run-a-dedicated-server-manually).

For an existing TCP tunnel, forward its external port to the host game at `127.0.0.1:22122`. Players joining through the tunnel enter its public IPv4 address and external port.

## Windows Firewall

When Windows asks, allow **Balatro** on the **Private** network you trust. Both devices must be on that LAN. Guest Wi-Fi may isolate clients. Direct LAN play uses TCP 22122 and requires no router port forwarding.

## Reconnect and resume

- After a brief disconnect, the client can reconnect to the running room.
- After leaving the room or restarting the game, both players can resume from a checkpoint saved on both devices. Compatible v5 saves require confirmation.
- With extra mods enabled, both players should use 0.4.4 with matching mod configurations. Host a LAN room or use a dedicated server running v0.4.2 or later. Keep the same configuration when resuming a saved run.

## Match reports

Choose **Export HTML report** from the scoreboard during a run, at results, or in co-op history. The HTML includes each player's contribution, best and average hands, round MVPs, and match medals. Open it offline from the game save folder on Windows or Downloads → BalatroCoop on Android 10 and later.

## Compatibility

Game target is **Balatro 1.0.1o-FULL** with **LÖVE 11.5 / LuaJIT (Lua 5.1 ABI)** on Android or Windows x64. The co-op protocol is **BCOOP_3**.

| Status | Steamodded / Lovely | Co-op |
| --- | --- | --- |
| **Verified** | 26.829.0 + 0.9.0; recorded user game sessions | Allowed |
| **Supported** | Steamodded 26.829.0–26.1002.0 and Lovely 0.9.0–0.10.0, including mixed combinations | Allowed; not every combination has been individually tested |
| **Unverified** | Newer versions (or an unrecognized/custom version label) | Allowed with a compatibility notice |
| **Incompatible** | Below either minimum, or an explicitly recorded known incompatibility | Blocked with a reason |

Newer versions show **Newer version detected — compatibility not yet verified**. They do not require a new BalatroCoop release just to pass a version whitelist. The known-incompatible list is currently empty. Missing dependencies or an unavailable networking backend still require repair.

The dependency status reflects recorded use of a specific version pair. Clean Windows and mod-manager installation and full two-PC gameplay have limited verification. See the [0.4.0 verification record](https://github.com/SeiShonagon520/balatro-coop-android/blob/main/docs/mod-center-0.4-plan.md#040-审核与使用记录) for the scenarios tested.

## Bug report

When opening a [GitHub issue](https://github.com/SeiShonagon520/balatro-coop-android/issues), include the following details.

- **Environment check → Copy diagnostics** from both players.
- Your installation method, Android or Windows version and whether both players use LAN or a dedicated server.
- Which player performed each action, steps to reproduce, and a screenshot or short video.
- The relevant Lovely log from `%AppData%\Balatro\Mods\lovely\log` (a manager may use a profile-specific Mods folder). Remove personal paths and IPs before posting publicly. Do not upload your entire save folder.
