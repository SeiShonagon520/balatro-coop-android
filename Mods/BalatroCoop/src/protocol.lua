return function(C)
    local P = { server = {}, client = {} }
    C.protocol = P
    function P.split(s)
        local out = {}
        for value in (s .. "|"):gmatch("(.-)|") do
            out[#out + 1] = value
        end
        return out
    end
    function P.finite(s)
        local n = tonumber(s)
        return n and n == n and math.abs(n) < 1e300 and n
    end
    function P.register(side, names, handler)
        assert(P[side], "Unknown dispatch side")
        for _, name in ipairs(names) do
            assert(not P[side][name], "Duplicate " .. side .. " handler: " .. name)
            P[side][name] = handler
        end
    end
    function P.command(message)
        if type(message) ~= "string" or #message > 65536 then
            return nil
        end
        return message:match("^([A-Z_]+)|") or message:match("^([A-Z_]+)$")
    end
    function C.handle_message(message)
        local name = P.command(message)
        local handler = P.client[name]
        if handler then
            C.log.debug("recv " .. name)
            return handler(message:gsub("\r$", ""))
        end
        C.log.debug("ignored server command " .. tostring(name))
    end
    function C.Room:message(id, message)
        local name = P.command(message)
        local client = self.clients[id]
        if not client or client.closing or (name ~= "COOP_HELLO" and not client.version) then
            return
        end
        local handler = P.server[name]
        if not handler or (self.ended and name ~= "COOP_HELLO") then
            return
        end
        if name:match("^MARKET_") or name == "COOP_CURSOR" or name == "NATIVE_COLLECTION" then
            if not self.started then
                return
            end
        end
        -- A transaction or absent participant must not be bypassed by NEXT.
        local p = P.split(message)
        if name == "READY" and p[2] == "SHOP" and p[4] == "NEXT" and self.market then
            if self.market.tx or not self.market.present[1] or not self.market.present[2] then
                self.shopready = self.shopready or {}
                self:phase_snapshot()
                return
            end
        end
        if (name == "RUN_START" or name == "START_BLIND") and id == 1 and self.started then
            self.market = nil
            self.market_arrivals = {}
        end
        C.log.debug(
            "request P"
                .. id
                .. " "
                .. name
                .. " round="
                .. tostring(self.round)
                .. " revision="
                .. tostring(self.rev)
                .. " market="
                .. tostring(self.market and self.market.epoch)
                .. " transaction="
                .. tostring(self.market and self.market.tx and self.market.tx.id)
        )
        return handler(self, id, message)
    end
    -- Existing client-only diagnostics have no state-changing server effect.
    P.register("server", { "READY_SEEN", "ACTION_DONE", "HOST_BLIND_WON" }, function() end)
end
