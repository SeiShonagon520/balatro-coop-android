#!/usr/bin/env python3
"""
BalatroCoop 0.3.0 (BCOOP_3) Dedicated Private Room Server
- Zero external dependencies (Python 3.10+ asyncio stdlib)
- Full wire parity with BalatroCoop 0.3.0 (Android & PC cross-play)
- Built-in anti-scanner shield (handshake timeout + auto-ban)
- Supports mid-run reconnect for both P1 and P2, custom seed, shared market, and MVP stats
"""

import argparse
import asyncio
import logging
import math
import re
import sqlite3
import time
import uuid
from pathlib import Path
from typing import Any, Dict, Optional

PROTOCOL_VERSION = "BCOOP_3"
MOD_VERSION = "0.3.0"

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
log = logging.getLogger("balatro-coop")


def is_finite_num(val: Any) -> Optional[float]:
    try:
        n = float(val)
        if math.isfinite(n):
            return n
    except (TypeError, ValueError):
        pass
    return None


def fmt_num(n: float) -> str:
    if isinstance(n, float) and n.is_integer() and abs(n) < 1e15:
        return str(int(n))
    return f"{n:.17g}"


def valid_tag_counts(counts: Any) -> bool:
    if not isinstance(counts, dict) or len(counts) > 80:
        return False
    for key, val in counts.items():
        if not isinstance(key, str) or not re.fullmatch(r"[A-Za-z0-9_]+", key):
            return False
        if isinstance(val, bool) or not isinstance(val, (int, float)) or not math.isfinite(val) or val < 0 or val > 160 or val % 1 != 0:
            return False
    return True


def valid_stock(items: Any) -> bool:
    if not isinstance(items, dict) or len(items) < 1 or len(items) > 24:
        return False
    for idx in range(1, len(items) + 1):
        item = items.get(idx)
        if not isinstance(item, dict) or item.get("group") not in ("cards", "voucher", "pack"):
            return False
        save = item.get("save")
        if not isinstance(save, dict):
            return False
        fields = save.get("save_fields")
        ability = save.get("ability")
        cost = save.get("cost")
        center = fields.get("center") if isinstance(fields, dict) else None
        if (
            not isinstance(fields, dict)
            or not isinstance(ability, dict)
            or not isinstance(center, str)
            or not re.fullmatch(r"[A-Za-z0-9_]+", center)
            or isinstance(cost, bool)
            or not isinstance(cost, (int, float))
            or not math.isfinite(cost)
            or cost < 0
            or cost > 1e12
        ):
            return False
    return True


# --- Exact port of BalatroCoop codec.lua (hex-encoded tagged binary) ---
def codec_encode(value: Any) -> str:
    count = 0

    def pack(v: Any, depth: int) -> bytes:
        nonlocal count
        count += 1
        if depth >= 18 or count >= 18000:
            raise ValueError("Shop data too large")
        if v is None:
            return b"z"
        if isinstance(v, bool):
            return b"t" if v else b"f"
        if isinstance(v, (int, float)):
            if not math.isfinite(v):
                raise ValueError("Invalid shop number")
            s = f"{float(v):.17g}".encode("ascii")
            return f"n{len(s)}:".encode("ascii") + s
        if isinstance(v, str):
            b = v.encode("utf-8")
            return f"s{len(b)}:".encode("ascii") + b
        if isinstance(v, dict):
            parts = []
            for k, x in v.items():
                if not isinstance(k, (int, float, str)) or isinstance(k, bool):
                    raise ValueError("Invalid shop key")
                parts.append(pack(k, depth + 1))
                parts.append(pack(x, depth + 1))
            return f"a{len(v)}:".encode("ascii") + b"".join(parts)
        raise ValueError(f"Unsupported type: {type(v)}")

    raw = pack(value, 0)
    if len(raw) > 29000:
        raise ValueError("Shop snapshot exceeds network limit")
    return raw.hex()


def codec_decode(hex_str: str) -> Any:
    if not isinstance(hex_str, str) or len(hex_str) > 58000 or len(hex_str) % 2 != 0:
        return None
    if not re.fullmatch(r"[0-9a-f]*", hex_str):
        return None
    try:
        raw = bytes.fromhex(hex_str)
    except ValueError:
        return None

    pos = 0
    count = 0

    def unpack_value(depth: int) -> Any:
        nonlocal pos, count
        count += 1
        if depth >= 18 or count >= 18000 or pos >= len(raw):
            raise ValueError("Malformed codec stream")
        tag = chr(raw[pos])
        pos += 1
        if tag == "z":
            return None
        if tag == "t":
            return True
        if tag == "f":
            return False
        stop = raw.find(b":", pos)
        if stop == -1 or stop - pos > 6:
            raise ValueError("Missing length delimiter")
        num_str = raw[pos:stop].decode("ascii")
        if not num_str.isdigit():
            raise ValueError("Invalid length")
        n = int(num_str)
        pos = stop + 1
        if n > 29000:
            raise ValueError("Field too large")
        if tag in ("s", "n"):
            if pos + n > len(raw):
                raise ValueError("Truncated value")
            chunk = raw[pos : pos + n].decode("utf-8", errors="replace")
            pos += n
            if tag == "n":
                v = is_finite_num(chunk)
                if v is None:
                    raise ValueError("Non-finite number")
                return int(v) if v.is_integer() and abs(v) < 1e15 else v
            return chunk
        if tag != "a" or n > 4096:
            raise ValueError("Invalid table tag")
        t: Dict[Any, Any] = {}
        for _ in range(n):
            k = unpack_value(depth + 1)
            if not isinstance(k, (int, float, str)) or isinstance(k, bool) or k in t:
                raise ValueError("Invalid/duplicate table key")
            t[k] = unpack_value(depth + 1)
        return t

    try:
        val = unpack_value(0)
        if pos != len(raw):
            return None
        return val
    except Exception:
        return None


class ClientConn:
    def __init__(self, slot: int, reader: asyncio.StreamReader, writer: asyncio.StreamWriter, peer: str):
        self.slot = slot
        self.reader = reader
        self.writer = writer
        self.peer = peer
        self.verified = False
        self.closing = False
        self.key = uuid.uuid4().hex
        self.checkpoints: set[str] = set()
        self.mod_profile = "-"

    def send_line(self, msg: str) -> None:
        if self.closing or self.writer.is_closing():
            return
        try:
            self.writer.write((msg + "\n").encode("utf-8"))
        except Exception:
            self.closing = True

    def close(self) -> None:
        self.closing = True
        try:
            self.writer.close()
        except Exception:
            pass


