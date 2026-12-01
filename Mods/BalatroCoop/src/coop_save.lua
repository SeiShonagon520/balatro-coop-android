return function(C)
    local legacy_file = "balatro_coop_save.lua"
    local native_save_run

    local function profile_path(name)
        local profile = G and G.SETTINGS and G.SETTINGS.profile
        return profile and (tostring(profile) .. "/" .. name)
    end

    local function read_table(path)
        if not path then return end
        local ok, body = pcall(get_compressed, path)
        local chunk = ok and body and loadstring(body)
        if not chunk then return end
        setfenv(chunk, {})
        local valid, value = pcall(chunk)
        return valid and type(value) == "table" and value or nil
    end

    local function write_table(path, data)
        if not path then return false end
        local ok, written = pcall(function()
            local compressed = love.data.compress("string", "deflate", STR_PACK(data), 1)
            return love.filesystem.write(path, compressed)
        end)
        return ok and written == true
    end

    local function checkpoint_path(slot)
        return profile_path("bcoop-checkpoint-" .. slot .. ".jkr")
    end

    local function read_checkpoint(slot)
        local data = read_table(checkpoint_path(slot))
        if data and data.protocol == C.PROTOCOL_VERSION and type(data.generation) == "number"
            and type(data.run_id) == "string" and type(data.checkpoint) == "string"
            and type(data.native) == "table" and type(data.native.GAME) == "table"
            and data.native.GAME.balatro_coop_run == data.run_id
        then
            return data
        end
    end

    local function find_checkpoint(run_id, checkpoint, id)
        local best
        for slot = 1, 2 do
            local data = read_checkpoint(slot)
            if data and (not run_id or data.run_id == run_id and data.checkpoint == checkpoint)
                and (not id or data.player_id == id) and (not best or data.generation > best.generation)
            then
                best = data
            end
        end
        return best
    end

    local function legacy_save(id, seed, stake, deck)
        local data = read_table(legacy_file)
        local native = read_table(profile_path("save.jkr"))
        local game = native and native.GAME
        if not data or data.protocol ~= "BCOOP_2" or data.player_id ~= id or not game or not game.pseudorandom
            or type(game.round_resets) ~= "table" or not native.BACK or not native.BLIND
            or not native.SCORING_CALC or not native.cardAreas or game.challenge
            or data.seed ~= game.pseudorandom.seed or data.stake ~= game.stake
            or data.ante ~= game.round_resets.ante
            or not (data.decks and get_deck_from_name(native.BACK.name)
                == G.P_CENTERS[data.decks[id]])
            or (seed and (seed ~= data.seed or stake ~= data.stake or deck ~= data.decks[id]))
            or data.lost or (G.STATES and native.STATE == G.STATES.GAME_OVER)
        then
            return
        end
        data.legacy = true
        data.native = native
        return data
    end

    function C.has_coop_save()
        local data = find_checkpoint(nil, nil, 1) or legacy_save(1)
        return data ~= nil, data
    end

    function C.checkpoint_list(id)
        local keys = {}
        for slot = 1, 2 do
            local data = read_checkpoint(slot)
            if data and data.player_id == id then
                keys[#keys + 1] = data.run_id .. ":" .. data.checkpoint
            end
        end
        return table.concat(keys, ",")
    end

    function C.can_resume_room(p)
        local id = C.state.room.player_id
        if p[2] == "LEGACY" then
            return legacy_save(id, p[3], tonumber(p[4]), p[id == 1 and 5 or 6]) ~= nil
        end
        return find_checkpoint(p[3], p[4], id) ~= nil
    end

    function C.install_save_hooks()
        native_save_run = save_run
        local native_remove_save = remove_save
        function save_run(...)
            if not (G.GAME and G.GAME.balatro_coop_run) then
                return native_save_run(...)
            end
        end
        function remove_save(...)
            if not (G.GAME and G.GAME.balatro_coop_run) then
                return native_remove_save(...)
            end
        end
    end

    local function capture_native()
        local args, handler = G.ARGS, G.FILE_HANDLER
        local old_save, old_run, old_queued, old_culled = args.save_run, handler.run, handler.update_queued, G.culled_table
        args.save_run = nil
        local ok = pcall(native_save_run)
        local native = ok and args.save_run or nil
        args.save_run, G.culled_table = old_save, old_culled
        handler.run, handler.update_queued = old_run, old_queued
        return native
    end

    local function parse_state(p)
        return {
            stake = tonumber(p[2]) or 1, seed = p[3], decks = { p[4], p[5] },
            round = tonumber(p[6]) or 0, blind_key = p[7], target = tonumber(p[8]) or 0,
            total = tonumber(p[9]) or 0, rev = tonumber(p[10]) or 0,
            scores = { tonumber(p[11]) or 0, tonumber(p[12]) or 0 },
            won = p[13] == "1", lost = p[14] == "1", settled = p[15] == "1",
            run_id = p[16], checkpoint = p[17], checkpoint_phase = p[18],
            hands = { tonumber(p[19]) or 1, tonumber(p[20]) or 1 },
            attempts = { tonumber(p[21]) or 0, tonumber(p[22]) or 0 },
        }
    end

    function C.encode_session_state(tag, srv)
        return table.concat({
            tag, srv.stake or 1, srv.seed or "", srv.decks[1], srv.decks[2],
            srv.round or 0, srv.blind_key or "", srv.target or 0, srv.total or 0, srv.rev or 0,
            srv.scores[1] or 0, srv.scores[2] or 0, srv.won and "1" or "0",
            srv.lost and "1" or "0", srv.settled and "1" or "0", srv.run_id or "",
            srv.checkpoint or "", srv.checkpoint_phase or "", srv.hands[1] or 1, srv.hands[2] or 1,
            srv.attempts[1] or 0, srv.attempts[2] or 0,
        }, "|")
    end

    function C.queue_coop_checkpoint(p)
        local data = parse_state(p)
        data.stats = C.state.stats
        C.state.room.pending_checkpoint = data
    end

    function C.update_coop_checkpoint(retry)
        local room, game = C.state.room, C.state.game
        local data = room.pending_checkpoint
        if not data or (data.write_failed and not retry) or not room.lobby_launched or room.session_ended or G.STAGE ~= G.STAGES.RUN
            or G.GAME.balatro_coop_run ~= data.run_id
        then
            return
        end
        if (game.active_round_id or 0) > data.round then
            room.pending_checkpoint = nil
            return
        end
        local phase = data.checkpoint_phase
        local context = G.GAME.round_resets and (G.GAME.round_resets.ante .. ":" .. tostring(G.GAME.blind_on_deck))
        local stable = phase == "EVAL" and G.STATE == G.STATES.ROUND_EVAL
            or phase == ("BLIND:" .. tostring(context)) and G.STATE == G.STATES.BLIND_SELECT
                and G.STATE_COMPLETE and not game.pending_action and not game.pending_remote_run_setup
                and not game.pending_blind_focus
        if not stable and not data.native then return end

        local native = data.native or capture_native()
        local latest = find_checkpoint()
        data.native = native
        data.player_id = room.player_id
        data.protocol = C.PROTOCOL_VERSION
        data.ante = G.GAME.round_resets.ante
        data.saved_at = os.date("%Y-%m-%d %H:%M")
        data.generation = latest and latest.generation + 1 or 1
        local ok = native and write_table(checkpoint_path(1 + data.generation % 2), data)
        room.checkpoint_write_ok = ok == true
        room.last_checkpoint = ok and data.checkpoint or room.last_checkpoint
        if ok then
            room.pending_checkpoint = nil
        else
            data.write_failed = true
            C.log.info("Unable to write co-op checkpoint")
        end
    end

    function C.save_coop_session()
        C.update_coop_checkpoint(true)
        local room = C.state.room
        local key = room.checkpoint_write_ok and room.last_checkpoint
        room.lobby.status = C.tr(key and "Latest shared checkpoint is saved on this device."
            or "No recent shared checkpoint could be saved.")
        C.state.ui.refresh_lobby = true
        return not not key
    end

    function C.apply_session_state(p, force_load)
        local data = parse_state(p)
        local room, game = C.state.room, C.state.game
        local id = room.player_id
        local in_run = not force_load and G.STAGE == G.STAGES.RUN and G.GAME.balatro_coop_run == data.run_id
            and room.lobby_launch and room.lobby_launch.player_id == id and room.lobby_launch.deck == data.decks[id]
        local saved
        if not in_run then
            if force_load and data.checkpoint == "legacy" then
                saved = legacy_save(id, data.seed, data.stake, data.decks[id])
            elseif force_load then
                saved = find_checkpoint(data.run_id, data.checkpoint, id)
            end
            if not saved then
                C.disconnect_transport()
                C.connection_error("CHECKPOINT_MISMATCH", "No matching co-op checkpoint on this device.")
                C.show_lobby()
                return true
            end
        end

        game.active_round_id = data.round > 0 and data.round or nil
        game.shared_blind = data.blind_key ~= "" and data.blind_key or nil
        game.shared_blind_target = data.target
        game.shared_blind_score = data.total
        game.score_revision = data.rev
        game.hand_sequence = data.attempts[id]
        local pending = in_run and game.pending_hand
        if pending and pending.round == data.round and pending.sequence > data.attempts[id]
            and not data.settled and not data.lost
        then
            game.hand_sequence = pending.sequence
            C.send_message(pending.message)
        else
            game.pending_hand = nil
        end
        game.waiting_for_hand = game.pending_hand ~= nil
        game.pending_shared_win = in_run and data.won or data.won and not data.settled
        game.pending_shared_loss = data.lost
        game.settlement_authorized = data.settled
        game.animation_done_sent = false
        for player = 1, 2 do
            game.players[player] = game.players[player] or {}
            game.players[player].total_score = data.scores[player]
        end
        game.last_meta = nil
        room.lobby_launched = true
        room.peer_disconnected = false
        room.connection_error = nil
        C.state.ui.lobby_open = false
        C.stop_auto_reconnect(true)

        if G.OVERLAY_MENU then G.FUNCS.exit_overlay_menu() end
        if in_run then
            G.SETTINGS.paused = false
            room.lobby.status = C.tr("Reconnected to room!")
            C.send_message("READY_SYNC")
        else
            local native = saved.native
            native.GAME.balatro_coop_run = data.run_id
            native.GAME.seeded = nil
            G.SAVED_GAME = native
            room.last_checkpoint = saved.checkpoint
            room.checkpoint_write_ok = not saved.legacy
            room.lobby_launch = {
                stake = data.stake, seed = data.seed, deck = data.decks[id], decks = data.decks,
                pending_start = true, resumed = true, run_id = data.run_id, player_id = id,
            }
            G.FUNCS.start_run(nil, { savetext = native })
        end
        return true
    end

    local function read_results()
        local first = read_table(profile_path("bcoop-results-1.jkr"))
        local second = read_table(profile_path("bcoop-results-2.jkr"))
        local function usable(data)
            return data and type(data.generation) == "number" and type(data.records) == "table"
        end
        if usable(second) and (not usable(first) or second.generation > first.generation) then return second end
        if usable(first) then return first end
        return { generation = 0, records = {} }
    end

    function C.record_coop_outcome(outcome)
        local room = C.state.room
        local run_id = G.GAME.balatro_coop_run
        local history = read_results()
        local records = history.records
        for i, record in ipairs(records) do
            if record.run_id == run_id then
                table.remove(records, i)
                break
            end
        end
        table.insert(records, 1, {
            run_id = run_id, outcome = outcome, player_id = room.player_id, seed = room.lobby_launch.seed,
            stake = G.GAME.stake, ante = G.GAME.round_resets.ante, stats = C.state.stats,
            saved_at = os.date("%Y-%m-%d %H:%M"),
        })
        history.generation = history.generation + 1
        local path = profile_path("bcoop-results-" .. (1 + history.generation % 2) .. ".jkr")
        if not write_table(path, history) then C.log.info("Unable to save co-op result") end
    end

    function C.close_coop_checkpoint()
        C.state.room.pending_checkpoint = nil
        for slot = 1, 2 do
            local data = read_checkpoint(slot)
            if data and data.run_id == G.GAME.balatro_coop_run then
                love.filesystem.remove(checkpoint_path(slot))
            end
        end
    end

    function C.coop_results()
        return read_results().records
    end
end
