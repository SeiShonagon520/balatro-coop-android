return function(C)
    local S = C.state.market
    local split = C.protocol.split

    local function wire(...)
        local t = { ... }
        for i = 1, #t do
            t[i] = tostring(t[i])
        end
        C.send_message(table.concat(t, "|"))
    end
    local function handle(msg)
        local p = split(msg)
        local k = p[1]
        if k == "MARKET_HUD" then
            local id = tonumber(p[2])
            local d = S.decode(p[3])
            if (id == 1 or id == 2) and type(d) == "table" then
                S.hud = S.hud or {}
                S.hud[id] = d
            end
            return true
        end
        if k == "MARKET_OWNER" then
            S.authority = tonumber(p[3])
            return true
        end
        if k == "MARKET_ERROR" then
            S.status = p[2] or "Shop error"
            S.request_pending = nil
            return true
        end
        if k == "MARKET_STATE" then
            local items = S.decode(p[4])
            if not S.valid_stock(items) then
                S.status = "Invalid shop snapshot"
                return true
            end
            if S.epoch ~= p[2] then
                S.applied = {}
                S.tx = nil
                S.page = 1
            end
            if S.rev ~= tonumber(p[3]) or S.epoch ~= p[2] then
                S.selections = {}
            end
            local tags = S.decode(p[5] or "") or {}
            if S.valid_tag_counts(tags) then
                S.remote_tag_counts = tags
            end
            S.epoch = p[2]
            S.rev = tonumber(p[3])
            S.items = items
            S.request_pending = nil
            S.open_sent = true
            if not S.tx then
                S.status = "Shared stock / personal money / vouchers benefit both players"
            end
            return true
        end
        if p[2] ~= S.epoch then
            return true
        end
        if k == "MARKET_SELECTION" then
            if tonumber(p[3]) == S.rev then
                local id, slot = tonumber(p[4]), tonumber(p[5])
                if (id == 1 or id == 2) and slot then
                    S.selections = S.selections or {}
                    S.selections[id] = slot
                end
            end
            return true
        end
        if k == "MARKET_PREPARE" then
            local t = {
                id = tonumber(p[3]),
                kind = p[4],
                slot = tonumber(p[5]),
                cost = tonumber(p[6]),
                buyer = tonumber(p[7]),
                phase = "prepare",
            }
            local ok, valid = pcall(S.validate, t)
            if ok and valid and not S.tx then
                S.tx = t
                S.status = "P" .. t.buyer .. ": " .. t.kind .. "..."
                wire("MARKET_VOTE", S.epoch, t.id, "YES")
            else
                wire("MARKET_VOTE", S.epoch, t.id, "NO")
            end
            S.request_pending = nil
            S.selected = nil
        elseif k == "MARKET_COMMIT" then
            local t = S.tx
            if t and t.id == tonumber(p[3]) and not S.applied[t.id] then
                S.applied[t.id] = true
                local item = t.kind == "BUY" and S.items[t.slot]
                local pack = item and item.group == "pack"
                if pack and t.buyer == C.state.room.player_id then
                    S.opening_pack = true
                end
                local ok, err = pcall(S.execute, t)
                if ok and pack then
                    t.detached_pack = true
                    if t.buyer == C.state.room.player_id then
                        wire("MARKET_PACK_ACCEPTED", S.epoch, t.id)
                    end
                end
                if not ok then
                    t.failed = true
                    S.status = "Shop action failed: " .. tostring(err)
                    wire("MARKET_FAILED", S.epoch, t.id)
                    C.log.debug("[BalatroCoop] " .. S.status)
                end
            end
        elseif k == "MARKET_ABORT" or k == "MARKET_FINISH" then
            if not S.tx or S.tx.id == tonumber(p[3]) then
                S.tx = nil
                S.request_pending = nil
                S.status = p[4] or "Purchase complete"
                S.selected = nil
            end
        end
        return true
    end

    C.protocol.register("client", {
        "MARKET_ABORT",
        "MARKET_COMMIT",
        "MARKET_ERROR",
        "MARKET_FINISH",
        "MARKET_HUD",
        "MARKET_OWNER",
        "MARKET_PREPARE",
        "MARKET_SELECTION",
        "MARKET_STATE",
    }, handle)
end
