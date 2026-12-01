return function(C)
    local S = C.state.market
    local N = C.state.ui.shop

    function N.cursor_mode()
        if not C.state.room.lobby_launched or not C.state.room.tcp or G.OVERLAY_MENU then
            return "NONE"
        end
        if S.active() then
            return "SHOP"
        end
        if G.STATE == G.STATES.BLIND_SELECT then
            return "BLIND"
        end
        return "NONE"
    end
    function N.cursor_bounds(mode)
        local w, h = love.graphics.getDimensions()
        if mode == "SHOP" then
            local scale, x, y, vw, vh = S.viewport(w, h)
            return x, y, vw * scale, vh * scale
        end
        local room = G.ROOM and G.ROOM.T
        local f = G.TILESIZE * G.TILESCALE
        local rw, rh = room and room.w * f or w, room and room.h * f or h
        return (w - rw) / 2, (h - rh) / 2, rw, rh
    end
    function N.update_cursor()
        if not C.state.room.tcp or not C.state.room.lobby_launched then
            N.peer_cursor = nil
            return
        end
        local time = love.timer.getTime()
        if time < (N.next_cursor or 0) then
            return
        end
        N.next_cursor = time + 1 / 60
        local mode = N.cursor_mode()
        local x, y = love.mouse.getPosition()
        local bx, by, bw, bh = N.cursor_bounds(mode)
        x, y = (x - bx) / bw, (y - by) / bh
        if x < 0 or x > 1 or y < 0 or y > 1 then
            mode = "NONE"
            x = 0
            y = 0
        end
        local packet = string.format(
            "COOP_CURSOR|%s|%s|%.5f|%.5f",
            mode,
            tostring(C.state.game.active_round_id or 0),
            x,
            y
        )
        if packet == N.last_cursor_packet and time < (N.cursor_heartbeat or 0) then
            return
        end
        N.last_cursor_packet = packet
        N.cursor_heartbeat = time + 0.25
        C.send_message(packet)
        -- Avoid waiting until the next game update to flush a fresh position.
        if C.flush_outgoing then
            C.flush_outgoing()
        end
    end
    function N.cursor_position(p, time)
        local dt = math.max(0, time - (p.drawn_at or time))
        p.drawn_at = time
        local alpha = 1 - math.exp(-dt / 0.010)
        p.display_x = (p.display_x or p.x) + (p.x - (p.display_x or p.x)) * alpha
        p.display_y = (p.display_y or p.y) + (p.y - (p.display_y or p.y)) * alpha
        return p.display_x, p.display_y
    end
    function N.draw_cursor(mode, logical)
        local p = N.peer_cursor
        if
            not p
            or p.id == C.state.room.player_id
            or p.mode ~= mode
            or p.round ~= (C.state.game.active_round_id or 0)
            or love.timer.getTime() - p.time > 1
            or not p.x
            or not p.y
            or p.x < 0
            or p.x > 1
            or p.y < 0
            or p.y > 1
        then
            return
        end
        local x, y, w, h = 0, 0, 1600, 900
        if logical then
            local _, _, _, vw, vh = S.viewport(love.graphics.getDimensions())
            w, h = vw, vh
        else
            x, y, w, h = N.cursor_bounds(mode)
        end
        local px, py = N.cursor_position(p, love.timer.getTime())
        local lg = love.graphics
        lg.push("all")
        if not logical then
            lg.origin()
            lg.setShader()
        end
        lg.translate(x + px * w, y + py * h)
        local scale = logical and 1 or math.min(w / 1600, h / 900)
        lg.scale(scale)
        lg.setColor(0, 0, 0, 0.95)
        lg.polygon("fill", -2, -2, -2, 29, 7, 21, 14, 34, 21, 30, 14, 18, 26, 17)
        lg.setColor(1, 0.82, 0.25, 0.88)
        lg.polygon("fill", 0, 0, 0, 25, 8, 18, 15, 31, 18, 29, 11, 16, 22, 15)
        lg.setColor(1, 1, 1, 0.9)
        lg.print("P" .. p.id, 25, 20)
        lg.pop()
    end
    function N.draw_bars()
        local lg = love.graphics
        local w, h = lg.getDimensions()
        local scale, x, y = S.transform(w, h)
        lg.push("all")
        lg.origin()
        lg.setShader()
        lg.setScissor()
        lg.setColor(0, 0, 0, 1)
        if x > 0 then
            lg.rectangle("fill", 0, 0, x, h)
            lg.rectangle("fill", w - x, 0, x, h)
        end
        if y > 0 then
            lg.rectangle("fill", 0, 0, w, y)
            lg.rectangle("fill", 0, h - y, w, y)
        end
        lg.pop()
    end
end
