# Changelog

## 0.4.7

- Expand Android Mod Manager package compatibility: support nested `main_file` paths (e.g. `src/main.lua`), duplicate manifests with the same mod ID in one directory, non-alphanumeric mod IDs, legacy `--- STEAMODDED HEADER` `.lua` files, and Lovely-only (`lovely.toml` / `lovely/*.toml`) packages.
- Align dependency constraint matching with Steamodded (`*` wildcards like `26.1002.*`, `|` alternatives, `>>`/`<<` operators, and `SMODS.provided_mods`), check native disabled dependencies, strip UTF-8 BOMs, skip `__MACOSX`/`.git` junk directories, retry transient catalog fetches, roll back failed enable/restore directory moves, and consume the one-shot crash recovery notice.
- Fix missing `C.log.warn`/`C.log.error` helpers, include `G.GAME.round` in host blind signatures, fall back to `centers` atlas in opponent hand previews, preserve silent auto-reconnect status, grant a resume ping grace window after Android backgrounding, and avoid locking pre-game lobby slots on `PEER_LEFT`.
- Harden LAN and dedicated servers: stop sending pre-verification lobby snapshots, evict stale half-open sockets on authenticated `REJOIN`, isolate client drain errors, validate `MARKET_OPEN`/`MARKET_STOCK` payloads, and clean stale bundled mod folders on Android APK upgrades.
- Update the main-menu top-right version badge to v0.4.7 and make it clickable to open the GitHub repository page.

## 0.4.0

- Add a Thunderstore Mod Manager for Android with search, version selection, installation, enable/disable, and recoverable deletion.
- Validate compatible Steamodded manifests and declared dependencies before installation. Keep core frameworks pinned to the Android bundle.
- Check both co-op clients' enabled Mod profile before ready/start on LAN and updated dedicated servers. Keep checkpoints for each profile separate.

## 0.3.0 — Co-op progress and recovery

- Count random and custom-seed co-op toward native profile stats and collection progress.
- Save matched, profile-scoped co-op checkpoints and a per-run history. Compatible v5 saves require manual confirmation.
- Count round MVPs after all hands settle. Keep the original win and loss controls available from the result screen.
- Preserve player slots on dedicated-server reconnect and close rooms cleanly after a run or an interrupted shop commit.
- Resume the newest shared checkpoint from an idle LAN room or dedicated server. Import an eligible solo save as an independent copy for each player.
- Keep booster selection active during shared voucher redemption. Preserve committed phase and settlement work on reconnect.
- Persist mutually confirmed room checkpoints across dedicated-server restarts, with a protected local copy and a recovery action for stalled runs.
- Update both clients and dedicated servers to BCOOP_3.

## 0.2.2 — remote address input, 2026-10-13

- Accept LAN/public IPv4 addresses with an optional TCP port for externally configured tunnels. Default connections still use 22122; hosting still binds 0.0.0.0:22122.
- Allow colon entry and retain the selected port through asynchronous connection completion.
- Publish Thunderstore only; no gameplay or wire protocol changes.

## 0.2.1 — alpha packaging update, 2026-10-12

- Publish the explicit Steamodded/Lovely Thunderstore requirements and updated player README under version 0.2.1.
- Keep the opponent information popup fix and MAVU author credit. No gameplay or protocol changes.

## 0.2.0 — distribution alpha candidate, 2026-10-11

- Fix a missing local text-row helper that crashed the opponent information popup after module splitting; cover waiting/empty/populated inventories, pagination and popup cleanup.

- Show one detected physical LAN/default-route IPv4 on the room home and host pages; ambiguous addresses have an explicit chooser. Keep the Join field empty with an Enter host LAN IP placeholder.
- Copy IP copies the displayed local address. Host binding remains 0.0.0.0:22122 and the network protocol is unchanged.
- Corrected Vortex 1.0.1 / Thunderstore manager status to pending clean-profile QA.
- Replace exact-pair approval with minimum supported versions, Supported ranges, recorded Verified combinations and an explicit known-incompatible list. Future versions are Unverified and allowed; compatible installed frameworks are not downgraded.
- Fixed Steam Browse fallback and added independent manifest/x64/library validation.
- Recognize Lovely 0.10.0 winmm.dll by hash; verified old DLL migration with external backup, rollback and unknown-injector protection.
- Added installer policy/filesystem tests; kept real Windows and Steam Balatro acceptance separate. No gameplay changes.

- Use protected loading of the LuaSocket built into LÖVE; missing networking leaves solo available.
- Add environment diagnostics, first-entry check, LAN IP/Copy IP and categorized nonblocking connection errors.
- Bump handshake to BCOOP_2 and require matching Mod version before room actions. Gameplay transactions/barriers remain unchanged.
- Add one-source platform packaging, pinned official dependency downloads, NSIS Windows installer, upgrade backup and reversible uninstall.
- Add player README, development docs, release provenance, tag-triggered draft releases and honest QA gates.
- Windows/Steam clean installation, manager deployment and gameplay acceptance are NOT RUN. Manager flows are PENDING_CLEAN_PROFILE_QA; this is not a certified public release.

## 0.1.2 — 2026-10-03

- Set co-op blind scaling to 2 + the number of Plasma decks, replacing native per-player scaling to prevent double multiplication. Solo runs keep native scaling.
- Render shop Next Round readiness as geometric checkmarks attached to native UI layout, without depending on Unicode font coverage. Readiness and cancellation retain the existing server protocol.
- Protocol remains BCOOP_1; both players should update and start a new run.

## 0.1.1 — 2026-10-03

- Restore three graphics.print calls incorrectly changed into debug logging during refactoring: remote cursor label and ready-marker shadow/text.
- Add rendering-path regression tests for blind/shop cursors, ready markers and expired cursor packets; add a static check against corrupted graphics namespaces.
- Protocol remains BCOOP_1. No gameplay changes.

## 0.1.0 — 2026-10-03

Behavior-preserving refactor based on the uploaded V12.16 prototype.

- Replaced the 4,275-line entry script with a dependency-ordered module loader.
- Consolidated four server message layers and four client message layers into explicit dispatcher registrations.
- Consolidated three Game draw layers, two update layers, two shop install/update layers, and three room cleanup layers.
- Removed the overridden, unreachable pre-native shop renderer. Kept the active native renderer, localization and viewport conversion.
- Separated room, game, market and UI state; moved captured callback references to their own hook namespace.
- Version comes from the mod manifest. Bumped the protocol to BCOOP_1 to prevent mixed old/new clients.
- Added authenticated snapshot queries, passive revisioned snapshot receipt and debug logging.
- Preserved transaction IDs, epoch/revision checks, applied-ID payment guard, pack acceptance, deferred vouchers and native-event/animation barriers.
- Added reproducible baseline traces, protocol tests, syntax/structure checks, documentation and conservative license notice.

No new gameplay, blind multiplier adjustment, reconnect, automatic resync, or server-side hand simulation was added.
