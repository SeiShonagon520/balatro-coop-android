return function(C)
    local messages = {
        INVALID_IP = "Invalid address: use IPv4 or IPv4:port (port 1-65535).",
        TIMEOUT = "Timed out: check Host IP/port, Wi-Fi/LAN, tunnel or firewall.",
        PROTOCOL_MISMATCH = "Protocol mismatch: both players must install the same BalatroCoop release.",
        VERSION_MISMATCH = "Mod version mismatch: both players must install the same release.",
        HOST_UNREACHABLE = "Host unreachable: ask the Host to create a room and check the IP, port and tunnel.",
        ROOM_FULL = "Room full or already playing: ask the Host to create a fresh room.",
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
    end
    function C.finish_connect(tcp)
        local room = C.state.room
        pcall(tcp.setoption, tcp, "tcp-nodelay", true)
        room.connecting = nil
        room.tcp = tcp
        room.outgoing = ""
        room.recv_partial = ""
        room.handshake_deadline = love.timer.getTime() + 8
        room.lobby.status = C.tr and C.tr("Connected. Checking versions...") or "Connected. Checking versions..."
    end
    function C.update_connect()
        local room = C.state.room
        local pending = room.connecting
        if pending then
            local _, writable, err = C.socket.select({}, {pending.tcp}, 0)
            if writable and #writable > 0 then
                local connected = pending.tcp:getpeername()
                if connected then
                    C.finish_connect(pending.tcp)
                else
                    local ok, reason = pending.tcp:connect(pending.ip, pending.port or C.runtime.port)
                    if ok or reason == "already connected" then
                        C.finish_connect(pending.tcp)
                    else
                        C.disconnect_transport()
                        C.connection_error(C.classify_network_error(reason), reason)
                    end
                end
            elseif err and err ~= "timeout" then
                C.disconnect_transport()
                C.connection_error("NETWORK_ERROR", err)
            elseif love.timer.getTime() > pending.deadline then
                C.disconnect_transport()
                C.connection_error("TIMEOUT")
            end
        elseif room.handshake_deadline and love.timer.getTime() > room.handshake_deadline then
            C.disconnect_transport()
            C.connection_error("TIMEOUT", "Handshake deadline exceeded")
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

        local hands_left = G.GAME.current_round.hands_left
        C.send_message(
            "HAND_PLAYED|"
                .. tostring(hand_type)
                .. "|"
                .. tostring(score)
                .. "|"
                .. tostring(cards or "")
                .. "|"
                .. tostring(C.state.game.active_round_id)
                .. "|"
                .. tostring(hands_left)
        )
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
