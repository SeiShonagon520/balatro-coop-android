return function(C)
    local socket = C.socket
    local Room = C.Room
    local split = C.protocol.split
    local finite = C.protocol.finite

    function Room.new(port)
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
        return setmetatable({
            listener = listener,
            clients = {},
            round = 0,
            total = 0,
            target = 0,
            rev = 0,
            scores = {},
            hands = {},
            done = {},
            decks = { "b_red", "b_red" },
            ready = { false, false },
            stake = 1,
        }, Room)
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
            self:snapshot()
            return
        end
        if not self.clients[id].version then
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
            self.seed = tostring(math.floor(socket.gettime() * 1000) % 100000000)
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
            return
        end
        if not self.started then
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
                self.blindready = {}
                self.blindcommit = nil
            end
            self.focus = table.concat(p, "|", 2)
            self:phase_snapshot()
            return
        end
        if k == "READY" and p[2] == "BLIND" and #p == 6 and self.focus then
            if p[3] .. "|" .. p[4] ~= self.context then
                self:phase_snapshot()
                return
            end
            local choice = p[6]
            if choice ~= "NONE" and choice ~= "SELECT" and choice ~= "SKIP" then
                return
            end
            if p[4] == "Boss" and choice == "SKIP" then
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
            if not id or self.started then
                incoming:send("ROOM_ERROR|ROOM_FULL\n")
                incoming:close()
            else
                self.clients[id] = { sock = incoming, input = "", out = "WELCOME|" .. id .. "\n" }
                self:snapshot()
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
        "HAND_PLAYED",
        "LOBBY_DECK",
        "LOBBY_READY",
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
