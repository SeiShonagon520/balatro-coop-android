return function(C)
    local socket = C.socket
    local Room = C.Room
    local split = C.protocol.split
    local finite = C.protocol.finite

    local function initial_state(r)
        return {
            round = r and (r.round or 0) or 0,
            total = r and (r.total or 0) or 0,
            target = r and (r.target or 0) or 0,
            rev = r and (r.rev or 0) or 0,
            scores = r and { [1] = r.scores and r.scores[1] or 0, [2] = r.scores and r.scores[2] or 0 } or {},
            hands = r and { [1] = r.hands and r.hands[1] or 1, [2] = r.hands and r.hands[2] or 1 } or {},
            done = {},
            attempts = r and r.attempts or {},
            run_id = r and r.run_id,
            checkpoint = r and r.checkpoint,
            checkpoint_phase = r and r.checkpoint_phase,
            checkpoint_round = r and r.round,
            checkpoint_rev = r and r.rev,
            decks = r and { (r.decks and r.decks[1]) or "b_red", (r.decks and r.decks[2]) or "b_red" } or { "b_red", "b_red" },
            ready = { false, false },
            stake = r and (r.stake or 1) or 1,
            seed = r and r.seed or nil,
            blind_key = r and r.blind_key or nil,
            won = r and (r.won == true) or false,
            lost = r and (r.lost == true) or false,
            settled = r and (r.settled == true) or false,
            focus = r and r.focus ~= "" and r.focus or nil,
            blindready = {},
            resume_save = r or nil,
            custom_seed = r and r.seed or "",
            pending_blind_ready = {},
            stats = r and r.stats or {
                p1_total = 0, p2_total = 0,
                p1_hands = 0, p2_hands = 0,
                p1_best = 0, p1_best_hand = "-",
                p2_best = 0, p2_best_hand = "-",
                p1_mvps = 0, p2_mvps = 0,
            },
        }
    end

    function Room.new(port, resume_save)
        if not socket then return nil, "NETWORK_ERROR" end
        local ok, listener, err = pcall(socket.bind, "0.0.0.0", port)
        if not ok then return nil, tostring(listener) end
        if not listener then return nil, err end
        listener:settimeout(0)
        local room = initial_state(resume_save)
        room.listener, room.clients = listener, {}
        return setmetatable(room, Room)
    end

    function Room:both_connected()
        local first, second = self.clients[1], self.clients[2]
        return first and first.version and second and second.version
    end

    function Room:cancel_solo_restore()
        for key, value in pairs(initial_state()) do self[key] = value end
        self.resume_save, self.blind_key = nil, nil
        self.checkpoint_phase, self.checkpoint_round, self.checkpoint_rev = nil, nil, nil
        self:all("ROOM_RESTORE|NONE")
        self:snapshot()
    end

    function Room:make_checkpoint(phase)
        if self.checkpoint_phase == phase and self.checkpoint_round == self.round and self.checkpoint_rev == self.rev then
            return
        end
        self.checkpoint_round, self.checkpoint_rev = self.round, self.rev
        self.checkpoint = string.format("%.0f-%d-%d", socket.gettime() * 1000000, self.round, self.rev)
        self.checkpoint_phase = phase
        self:all(C.encode_session_state("COOP_CHECKPOINT", self))
    end

    function Room:finish_room(message)
        if self.ended then return end
        self.ended = true
        if self.market then self.market.tx = nil end
        self:all("ROOM_ENDED|" .. message)
    end

    function Room:rejoin_sync(id)
        self:snapshot()
        self:send(id, C.encode_session_state("REJOIN_STATE", self))
        self:send(id, C.encode_stats(self.stats))
        self:phase_snapshot()
        if self.market and self.market_snapshot then
            self:market_snapshot()
        end
        if self:both_connected() then
            self:all("PEER_REJOINED|" .. id)
        else
            self:send(id, "PEER_LEFT|" .. (3 - id))
        end
    end
    function Room:send(id, msg)
        local c = self.clients[id]
        if c then
            c.out = c.out .. msg .. "\n"
        end
    end
    function Room:all(msg)
        for id in pairs(self.clients) do
            self:send(id, msg)
        end
    end
    function Room:mod_profile_status()
        if not self:both_connected() then return "WAITING" end
        if self.clients[1].mod_profile ~= self.clients[2].mod_profile then return "MISMATCH" end
        return "MATCH"
    end
    function Room:snapshot()
        self:all("MOD_PROFILE_CHECK|" .. self:mod_profile_status())
        self:all(table.concat({
            "LOBBY_STATE",
            self.stake,
            self.decks[1],
            self.decks[2],
            self.ready[1] and "1" or "0",
            self.ready[2] and "1" or "0",
            self.clients[2] and "1" or "0",
            self.started and "1" or "0",
        }, "|"))
        self:all("LOBBY_SEED|" .. tostring(self.custom_seed or ""))
        local r = self.resume_save
        if r then
            local args
            if r.mode == "SOLO" then
                args = { "ROOM_RESTORE", "SOLO", r.seed, r.stake, r.decks[1] }
            elseif r.legacy then
                args = { "ROOM_RESTORE", "LEGACY", r.seed, r.stake, r.decks[1], r.decks[2] }
                if r.native_state then
                    args[7], args[8], args[9] = r.ante, r.native_state, r.blind_on_deck
                end
            else
                args = { "ROOM_RESTORE", "CHECKPOINT", r.run_id, r.checkpoint }
            end
            self:all(table.concat(args, "|"))
        end
    end
    function Room:phase_snapshot()
        if self.focus then
            self:all("BLIND_FOCUS|" .. self.focus)
            self:all(
                "READY_STATE|BLIND|"
                    .. self.focus
                    .. "|"
                    .. (self.blindready[1] or "NONE")
                    .. "|"
                    .. (self.blindready[2] or "NONE")
            )
            if self.blindcommit then
                self:all("ACTION_COMMIT|BLIND|" .. self.focus .. "|" .. self.blindcommit)
            end
        end
        if self.shopready then
            self:all(
                "READY_STATE|SHOP|"
                    .. self.round
                    .. "|"
                    .. (self.shopready[1] or "NONE")
                    .. "|"
                    .. (self.shopready[2] or "NONE")
            )
            if self.shopcommit then
                self:all("ACTION_COMMIT|SHOP|" .. self.round .. "|NEXT")
            end
        end
    end
    function Room:handle_round(id, msg)
        local p = split(msg)
        local k = p[1]
        if k == "COOP_HELLO" then
            if p[2] ~= C.PROTOCOL_VERSION then
                self:send(id, "ROOM_ERROR|PROTOCOL_MISMATCH")
                self.clients[id].closing = true
                return
            end
            if p[3] ~= (C.WIRE_VERSION or C.MOD_VERSION) then
                self:send(id, "ROOM_ERROR|VERSION_MISMATCH")
                self.clients[id].closing = true
                return
            end
            local profile = p[9] or "-"
            if profile ~= "-" and (#profile ~= 64 or profile:find("[^a-f0-9]")) then
                self:send(id, "ROOM_ERROR|MOD_PROFILE_MISMATCH")
                self.clients[id].closing = true
                return
            end
            if self.started and profile ~= (self.run_profiles and self.run_profiles[id] or "-") then
                self:send(id, "ROOM_ERROR|MOD_PROFILE_MISMATCH")
                self.clients[id].closing = true
                return
            end
            self.clients[id].mod_profile = profile
            self.clients[id].version = true
            self.clients[id].checkpoints = "," .. (p[4] or "") .. ","
            if self.started and (self.ended or self.completed or self.lost) then
                self:send(id, "ROOM_ENDED|This co-op room has ended.")
                return
            end
            self:send(id, "COOP_PROTOCOL|" .. C.PROTOCOL_VERSION)
            if self.started then
                if p[5] ~= self.run_id or tonumber(p[6]) ~= id then
                    self:send(id, "ROOM_ERROR|ROOM_FULL")
                    self.clients[id].closing = true
                    return
                end
                self:rejoin_sync(id)
            else
                self:snapshot()
            end
            return
        end
        if not self.clients[id].version then
            return
        end
        if k == "COOP_PING" then
            self:send(id, "COOP_PONG|" .. tostring(p[2] or ""))
            return
        end
        if k == "LOBBY_LOAD" and id == 1 and not self.started and not self.resume_save then
            if not self:both_connected() then
                self:send(id, "ROOM_ERROR|Join with both players before choosing a save.")
                return
            end
            local restore = C.select_restore(p[2], self.clients[1].checkpoints, self.clients[2].checkpoints)
            if not restore then
                self:send(id, "ROOM_ERROR|CHECKPOINT_MISMATCH")
                return
            end
            for key, value in pairs(initial_state(restore)) do self[key] = value end
            self.solo_bytes, self.solo_ended, self.solo_received = 0, nil, nil
            self:snapshot()
            return
        end
        if not self.started and self.resume_save and self.resume_save.mode == "SOLO" then
            if k == "SOLO_SAVE_CHUNK" and id == 1 and not self.solo_ended and self:both_connected()
                and p[2] and #p[2] <= 20000 and p[2]:match("^[%da-f]+$")
                and self.solo_bytes + #p[2] <= 1048576
            then
                self.solo_bytes = self.solo_bytes + #p[2]
                self:send(2, msg)
                return
            elseif k == "SOLO_SAVE_END" and id == 1 and not self.solo_ended and self.solo_bytes > 0 then
                self.solo_ended = true
                self:send(2, msg)
                return
            elseif k == "SOLO_SAVE_READY" and id == 2 and self.solo_ended then
                self.solo_received = true
                self:all("SOLO_SAVE_READY")
                return
            elseif k == "SOLO_SAVE_FAILED" and id == 2 and self.solo_ended then
                self:cancel_solo_restore()
                self:all("ROOM_ERROR|SOLO_SAVE_UNAVAILABLE")
                return
            end
        end
        if k == "LOBBY_SEED" and id == 1 and not self.started and not self.resume_save then
            local cleaned = tostring(p[2] or ""):upper():gsub("[^A-Z0-9]", ""):sub(1, 16)
            self.custom_seed = cleaned
            self:snapshot()
            return
        end
        if k == "LOBBY_DECK" and not self.started and not self.resume_save and p[2] and p[2]:match("^b_[%w_]+$") then
            self.decks[id] = p[2]
            self.ready[id] = false
            self:snapshot()
            return
        elseif k == "LOBBY_STAKE" and id == 1 and not self.started and not self.resume_save then
            local n = tonumber(p[2])
            if n and n >= 1 and n <= 8 and n % 1 == 0 then
                self.stake = n
                self.ready = { false, false }
                self:snapshot()
            end
            return
        elseif k == "LOBBY_READY" and not self.started then
            local status = self:mod_profile_status()
            if p[2] == "1" and (status == "MISMATCH" or self.clients[id].mod_profile ~= "-" and status ~= "MATCH") then
                self:send(id, "ROOM_ERROR|MOD_PROFILE_MISMATCH")
                return
            end
            local r = self.resume_save
            local key = r and not r.legacy and r.mode ~= "SOLO" and ("," .. r.run_id .. ":" .. r.checkpoint .. ",")
            if p[2] == "1" and r and (p[3] ~= "MATCH" or key and not self.clients[id].checkpoints:find(key, 1, true)
                or r.mode == "SOLO" and not self.solo_received)
            then
                self:send(id, "ROOM_ERROR|CHECKPOINT_MISMATCH")
                return
            end
            self.ready[id] = p[2] == "1"
            self:snapshot()
            return
        elseif k == "LOBBY_START" and id == 1 and not self.started then
            if
                not self.clients[2]
                or not self.clients[2].version
                or not self.ready[1]
                or not self.ready[2]
            then
                self:send(id, "ROOM_ERROR|Both players must be ready")
                return
            end
            if self:mod_profile_status() ~= "MATCH" then
                self:send(id, "ROOM_ERROR|MOD_PROFILE_MISMATCH")
                return
            end
            self.started = true
            self.run_profiles = { self.clients[1].mod_profile, self.clients[2].mod_profile }
            self.run_id = self.run_id or ("lan-" .. string.format("%.0f", socket.gettime() * 1000000))
            if self.resume_save then
                if self.resume_save.legacy then
                    self.checkpoint = "legacy"
                elseif self.resume_save.mode == "SOLO" then
                    self.checkpoint, self.checkpoint_phase = "import", "IMPORT"
                end
                self.seed = self.seed or tostring(math.floor(socket.gettime() * 1000) % 100000000)
                self:all(C.encode_session_state("LOBBY_RESUME", self))
                self:all(C.encode_stats(self.stats))
                self:phase_snapshot()
                self.resume_save = nil
            else
                if self.custom_seed and #self.custom_seed > 0 then
                    self.seed = self.custom_seed
                else
                    self.seed = tostring(math.floor(socket.gettime() * 1000) % 100000000)
                end
                self.stats = {
                    p1_total = 0, p2_total = 0,
                    p1_hands = 0, p2_hands = 0,
                    p1_best = 0, p1_best_hand = "-",
                    p2_best = 0, p2_best_hand = "-",
                    p1_mvps = 0, p2_mvps = 0,
                }
                self:all(C.encode_stats(self.stats))
                self:all(
                    "LOBBY_LAUNCH|"
                        .. self.stake
                        .. "|"
                        .. self.seed
                        .. "|"
                        .. self.decks[1]
                        .. "|"
                        .. self.decks[2] .. "|" .. self.run_id
                )
            end
            return
        end
        if not self.started then
            return
        end
        if k == "RUN_FINISHED" and p[2] == self.run_id and self.lost then
            self.completed = true
            return
        end
        if k == "COOP_LEAVE" and p[2] == self.run_id and not self.lost then
            self:finish_room("A player left the run.")
            return
        end
        if self.ended or self.completed then return end
        if k == "PLAYER_META" and #msg < 16000 then
            self:all("PLAYER_META|" .. id .. "|" .. table.concat(p, "|", 2))
            return
        end
        if k == "READY_SYNC" then
            self:phase_snapshot()
            return
        end
        if k == "RUN_START" and id == 1 and #p == 6 then
            self.round = 0
            self.total = 0
            self.target = 0
            self.won = false
            self.lost = false
            self.done = {}
            self.rev = 0
            self.attempts = {}
            self.settled = false
            self.focus = nil
            self.blindready = {}
            self.shopready = nil
            self:all(msg)
            return
        end
        if k == "BLIND_SETUP" and id == 1 and #p == 7 then
            self:all(msg)
            return
        end
        if k == "START_BLIND" and id == 1 and finite(p[3]) and tonumber(p[3]) > 0 then
            self.blind_key = p[2]
            self.round = self.round + 1
            self.target = tonumber(p[3])
            self.total = 0
            self.rev = 0
            self.done = {}
            self.scores = {}
            self.hands = {}
            self.attempts = {}
            self.won = false
            self.lost = false
            self.settled = false
            self.focus = nil
            self.blindready = {}
            self.blindcommit = nil
            self.shopready = nil
            self.shopcommit = nil
            self:all("PLAYER_SCORE|1|0")
            self:all("PLAYER_SCORE|2|0")
            self:all("START_BLIND|" .. p[2] .. "|" .. self.target .. "|" .. self.round)
            self:all("BLIND_SCORE|0|" .. self.target)
            return
        end
        if k == "BLIND_FOCUS" and id == 1 and #p == 4 then
            local context = p[2] .. "|" .. p[3]
            local next_focus = table.concat(p, "|", 2)
            if context == self.context and self.blindcommit and next_focus ~= self.focus then
                self:phase_snapshot()
                return
            end
            if context ~= self.context then
                self.context = context
                self.pending_blind_ready = self.pending_blind_ready or {}
                local early = self.pending_blind_ready[context] or {}
                self.pending_blind_ready[context] = nil
                self.blindready = {}
                for player, vote in pairs(early) do
                    if vote.focus == next_focus then self.blindready[player] = vote.choice end
                end
                self.blindcommit = nil
                if
                    self:both_connected()
                    and self.blindready[1]
                    and self.blindready[1] ~= "NONE"
                    and self.blindready[1] == self.blindready[2]
                then
                    self.blindcommit = self.blindready[1]
                end
            elseif next_focus ~= self.focus then
                self.blindready = {}
            end
            self.focus = next_focus
            self:phase_snapshot()
            if not self.blindcommit and (self.target == 0 or self.settled) then
                self:make_checkpoint("BLIND:" .. p[2] .. ":" .. p[3])
            end
            return
        end
        if k == "BOSS_REROLL" and #p == 3 and not self.blindcommit then
            local ante, boss = p[2], p[3]
            if not ante:match("^%d+$") or not boss:match("^bl_[%w_]+$") then
                return
            end
            local boss_ctx = ante .. "|Boss"
            if self.context == boss_ctx and self.focus then
                local next_focus = boss_ctx .. "|" .. boss
                if next_focus ~= self.focus then
                    self.focus = next_focus
                    self.blindready = {}
                    self:phase_snapshot()
                end
            end
            self:all("BOSS_REROLL|" .. ante .. "|" .. boss .. "|" .. id)
            return
        end
        if k == "READY" and p[2] == "BLIND" and #p == 6 then
            local choice = p[6]
            if choice ~= "NONE" and choice ~= "SELECT" and choice ~= "SKIP" then
                return
            end
            if p[4] == "Boss" and choice == "SKIP" then
                return
            end
            local req_ctx = p[3] .. "|" .. p[4]
            local req_focus = req_ctx .. "|" .. p[5]
            if not self.focus or req_ctx ~= self.context then
                -- Cache early ready click so it is not dropped before host BLIND_FOCUS arrives
                self.pending_blind_ready = self.pending_blind_ready or {}
                self.pending_blind_ready[req_ctx] = self.pending_blind_ready[req_ctx] or {}
                self.pending_blind_ready[req_ctx][id] = { focus = req_focus, choice = choice }
                if self.focus then
                    self:phase_snapshot()
                end
                return
            end
            if req_focus ~= self.focus then
                self:phase_snapshot()
                return
            end
            if not self.blindcommit then
                self.blindready[id] = choice
                if self:both_connected() and choice ~= "NONE" and self.blindready[1] == self.blindready[2] then
                    self.blindcommit = choice
                end
            end
            self:phase_snapshot()
            return
        end
        if k == "READY" and p[2] == "SHOP" and tonumber(p[3]) == self.round then
            if p[4] ~= "NEXT" and p[4] ~= "NONE" then
                return
            end
            self.shopready = self.shopready or {}
            if not self.shopcommit then
                self.shopready[id] = p[4]
                if self:both_connected() and self.shopready[1] == "NEXT" and self.shopready[2] == "NEXT" then
                    self.shopcommit = true
                end
            end
            self:phase_snapshot()
            return
        end
        if k == "HAND_PLAYED" and #p == 7 and tonumber(p[5]) == self.round and self.target > 0 then
            local score = finite(p[3])
            local hands = finite(p[6])
            local attempt = finite(p[7])
            if not score or score < 0 or not hands or not attempt or attempt % 1 ~= 0 or attempt < 1 then
                return
            end
            if not self.lost and not self.settled and attempt == (self.attempts[id] or 0) + 1 then
                self.attempts[id] = attempt
                self.rev = self.rev + 1
                self.done = {}
                self.total = self.total + score
                self.scores[id] = (self.scores[id] or 0) + score
                self.hands[id] = hands
                self.stats = self.stats or {
                    p1_total = 0, p2_total = 0, p1_hands = 0, p2_hands = 0,
                    p1_best = 0, p1_best_hand = "-", p2_best = 0, p2_best_hand = "-",
                    p1_mvps = 0, p2_mvps = 0,
                }
                if id == 1 then
                    self.stats.p1_total = (self.stats.p1_total or 0) + score
                    self.stats.p1_hands = (self.stats.p1_hands or 0) + 1
                    if score > (self.stats.p1_best or 0) then
                        self.stats.p1_best = score
                        self.stats.p1_best_hand = tostring(p[2] or "-")
                    end
                elseif id == 2 then
                    self.stats.p2_total = (self.stats.p2_total or 0) + score
                    self.stats.p2_hands = (self.stats.p2_hands or 0) + 1
                    if score > (self.stats.p2_best or 0) then
                        self.stats.p2_best = score
                        self.stats.p2_best_hand = tostring(p[2] or "-")
                    end
                end
                self:all(C.encode_stats(self.stats))
                self:all("SCORE_REVISION|" .. self.round .. "|" .. self.rev)
                self:all(
                    "PLAYER_HAND|"
                        .. id
                        .. "|"
                        .. p[2]
                        .. "|"
                        .. score
                        .. "|"
                        .. self.scores[id]
                        .. "|"
                        .. p[4]
                )
                self:all("PLAYER_SCORE|" .. id .. "|" .. self.scores[id])
                self:all("BLIND_SCORE|" .. self.total .. "|" .. self.target)
            end
            self:all("HAND_RESULT|" .. id .. "|" .. self.total .. "|" .. self.target .. "|" .. self.round .. "|" .. attempt)
            if not self.won and not self.lost and self.total >= self.target then
                self.won = true
                self:all("BLIND_WON|" .. self.total .. "|" .. self.target .. "|" .. self.round)
            elseif
                not self.won
                and not self.lost
                and (self.hands[1] or 1) <= 0
                and (self.hands[2] or 1) <= 0
            then
                self.lost = true
                self:all("BLIND_LOST|" .. self.total .. "|" .. self.target .. "|" .. self.round)
            end
            return
        end
        if
            k == "ROUND_ANIM_DONE"
            and tonumber(p[2]) == self.round
            and tonumber(p[3]) == self.rev
            and self.won
        then
            self.done[id] = true
            if self:both_connected() and self.done[1] and self.done[2] and not self.settled then
                self.settled = true
                local s1, s2 = self.scores[1] or 0, self.scores[2] or 0
                if s1 ~= s2 then
                    local field = s1 > s2 and "p1_mvps" or "p2_mvps"
                    self.stats[field] = self.stats[field] + 1
                end
                self:all(C.encode_stats(self.stats))
                self:all("ROUND_SETTLE|" .. self.round .. "|" .. self.rev)
                self:make_checkpoint("EVAL")
            end
        end
    end
    function Room:close()
        for _, c in pairs(self.clients) do
            c.sock:close()
        end
        self.clients = {}
        self.listener:close()
    end
    function Room:tick()
        local incoming = self.listener:accept()
        if incoming then
            incoming:settimeout(0)
            pcall(incoming.setoption, incoming, "tcp-nodelay", true)
            local id = not self.clients[1] and 1 or not self.clients[2] and 2
            if not id or (self.started and id ~= 2) then
                incoming:send("ROOM_ERROR|ROOM_FULL\n")
                incoming:close()
            else
                self.clients[id] = { sock = incoming, input = "", out = "WELCOME|" .. id .. "\n" }
                if not self.started then
                    self:snapshot()
                end
            end
        end
        for id, c in pairs(self.clients) do
            local disconnected = false
            for _ = 1, 32 do
                local line, err, partial = c.sock:receive("*l")
                if line then
                    local msg = c.input .. line
                    c.input = ""
                    self:message(id, msg)
                elseif partial then
                    c.input = c.input .. partial
                end
                if #c.input > 65536 or #c.out > 262144 or err == "closed" then
                    disconnected = true
                    break
                end
                if err == "timeout" then
                    break
                end
            end
            if #c.out > 0 then
                local n, err, last = c.sock:send(c.out)
                c.out = c.out:sub((n or last or 0) + 1)
                if err == "closed" then
                    disconnected = true
                end
            end
            if c.closing and #c.out == 0 then
                disconnected = true
            end
            if disconnected then
                c.sock:close()
                self.clients[id] = nil
                self.ready = { false, false }
                self.pending_blind_ready = {}
                if not self.blindcommit then self.blindready = {} end
                if not self.shopcommit then self.shopready = nil end
                if self.market then self.market.present[id] = false end
                if not self.started and self.resume_save and self.resume_save.mode == "SOLO" then
                    self:cancel_solo_restore()
                end
                self:all("PEER_LEFT|" .. id)
                self:snapshot()
            end
        end
        self:expire_market()
    end

    C.protocol.register("server", {
        "BLIND_FOCUS",
        "BLIND_SETUP",
        "BOSS_REROLL",
        "COOP_HELLO",
        "LOBBY_LOAD",
        "SOLO_SAVE_CHUNK",
        "SOLO_SAVE_END",
        "SOLO_SAVE_READY",
        "SOLO_SAVE_FAILED",
        "COOP_PING",
        "COOP_LEAVE",
        "RUN_FINISHED",
        "HAND_PLAYED",
        "LOBBY_DECK",
        "LOBBY_READY",
        "LOBBY_SEED",
        "LOBBY_STAKE",
        "LOBBY_START",
        "PLAYER_META",
        "READY",
        "READY_SYNC",
        "ROUND_ANIM_DONE",
        "RUN_START",
        "START_BLIND",
    }, Room.handle_round)
end
