return function(C)
    local socket = C.socket
    local Room = C.Room
    local S = C.state.market
    local split = C.protocol.split
    local finite = C.protocol.finite

    function Room:market_snapshot()
        local m = self.market
        if not m then
            return
        end
        self:all("MARKET_OWNER|" .. m.epoch .. "|" .. (m.owner or 1))
        self:all(
            "MARKET_STATE|"
                .. m.epoch
                .. "|"
                .. m.rev
                .. "|"
                .. S.encode(m.items)
                .. "|"
                .. S.encode(m.tags or {})
        )
        for id, slot in pairs(m.selections or {}) do
            self:all("MARKET_SELECTION|" .. m.epoch .. "|" .. m.rev .. "|" .. id .. "|" .. slot)
        end
    end
    function Room:market_abort(reason)
        local m = self.market
        if not m or not m.tx then
            return
        end
        self:all("MARKET_ABORT|" .. m.epoch .. "|" .. m.tx.id .. "|" .. reason)
        m.tx = nil
    end
    function Room:market_finish()
        local m = self.market
        local t = m and m.tx
        if not t or t.phase ~= "commit" or not t.done[1] or not t.done[2] then
            return
        end
        if not t.stock then
            return
        end
        if t.stock then
            m.items = t.stock
            m.tags = t.tags or m.tags
        end
        if t.kind == "BUY" then
            m.items[t.slot].sold = t.buyer
        end
        m.rev = m.rev + 1
        m.tx = nil
        m.selections = {}
        self:market_snapshot()
        self:all("MARKET_FINISH|" .. m.epoch .. "|" .. t.id)
    end
    function Room:handle_market(id, msg)
        local p = split(msg)
        local k = p[1]
        local client = self.clients[id]
        if k == "MARKET_OPEN" or k == "MARKET_ENTER" or k == "MARKET_HUD" or k:match("^MARKET_") then
            if not client or not client.version or not self.started then
                return
            end
            if k == "MARKET_HUD" and #msg < 1800 then
                self:all("MARKET_HUD|" .. id .. "|" .. table.concat(p, "|", 2))
                return
            end
            if k == "MARKET_ENTER" and tonumber(p[2]) == self.round then
                self.market_arrivals = self.market_arrivals or {}
                self.market_arrivals[id] = true
                if self.market then
                    self:market_snapshot()
                end
                return
            end
            if k == "MARKET_OPEN" and tonumber(p[2]) == self.round and self.market then
                self:market_snapshot()
                return
            end
            if k == "MARKET_OPEN" and tonumber(p[2]) == self.round and not self.market then
                local items = S.decode(p[3])
                local tags = S.decode(p[4] or "") or {}
                if not S.valid_tag_counts(tags) then
                    return
                end
                if not S.valid_stock(items) then
                    self:send(id, "MARKET_ERROR|Invalid or oversized stock")
                    return
                end
                self.market_serial = (self.market_serial or 0) + 1
                self.market = {
                    epoch = self.round .. "." .. self.market_serial,
                    rev = 1,
                    items = items,
                    seq = 0,
                    present = {},
                    owner = id,
                    selections = {},
                    tags = tags,
                }
                self.shopcommit = nil
                self.shopready = self.shopready or {}
                self:market_snapshot()
                return
            end
            local m = self.market
            if not m or p[2] ~= m.epoch then
                return
            end
            if k == "MARKET_SELECT" then
                local slot = tonumber(p[4])
                if tonumber(p[3]) ~= m.rev or not slot or slot % 1 ~= 0 then
                    return
                end
                if slot ~= 0 and (not m.items[slot] or m.items[slot].sold) then
                    return
                end
                m.selections = m.selections or {}
                m.selections[id] = slot
                self:all("MARKET_SELECTION|" .. m.epoch .. "|" .. m.rev .. "|" .. id .. "|" .. slot)
                return
            end
            if k == "MARKET_PRESENCE" then
                m.present[id] = p[3] == "1"
                return
            end
            if k == "MARKET_REQUEST" then
                local function reject(s)
                    self:send(id, "MARKET_ERROR|" .. s)
                end
                if m.tx or self.shopcommit then
                    reject("Transaction in progress")
                    return
                end
                if tonumber(p[3]) ~= m.rev then
                    reject("Stock changed; try again")
                    self:market_snapshot()
                    return
                end
                if not m.present[id] or not self:both_connected() then
                    reject("Buyer must be in the shop")
                    return
                end
                local kind, slot, cost = p[4], tonumber(p[5]), finite(p[6])
                if kind ~= "BUY" and kind ~= "REROLL" and kind ~= "SELL" and kind ~= "USE" then
                    return
                end
                if not slot or slot % 1 ~= 0 or not cost or cost < 0 or cost > 1e12 then
                    return
                end
                if kind == "BUY" then
                    local item = m.items[slot]
                    if not item or item.sold then
                        reject("Already purchased")
                        return
                    end
                    cost = item.save.cost
                end
                m.seq = m.seq + 1
                self.shopready = {}
                self:phase_snapshot()
                m.tx = {
                    id = m.seq,
                    kind = kind,
                    slot = slot,
                    cost = cost,
                    buyer = id,
                    phase = "prepare",
                    yes = {},
                    done = {},
                    started = socket.gettime(),
                }
                self.shopready = {}
                self:phase_snapshot()
                self:all(table.concat({ "MARKET_PREPARE", m.epoch, m.seq, kind, slot, cost, id }, "|"))
                return
            end
            local t = m.tx
            if not t or tonumber(p[3]) ~= t.id then
                return
            end
            if k == "MARKET_VOTE" and t.phase == "prepare" then
                if p[4] ~= "YES" then
                    self:market_abort("Purchase unavailable: money, space or player busy")
                    return
                end
                t.yes[id] = true
                if t.yes[1] and t.yes[2] then
                    t.phase = "commit"
                    t.started = socket.gettime()
                    local item = t.kind == "BUY" and m.items[t.slot]
                    t.pack_purchase = item and item.group == "pack"
                    self:all("MARKET_COMMIT|" .. m.epoch .. "|" .. t.id)
                    if t.pack_purchase then
                        -- Reserve globally at commit, before any opening animation.
                        item.sold = t.buyer
                        m.rev = m.rev + 1
                        m.selections = {}
                        m.present[t.buyer] = false
                        self:market_snapshot()
                    end
                end
            elseif
                k == "MARKET_PACK_ACCEPTED"
                and t.phase == "commit"
                and t.pack_purchase
                and id == t.buyer
            then
                -- The buyer accepted the native opening action. Selection is local
                -- and cannot hold the canonical inventory transaction open.
                m.tx = nil
                self:all("MARKET_FINISH|" .. m.epoch .. "|" .. t.id)
                return
            elseif k == "MARKET_STOCK" and id == (m.owner or 1) and t.phase == "commit" then
                local items = S.decode(p[4])
                local tags = S.decode(p[5] or "") or {}
                if not S.valid_stock(items) or not S.valid_tag_counts(tags) then
                    return
                end
                t.tags = tags
                t.stock = items
                self:market_finish()
            elseif k == "MARKET_DONE" and t.phase == "commit" then
                t.done[id] = true
                self:market_finish()
            elseif k == "MARKET_FAILED" then
                self:finish_room("Shop transaction interrupted. Resume from the last shared checkpoint.")
            end
            return
        end
    end
    function Room:expire_market()
        local t = self.market and self.market.tx
        if t and t.phase == "prepare" and socket.gettime() - t.started > 12 then
            self:market_abort("Player did not respond; no money charged")
        elseif t and t.phase == "commit" and socket.gettime() - t.started > 30 then
            self:finish_room("Shop transaction interrupted. Resume from the last shared checkpoint.")
        end
    end

    C.protocol.register("server", {
        "MARKET_DONE",
        "MARKET_ENTER",
        "MARKET_FAILED",
        "MARKET_HUD",
        "MARKET_OPEN",
        "MARKET_PACK_ACCEPTED",
        "MARKET_PRESENCE",
        "MARKET_REQUEST",
        "MARKET_SELECT",
        "MARKET_STOCK",
        "MARKET_VOTE",
    }, Room.handle_market)
end
