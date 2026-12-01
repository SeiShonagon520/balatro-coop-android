return function(C)
    local P = C.protocol
    local S = C.state.market
    local Room = C.Room
    local schema = 1

    function Room:room_snapshot_data()
        local connected = {}
        for id, client in pairs(self.clients) do
            connected[id] = { connected = true, compatible = client.version == true }
        end
        return {
            stake = self.stake,
            decks = self.decks,
            ready = self.ready,
            started = self.started or false,
            players = connected,
        }
    end

    function Room:game_snapshot_data()
        return {
            round = self.round,
            seed = self.seed,
            run_setup = self.run_setup,
            blind_setup = self.blind_setup,
            blind_key = self.blind_key,
            total = self.total,
            target = self.target,
            revision = self.rev,
            scores = self.scores,
            hands = self.hands,
            animation_done = self.done,
            won = self.won or false,
            lost = self.lost or false,
            settled = self.settled or false,
            focus = self.focus,
            context = self.context,
            blind_ready = self.blindready or {},
            blind_commit = self.blindcommit,
            shop_ready = self.shopready or {},
            shop_commit = self.shopcommit,
        }
    end

    function Room:market_snapshot_data()
        -- Include pending votes, DONE acknowledgements and staged stock. They
        -- are diagnostic state, never instructions to replay a native action.
        return {
            active = self.market ~= nil,
            market = self.market,
            arrivals = self.market_arrivals or {},
            serial = self.market_serial or 0,
        }
    end

    function Room:send_snapshots(id)
        self.snapshot_revision = (self.snapshot_revision or 0) + 1
        for _, part in ipairs({ "room", "game", "market" }) do
            local packet = {
                schema = schema,
                revision = self.snapshot_revision,
                state = self[part .. "_snapshot_data"](self),
            }
            local ok, payload = pcall(S.encode, packet)
            if ok then
                self:send(id, part:upper() .. "_SNAPSHOT|" .. payload)
            else
                -- A transaction can contain two full inventories. Refuse an
                -- oversized snapshot rather than silently dropping its state.
                self:send(id, "SNAPSHOT_ERROR|" .. part .. "|Snapshot exceeds codec limit")
            end
        end
    end

    P.register("server", { "SNAPSHOT_REQUEST" }, function(room, id)
        room:send_snapshots(id)
    end)

    local function receive(message)
        local fields = P.split(message)
        if fields[1] == "SNAPSHOT_ERROR" then
            C.state.snapshots.error = (fields[2] or "snapshot") .. ": " .. (fields[3] or "unknown")
            return
        end
        local packet = S.decode(fields[2])
        if
            type(packet) ~= "table"
            or packet.schema ~= schema
            or type(packet.state) ~= "table"
            or type(packet.revision) ~= "number"
            or not P.finite(packet.revision)
            or packet.revision < 1
            or packet.revision % 1 ~= 0
        then
            return
        end
        local old = C.state.snapshots[fields[1]]
        if old and old.revision >= packet.revision then
            return
        end
        C.state.snapshots[fields[1]] = packet
    end
    P.register("client", { "ROOM_SNAPSHOT", "GAME_SNAPSHOT", "MARKET_SNAPSHOT", "SNAPSHOT_ERROR" }, receive)

    function C.request_snapshots()
        if C.state.room.tcp then
            C.send_message("SNAPSHOT_REQUEST")
        end
    end
end