class CheckpointStore:
    def __init__(self, path: Path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.db = sqlite3.connect(path)
        with self.db:
            self.db.execute("""
                CREATE TABLE IF NOT EXISTS checkpoints (
                    run_id TEXT NOT NULL,
                    checkpoint TEXT NOT NULL,
                    payload TEXT NOT NULL,
                    PRIMARY KEY (run_id, checkpoint)
                )
            """)

    def save(self, data: dict) -> None:
        with self.db:
            self.db.execute(
                "INSERT OR IGNORE INTO checkpoints VALUES (?, ?, ?)",
                (data["run_id"], data["checkpoint"], codec_encode(data)),
            )

    def get(self, run_id: str, checkpoint: str) -> Optional[dict]:
        row = self.db.execute(
            "SELECT payload FROM checkpoints WHERE run_id = ? AND checkpoint = ?",
            (run_id, checkpoint),
        ).fetchone()
        return codec_decode(row[0]) if row else None


class CoopRoom:
    def __init__(self, checkpoint_store: Optional[CheckpointStore] = None) -> None:
        self.checkpoint_store = checkpoint_store
        self.clients: Dict[int, ClientConn] = {}
        self.pending_clients: set[ClientConn] = set()
        self.ban_until: Dict[str, float] = {}
        self.bad_strikes: Dict[str, int] = {}
        self.empty_since: Optional[float] = None
        self.reset_state()

    def reset_state(self) -> None:
        self.started = False
        self.ended = False
        self.run_id = ""
        self.player_keys: Dict[int, str] = {}
        self.run_profiles: Dict[int, str] = {}
        self.checkpoint = ""
        self.recoverable_checkpoint = ""
        self.pending_checkpoints: Dict[str, tuple[dict, set[int]]] = {}
        self.restore: Optional[dict] = None
        self.solo_bytes = 0
        self.solo_ended = self.solo_received = False
        self.checkpoint_phase = ""
        self.checkpoint_state: Optional[tuple[int, int, str]] = None
        self.attempts: Dict[int, int] = {}
        self.stake = 1
        self.seed = ""
        self.custom_seed = ""
        self.decks = {1: "b_red", 2: "b_red"}
        self.ready = {1: False, 2: False}
        self.round = 0
        self.total = 0.0
        self.target = 0.0
        self.rev = 0
        self.scores: Dict[int, float] = {}
        self.hands: Dict[int, float] = {}
        self.done: Dict[int, bool] = {}
        self.won = False
        self.lost = False
        self.settled = False
        self.blind_key = ""
        self.focus: Optional[str] = None
        self.context: Optional[str] = None
        self.blindready: Dict[int, str] = {}
        self.pending_blind_ready: Dict[str, Dict[int, tuple[str, str]]] = {}
        self.blindcommit: Optional[str] = None
        self.shopready: Optional[Dict[int, str]] = None
        self.shopcommit = False
        self.market: Optional[Dict[str, Any]] = None
        self.market_serial = 0
        self.market_arrivals: Dict[int, bool] = {}
        self.stats = {
            "p1_total": 0.0, "p2_total": 0.0,
            "p1_hands": 0, "p2_hands": 0,
            "p1_best": 0.0, "p1_best_hand": "-",
            "p2_best": 0.0, "p2_best_hand": "-",
            "p1_mvps": 0, "p2_mvps": 0,
        }

    def record_strike(self, ip: str) -> None:
        n = self.bad_strikes.get(ip, 0) + 1
        self.bad_strikes[ip] = n
        if n >= 5:
            self.ban_until[ip] = time.monotonic() + 600
            self.bad_strikes[ip] = 0
            log.warning("Banned suspicious IP %s for 10 minutes", ip)

    def is_banned(self, ip: str) -> bool:
        until = self.ban_until.get(ip)
        if until and time.monotonic() < until:
            return True
        if until:
            del self.ban_until[ip]
        return False

    def send(self, slot: int, msg: str) -> None:
        c = self.clients.get(slot)
        if c:
            c.send_line(msg)

    def broadcast(self, msg: str) -> None:
        for c in list(self.clients.values()):
            c.send_line(msg)

    def encode_stats(self) -> str:
        st = self.stats
        return "|".join([
            "STATS_SYNC",
            fmt_num(st["p1_total"]),
            fmt_num(st["p2_total"]),
            str(st["p1_hands"]),
            str(st["p2_hands"]),
            fmt_num(st["p1_best"]),
            str(st["p1_best_hand"]).replace("|", "/"),
            fmt_num(st["p2_best"]),
            str(st["p2_best_hand"]).replace("|", "/"),
            str(st["p1_mvps"]),
            str(st["p2_mvps"]),
        ])

    def encode_session_state(self, tag: str) -> str:
        return "|".join([
            tag,
            str(self.stake),
            str(self.seed),
            str(self.decks.get(1, "b_red")),
            str(self.decks.get(2, "b_red")),
            str(self.round),
            str(self.blind_key or ""),
            fmt_num(self.target),
            fmt_num(self.total),
            str(self.rev),
            fmt_num(self.scores.get(1, 0.0)),
            fmt_num(self.scores.get(2, 0.0)),
            "1" if self.won else "0",
            "1" if self.lost else "0",
            "1" if self.settled else "0",
            self.run_id,
            self.checkpoint,
            self.checkpoint_phase,
            fmt_num(self.hands.get(1, 1)),
            fmt_num(self.hands.get(2, 1)),
            str(self.attempts.get(1, 0)),
            str(self.attempts.get(2, 0)),
        ])

    def make_checkpoint(self, phase: str) -> None:
        state = (self.round, self.rev, phase)
        if self.checkpoint_state == state:
            return
        self.checkpoint_state = state
        self.checkpoint = uuid.uuid4().hex
        self.checkpoint_phase = phase
        self.track_checkpoint()
        self.broadcast(self.encode_session_state("COOP_CHECKPOINT"))

    def track_checkpoint(self) -> None:
        if not self.checkpoint_store or not self.checkpoint or self.checkpoint == "legacy":
            return
        state = {field: getattr(self, field) for field in (
            "run_id", "checkpoint", "checkpoint_phase", "stake", "seed", "round", "blind_key",
            "target", "total", "rev", "won", "lost", "settled",
        )}
        for field in ("decks", "scores", "hands", "attempts", "stats"):
            state[field] = getattr(self, field).copy()
        state["mode"] = "CHECKPOINT"
        self.pending_checkpoints[self.checkpoint] = (state, set())
        while len(self.pending_checkpoints) > 4:
            del self.pending_checkpoints[next(iter(self.pending_checkpoints))]

    def confirm_checkpoint(self, slot: int, run_id: str, checkpoint: str) -> None:
        if run_id != self.run_id or checkpoint not in self.pending_checkpoints:
            return
        state, confirmed = self.pending_checkpoints[checkpoint]
        confirmed.add(slot)
        if confirmed == {1, 2}:
            try:
                self.checkpoint_store.save(state)
            except (sqlite3.Error, ValueError):
                log.exception("Unable to persist shared checkpoint")
                return
            del self.pending_checkpoints[checkpoint]
            if not self.recoverable_checkpoint or checkpoint == self.checkpoint:
                self.recoverable_checkpoint = checkpoint
                self.broadcast(f"COOP_CHECKPOINT_CONFIRMED|{run_id}|{checkpoint}")

    def finish_room(self, message: str) -> None:
        if self.ended:
            return
        self.ended = True
        if self.market:
            self.market["tx"] = None
        self.broadcast(f"ROOM_ENDED|{message}")

    def both_connected(self) -> bool:
        return all(slot in self.clients and self.clients[slot].verified for slot in (1, 2))

    def select_restore(self, payload: str) -> Optional[dict]:
        candidates = codec_decode(payload)
        if not isinstance(candidates, dict) or not 1 <= len(candidates) <= 3:
            return None
        for index in range(1, len(candidates) + 1):
            data = candidates.get(index)
            if not isinstance(data, dict):
                continue
            mode, decks, seed, stake = (data.get(key) for key in ("mode", "decks", "seed", "stake"))
            if (
                mode not in ("CHECKPOINT", "LEGACY", "SOLO")
                or not isinstance(decks, dict)
                or not all(isinstance(decks.get(i), str) and re.fullmatch(r"b_[A-Za-z0-9_]{1,62}", decks[i]) for i in (1, 2))
                or not isinstance(seed, str) or not re.fullmatch(r"[A-Za-z0-9]{1,32}", seed)
                or type(stake) is not int or not 1 <= stake <= 8
                or data.get("lost")
            ):
                continue
            if mode == "CHECKPOINT":
                run_id, checkpoint = data.get("run_id"), data.get("checkpoint")
                if not all(isinstance(token, str) and re.fullmatch(r"[A-Za-z0-9-]{1,80}", token) for token in (run_id, checkpoint)):
                    continue
                if not all(f"{run_id}:{checkpoint}" in self.clients[slot].checkpoints for slot in (1, 2)):
                    continue
                if self.checkpoint_store:
                    try:
                        persisted = self.checkpoint_store.get(run_id, checkpoint)
                    except sqlite3.Error:
                        log.exception("Unable to read shared checkpoint")
                        persisted = None
                    if persisted:
                        return persisted
            elif mode == "SOLO" and decks[1] != decks[2]:
                continue
            elif mode == "LEGACY" and (
                type(data.get("ante")) is not int or type(data.get("native_state")) is not int
                or not isinstance(data.get("blind_on_deck"), str)
                or not re.fullmatch(r"[A-Za-z]{0,16}", data["blind_on_deck"])
            ):
                continue
            return data
        return None

    def restore_state(self, data: dict) -> None:
        self.restore = data
        self.stake = data["stake"]
        self.seed = self.custom_seed = data["seed"]
        self.decks = {i: data["decks"][i] for i in (1, 2)}
        self.ready = {1: False, 2: False}
        for key in ("round", "rev"):
            value = data.get(key)
            setattr(self, key, value if type(value) is int and 0 <= value < 10**9 else 0)
        for key in ("total", "target"):
            value = data.get(key)
            setattr(self, key, value if type(value) in (int, float) and 0 <= value < 1e300 else 0)
        for key in ("scores", "hands", "attempts"):
            table = data.get(key)
            values = table if isinstance(table, dict) else {}
            setattr(self, key, {i: v for i, v in values.items() if i in (1, 2) and type(v) in (int, float) and 0 <= v < 1e300})
        for key in ("won", "settled"):
            setattr(self, key, data.get(key) is True)
        for key in ("blind_key", "checkpoint_phase"):
            value = data.get(key)
            setattr(self, key, value if isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_:.-]{1,80}", value) else "")
        if data["mode"] == "CHECKPOINT":
            self.run_id, self.checkpoint = data["run_id"], data["checkpoint"]
            self.checkpoint_state = (self.round, self.rev, self.checkpoint_phase)
        stats = data.get("stats")
        if isinstance(stats, dict):
            for key, default in self.stats.items():
                value = stats.get(key)
                if type(value) in (int, float) and not isinstance(default, str) and 0 <= value < 1e300:
                    self.stats[key] = int(value) if type(default) is int else value
                elif isinstance(value, str) and isinstance(default, str):
                    self.stats[key] = re.sub(r"[|\r\n]", "/", value)[:80]

    def handle_restore_transfer(self, slot: int, p: list[str], msg: str) -> None:
        if p[0] == "SOLO_SAVE_CHUNK" and slot == 1 and not self.solo_ended and self.both_connected() and len(p) == 2:
            chunk = p[1]
            if len(chunk) <= 20000 and self.solo_bytes + len(chunk) <= 1048576 and re.fullmatch(r"[0-9a-f]+", chunk):
                self.solo_bytes += len(chunk)
                self.send(2, msg)
        elif p[0] == "SOLO_SAVE_END" and slot == 1 and not self.solo_ended and self.solo_bytes > 0:
            self.solo_ended = True
            self.send(2, msg)
        elif p[0] == "SOLO_SAVE_READY" and slot == 2 and self.solo_ended:
            self.solo_received = True
            self.broadcast("SOLO_SAVE_READY")
        elif p[0] == "SOLO_SAVE_FAILED" and slot == 2 and self.solo_ended:
            self.reset_state()
            self.broadcast("ROOM_RESTORE|NONE")
            self.snapshot()
            self.broadcast("ROOM_ERROR|SOLO_SAVE_UNAVAILABLE")

    def mod_profile_status(self) -> str:
        if not self.both_connected():
            return "WAITING"
        if self.clients[1].mod_profile != self.clients[2].mod_profile:
            return "MISMATCH"
        return "MATCH"

    def snapshot(self) -> None:
        self.broadcast("MOD_PROFILE_CHECK|" + self.mod_profile_status())
        self.broadcast("|".join([
            "LOBBY_STATE",
            str(self.stake),
            self.decks.get(1, "b_red"),
            self.decks.get(2, "b_red"),
            "1" if self.ready.get(1) else "0",
            "1" if self.ready.get(2) else "0",
            "1" if 2 in self.clients else "0",
            "1" if self.started else "0",
        ]))
        self.broadcast("LOBBY_SEED|" + str(self.custom_seed or ""))
        data = self.restore
        if data:
            mode = data["mode"]
            if mode == "CHECKPOINT":
                fields = (data["run_id"], data["checkpoint"])
            elif mode == "SOLO":
                fields = (self.seed, self.stake, self.decks[1])
            else:
                fields = (self.seed, self.stake, self.decks[1], self.decks[2], data["ante"], data["native_state"], data["blind_on_deck"])
            self.broadcast("|".join(map(str, ("ROOM_RESTORE", mode, *fields))))

    def phase_snapshot(self) -> None:
        if self.focus:
            self.broadcast("BLIND_FOCUS|" + self.focus)
            self.broadcast(
                f"READY_STATE|BLIND|{self.focus}|{self.blindready.get(1, 'NONE')}|{self.blindready.get(2, 'NONE')}"
            )
            if self.blindcommit:
                self.broadcast(f"ACTION_COMMIT|BLIND|{self.focus}|{self.blindcommit}")
        if self.shopready is not None:
            self.broadcast(
                f"READY_STATE|SHOP|{self.round}|{self.shopready.get(1, 'NONE')}|{self.shopready.get(2, 'NONE')}"
            )
            if self.shopcommit:
                self.broadcast(f"ACTION_COMMIT|SHOP|{self.round}|NEXT")

    def market_snapshot(self) -> None:
        m = self.market
        if not m:
            return
        self.broadcast(f"MARKET_OWNER|{m['epoch']}|{m.get('owner', 1)}")
        self.broadcast(
            f"MARKET_STATE|{m['epoch']}|{m['rev']}|{codec_encode(m['items'])}|{codec_encode(m.get('tags', {}))}"
        )
        for pid, slot in m.get("selections", {}).items():
            self.broadcast(f"MARKET_SELECTION|{m['epoch']}|{m['rev']}|{pid}|{slot}")

    def market_abort(self, reason: str) -> None:
        m = self.market
        if not m or not m.get("tx"):
            return
        self.broadcast(f"MARKET_ABORT|{m['epoch']}|{m['tx']['id']}|{reason}")
        m["tx"] = None

    def market_finish(self) -> None:
        m = self.market
        t = m and m.get("tx")
        if not t or t["phase"] != "commit" or not t["done"].get(1) or not t["done"].get(2):
            return
        if not t.get("stock"):
            return
        m["items"] = t["stock"]
        if t.get("tags") is not None:
            m["tags"] = t["tags"]
        if t["kind"] == "BUY":
            item = m["items"].get(t["slot"])
            if isinstance(item, dict):
                item["sold"] = t["buyer"]
        m["rev"] += 1
        tx_id = t["id"]
        m["tx"] = None
        m["selections"] = {}
        self.market_snapshot()
        self.broadcast(f"MARKET_FINISH|{m['epoch']}|{tx_id}")

    def rejoin_sync(self, slot: int) -> None:
        self.snapshot()
        self.send(slot, self.encode_session_state("REJOIN_STATE"))
        self.send(slot, self.encode_stats())
        if self.recoverable_checkpoint:
            self.send(slot, f"COOP_CHECKPOINT_CONFIRMED|{self.run_id}|{self.recoverable_checkpoint}")
        self.phase_snapshot()
        if self.market:
            self.market_snapshot()
        if self.both_connected():
            self.broadcast(f"PEER_REJOINED|{slot}")
        else:
            self.send(slot, f"PEER_LEFT|{3 - slot}")

    def assign_slot(self, conn: ClientConn, requested: int) -> bool:
        slot = conn.slot
        if requested == slot:
            return True
        other = self.clients.get(requested)
        if other and other.verified:
            return False
        if other:
            self.clients[slot] = other
            other.slot = slot
        else:
            del self.clients[slot]
        self.clients[requested] = conn
        conn.slot = requested
        return True

    def handle_message(self, slot: int, msg: str) -> None:
        c = self.clients.get(slot)
        if not c:
            return
        p = msg.split("|")
        k = p[0]

        if k == "COOP_HELLO":
            if len(p) < 3 or p[1] != PROTOCOL_VERSION:
                self.send(slot, "ROOM_ERROR|PROTOCOL_MISMATCH")
                c.closing = True
                return
            if p[2] != MOD_VERSION:
                self.send(slot, "ROOM_ERROR|VERSION_MISMATCH")
                c.closing = True
                return
            profile = p[8] if len(p) > 8 else "-"
            if profile != "-" and not re.fullmatch(r"[a-f0-9]{64}", profile):
                self.send(slot, "ROOM_ERROR|MOD_PROFILE_MISMATCH")
                c.closing = True
                return
            c.mod_profile = profile
            if self.started and not self.ended and not self.lost and len(p) >= 8 and p[7] in ("RECOVER:1", "RECOVER:2"):
                # A cold client cannot resume the unsaved live state. Open a
                # restore lobby only when nobody is still playing and this
                # device advertises a confirmed checkpoint for this run.
                if self.recoverable_checkpoint:
                    key = f"{self.run_id}:{self.recoverable_checkpoint}"
                    if key in p[3][:400].split(","):
                        if any(peer.verified for peer in self.clients.values()):
                            self.send(slot, "ROOM_ERROR|Your partner is still in the run. Ask them to recover from the shared checkpoint.")
                            c.closing = True
                            return
                        self.reset_state()
            if not self.started and len(p) >= 5 and p[4]:
                self.send(slot, "ROOM_ENDED|This co-op room has ended.")
                c.closing = True
                return
            if self.started:
                if self.ended or self.lost:
                    self.send(slot, "ROOM_ENDED|This co-op room has ended.")
                    c.closing = True
                    return
                requested = int(p[5]) if len(p) >= 7 and p[5] in ("1", "2") else None
                if not requested or p[4] != self.run_id or p[6] != self.player_keys.get(requested):
                    self.send(slot, "ROOM_ERROR|ROOM_FULL")
                    c.closing = True
                    return
                if profile != self.run_profiles.get(requested, "-"):
                    self.send(slot, "ROOM_ERROR|MOD_PROFILE_MISMATCH")
                    c.closing = True
                    return
                if not self.assign_slot(c, requested):
                    self.send(slot, "ROOM_ERROR|ROOM_FULL")
                    c.closing = True
                    return
                slot = c.slot
                c.key = self.player_keys[slot]
            elif len(p) >= 8 and p[7] in ("RECOVER:1", "RECOVER:2"):
                if not self.assign_slot(c, int(p[7][-1])):
                    self.send(slot, "ROOM_ERROR|ROOM_FULL")
                    c.closing = True
                    return
                slot = c.slot
            c.verified = True
            c.checkpoints = set(p[3][:400].split(",")) if len(p) >= 4 else set()
            self.send(slot, f"PLAYER_SLOT|{slot}")
            self.send(slot, f"ROOM_KEY|{c.key}")
            self.send(slot, f"COOP_PROTOCOL|{PROTOCOL_VERSION}")
            log.info("P%d verified (%s)", slot, c.peer)
            if self.started:
                self.rejoin_sync(slot)
            else:
                self.snapshot()
            return

        if not c.verified:
            return

        if k == "COOP_PING":
            self.send(slot, f"COOP_PONG|{p[1] if len(p) > 1 else ''}")
            return

        if k == "LOBBY_LOAD" and slot == 1 and not self.started and not self.restore and len(p) == 2:
            if not self.both_connected():
                self.send(slot, "ROOM_ERROR|Join with both players before choosing a save.")
                return
            data = self.select_restore(p[1])
            if not data:
                self.send(slot, "ROOM_ERROR|CHECKPOINT_MISMATCH")
                return
            self.restore_state(data)
            self.snapshot()
            return

        if not self.started and self.restore and self.restore["mode"] == "SOLO" and k.startswith("SOLO_SAVE_"):
            self.handle_restore_transfer(slot, p, msg)
            return

        if k == "LOBBY_SEED" and slot == 1 and not self.started and not self.restore:
            raw = p[1] if len(p) > 1 else ""
            self.custom_seed = re.sub(r"[^A-Z0-9]", "", raw.upper())[:16]
            self.snapshot()
            return

        if k == "LOBBY_DECK" and not self.started and not self.restore and len(p) >= 2 and re.fullmatch(r"b_[A-Za-z0-9_]+", p[1]):
            self.decks[slot] = p[1]
            self.ready[slot] = False
            self.snapshot()
            return

        if k == "LOBBY_STAKE" and slot == 1 and not self.started and not self.restore and len(p) >= 2:
            try:
                n = int(p[1])
                if 1 <= n <= 8:
                    self.stake = n
                    self.ready = {1: False, 2: False}
                    self.snapshot()
            except ValueError:
                pass
            return

        if k == "LOBBY_READY" and not self.started and len(p) >= 2:
            status = self.mod_profile_status()
            if p[1] == "1" and (status == "MISMATCH" or c.mod_profile != "-" and status != "MATCH"):
                self.send(slot, "ROOM_ERROR|MOD_PROFILE_MISMATCH")
                return
            if p[1] == "1" and self.restore:
                mode = self.restore["mode"]
                if p[2:] != ["MATCH"] or (
                    mode == "CHECKPOINT" and f"{self.run_id}:{self.checkpoint}" not in c.checkpoints
                ) or (mode == "SOLO" and not self.solo_received):
                    self.send(slot, "ROOM_ERROR|CHECKPOINT_MISMATCH")
                    return
            self.ready[slot] = (p[1] == "1")
            self.snapshot()
            return

        if k == "LOBBY_START" and slot == 1 and not self.started:
            c2 = self.clients.get(2)
            if not c2 or not c2.verified or not self.ready.get(1) or not self.ready.get(2):
                self.send(slot, "ROOM_ERROR|Both players must be ready")
                return
            if self.mod_profile_status() != "MATCH":
                self.send(slot, "ROOM_ERROR|MOD_PROFILE_MISMATCH")
                return
            self.started = True
            self.run_profiles = {id: client.mod_profile for id, client in self.clients.items()}
            self.run_id = self.run_id or uuid.uuid4().hex
            self.player_keys = {id: client.key for id, client in self.clients.items()}
            if self.restore:
                mode = self.restore["mode"]
                if mode == "LEGACY":
                    self.checkpoint = "legacy"
                elif mode == "SOLO":
                    self.checkpoint, self.checkpoint_phase = "import", "IMPORT"
                self.restore = None
                self.track_checkpoint()
                self.broadcast(self.encode_stats())
                self.broadcast(self.encode_session_state("LOBBY_RESUME"))
                return
            self.seed = self.custom_seed if self.custom_seed else str(int(time.time() * 1000) % 100000000)
            self.stats = {
                "p1_total": 0.0, "p2_total": 0.0, "p1_hands": 0, "p2_hands": 0,
                "p1_best": 0.0, "p1_best_hand": "-", "p2_best": 0.0, "p2_best_hand": "-",
                "p1_mvps": 0, "p2_mvps": 0,
            }
            self.broadcast(self.encode_stats())
            self.broadcast(f"LOBBY_LAUNCH|{self.stake}|{self.seed}|{self.decks[1]}|{self.decks[2]}|{self.run_id}")
            log.info("Run started! stake=%d seed=%s decks=%s/%s", self.stake, self.seed, self.decks[1], self.decks[2])
            return

        if not self.started:
            return

        if k == "COOP_CHECKPOINT_SAVED" and len(p) == 3:
            self.confirm_checkpoint(slot, p[1], p[2])
            return

        if k == "COOP_RECOVER" and not self.lost and p[1:] == [self.run_id]:
            if self.recoverable_checkpoint:
                self.finish_room("Resume from the last shared checkpoint.")
            else:
                self.send(slot, "ROOM_ERROR|CHECKPOINT_MISMATCH")
            return

        if k == "COOP_LEAVE" and not self.lost and p[1:] == [self.run_id]:
            self.finish_room("A player left the run.")
            return

        if self.ended or self.lost:
            return

        if k == "NATIVE_COLLECTION":
            payload = msg[len("NATIVE_COLLECTION|"):]
            if len(payload) <= 58000:
                self.broadcast(f"NATIVE_COLLECTION|{slot}|{payload}")
            return

        if k == "COOP_CURSOR" and len(p) == 5:
            mode, rnd, xs, ys = p[1], p[2], p[3], p[4]
            x, y = is_finite_num(xs), is_finite_num(ys)
            if mode in ("SHOP", "BLIND", "NONE") and rnd.isdigit() and int(rnd) == self.round:
                if x is not None and y is not None and 0 <= x <= 1 and 0 <= y <= 1:
                    other = 2 if slot == 1 else 1
                    self.send(other, f"COOP_CURSOR|{slot}|{mode}|{rnd}|{xs}|{ys}")
            return

        if k == "PLAYER_META" and len(msg) < 16000:
            self.broadcast(f"PLAYER_META|{slot}|" + "|".join(p[1:]))
            return

        if k == "READY_SYNC":
            self.phase_snapshot()
            return

        if k == "RUN_START" and slot == 1 and len(p) == 6:
            self.round = 0
            self.total = 0.0
            self.target = 0.0
            self.won = False
            self.lost = False
            self.done = {}
            self.rev = 0
            self.attempts = {}
            self.settled = False
            self.focus = None
            self.context = None
            self.blindready = {}
            self.shopready = None
            self.broadcast(msg)
            return

        if k == "BLIND_SETUP" and slot == 1 and len(p) == 7:
            self.broadcast(msg)
            return

        if k == "START_BLIND" and slot == 1 and len(p) >= 3:
            tgt = is_finite_num(p[2])
            if tgt is not None and tgt > 0:
                self.blind_key = p[1]
                self.round += 1
                self.target = tgt
                self.total = 0.0
                self.rev = 0
                self.done = {}
                self.scores = {}
                self.hands = {}
                self.attempts = {}
                self.won = False
                self.lost = False
                self.settled = False
                self.focus = None
                self.context = None
                self.blindready = {}
                self.blindcommit = None
                self.shopready = None
                self.shopcommit = False
                self.market = None
                self.broadcast("PLAYER_SCORE|1|0")
                self.broadcast("PLAYER_SCORE|2|0")
                self.broadcast(f"START_BLIND|{p[1]}|{fmt_num(self.target)}|{self.round}")
                self.broadcast(f"BLIND_SCORE|0|{fmt_num(self.target)}")
            return

        if k == "BLIND_FOCUS" and slot == 1 and len(p) == 4:
            ctx = f"{p[1]}|{p[2]}"
            next_focus = "|".join(p[1:])
            if ctx == self.context and self.blindcommit and next_focus != self.focus:
                self.phase_snapshot()
                return
            if ctx != self.context:
                self.context = ctx
                early = self.pending_blind_ready.pop(ctx, {})
                self.blindready = {player: choice for player, (focus, choice) in early.items()
                                   if focus == next_focus}
                self.blindcommit = None
                if (
                    self.both_connected()
                    and self.blindready.get(1)
                    and self.blindready.get(1) != "NONE"
                    and self.blindready.get(1) == self.blindready.get(2)
                ):
                    self.blindcommit = self.blindready[1]
            elif next_focus != self.focus:
                self.blindready = {}
            self.focus = next_focus
            self.phase_snapshot()
            if not self.blindcommit and (self.target == 0 or self.settled):
                self.make_checkpoint(f"BLIND:{p[1]}:{p[2]}")
            return

        if k == "BOSS_REROLL" and len(p) == 3 and not self.blindcommit:
            ante, boss = p[1], p[2]
            if not ante.isdigit() or not re.fullmatch(r"bl_[A-Za-z0-9_]+", boss):
                return
            boss_ctx = f"{ante}|Boss"
            if self.context == boss_ctx and self.focus:
                next_focus = f"{boss_ctx}|{boss}"
                if next_focus != self.focus:
                    self.focus = next_focus
                    self.blindready = {}
                    self.phase_snapshot()
            self.broadcast(f"BOSS_REROLL|{ante}|{boss}|{slot}")
            return

        if k == "READY" and len(p) == 6 and p[1] == "BLIND":
            choice = p[5]
            if choice not in ("NONE", "SELECT", "SKIP"):
                return
            if p[3] == "Boss" and choice == "SKIP":
                return
            req_ctx = f"{p[2]}|{p[3]}"
            req_focus = f"{req_ctx}|{p[4]}"
            if not self.focus or req_ctx != self.context:
                self.pending_blind_ready.setdefault(req_ctx, {})[slot] = (req_focus, choice)
                if self.focus:
                    self.phase_snapshot()
                return
            if req_focus != self.focus:
                self.phase_snapshot()
                return
            if not self.blindcommit:
                self.blindready[slot] = choice
                if self.both_connected() and choice != "NONE" and self.blindready.get(1) == self.blindready.get(2):
                    self.blindcommit = choice
            self.phase_snapshot()
            return

        if k == "READY" and len(p) >= 4 and p[1] == "SHOP" and p[2].isdigit() and int(p[2]) == self.round:
            if p[3] not in ("NEXT", "NONE"):
                return
            if self.shopready is None:
                self.shopready = {}
            if p[3] == "NEXT" and self.market and (
                self.market.get("tx") or not all(self.market["present"].get(id) for id in (1, 2))
            ):
                self.phase_snapshot()
                return
            if not self.shopcommit:
                self.shopready[slot] = p[3]
                if self.both_connected() and self.shopready.get(1) == "NEXT" and self.shopready.get(2) == "NEXT":
                    self.shopcommit = True
            self.phase_snapshot()
            return

        if k == "HAND_PLAYED" and len(p) == 7 and p[4].isdigit() and int(p[4]) == self.round and self.target > 0:
            score = is_finite_num(p[2])
            hands = is_finite_num(p[5])
            attempt = int(p[6]) if p[6].isascii() and p[6].isdigit() and len(p[6]) <= 9 else 0
            if score is None or score < 0 or hands is None or not attempt:
                return
            if not self.lost and not self.settled and attempt == self.attempts.get(slot, 0) + 1:
                self.attempts[slot] = attempt
                self.rev += 1
                self.done = {}
                self.total += score
                self.scores[slot] = self.scores.get(slot, 0.0) + score
                self.hands[slot] = hands
                if slot == 1:
                    self.stats["p1_total"] += score
                    self.stats["p1_hands"] += 1
                    if score > self.stats["p1_best"]:
                        self.stats["p1_best"] = score
                        self.stats["p1_best_hand"] = p[1] or "-"
                else:
                    self.stats["p2_total"] += score
                    self.stats["p2_hands"] += 1
                    if score > self.stats["p2_best"]:
                        self.stats["p2_best"] = score
                        self.stats["p2_best_hand"] = p[1] or "-"
                self.broadcast(self.encode_stats())
                self.broadcast(f"SCORE_REVISION|{self.round}|{self.rev}")
                self.broadcast(f"PLAYER_HAND|{slot}|{p[1]}|{fmt_num(score)}|{fmt_num(self.scores[slot])}|{p[3]}")
                self.broadcast(f"PLAYER_SCORE|{slot}|{fmt_num(self.scores[slot])}")
                self.broadcast(f"BLIND_SCORE|{fmt_num(self.total)}|{fmt_num(self.target)}")
            self.broadcast(f"HAND_RESULT|{slot}|{fmt_num(self.total)}|{fmt_num(self.target)}|{self.round}|{attempt}")
            if not self.won and not self.lost and self.total >= self.target:
                self.won = True
                self.broadcast(f"BLIND_WON|{fmt_num(self.total)}|{fmt_num(self.target)}|{self.round}")
            elif not self.won and not self.lost and self.hands.get(1, 1) <= 0 and self.hands.get(2, 1) <= 0:
                self.lost = True
                self.broadcast(f"BLIND_LOST|{fmt_num(self.total)}|{fmt_num(self.target)}|{self.round}")
            return

        if k == "ROUND_ANIM_DONE" and len(p) >= 3 and p[1].isdigit() and p[2].isdigit():
            if int(p[1]) == self.round and int(p[2]) == self.rev and self.won:
                self.done[slot] = True
                if self.both_connected() and self.done.get(1) and self.done.get(2) and not self.settled:
                    self.settled = True
                    s1, s2 = self.scores.get(1, 0.0), self.scores.get(2, 0.0)
                    if s1 != s2:
                        self.stats["p1_mvps" if s1 > s2 else "p2_mvps"] += 1
                    self.broadcast(self.encode_stats())
                    self.broadcast(f"ROUND_SETTLE|{self.round}|{self.rev}")
                    self.make_checkpoint("EVAL")
            return

        if k.startswith("MARKET_"):
            self.handle_market(slot, p, msg)

    def handle_market(self, slot: int, p: list, msg: str) -> None:
        k = p[0]
        if k == "MARKET_HUD" and len(msg) < 1800:
            self.broadcast(f"MARKET_HUD|{slot}|" + "|".join(p[1:]))
            return
        if k == "MARKET_ENTER" and len(p) >= 2 and p[1].isdigit() and int(p[1]) == self.round:
            self.market_arrivals[slot] = True
            if self.market:
                self.market_snapshot()
            return
        if k == "MARKET_OPEN" and len(p) >= 3 and p[1].isdigit() and int(p[1]) == self.round:
            if self.market:
                self.market_snapshot()
                return
            items = codec_decode(p[2])
            tags = codec_decode(p[3]) if len(p) >= 4 and p[3] else {}
            if not valid_tag_counts(tags):
                return
            if not valid_stock(items):
                self.send(slot, "MARKET_ERROR|Invalid or oversized stock")
                return
            self.market_serial += 1
            self.market = {
                "epoch": f"{self.round}.{self.market_serial}",
                "rev": 1,
                "items": items,
                "seq": 0,
                "present": {},
                "owner": slot,
                "selections": {},
                "tags": tags,
                "tx": None,
            }
            self.shopcommit = False
            if self.shopready is None:
                self.shopready = {}
            self.market_snapshot()
            return

        m = self.market
        if not m or len(p) < 2 or p[1] != m["epoch"]:
            return

        if k == "MARKET_SELECT" and len(p) >= 4:
            if not p[2].isdigit() or int(p[2]) != m["rev"] or not p[3].isdigit():
                return
            sel = int(p[3])
            if sel != 0:
                it = m["items"].get(sel)
                if not isinstance(it, dict) or it.get("sold"):
                    return
            m["selections"][slot] = sel
            self.broadcast(f"MARKET_SELECTION|{m['epoch']}|{m['rev']}|{slot}|{sel}")
            return

        if k == "MARKET_PRESENCE" and len(p) >= 3:
            m["present"][slot] = (p[2] == "1")
            return

        if k == "MARKET_REQUEST" and len(p) >= 6:
            if m.get("tx") or self.shopcommit:
                self.send(slot, "MARKET_ERROR|Transaction in progress")
                return
            if not p[2].isdigit() or int(p[2]) != m["rev"]:
                self.send(slot, "MARKET_ERROR|Stock changed; try again")
                self.market_snapshot()
                return
            if not m["present"].get(slot) or not self.both_connected():
                self.send(slot, "MARKET_ERROR|Buyer must be in the shop")
                return
            kind = p[3]
            if kind not in ("BUY", "REROLL", "SELL", "USE") or not p[4].isdigit():
                return
            req_slot = int(p[4])
            cost = is_finite_num(p[5])
            if cost is None or cost < 0 or cost > 1e12:
                return
            if kind == "BUY":
                it = m["items"].get(req_slot)
                if not isinstance(it, dict) or it.get("sold"):
                    self.send(slot, "MARKET_ERROR|Already purchased")
                    return
                save_tbl = it.get("save")
                if isinstance(save_tbl, dict) and "cost" in save_tbl:
                    cost = float(save_tbl["cost"])
            m["seq"] += 1
            self.shopready = {}
            self.phase_snapshot()
            m["tx"] = {
                "id": m["seq"],
                "kind": kind,
                "slot": req_slot,
                "cost": cost,
                "buyer": slot,
                "phase": "prepare",
                "yes": {},
                "done": {},
                "started": time.monotonic(),
                "stock": None,
                "tags": None,
                "pack_purchase": False,
            }
            self.shopready = {}
            self.phase_snapshot()
            self.broadcast(f"MARKET_PREPARE|{m['epoch']}|{m['seq']}|{kind}|{req_slot}|{fmt_num(cost)}|{slot}")
            return

        t = m.get("tx")
        if not t or len(p) < 3 or not p[2].isdigit() or int(p[2]) != t["id"]:
            return

        if k == "MARKET_VOTE" and t["phase"] == "prepare" and len(p) >= 4:
            if p[3] != "YES":
                self.market_abort("Purchase unavailable: money, space or player busy")
                return
            t["yes"][slot] = True
            if t["yes"].get(1) and t["yes"].get(2):
                t["phase"] = "commit"
                t["started"] = time.monotonic()
                item = m["items"].get(t["slot"]) if t["kind"] == "BUY" else None
                t["pack_purchase"] = isinstance(item, dict) and item.get("group") == "pack"
                self.broadcast(f"MARKET_COMMIT|{m['epoch']}|{t['id']}")
                if t["pack_purchase"] and isinstance(item, dict):
                    item["sold"] = t["buyer"]
                    m["rev"] += 1
                    m["selections"] = {}
                    m["present"][t["buyer"]] = False
                    self.market_snapshot()
            return

        if k == "MARKET_PACK_ACCEPTED" and t["phase"] == "commit" and t["pack_purchase"] and slot == t["buyer"]:
            tx_id = t["id"]
            m["tx"] = None
            self.broadcast(f"MARKET_FINISH|{m['epoch']}|{tx_id}")
            return

        if k == "MARKET_STOCK" and slot == m.get("owner", 1) and t["phase"] == "commit" and len(p) >= 4:
            items = codec_decode(p[3])
            tags = codec_decode(p[4]) if len(p) >= 5 and p[4] else {}
            if not valid_stock(items) or not valid_tag_counts(tags):
                return
            t["stock"] = items
            t["tags"] = tags
            self.market_finish()
            return

        if k == "MARKET_DONE" and t["phase"] == "commit":
            t["done"][slot] = True
            self.market_finish()
            return

        if k == "MARKET_FAILED":
            self.finish_room("Shop transaction interrupted. Resume from the last shared checkpoint.")

    def try_rejoin_takeover(self, conn: ClientConn, line: str) -> bool:
        p = line.split("|")
        if p[0] != "COOP_HELLO":
            self.record_strike(conn.peer)
            conn.closing = True
            return False
        if len(p) < 3 or p[1] != PROTOCOL_VERSION:
            conn.send_line("ROOM_ERROR|PROTOCOL_MISMATCH")
            conn.closing = True
            return False
        if p[2] != MOD_VERSION:
            conn.send_line("ROOM_ERROR|VERSION_MISMATCH")
            conn.closing = True
            return False
        profile = p[8] if len(p) > 8 else "-"
        if profile != "-" and not re.fullmatch(r"[a-f0-9]{64}", profile):
            conn.send_line("ROOM_ERROR|MOD_PROFILE_MISMATCH")
            conn.closing = True
            return False
        if not self.started or self.ended or self.lost:
            conn.send_line("ROOM_ENDED|This co-op room has ended.")
            conn.closing = True
            return False
        if self.recoverable_checkpoint and len(p) >= 8 and p[7] in ("RECOVER:1", "RECOVER:2"):
            key = f"{self.run_id}:{self.recoverable_checkpoint}"
            if key in p[3][:400].split(",") and any(peer.verified for peer in self.clients.values()):
                conn.send_line("ROOM_ERROR|Your partner is still in the run. Ask them to recover from the shared checkpoint.")
                conn.closing = True
                return False
        requested = int(p[5]) if len(p) >= 7 and p[5] in ("1", "2") else None
        if not requested or p[4] != self.run_id or p[6] != self.player_keys.get(requested):
            conn.send_line("ROOM_ERROR|ROOM_FULL")
            conn.closing = True
            return False
        if profile != self.run_profiles.get(requested, "-"):
            conn.send_line("ROOM_ERROR|MOD_PROFILE_MISMATCH")
            conn.closing = True
            return False
        old = self.clients.get(requested)
        conn.slot = requested
        conn.key = self.player_keys[requested]
        conn.mod_profile = profile
        conn.verified = True
        conn.checkpoints = set(p[3][:400].split(",")) if len(p) >= 4 else set()
        self.clients[requested] = conn
        if old and old is not conn:
            old.close()
        conn.send_line(f"PLAYER_SLOT|{requested}")
        conn.send_line(f"ROOM_KEY|{conn.key}")
        conn.send_line(f"COOP_PROTOCOL|{PROTOCOL_VERSION}")
        log.info("P%d (%s) took over occupied slot via authenticated REJOIN", requested, conn.peer)
        self.rejoin_sync(requested)
        return True

    async def drain_clients(self) -> None:
        for cl in list(self.clients.values()):
            if not cl.writer.is_closing():
                try:
                    await cl.writer.drain()
                except Exception:
                    cl.close()

    async def handle_client(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        peer_info = writer.get_extra_info("peername")
        ip = peer_info[0] if peer_info else "unknown"
        if self.is_banned(ip):
            writer.close()
            return

        # Reset stale room if both players have been gone for > 10 minutes
        if not self.clients and self.empty_since and (time.monotonic() - self.empty_since > 600):
            log.info("Room empty > 10m; resetting room state")
            self.reset_state()
            self.empty_since = None

        slot = 1 if 1 not in self.clients else (2 if 2 not in self.clients else None)
        if slot is None:
            if not self.started or self.ended or self.lost or len(self.pending_clients) >= 4:
                try:
                    writer.write(b"ROOM_ERROR|ROOM_FULL\n")
                    await writer.drain()
                except Exception:
                    pass
                writer.close()
                return
            conn = ClientConn(0, reader, writer, ip)
            self.pending_clients.add(conn)
            conn.send_line("WELCOME|0")
            try:
                await writer.drain()
                raw_line = await asyncio.wait_for(reader.readline(), timeout=3.5)
                if not raw_line or len(raw_line) > 65536:
                    self.record_strike(ip)
                    return
                line = raw_line.decode("utf-8", errors="replace").rstrip("\r\n")
                if not self.try_rejoin_takeover(conn, line):
                    if not conn.writer.is_closing():
                        await conn.writer.drain()
                    return
                await self.drain_clients()
            except asyncio.TimeoutError:
                log.warning("Rejoin handshake timeout from %s", ip)
                self.record_strike(ip)
                return
            except Exception as exc:
                log.debug("Rejoin probe (%s) error: %s", ip, exc)
                return
            finally:
                self.pending_clients.discard(conn)
                if not conn.verified:
                    conn.close()
            slot = conn.slot
        else:
            self.empty_since = None
            conn = ClientConn(slot, reader, writer, ip)
            self.clients[slot] = conn
            conn.send_line(f"WELCOME|{slot}")
            if not self.started:
                self.snapshot()
            await writer.drain()
            log.info("Client %s assigned slot P%d", ip, slot)

        try:
            while not conn.closing:
                timeout = 3.5 if not conn.verified else 30.0
                try:
                    raw_line = await asyncio.wait_for(reader.readline(), timeout=timeout)
                except asyncio.TimeoutError:
                    if not conn.verified:
                        log.warning("Handshake timeout from %s", ip)
                        self.record_strike(ip)
                    else:
                        log.info("Client P%d (%s) idle timeout", conn.slot, ip)
                    break
                if not raw_line:
                    break
                if len(raw_line) > 65536:
                    self.record_strike(ip)
                    break
                line = raw_line.decode("utf-8", errors="replace").rstrip("\r\n")
                if line:
                    self.handle_message(conn.slot, line)
                    await self.drain_clients()
        except Exception as exc:
            log.debug("Client P%d (%s) error: %s", slot, ip, exc)
        finally:
            conn.close()
            slot = conn.slot
            if self.clients.get(slot) is conn:
                del self.clients[slot]
                log.info("P%d (%s) disconnected", slot, ip)
                self.ready = {1: False, 2: False}
                self.pending_blind_ready.clear()
                if not self.blindcommit:
                    self.blindready = {}
                if not self.shopcommit:
                    self.shopready = None
                if self.market:
                    self.market["present"][slot] = False
                if not self.started and self.restore and self.restore["mode"] == "SOLO":
                    self.reset_state()
                    self.broadcast("ROOM_RESTORE|NONE")
                if self.clients:
                    self.broadcast(f"PEER_LEFT|{slot}")
                    self.snapshot()
                else:
                    self.empty_since = time.monotonic()
                    if not self.started or self.ended or self.lost:
                        self.reset_state()

    async def housekeeping(self) -> None:
        while True:
            await asyncio.sleep(2.0)
            m = self.market
            t = m and m.get("tx")
            if t and t["phase"] == "prepare" and time.monotonic() - t["started"] > 12.0:
                self.market_abort("Player did not respond; no money charged")
            elif t and t["phase"] == "commit" and time.monotonic() - t["started"] > 30.0:
                self.finish_room("Shop transaction interrupted. Resume from the last shared checkpoint.")


async def main() -> None:
    parser = argparse.ArgumentParser(description="BalatroCoop Dedicated Private Server")
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=47291)
    parser.add_argument("--checkpoint-file", type=Path, default=Path("balatro-coop-checkpoints.sqlite3"))
    args = parser.parse_args()

    room = CoopRoom(CheckpointStore(args.checkpoint_file))
    server = await asyncio.start_server(room.handle_client, args.host, args.port)
    log.info("BalatroCoop private server listening on %s:%d (protocol=%s)", args.host, args.port, PROTOCOL_VERSION)
    asyncio.create_task(room.housekeeping())
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
