return function(C)
    local socket = C.socket
    local Room = C.Room
    local split = C.protocol.split
    local finite = C.protocol.finite

    function Room.new(port, resume_save)
        if not socket then
            return nil, "NETWORK_ERROR"
        end
        local ok, listener, err = pcall(socket.bind, "0.0.0.0", port)
        if not ok then
            return nil, tostring(listener)
        end
        if not listener then
            return nil, err
        end
        listener:settimeout(0)
        local r = resume_save
        return setmetatable({
            listener = listener,
            clients = {},
            round = r and (r.round or 0) or 0,
            total = r and (r.total or 0) or 0,
            target = r and (r.target or 0) or 0,
            rev = r and (r.rev or 0) or 0,
            scores = r and { [1] = r.scores and r.scores[1] or 0, [2] = r.scores and r.scores[2] or 0 } or {},
            hands = r and { [1] = r.hands and r.hands[1] or 1, [2] = r.hands and r.hands[2] or 1 } or {},
            done = {},
            decks = r and { (r.decks and r.decks[1]) or "b_red", (r.decks and r.decks[2]) or "b_red" } or { "b_red", "b_red" },
            ready = { false, false },
            stake = r and (r.stake or 1) or 1,
            seed = r and r.seed or nil,
            blind_key = r and r.blind_key or nil,
            won = r and (r.won == true) or false,
            lost = r and (r.lost == true) or false,
            settled = r and (r.settled == true) or false,
            focus = r and r.focus ~= "" and r.focus or nil,
            run_setup = r and r.run_setup ~= "" and r.run_setup or nil,
            blind_setup = r and r.blind_setup ~= "" and r.blind_setup or nil,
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
        }, Room)
    end
    function Room:rejoin_sync(id)
        self:snapshot()
        self:send(id, C.encode_session_state("REJOIN_STATE", self))
        self:send(id, C.encode_stats(self.stats))
        self:phase_snapshot()
        if self.market and self.market_snapshot then
            self:market_snapshot()
        end
        self:all("PEER_REJOINED|" .. id)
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
    function Room:snapshot()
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
            if p[3] ~= C.MOD_VERSION then
                self:send(id, "ROOM_ERROR|VERSION_MISMATCH")
                self.clients[id].closing = true
                return
            end
            self.clients[id].version = true
            self:send(id, "COOP_PROTOCOL|" .. C.PROTOCOL_VERSION)
            if self.started then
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
        if k == "LOBBY_SEED" and id == 1 and not self.started then
            local cleaned = tostring(p[2] or ""):upper():gsub("[^A-Z0-9]", ""):sub(1, 16)
            self.custom_seed = cleaned
            self:snapshot()
            return
        end
        if k == "LOBBY_DECK" and not self.started and p[2] and p[2]:match("^b_[%w_]+$") then
            self.decks[id] = p[2]
            self.ready[id] = false
            self:snapshot()
            return
        elseif k == "LOBBY_STAKE" and id == 1 and not self.started then
            local n = tonumber(p[2])
            if n and n >= 1 and n <= 8 and n % 1 == 0 then
                self.stake = n
                self.ready = { false, false }
                self:snapshot()
            end
            return
        elseif k == "LOBBY_READY" and not self.started then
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
            self.started = true
            if self.resume_save then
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
                        .. self.decks[2]
                )
            end
            return
        end
        if not self.started then
            return
        end
        if k == "COOP_SAVE_NOW" then
            self:all("COOP_SAVE_NOW")
            return
        end
        if k == "PLAYER_META" and #msg < 16000 then
            self:all("PLAYER_META|" .. id .. "|" .. table.concat(p, "|", 2))
            return
        end
        if k == "READY_SYNC" then
            self:phase_snapshot()
            return
        end
        if k == "RUN_START" and id == 1 and #p == 6 then
            self.run_setup = msg
            self.round = 0
            self.total = 0
            self.target = 0
            self.won = false
            self.lost = false
            self.done = {}
            self.rev = 0
            self.settled = false
            self.focus = nil
            self.blindready = {}
            self.shopready = nil
            self:all(msg)
            return
        end
        if k == "BLIND_SETUP" and id == 1 and #p == 7 then
            self.blind_setup = msg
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
            if context ~= self.context then
                self.context = context
                self.pending_blind_ready = self.pending_blind_ready or {}
                self.blindready = self.pending_blind_ready[context] or {}
                self.pending_blind_ready[context] = nil
                self.blindcommit = nil
                if
                    self.clients[2]
                    and self.blindready[1]
                    and self.blindready[1] ~= "NONE"
                    and self.blindready[1] == self.blindready[2]
                then
                    self.blindcommit = self.blindready[1]
                end
            end
            self.focus = table.concat(p, "|", 2)
            self:phase_snapshot()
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
            if not self.focus or req_ctx ~= self.context then
                -- Cache early ready click so it is not dropped before host BLIND_FOCUS arrives
                self.pending_blind_ready = self.pending_blind_ready or {}
                self.pending_blind_ready[req_ctx] = self.pending_blind_ready[req_ctx] or {}
                self.pending_blind_ready[req_ctx][id] = choice
                if self.focus then
                    self:phase_snapshot()
                end
                return
            end
            if not self.blindcommit then
                self.blindready[id] = choice
                if self.clients[2] and choice ~= "NONE" and self.blindready[1] == self.blindready[2] then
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
                if self.clients[2] and self.shopready[1] == "NEXT" and self.shopready[2] == "NEXT" then
                    self.shopcommit = true
                end
            end
            self:phase_snapshot()
            return
        end
        if k == "HAND_PLAYED" and #p == 6 and tonumber(p[5]) == self.round and self.target > 0 then
            local score = finite(p[3])
            local hands = finite(p[6])
            if not score or score < 0 or not hands then
                return
            end
            if not self.lost and not self.settled then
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
            self:all("HAND_RESULT|" .. id .. "|" .. self.total .. "|" .. self.target .. "|" .. self.round)
            if not self.won and not self.lost and self.total >= self.target then
                self.won = true
                if self.stats then
                    local s1, s2 = self.scores[1] or 0, self.scores[2] or 0
                    if s1 > s2 then
                        self.stats.p1_mvps = (self.stats.p1_mvps or 0) + 1
                    elseif s2 > s1 then
                        self.stats.p2_mvps = (self.stats.p2_mvps or 0) + 1
                    end
                    self:all(C.encode_stats(self.stats))
                end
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
            if self.clients[2] and self.done[1] and self.done[2] and not self.settled then
                self.settled = true
                self:all("ROUND_SETTLE|" .. self.round .. "|" .. self.rev)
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
                self.done = {}
                self.blindready = {}
                self.blindcommit = nil
                self.shopready = nil
                self.shopcommit = nil
                self:all("PEER_LEFT|" .. id)
                self:snapshot()
            end
        end
        self:expire_market()
    end

    C.protocol.register("server", {
        "BLIND_FOCUS",
        "BLIND_SETUP",
        "COOP_HELLO",
        "COOP_PING",
        "COOP_SAVE_NOW",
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
