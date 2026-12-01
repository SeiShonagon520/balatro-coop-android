return function(C)
    local SAVE_FILE = "balatro_coop_save.lua"

    local function serialize_value(v)
        local t = type(v)
        if t == "number" or t == "boolean" then
            return tostring(v)
        elseif t == "string" then
            return string.format("%q", v)
        elseif t == "table" then
            local parts = {}
            for k, val in pairs(v) do
                local ks = type(k) == "number" and ("[" .. k .. "]") or ("[" .. string.format("%q", tostring(k)) .. "]")
                local vs = serialize_value(val)
                if vs ~= nil then
                    parts[#parts + 1] = ks .. "=" .. vs
                end
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
        return nil
    end

    function C.load_native_run_save()
        if not G or not G.SETTINGS or not G.SETTINGS.profile then
            return nil
        end
        local path = tostring(G.SETTINGS.profile) .. "/save.jkr"
        if not love.filesystem.getInfo(path) then
            return nil
        end
        local ok, raw = pcall(get_compressed, path)
        if not ok or not raw then
            return nil
        end
        local uok, unpacked = pcall(STR_UNPACK, raw)
        if not uok or type(unpacked) ~= "table" then
            return nil
        end
        return unpacked
    end

    function C.save_coop_session(silent)
        if not C.state.room.lobby_launched then
            return false
        end
        -- Flush Balatro's native run save so save.jkr matches the exact co-op state
        if G and G.STAGE == G.STAGES.RUN and type(save_run) == "function" then
            pcall(save_run)
        end
        local srv = C.state.room.room_server
        local l = C.state.room.lobby
        local g = C.state.game
        local data = {
            version = C.MOD_VERSION,
            protocol = C.PROTOCOL_VERSION,
            saved_at = os.date("%Y-%m-%d %H:%M"),
            role = srv and "host" or "client",
            player_id = C.state.room.player_id or 1,
            host_ip = l.ip or "",
            stake = srv and srv.stake or l.stake or 1,
            seed = srv and srv.seed or (C.state.room.lobby_launch and C.state.room.lobby_launch.seed) or "",
            decks = srv and { srv.decks[1], srv.decks[2] } or { l.decks[1] or "b_red", l.decks[2] or "b_red" },
            ante = G and G.GAME and G.GAME.round_resets and G.GAME.round_resets.ante or 1,
            round = srv and srv.round or g.active_round_id or 0,
            blind_key = srv and srv.blind_key or g.shared_blind or "",
            target = srv and srv.target or g.shared_blind_target or 0,
            total = srv and srv.total or g.shared_blind_score or 0,
            rev = srv and srv.rev or g.score_revision or 0,
            scores = {
                [1] = srv and (srv.scores[1] or 0) or (g.players[1] and g.players[1].total_score or 0),
                [2] = srv and (srv.scores[2] or 0) or (g.players[2] and g.players[2].total_score or 0),
            },
            hands = {
                [1] = srv and (srv.hands[1] or 1) or 1,
                [2] = srv and (srv.hands[2] or 1) or 1,
            },
            won = srv and (srv.won == true) or (g.pending_shared_win == true),
            lost = srv and (srv.lost == true) or (g.pending_shared_loss == true),
            settled = srv and (srv.settled == true) or (g.settlement_authorized == true),
            focus = srv and srv.focus or "",
            run_setup = srv and srv.run_setup or "",
            blind_setup = srv and srv.blind_setup or "",
            stats = srv and srv.stats or C.state.stats,
        }
        local body = "return " .. serialize_value(data)
        local ok = pcall(love.filesystem.write, SAVE_FILE, body)
        if ok and not silent then
            C.state.room.lobby.status = C.tr("Co-op progress saved!")
            C.state.ui.refresh_lobby = true
        end
        return ok
    end

    function C.load_coop_save()
        if not love.filesystem.getInfo(SAVE_FILE) then
            return nil
        end
        local content = love.filesystem.read(SAVE_FILE)
        if not content then
            return nil
        end
        local chunk = loadstring(content)
        if not chunk then
            return nil
        end
        setfenv(chunk, {})
        local ok, data = pcall(chunk)
        if not ok or type(data) ~= "table" then
            return nil
        end
        return data
    end

    function C.has_coop_save()
        local data = C.load_coop_save()
        if not data then
            return false, nil
        end
        -- Must also have a local Balatro save.jkr to resume
        if not G or not G.SETTINGS or not G.SETTINGS.profile then
            return false, nil
        end
        local path = tostring(G.SETTINGS.profile) .. "/save.jkr"
        if not love.filesystem.getInfo(path) then
            return false, nil
        end
        return true, data
    end

    function C.clear_coop_save()
        if love.filesystem.getInfo(SAVE_FILE) then
            pcall(love.filesystem.remove, SAVE_FILE)
        end
    end

    -- Build wire payload for REJOIN_STATE / LOBBY_RESUME
    function C.encode_session_state(tag, srv)
        return table.concat({
            tag,
            tostring(srv.stake or 1),
            tostring(srv.seed or ""),
            tostring((srv.decks and srv.decks[1]) or "b_red"),
            tostring((srv.decks and srv.decks[2]) or "b_red"),
            tostring(srv.round or 0),
            tostring(srv.blind_key or ""),
            tostring(srv.target or 0),
            tostring(srv.total or 0),
            tostring(srv.rev or 0),
            tostring((srv.scores and srv.scores[1]) or 0),
            tostring((srv.scores and srv.scores[2]) or 0),
            srv.won and "1" or "0",
            srv.lost and "1" or "0",
            srv.settled and "1" or "0",
        }, "|")
    end

    -- Apply REJOIN_STATE or LOBBY_RESUME payload on client
    function C.apply_session_state(p, force_load_save)
        local id = C.state.room.player_id or 2
        local stake = tonumber(p[2]) or 1
        local seed = p[3] or ""
        local deck1 = p[4] or "b_red"
        local deck2 = p[5] or "b_red"
        local deck = id == 1 and deck1 or deck2
        local round_id = tonumber(p[6]) or 0
        local blind_key = p[7] or ""
        local target = tonumber(p[8]) or 0
        local total = tonumber(p[9]) or 0
        local rev = tonumber(p[10]) or 0
        local s1 = tonumber(p[11]) or 0
        local s2 = tonumber(p[12]) or 0
        local won = p[13] == "1"
        local lost = p[14] == "1"
        local settled = p[15] == "1"

        local g = C.state.game
        g.active_round_id = round_id > 0 and round_id or nil
        g.shared_blind = blind_key ~= "" and blind_key or nil
        g.shared_blind_target = target
        g.shared_blind_score = total
        g.score_revision = rev
        g.waiting_for_hand = false
        g.pending_shared_win = won
        g.pending_shared_loss = lost
        g.settlement_authorized = settled
        g.animation_done_sent = false
        g.players[1] = g.players[1] or {}
        g.players[2] = g.players[2] or {}
        g.players[1].total_score = s1
        g.players[2].total_score = s2
        g.last_meta = nil

        C.state.room.lobby_launched = true
        C.state.room.peer_disconnected = false
        C.state.room.connection_error = nil
        C.state.ui.lobby_open = false
        if C.stop_auto_reconnect then C.stop_auto_reconnect(true) end

        local in_run = G and G.STAGES and G.STAGE == G.STAGES.RUN
        if in_run and not force_load_save then
            -- Seamless mid-run reconnect: stay in the active run, unpause and close overlay!
            if G.SETTINGS then G.SETTINGS.paused = false end
            if G.OVERLAY_MENU and G.FUNCS and G.FUNCS.exit_overlay_menu then
                G.FUNCS.exit_overlay_menu()
            end
            C.state.room.lobby.status = C.tr("Reconnected to room!")
            if G.GAME and G.GAME.chips and total > 0 then
                G.GAME.chips = total
            end
            C.send_message("READY_SYNC")
            return true
        end

        -- Load local saved run (or start fresh with room seed/deck if no local save)
        local saved = C.load_native_run_save()
        C.state.room.lobby_launch = {
            stake = stake,
            seed = seed,
            deck = deck,
            decks = { deck1, deck2 },
            pending_start = true,
            resumed = true,
        }
        if G.OVERLAY_MENU and G.FUNCS and G.FUNCS.exit_overlay_menu then
            G.FUNCS.exit_overlay_menu()
        end
        if saved then
            G.SAVED_GAME = saved
            G.FUNCS.start_run(nil, { savetext = saved })
        else
            G.FUNCS.start_run(nil, { stake = stake, seed = seed })
        end
        return true
    end
end
