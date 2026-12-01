import asyncio
import unittest

from scripts.balatro_coop_server import CoopRoom, MOD_VERSION, PROTOCOL_VERSION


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

    async def join(self, resume=None):
        reader, writer = await asyncio.open_connection(*self.address)
        self.writers.append(writer)
        await self.read(reader, "WELCOME|")
        suffix = "|".join(resume or ("", "", ""))
        await self.send(writer, f"COOP_HELLO|{PROTOCOL_VERSION}|{MOD_VERSION}||{suffix}")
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


if __name__ == "__main__":
    unittest.main()
