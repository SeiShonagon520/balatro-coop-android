import asyncio
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from scripts.balatro_coop_server import CheckpointStore, CoopRoom, MOD_VERSION, PROTOCOL_VERSION, codec_encode


class DedicatedRoomTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.room = CoopRoom()
        self.server = await asyncio.start_server(self.room.handle_client, "127.0.0.1", 0)
        self.address = self.server.sockets[0].getsockname()
        self.writers = []

    async def asyncTearDown(self):
        for writer in self.writers:
            writer.close()
            await writer.wait_closed()
        self.server.close()
        await self.server.wait_closed()

    async def read(self, reader, prefix):
        while True:
            line = (await asyncio.wait_for(reader.readline(), 2)).decode().rstrip()
            self.assertTrue(line, f"Connection closed waiting for {prefix!r}")
            if line.startswith(prefix):
                return line

    async def send(self, writer, message):
        writer.write((message + "\n").encode())
        await writer.drain()

    async def join(self, resume=None, checkpoints="", recovery_slot=None):
        reader, writer = await asyncio.open_connection(*self.address)
        self.writers.append(writer)
        await self.read(reader, "WELCOME|")
        suffix = "|".join(resume or ("", "", ""))
        if recovery_slot:
            suffix += f"|RECOVER:{recovery_slot}"
        await self.send(writer, f"COOP_HELLO|{PROTOCOL_VERSION}|{MOD_VERSION}|{checkpoints}|{suffix}")
        slot = (await self.read(reader, "PLAYER_SLOT|")).split("|")[1]
        key = (await self.read(reader, "ROOM_KEY|")).split("|")[1]
        await self.read(reader, f"COOP_PROTOCOL|{PROTOCOL_VERSION}")
        return reader, writer, slot, key

    async def start_run(self, seed=None):
        p1, p2 = await self.join(), await self.join()
        if seed:
            await self.send(p1[1], f"LOBBY_SEED|{seed}")
        await self.send(p1[1], "LOBBY_READY|1")
        await self.send(p2[1], "LOBBY_READY|1")
        await self.read(p1[0], "LOBBY_STATE|1|b_red|b_red|1|1")
        await self.send(p1[1], "LOBBY_START")
        launch = (await self.read(p2[0], "LOBBY_LAUNCH|")).split("|")
        self.assertEqual(len(launch), 6)
        self.assertTrue(launch[2])
        if seed:
            self.assertEqual(launch[2], seed)
        return p1, p2, launch[5]

    async def disconnect(self, *players):
        for player in players:
            player[1].close()
            await player[1].wait_closed()
        for _ in range(100):
            if not self.room.clients:
                return
            await asyncio.sleep(0.01)
        self.fail("Room slots remain occupied")

    async def test_settlement_uses_final_score_and_ignores_replayed_hand(self):
        p1, p2, run_id = await self.start_run("CUSTOM")
        await self.send(p1[1], "BLIND_FOCUS|1|Small|bl_small")
        initial = (await self.read(p2[0], "COOP_CHECKPOINT|")).split("|")
        self.assertEqual(initial[15], run_id)
        self.assertEqual(initial[17], "BLIND:1:Small")
        await self.send(p1[1], "BLIND_FOCUS|1|Small|bl_small")
        await self.send(p1[1], "COOP_PING|checkpoint")
        await self.read(p1[0], "COOP_PONG|checkpoint")
        self.assertEqual(self.room.checkpoint, initial[16])
        await self.send(p1[1], "START_BLIND|bl_small|100")
        await self.read(p2[0], "START_BLIND|")
        await self.send(p1[1], "HAND_PLAYED|Pair|120||1|2|1")
        await self.read(p1[0], "BLIND_WON|")
        await self.send(p1[1], "HAND_PLAYED|Pair|120||1|2|1")
        await self.send(p2[1], "HAND_PLAYED|Flush|200||1|2|1")
        await self.read(p1[0], "HAND_RESULT|2|320|100|1|1")
        await self.send(p1[1], "ROUND_ANIM_DONE|1|2")
        await self.send(p2[1], "ROUND_ANIM_DONE|1|2")
        stats = await self.read(p1[0], "STATS_SYNC|120|200|1|1|120|Pair|200|Flush|0|1")
        self.assertTrue(stats.endswith("|0|1"))
        await self.read(p1[0], "ROUND_SETTLE|1|2")
        state = (await self.read(p1[0], "COOP_CHECKPOINT|")).split("|")
        self.assertEqual(state[8:12], ["320", "2", "120", "200"])
        self.assertEqual(state[14:16], ["1", run_id])
        self.assertEqual(state[17], "EVAL")

    async def test_reverse_order_reconnect_and_then_new_run(self):
        p1, p2, run_id = await self.start_run()
        await self.disconnect(p1, p2)
        again2 = await self.join((run_id, "2", p2[3]))
        self.assertEqual(again2[2], "2")
        await self.read(again2[0], "REJOIN_STATE|")
        again1 = await self.join((run_id, "1", p1[3]))
        self.assertEqual(again1[2], "1")
        await self.send(again1[1], f"COOP_LEAVE|{run_id}")
        await self.read(again2[0], "ROOM_ENDED|")
        await self.disconnect(again1, again2)
        _, _, fresh = await self.start_run()
        self.assertNotEqual(fresh, run_id)

    async def test_both_clients_can_cold_rejoin_without_waiting_for_room_expiry(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        store = CheckpointStore(Path(directory.name) / "checkpoints.sqlite3")
        self.addCleanup(store.db.close)
        self.room.checkpoint_store = store
        p1, p2, run_id = await self.start_run("COLD")
        await self.send(p1[1], "BLIND_FOCUS|1|Small|bl_small")
        checkpoint = (await self.read(p1[0], "COOP_CHECKPOINT|")).split("|")[16]
        for peer in (p1, p2):
            await self.send(peer[1], f"COOP_CHECKPOINT_SAVED|{run_id}|{checkpoint}")
        await self.read(p1[0], "COOP_CHECKPOINT_CONFIRMED|")
        keys = f"{run_id}:{checkpoint}"
        p2[1].close()
        await self.read(p1[0], "PEER_LEFT|2")
        reader, writer = await asyncio.open_connection(*self.address)
        self.writers.append(writer)
        await self.read(reader, "WELCOME|")
        await self.send(writer, f"COOP_HELLO|{PROTOCOL_VERSION}|{MOD_VERSION}|{keys}||||RECOVER:2")
        await self.read(reader, "ROOM_ERROR|Your partner is still in the run.")
        self.assertFalse(self.room.ended)
        await self.disconnect(p1, p2)
        self.assertTrue(self.room.started)
        p2 = await self.join(checkpoints=keys, recovery_slot=2)
        p1 = await self.join(checkpoints=keys, recovery_slot=1)
        self.assertEqual((p1[2], p2[2]), ("1", "2"))
        offer = {1: store.get(run_id, checkpoint)}
        await self.send(p1[1], "LOBBY_LOAD|" + codec_encode(offer))
        await self.read(p2[0], f"ROOM_RESTORE|CHECKPOINT|{run_id}|{checkpoint}")
        await self.send(p1[1], "LOBBY_READY|1|MATCH")
        await self.send(p2[1], "LOBBY_READY|1|MATCH")
        await self.read(p1[0], "LOBBY_STATE|1|b_red|b_red|1|1")
        await self.send(p1[1], "LOBBY_START")
        restored = (await self.read(p2[0], "LOBBY_RESUME|")).split("|")
        self.assertEqual(restored[15:18], [run_id, checkpoint, "BLIND:1:Small"])

    async def test_mod_profile_blocks_mismatch_and_allows_matching_players(self):
        async def join_with(profile):
            reader, writer = await asyncio.open_connection(*self.address)
            self.writers.append(writer)
            await self.read(reader, "WELCOME|")
            await self.send(writer, f"COOP_HELLO|{PROTOCOL_VERSION}|{MOD_VERSION}||||||{profile}")
            await self.read(reader, "COOP_PROTOCOL|")
            return reader, writer
        profile = "a" * 64
        p1 = await join_with(profile)
        p2 = await join_with("b" * 64)
        await self.read(p1[0], "MOD_PROFILE_CHECK|MISMATCH")
        await self.send(p1[1], "LOBBY_READY|1")
        await self.read(p1[0], "ROOM_ERROR|MOD_PROFILE_MISMATCH")
        self.assertFalse(self.room.ready[1])
        p2[1].close()
        await self.read(p1[0], "PEER_LEFT|2")
        p2 = await join_with(profile)
        await self.read(p1[0], "MOD_PROFILE_CHECK|MATCH")
        await self.send(p1[1], "LOBBY_READY|1")
        await self.send(p2[1], "LOBBY_READY|1")
        await self.read(p1[0], "LOBBY_STATE|1|b_red|b_red|1|1")
        await self.send(p1[1], "LOBBY_START")
        await self.read(p2[0], "LOBBY_LAUNCH|")

    async def test_final_loss_releases_the_room(self):
        p1, p2, run_id = await self.start_run()
        await self.send(p1[1], "START_BLIND|bl_small|100")
        await self.read(p2[0], "START_BLIND|")
        await self.send(p1[1], "HAND_PLAYED|Pair|20||1|0|1")
        await self.send(p2[1], "HAND_PLAYED|Pair|30||1|0|1")
        await self.read(p1[0], "BLIND_LOST|50|100|1")
        await self.disconnect(p1, p2)
        _, _, fresh = await self.start_run()
        self.assertNotEqual(fresh, run_id)

    async def test_restore_uses_latest_checkpoint_both_players_have(self):
        p1 = await self.join(checkpoints="saved:latest,saved:common")
        p2 = await self.join(checkpoints="saved:common")
        shared = {
            "mode": "CHECKPOINT", "run_id": "saved", "checkpoint_phase": "EVAL",
            "seed": "SAVED", "stake": 2, "decks": {1: "b_red", 2: "b_blue"},
            "round": 30, "total": 639112, "target": 600000, "rev": 4,
            "won": True, "settled": True, "scores": {1: 400000, 2: 239112},
            "stats": {"p1_hands": 21, "p2_hands": 17},
        }
        await self.send(p1[1], "LOBBY_LOAD|" + codec_encode({
            1: dict(shared, checkpoint="latest", round=31),
            2: dict(shared, checkpoint="common"),
        }))
        await self.read(p2[0], "ROOM_RESTORE|CHECKPOINT|saved|common")
        await self.send(p1[1], "LOBBY_READY|1|MATCH")
        await self.send(p2[1], "LOBBY_READY|1")
        await self.read(p2[0], "ROOM_ERROR|CHECKPOINT_MISMATCH")
        await self.send(p2[1], "LOBBY_READY|1|MATCH")
        await self.read(p1[0], "LOBBY_STATE|2|b_red|b_blue|1|1")
        await self.send(p1[1], "LOBBY_START")
        state = (await self.read(p2[0], "LOBBY_RESUME|")).split("|")
        self.assertEqual(state[5:12], ["30", "", "600000", "639112", "4", "400000", "239112"])
        self.assertEqual(state[15:18], ["saved", "common", "EVAL"])
        self.assertEqual(self.room.stats["p2_hands"], 17)

    async def test_cloud_checkpoint_requires_two_writes_and_survives_restart(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        db = Path(directory.name) / "state" / "checkpoints.sqlite3"
        store = CheckpointStore(db)
        self.addCleanup(store.db.close)
        self.room.checkpoint_store = store
        p1, p2, run = await self.start_run("DURABLE")
        await self.send(p1[1], "BLIND_FOCUS|1|Small|bl_small")
        checkpoint = (await self.read(p2[0], "COOP_CHECKPOINT|")).split("|")[16]

        await self.send(p1[1], f"COOP_CHECKPOINT_SAVED|{run}|{checkpoint}")
        await self.send(p1[1], f"COOP_CHECKPOINT_SAVED|{run}|{checkpoint}")
        await self.send(p1[1], f"COOP_RECOVER|{run}")
        await self.read(p1[0], "ROOM_ERROR|CHECKPOINT_MISMATCH")
        self.assertIsNone(store.get(run, checkpoint))
        self.assertFalse(self.room.ended)

        await self.send(p2[1], f"COOP_CHECKPOINT_SAVED|{run}|{checkpoint}")
        await self.read(p1[0], f"COOP_CHECKPOINT_CONFIRMED|{run}|{checkpoint}")
        record = store.get(run, checkpoint)
        self.assertEqual(record["seed"], "DURABLE")
        self.assertNotIn("native", record)

        await self.send(p1[1], f"COOP_RECOVER|{run}")
        await self.read(p2[0], "ROOM_ENDED|Resume from the last shared checkpoint.")
        await self.disconnect(p1, p2)
        self.server.close()
        await self.server.wait_closed()
        restarted = CheckpointStore(db)
        self.addCleanup(restarted.db.close)
        self.room = CoopRoom(restarted)
        self.server = await asyncio.start_server(self.room.handle_client, "127.0.0.1", 0)
        self.address = self.server.sockets[0].getsockname()

        p2 = await self.join(checkpoints=f"{run}:{checkpoint}", recovery_slot=2)
        p1 = await self.join(checkpoints=f"{run}:{checkpoint}", recovery_slot=1)
        self.assertEqual((p1[2], p2[2]), ("1", "2"))
        offered = dict(record, round=900, seed="CLIENT", scores={1: 3})
        await self.send(p1[1], "LOBBY_LOAD|" + codec_encode({1: offered}))
        await self.read(p2[0], f"ROOM_RESTORE|CHECKPOINT|{run}|{checkpoint}")
        await self.send(p1[1], "LOBBY_READY|1|MATCH")
        await self.send(p2[1], "LOBBY_READY|1|MATCH")
        await self.read(p1[0], "LOBBY_STATE|1|b_red|b_red|1|1")
        await self.send(p1[1], "LOBBY_START")
        recovered = (await self.read(p2[0], "LOBBY_RESUME|")).split("|")
        self.assertEqual(recovered[2], "DURABLE")
        self.assertEqual(recovered[5], "0")
        self.assertEqual(recovered[15:18], [run, checkpoint, "BLIND:1:Small"])

    async def test_legacy_save_requires_both_to_confirm(self):
        p1, p2 = await self.join(), await self.join()
        await self.send(p1[1], "LOBBY_LOAD|" + codec_encode({
            1: {"mode": "LEGACY", "seed": "OLD", "stake": 1, "decks": {1: "b_red", 2: "b_blue"},
                "round": 16, "ante": 6, "native_state": 5, "blind_on_deck": "Small"},
        }))
        await self.read(p2[0], "ROOM_RESTORE|LEGACY|OLD|1|b_red|b_blue|6|5|Small")
        await self.send(p2[1], "LOBBY_READY|1")
        await self.read(p2[0], "ROOM_ERROR|CHECKPOINT_MISMATCH")
        await self.send(p2[1], "LOBBY_READY|1|MATCH")
        await self.send(p1[1], "LOBBY_READY|1|MATCH")
        await self.read(p1[0], "LOBBY_STATE|1|b_red|b_blue|1|1")
        await self.send(p1[1], "LOBBY_START")
        state = (await self.read(p2[0], "LOBBY_RESUME|")).split("|")
        self.assertTrue(state[15])
        self.assertEqual(state[16], "legacy")

    async def test_solo_copy_is_forwarded_and_required_before_ready(self):
        p1, p2 = await self.join(), await self.join()
        await self.send(p1[1], "LOBBY_LOAD|" + codec_encode({
            1: {"mode": "SOLO", "seed": "SOLO", "stake": 3, "decks": {1: "b_blue", 2: "b_blue"},
                "round": 18, "target": 123, "total": 25, "hands": {1: 2, 2: 2}},
        }))
        await self.read(p2[0], "ROOM_RESTORE|SOLO|SOLO|3|b_blue")
        await self.send(p1[1], "LOBBY_READY|1|MATCH")
        await self.read(p1[0], "ROOM_ERROR|CHECKPOINT_MISMATCH")
        await self.send(p1[1], "SOLO_SAVE_CHUNK|deadbeef")
        await self.send(p1[1], "SOLO_SAVE_CHUNK|abcd0123")
        await self.send(p1[1], "SOLO_SAVE_END")
        self.assertEqual(await self.read(p2[0], "SOLO_SAVE_CHUNK|"), "SOLO_SAVE_CHUNK|deadbeef")
        self.assertEqual(await self.read(p2[0], "SOLO_SAVE_CHUNK|"), "SOLO_SAVE_CHUNK|abcd0123")
        await self.read(p2[0], "SOLO_SAVE_END")
        await self.send(p2[1], "SOLO_SAVE_READY")
        await self.read(p1[0], "SOLO_SAVE_READY")
        await self.send(p1[1], "LOBBY_READY|1|MATCH")
        await self.send(p2[1], "LOBBY_READY|1|MATCH")
        await self.read(p1[0], "LOBBY_STATE|3|b_blue|b_blue|1|1")
        await self.send(p1[1], "LOBBY_START")
        state = (await self.read(p2[0], "LOBBY_RESUME|")).split("|")
        self.assertEqual(state[5], "18")
        self.assertEqual(state[7:9], ["123", "25"])
        self.assertEqual(state[16:20], ["import", "IMPORT", "2", "2"])

    async def test_invalid_solo_copy_clears_offer_and_allows_normal_start(self):
        p1, p2 = await self.join(), await self.join()
        await self.send(p1[1], "LOBBY_LOAD|" + codec_encode({
            1: {"mode": "SOLO", "seed": "SOLO", "stake": 3, "decks": {1: "b_blue", 2: "b_blue"},
                "round": 18, "target": 123, "total": 25},
        }))
        await self.read(p2[0], "ROOM_RESTORE|SOLO|")
        await self.send(p1[1], "SOLO_SAVE_CHUNK|abcd")
        await self.send(p1[1], "SOLO_SAVE_END")
        await self.read(p2[0], "SOLO_SAVE_END")
        await self.send(p2[1], "SOLO_SAVE_FAILED")
        await self.read(p1[0], "ROOM_RESTORE|NONE")
        await self.read(p1[0], "ROOM_ERROR|SOLO_SAVE_UNAVAILABLE")
        await self.send(p1[1], "LOBBY_READY|1")
        await self.send(p2[1], "LOBBY_READY|1")
        await self.read(p1[0], "LOBBY_STATE|1|b_red|b_red|1|1")
        await self.send(p1[1], "LOBBY_START")
        await self.read(p2[0], "LOBBY_LAUNCH|")
        self.assertEqual(self.room.round, 0)
        self.assertFalse(self.room.restore)

    async def test_preserves_settlement_report_across_partner_disconnect(self):
        p1, p2, run = await self.start_run()
        await self.send(p1[1], "START_BLIND|bl_small|100")
        await self.read(p2[0], "START_BLIND|")
        await self.send(p1[1], "HAND_PLAYED|Pair|120||1|1|1")
        await self.read(p1[0], "BLIND_WON|")
        await self.send(p1[1], "ROUND_ANIM_DONE|1|1")
        await self.send(p1[1], "COOP_PING|animation")
        await self.read(p1[0], "COOP_PONG|animation")
        p2[1].close()
        await self.read(p1[0], "PEER_LEFT|2")
        again = await self.join((run, "2", p2[3]))
        await self.read(again[0], "REJOIN_STATE|")
        await self.send(again[1], "ROUND_ANIM_DONE|1|1")
        await self.read(p1[0], "ROUND_SETTLE|1|1")

    async def test_shop_waits_for_pack_and_replays_committed_next(self):
        p1, p2, run = await self.start_run()
        self.room.round = 2
        self.room.market = {
            "epoch": "2.1", "rev": 1, "items": {},
            "present": {1: True, 2: False}, "selections": {}, "owner": 1, "tx": None,
        }
        await self.send(p1[1], "READY|SHOP|2|NEXT")
        await self.read(p1[0], "READY_STATE|SHOP|2|NONE|NONE")
        await self.send(p2[1], "MARKET_PRESENCE|2.1|1")
        await self.send(p2[1], "COOP_PING|market")
        await self.read(p2[0], "COOP_PONG|market")
        await self.send(p1[1], "READY|SHOP|2|NEXT")
        await self.send(p2[1], "READY|SHOP|2|NEXT")
        await self.read(p1[0], "ACTION_COMMIT|SHOP|2|NEXT")
        p2[1].close()
        await self.read(p1[0], "PEER_LEFT|2")
        again = await self.join((run, "2", p2[3]))
        await self.read(again[0], "ACTION_COMMIT|SHOP|2|NEXT")

    async def test_shop_commit_error_ends_room_instead_of_locking_shop(self):
        p1, p2, _ = await self.start_run()
        self.room.round = 1
        self.room.market = {
            "epoch": "1.1", "rev": 1, "seq": 0,
            "items": {1: {"group": "joker", "save": {"cost": 4}}},
            "present": {1: True, 2: True}, "selections": {}, "owner": 1, "tx": None,
        }
        await self.send(p1[1], "MARKET_REQUEST|1.1|1|BUY|1|4")
        await self.read(p1[0], "MARKET_PREPARE|1.1|1")
        await self.send(p1[1], "MARKET_VOTE|1.1|1|YES")
        await self.send(p2[1], "MARKET_VOTE|1.1|1|YES")
        await self.read(p2[0], "MARKET_COMMIT|1.1|1")
        await self.send(p2[1], "MARKET_FAILED|1.1|1")
        await self.read(p1[0], "ROOM_ENDED|Shop transaction interrupted.")
        self.assertTrue(self.room.ended)
        self.assertIsNone(self.room.market["tx"])

    async def test_boss_reroll_updates_focus_clears_stale_ready_and_commits_new_boss(self):
        p1, p2, _ = await self.start_run()
        await self.send(p1[1], "BLIND_FOCUS|2|Boss|bl_hook")
        await self.read(p2[0], "BLIND_FOCUS|2|Boss|bl_hook")
        await self.send(p2[1], "READY|BLIND|2|Boss|bl_hook|SELECT")
        await self.read(p1[0], "READY_STATE|BLIND|2|Boss|bl_hook|NONE|SELECT")
        # Host rerolls boss: focus updates to bl_wheel and stale ready vote clears.
        await self.send(p1[1], "BLIND_FOCUS|2|Boss|bl_wheel")
        await self.read(p2[0], "BLIND_FOCUS|2|Boss|bl_wheel")
        await self.read(p2[0], "READY_STATE|BLIND|2|Boss|bl_wheel|NONE|NONE")
        # Stale READY for previous boss key is rejected and re-snapshots new boss.
        await self.send(p2[1], "READY|BLIND|2|Boss|bl_hook|SELECT")
        await self.read(p2[0], "READY_STATE|BLIND|2|Boss|bl_wheel|NONE|NONE")
        # Ready votes on the rerolled boss commit cleanly with bl_wheel.
        await self.send(p1[1], "READY|BLIND|2|Boss|bl_wheel|SELECT")
        await self.send(p2[1], "READY|BLIND|2|Boss|bl_wheel|SELECT")
        await self.read(p1[0], "ACTION_COMMIT|BLIND|2|Boss|bl_wheel|SELECT")
        await self.read(p2[0], "ACTION_COMMIT|BLIND|2|Boss|bl_wheel|SELECT")

    async def test_late_boss_focus_cannot_change_a_commit(self):
        p1, p2, _ = await self.start_run()
        await self.send(p1[1], "BLIND_FOCUS|2|Boss|bl_hook")
        await self.read(p2[0], "BLIND_FOCUS|2|Boss|bl_hook")
        await self.send(p1[1], "READY|BLIND|2|Boss|bl_hook|SELECT")
        await self.send(p2[1], "READY|BLIND|2|Boss|bl_hook|SELECT")
        await self.read(p1[0], "ACTION_COMMIT|BLIND|2|Boss|bl_hook|SELECT")
        await self.send(p1[1], "READY|BLIND|2|Boss|bl_hook|NONE")
        await self.send(p1[1], "BLIND_FOCUS|2|Boss|bl_wheel")
        await self.send(p1[1], "COOP_PING")
        while True:
            line = (await asyncio.wait_for(p1[0].readline(), 2)).decode().rstrip()
            self.assertTrue(line)
            if line.startswith("COOP_PONG"):
                break
            self.assertNotIn("bl_wheel", line)
        self.assertEqual(self.room.focus, "2|Boss|bl_hook")
        self.assertEqual(self.room.blindcommit, "SELECT")

    async def test_early_ready_only_applies_to_the_selected_boss_key(self):
        p1, p2, _ = await self.start_run()
        await self.send(p1[1], "BLIND_FOCUS|3|Small|bl_small")
        await self.read(p2[0], "BLIND_FOCUS|3|Small|bl_small")
        await self.send(p1[1], "READY|BLIND|3|Boss|bl_hook|SELECT")
        await self.send(p2[1], "READY|BLIND|3|Boss|bl_wheel|SELECT")
        await self.send(p2[1], "COOP_PING")
        await self.read(p2[0], "COOP_PONG")
        await self.send(p1[1], "BLIND_FOCUS|3|Boss|bl_wheel")
        await self.read(p2[0], "READY_STATE|BLIND|3|Boss|bl_wheel|NONE|SELECT")
        self.assertIsNone(self.room.blindcommit)
        await self.send(p1[1], "READY|BLIND|3|Boss|bl_wheel|SELECT")
        await self.read(p2[0], "ACTION_COMMIT|BLIND|3|Boss|bl_wheel|SELECT")

    async def test_client_boss_reroll_broadcasts_and_updates_focus(self):
        p1, p2, _ = await self.start_run()
        await self.send(p1[1], "BLIND_FOCUS|2|Boss|bl_hook")
        await self.read(p2[0], "BLIND_FOCUS|2|Boss|bl_hook")
        await self.send(p1[1], "READY|BLIND|2|Boss|bl_hook|SELECT")
        await self.read(p2[0], "READY_STATE|BLIND|2|Boss|bl_hook|SELECT|NONE")
        await self.send(p2[1], "BOSS_REROLL|2|bl_wheel")
        await self.read(p1[0], "BLIND_FOCUS|2|Boss|bl_wheel")
        await self.read(p1[0], "READY_STATE|BLIND|2|Boss|bl_wheel|NONE|NONE")
        await self.read(p1[0], "BOSS_REROLL|2|bl_wheel|2")
        await self.send(p1[1], "READY|BLIND|2|Boss|bl_wheel|SELECT")
        await self.send(p2[1], "READY|BLIND|2|Boss|bl_wheel|SELECT")
        await self.read(p1[0], "ACTION_COMMIT|BLIND|2|Boss|bl_wheel|SELECT")
        await self.read(p2[0], "ACTION_COMMIT|BLIND|2|Boss|bl_wheel|SELECT")

    async def test_authenticated_rejoin_evicts_occupied_half_open_slot_without_peer_left(self):
        p1, p2, run_id = await self.start_run("HALFOPEN")
        # Keep p2 socket open to simulate a half-open ghost connection on mobile network drop.
        bad_reader, bad_writer = await asyncio.open_connection(*self.address)
        self.writers.append(bad_writer)
        await self.read(bad_reader, "WELCOME|0")
        await self.send(bad_writer, f"COOP_HELLO|{PROTOCOL_VERSION}|{MOD_VERSION}||{run_id}|2|wrong-key||-")
        await self.read(bad_reader, "ROOM_ERROR|ROOM_FULL")
        self.assertEqual(len(self.room.clients), 2)

        new_p2 = await self.join((run_id, "2", p2[3]))
        await self.read(new_p2[0], "REJOIN_STATE|")
        self.assertEqual(await p2[0].readline(), b"")

        await self.send(p1[1], "COOP_PING|after_takeover")
        while True:
            line = (await asyncio.wait_for(p1[0].readline(), 2)).decode().rstrip()
            self.assertFalse(line.startswith("PEER_LEFT|"), f"Unexpected PEER_LEFT: {line}")
            if line == "COOP_PONG|after_takeover":
                break
        await self.send(new_p2[1], "COOP_PING|new_p2_alive")
        await self.read(new_p2[0], "COOP_PONG|new_p2_alive")

    async def test_market_open_and_stock_reject_malformed_or_invalid_center(self):
        p1, p2, _ = await self.start_run("MKTCHECK")
        self.room.round = 1
        bad_stock = codec_encode({1: {"group": "cards", "save": {"save_fields": {"center": "j_bad-key!"}, "ability": {}, "cost": 4}}})
        await self.send(p1[1], f"MARKET_OPEN|1|{bad_stock}")
        await self.read(p1[0], "MARKET_ERROR|Invalid or oversized stock")
        self.assertIsNone(self.room.market)

        good_stock = codec_encode({1: {"group": "cards", "save": {"save_fields": {"center": "j_joker"}, "ability": {}, "cost": 4}}})
        await self.send(p1[1], f"MARKET_OPEN|1|{good_stock}")
        await self.read(p2[0], "MARKET_STATE|1.1|1|")
        await self.send(p1[1], "MARKET_PRESENCE|1.1|1")
        await self.send(p2[1], "MARKET_PRESENCE|1.1|1")
        await self.send(p1[1], "MARKET_REQUEST|1.1|1|BUY|1|4")
        await self.read(p1[0], "MARKET_PREPARE|1.1|1")
        await self.send(p1[1], "MARKET_VOTE|1.1|1|YES")
        await self.send(p2[1], "MARKET_VOTE|1.1|1|YES")
        await self.read(p1[0], "MARKET_COMMIT|1.1|1")
        await self.send(p1[1], f"MARKET_STOCK|1.1|1|{bad_stock}")
        await self.send(p1[1], "COOP_PING|stock_check")
        await self.read(p1[0], "COOP_PONG|stock_check")
        self.assertIsNotNone(self.room.market["tx"])


if __name__ == "__main__":
    unittest.main()
