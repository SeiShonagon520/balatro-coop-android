return function(C)
    local messages = {
        INVALID_IP = "Invalid address: use IPv4 or IPv4:port (port 1-65535).",
        TIMEOUT = "Timed out: check Host IP/port, Wi-Fi/LAN, tunnel or firewall.",
        PROTOCOL_MISMATCH = "Protocol mismatch: both players must install the same BalatroCoop release.",
        VERSION_MISMATCH = "Mod version mismatch: both players must install the same release.",
        HOST_UNREACHABLE = "Host unreachable: ask the Host to create a room and check the IP, port and tunnel.",
        ROOM_FULL = "Room full or already playing: ask the Host to create a fresh room.",
        MOD_PROFILE_MISMATCH = "Mods differ, need a restart, or the server cannot verify them.",
        CHECKPOINT_MISMATCH = "No matching co-op checkpoint on this device.",
        SOLO_SAVE_UNAVAILABLE = "Solo save is missing, incompatible, or too large to copy.",
        NETWORK_ERROR = "Network/dependency error: open Environment check for help.",
        DISCONNECTED = "Connection lost: leave the room and create a new room.",
    }
    function C.connection_error(code, detail)
        C.state.room.connection_error = code
        local raw = messages[code] or tostring(detail or code)
        C.state.room.lobby.status = C.tr and C.tr(raw) or raw
        C.state.ui.refresh_lobby = true
        C.log.debug("Network " .. tostring(code) .. ": " .. tostring(detail or ""))
    end
    function C.classify_network_error(err)
        local text = tostring(err):lower()
        if text:find("timeout", 1, true) or text:find("timed out", 1, true) then return "TIMEOUT" end
        if text:find("refused", 1, true) or text:find("unreachable", 1, true)
            or text:find("no route", 1, true) or text:find("not reachable", 1, true) then return "HOST_UNREACHABLE" end
        return "NETWORK_ERROR"
    end
    function C.disconnect_transport()
        local room = C.state.room
        if room.connecting then room.connecting.tcp:close() end
        if room.tcp then room.tcp:close() end
        room.connecting = nil
        room.tcp = nil
        room.outgoing = ""
        room.recv_partial = ""
        room.handshake_deadline = nil
        room.silent_connect = nil
    end
    function C.finish_connect(tcp, silent)
        local room = C.state.room
        pcall(tcp.setoption, tcp, "tcp-nodelay", true)
        room.connecting = nil
        room.tcp = tcp
        room.outgoing = ""
        room.recv_partial = ""
        room.silent_connect = silent or nil
        local t = love.timer.getTime()
        room.last_rx_time = t
        room.last_ping_time = t
        room.handshake_deadline = t + 8
        if not silent then
            room.lobby.status = C.tr and C.tr("Connected. Checking versions...") or "Connected. Checking versions..."
        end
    end
    function C.start_auto_reconnect()
        local room = C.state.room
        if not room.lobby_launched or room.room_server then
            return false
        end
        local ip = room.lobby and room.lobby.ip
        if not ip or #ip == 0 then
            return false
        end
        local ar = room.auto_reconnect
        if ar and ar.active then
            return true
        end
        G.SETTINGS.paused = true
        room.auto_reconnect = {
            active = true,
            attempts = 0,
            max_attempts = 15,
            next_try = love.timer.getTime() + 0.5,
        }
        return true
    end
    function C.stop_auto_reconnect(succeeded)
        local room = C.state.room
        if succeeded and room.auto_reconnect and room.auto_reconnect.active then
            room.reconnect_toast = {
                text = C.tr and C.tr("Reconnected automatically!") or "Reconnected automatically!",
                until_time = love.timer.getTime() + 3.0,
            }
        end
        room.auto_reconnect = nil
    end
    function C.draw_reconnect_banner()
        local room = C.state.room
        local now = love.timer.getTime()
        local text, bg_r, bg_g, bg_b
        if room.auto_reconnect and room.auto_reconnect.active then
            local ar = room.auto_reconnect
            local zh = C.is_zh and C.is_zh()
            text = zh
                and ("正在自动重连房主 (" .. tostring(ar.attempts) .. "/" .. tostring(ar.max_attempts) .. ")…")
                or ("Auto-reconnecting to Host (" .. tostring(ar.attempts) .. "/" .. tostring(ar.max_attempts) .. ")...")
            bg_r, bg_g, bg_b = 0.85, 0.45, 0.10
        elseif room.reconnect_toast and now < room.reconnect_toast.until_time then
            text = room.reconnect_toast.text
            bg_r, bg_g, bg_b = 0.15, 0.65, 0.30
        else
            return
        end
        local lg = love.graphics
        local w = lg.getWidth()
        lg.push("all")
        lg.origin()
        lg.setShader()
        lg.setScissor()
        if G and G.LANG and G.LANG.font and G.LANG.font.FONT then
            lg.setFont(G.LANG.font.FONT)
        end
        local font = lg.getFont()
        local tw = font and font:getWidth(text) or (#text * 10)
        local th = font and font:getHeight() or 18
        local bw = math.max(260, tw + 36)
        local bh = th + 18
        local bx = math.floor((w - bw) * 0.5)
        local by = 14
        lg.setColor(bg_r, bg_g, bg_b, 0.92)
        lg.rectangle("fill", bx, by, bw, bh, 8, 8)
        lg.setColor(1, 1, 1, 0.95)
        lg.rectangle("line", bx, by, bw, bh, 8, 8)
        lg.printf(text, bx, by + 9, bw, "center")
        lg.pop()
    end
    function C.update_connect()
        local room = C.state.room
        local pending = room.connecting
        if pending then
            local _, writable, err = C.socket.select({}, {pending.tcp}, 0)
            if writable and #writable > 0 then
                local connected = pending.tcp:getpeername()
                if connected then
                    C.finish_connect(pending.tcp, pending.silent)
                else
                    local ok, reason = pending.tcp:connect(pending.ip, pending.port or C.runtime.port)
                    if ok or reason == "already connected" then
                        C.finish_connect(pending.tcp, pending.silent)
                    else
                        C.disconnect_transport()
                        if not pending.silent then
                            C.connection_error(C.classify_network_error(reason), reason)
                        end
                    end
                end
            elseif err and err ~= "timeout" then
                C.disconnect_transport()
                if not pending.silent then
                    C.connection_error("NETWORK_ERROR", err)
                end
            elseif love.timer.getTime() > pending.deadline then
                C.disconnect_transport()
                if not pending.silent then
                    C.connection_error("TIMEOUT")
                end
            end
        elseif room.handshake_deadline and love.timer.getTime() > room.handshake_deadline then
            local silent = room.silent_connect
            C.disconnect_transport()
            if not silent then
                C.connection_error("TIMEOUT", "Handshake deadline exceeded")
            end
        end
    end
    function C.send_message(message)
        if not C.state.room.tcp then
            return false
        end
        C.state.room.outgoing = (C.state.room.outgoing or "") .. message .. "\n"
        return true
    end

    function C.send_hand_played(hand_type, score, cards)
        if not C.state.game.active_round_id then
            C.log.debug("[BalatroCoop] No active shared blind for hand")
            return
        end

        local game = C.state.game
        local hands_left = G.GAME.current_round.hands_left
        game.hand_sequence = (game.hand_sequence or 0) + 1
        local message = "HAND_PLAYED|"
                .. tostring(hand_type)
                .. "|"
                .. tostring(score)
                .. "|"
                .. tostring(cards or "")
                .. "|"
                .. tostring(C.state.game.active_round_id)
                .. "|"
                .. tostring(hands_left) .. "|" .. game.hand_sequence
        game.waiting_for_hand = true
        game.pending_hand = { message = message, round = game.active_round_id, sequence = game.hand_sequence }
        C.send_message(message)
    end

    function C.poll_network()
        if not C.state.room.tcp then
            return
        end

        for _ = 1, 64 do
            local line, err, partial = C.state.room.tcp:receive("*l")

            if line then
                local complete = C.state.room.recv_partial .. line

                C.state.room.recv_partial = ""
                C.state.room.last_rx_time = love.timer.getTime()

                C.handle_message(complete)
                if not C.state.room.tcp then break end
            elseif partial and #partial > 0 then
                C.state.room.recv_partial = C.state.room.recv_partial .. partial
            end

            if #C.state.room.recv_partial > 65536 then
                C.disconnect_transport()
                C.connection_error("NETWORK_ERROR", "Incoming packet exceeded limit")
                break
            end
            if err == "timeout" then
                break
            end

            if err and err ~= "timeout" then
                C.log.debug("[BalatroCoop] Server disconnected")

                C.disconnect_transport()
                C.state.room.peer_disconnected = true
                if C.state.room.lobby_launched and C.start_auto_reconnect() then
                    -- Silent background auto-reconnect for client mid-run
                    break
                end
                if not C.state.room.connection_error then
                    C.connection_error("DISCONNECTED", err)
                end
                if C.state.room.lobby_launched then
                    G.SETTINGS.paused = true
                    C.show_lobby()
                end
                break
            end
        end
    end
    function C.flush_outgoing()
        if not C.state.room.tcp or not C.state.room.outgoing or #C.state.room.outgoing == 0 then
            return
        end
        local n, err, last = C.state.room.tcp:send(C.state.room.outgoing)
        C.state.room.outgoing = C.state.room.outgoing:sub((n or last or 0) + 1)
        if err == "closed" then
            C.state.room.lobby.status = C.tr and C.tr("Connection lost") or "Connection lost"
            C.state.room.peer_disconnected = true
        end
    end
    function C.update_lobby_network()
        C.install_lobby()
        C.update_connect()
        local room = C.state.room
        local now = love.timer.getTime()
        -- Heartbeat to detect silent half-open TCP drop after Android backgrounding
        if room.tcp and room.server_protocol == C.PROTOCOL_VERSION and not room.room_server then
            if now - (room.last_ping_time or 0) >= 5 then
                room.last_ping_time = now
                C.send_message("COOP_PING|" .. tostring(math.floor(now)))
            end
            if room.last_rx_time and now - room.last_rx_time > 14 then
                C.disconnect_transport()
                room.peer_disconnected = true
                if room.lobby_launched and C.start_auto_reconnect() then
                    -- Handled silently by auto-reconnect loop below
                else
                    C.connection_error("DISCONNECTED", "Heartbeat timeout")
                end
            end
        end
        -- Silent background auto-reconnect loop (every 2s, up to 15 attempts / 30s)
        local ar = room.auto_reconnect
        if ar and ar.active and not room.tcp and not room.connecting then
            if now >= (ar.next_try or 0) then
                if ar.attempts >= ar.max_attempts then
                    room.auto_reconnect = nil
                    room.lobby.status = C.tr and C.tr("Auto-reconnect timed out. Tap Reconnect to try again.")
                        or "Auto-reconnect timed out. Tap Reconnect to try again."
                    if room.lobby_launched then
                        G.SETTINGS.paused = true
                        C.show_lobby()
                    end
                else
                    ar.attempts = ar.attempts + 1
                    ar.next_try = now + 2.0
                    C.connect_room(room.lobby.ip, true)
                end
            end
        end
        C.flush_outgoing()
        if C.state.room.room_server then
            C.state.room.room_server:tick()
        end
        if C.state.ui.refresh_lobby then
            C.state.ui.refresh_lobby = false
            if C.state.ui.lobby_open then
                C.show_lobby()
            end
        end
    end
end
