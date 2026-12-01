return function(C)
    local Room = C.Room
    local S = C.state.market
    local N = C.state.ui.shop

    function Room:handle_collection(id, msg)
        local payload = msg:match("^NATIVE_COLLECTION|(.*)$")
        if payload then
            if self.started and self.clients[id] and self.clients[id].version and #payload <= 58000 then
                self:all("NATIVE_COLLECTION|" .. id .. "|" .. payload)
            end
            return
        end
    end
    local function collection(msg)
        local id, payload = msg:match("^NATIVE_COLLECTION|([12])|(.*)$")
        if id then
            local d = S.decode(payload)
            if
                type(d) == "table"
                and type(d.jokers) == "table"
                and type(d.consumables) == "table"
                and #d.jokers <= 80
                and #d.consumables <= 80
            then
                N.collections[tonumber(id)] = d
                N.collection_revision = (N.collection_revision or 0) + 1
            end
            return true
        end
    end
    function Room:handle_cursor(id, msg)
        local mode, round, x, y = msg:match("^COOP_CURSOR|([A-Z]+)|(%d+)|([%d%.]+)|([%d%.]+)$")
        if mode then
            x, y = tonumber(x), tonumber(y)
            if
                self.started
                and self.clients[id]
                and self.clients[id].version
                and (mode == "SHOP" or mode == "BLIND" or mode == "NONE")
                and tonumber(round) == self.round
                and x
                and y
                and x >= 0
                and x <= 1
                and y >= 0
                and y <= 1
            then
                self:send(
                    id == 1 and 2 or 1,
                    "COOP_CURSOR|" .. id .. "|" .. mode .. "|" .. round .. "|" .. x .. "|" .. y
                )
            end
            return
        end
    end
    local function cursor(msg)
        local id, mode, round, x, y = msg:match("^COOP_CURSOR|([12])|([A-Z]+)|(%d+)|([%d%.]+)|([%d%.]+)$")
        if id then
            local old = N.peer_cursor
            local same = old and old.id == tonumber(id) and old.mode == mode and old.round == tonumber(round)
            N.peer_cursor = {
                id = tonumber(id),
                mode = mode,
                round = tonumber(round),
                x = tonumber(x),
                y = tonumber(y),
                time = love.timer.getTime(),
                display_x = same and old.display_x or tonumber(x),
                display_y = same and old.display_y or tonumber(y),
                drawn_at = same and old.drawn_at or love.timer.getTime(),
            }
            return true
        end
    end

    C.protocol.register("server", { "NATIVE_COLLECTION" }, Room.handle_collection)
    C.protocol.register("server", { "COOP_CURSOR" }, Room.handle_cursor)
    C.protocol.register("client", { "NATIVE_COLLECTION" }, collection)
    C.protocol.register("client", { "COOP_CURSOR" }, cursor)
end
