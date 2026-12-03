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
        local profile = C.mod_profile and C.mod_profile() or "-"
        local prefix = profile ~= "-" and (profile .. "-") or ""
        return profile_path("bcoop-checkpoint-" .. prefix .. slot .. ".jkr")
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

    local function compatible_checkpoint(data)
        return data and (not C.mod_profile or (data.mod_profile or "-") == C.mod_profile())
    end

    local function find_checkpoint(run_id, checkpoint, id)
        local best
        for _, slot in ipairs({ 1, 2, "shared" }) do
            local data = read_checkpoint(slot)
            if compatible_checkpoint(data) and (not run_id or data.run_id == run_id and data.checkpoint == checkpoint)
                and (not id or data.player_id == id) and (not best or data.generation > best.generation)
            then
                best = data
            end
        end
        return best
    end

    local function restore_interrupted_shop(native)
        local game, areas = native.GAME, native.cardAreas
        if game.PACK_INTERRUPT ~= G.STATES.SHOP or not (areas and areas.deck and areas.deck.cards) then
            return false
        end

        -- The interrupted pack UI is runtime-only. Close it as a skipped pack
        -- while retaining cards and voucher effects already in the saved run.
        for _, name in ipairs({ "hand", "play" }) do
            local area = areas[name]
            if area then
                for _, card in ipairs(area.cards) do
                    if card.playing_card then
                        card.facing, card.sprite_facing = "back", "back"
                        card.highlighted = nil
                        table.insert(areas.deck.cards, 1, card)
                    end
                end
                area.cards = {}
            end
        end
        areas.pack_cards = nil
        game.PACK_INTERRUPT = nil
        game.STOP_USE = 0
        native.ACTION = nil
        native.STATE = G.STATES.SHOP
        return true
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
        if native.STATE == G.STATES.SMODS_REDEEM_VOUCHER and not restore_interrupted_shop(native) then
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

    function C.resume_candidates()
        local newest = find_checkpoint(nil, nil, 1)
        if not newest then
            local old = legacy_save(1)
            return old and { old } or {}
        end
        local candidates, seen = { newest }, { [newest.checkpoint] = true }
        for _, slot in ipairs({ 1, 2, "shared" }) do
            local data = read_checkpoint(slot)
            if compatible_checkpoint(data) and data.run_id == newest.run_id and data.player_id == 1 and not seen[data.checkpoint] then
                candidates[#candidates + 1] = data
                seen[data.checkpoint] = true
            end
        end
        table.sort(candidates, function(a, b) return a.generation > b.generation end)
        return candidates
    end

    function C.describe_solo_save(native)
        local game = type(native) == "table" and native.GAME
        local resets = type(game) == "table" and game.round_resets
        local areas, blind = type(native) == "table" and native.cardAreas, type(native) == "table" and native.BLIND
        local state = type(native) == "table" and native.STATE
        local states = G.STATES
        if type(resets) ~= "table" or game.balatro_coop_run or game.challenge or native.ACTION
            or native.VERSION ~= G.VERSION or type(native.BACK) ~= "table" or type(blind) ~= "table"
            or type(areas) ~= "table" or type(areas.deck) ~= "table" or type(native.SCORING_CALC) ~= "table"
            or (state ~= states.BLIND_SELECT and state ~= states.SHOP and state ~= states.SELECTING_HAND)
        then
            return
        end
        local deck = get_deck_from_name(native.BACK.name)
        local seed = game.pseudorandom and game.pseudorandom.seed
        local stake = game.stake
        if not deck or not deck.key or type(seed) ~= "string" or not seed:match("^%w+$")
            or type(stake) ~= "number" or stake % 1 ~= 0 or stake < 1 or stake > 8
        then
            return
        end
        if state == states.SHOP and not (areas.shop_jokers and areas.shop_booster and areas.shop_vouchers) then
            return
        end
        if type(game.current_round) ~= "table" or not C.protocol.finite(game.round) or not C.protocol.finite(resets.ante)
            or not SMODS.Scoring_Calculations[native.SCORING_CALC.key]
        then
            return
        end
        for _, area in pairs(areas) do
            if type(area) ~= "table" or type(area.cards) ~= "table" or type(area.config) ~= "table" then return end
            for _, card in ipairs(area.cards) do
                if type(card) ~= "table" or type(card.save_fields) ~= "table"
                    or not G.P_CENTERS[card.save_fields.center]
                    or (card.save_fields.card and not G.P_CARDS[card.save_fields.card])
                then
                    return
                end
            end
        end
        local playing = state == states.SELECTING_HAND
        local hands = C.protocol.finite(game.current_round.hands_left) or 1
        local target, total = 0, 0
        if playing then
            target, total = C.protocol.finite(blind.chips), C.protocol.finite(game.chips)
            if not target or not total or target <= 0 or total < 0 or total >= target or hands < 1
                or not G.P_BLINDS[blind.config_blind] or (areas.play and #areas.play.cards > 0)
                or not areas.hand or #areas.hand.cards == 0
            then
                return
            end
        end
        return {
            mode = "SOLO", seed = seed, stake = stake, decks = { deck.key, deck.key },
            round = state ~= states.BLIND_SELECT and math.max(1, game.round) or 0,
            target = target, total = total, scores = { total, 0 }, settled = state == states.SHOP,
            blind_key = playing and blind.config_blind or "", native = native,
            hands = { hands, hands },
        }
    end

    function C.solo_save()
        local native = read_table(profile_path("save.jkr"))
        -- v5 saved co-op progress in save.jkr. Never offer that as a solo run.
        local legacy = read_table(legacy_file)
        local game = native and native.GAME
        if legacy and legacy.protocol == "BCOOP_2" and game and game.pseudorandom
            and legacy.seed == game.pseudorandom.seed and legacy.stake == game.stake
        then
            return
        end
        return C.describe_solo_save(native)
    end

    function C.restore_metadata(data)
        local metadata = {}
        for _, key in ipairs({
            "mode", "run_id", "checkpoint", "checkpoint_phase", "stake", "seed", "decks", "round",
            "blind_key", "target", "total", "rev", "scores", "won", "lost", "settled",
            "hands", "attempts", "stats",
        }) do
            metadata[key] = data[key]
        end
        metadata.mode = data.mode or (data.legacy and "LEGACY" or "CHECKPOINT")
        if data.legacy then
            metadata.ante = data.ante
            metadata.native_state = data.native.STATE
            metadata.blind_on_deck = data.native.GAME.blind_on_deck or ""
        end
        return metadata
    end

    function C.checkpoint_list(id)
        local keys, seen = {}, {}
        for _, slot in ipairs({ 1, 2, "shared" }) do
            local data = read_checkpoint(slot)
            if compatible_checkpoint(data) and data.player_id == id then
                local key = data.run_id .. ":" .. data.checkpoint
                if not seen[key] then keys[#keys + 1], seen[key] = key, true end
            end
        end
        return table.concat(keys, ",")
    end

    local function cloud_address(address)
        local host, port = C.runtime.parse_address(address or "")
        return host and (host .. ":" .. port)
    end

    function C.cloud_recovery_slot(address)
        local endpoint = cloud_address(address)
        if not endpoint then return end
        local best
        for _, slot in ipairs({ 1, 2, "shared" }) do
            local data = read_checkpoint(slot)
            if data and data.cloud_address == endpoint and (data.player_id == 1 or data.player_id == 2)
                and (not best or data.generation > best.generation)
            then
                best = data
            end
        end
        return best and best.player_id
    end

    function C.keep_cloud_checkpoint(run_id, checkpoint)
        local room = C.state.room
        local previous = read_checkpoint("shared")
        local saved = find_checkpoint(run_id, checkpoint, room.player_id)
        if not saved then return false end
        if not room.room_server and C.runtime then saved.cloud_address = cloud_address(room.lobby.ip) end
        if previous and previous.run_id == run_id and previous.checkpoint == checkpoint
            and previous.cloud_address == saved.cloud_address then return true end
        return write_table(checkpoint_path("shared"), saved)
    end

    function C.cloud_checkpoint_position()
        local room = C.state.room
        if not room.cloud_checkpoint or not room.lobby_launch then return end
        local saved = find_checkpoint(room.lobby_launch.run_id, room.cloud_checkpoint, room.player_id)
        if not saved then return end
        return saved.ante, saved.checkpoint_phase
    end

    function C.can_resume_room(p)
        local id = C.state.room.player_id
        if p[2] == "LEGACY" then
            local saved = legacy_save(id, p[3], tonumber(p[4]), p[id == 1 and 5 or 6])
            return saved and (not p[7] or saved.ante == tonumber(p[7])
                and saved.native.STATE == tonumber(p[8]) and (saved.native.GAME.blind_on_deck or "") == p[9])
        end
        if p[2] == "SOLO" then
            local data = C.state.room.solo_data
            return data and data.seed == p[3] and data.stake == tonumber(p[4]) and data.decks[id] == p[5]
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

    local function confirm_save(run_id, checkpoint)
        if not C.state.room.room_server then
            C.send_message("COOP_CHECKPOINT_SAVED|" .. run_id .. "|" .. checkpoint)
        end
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
                and G.STATE_COMPLETE and not game.pending_remote_run_setup
                and not game.pending_blind_focus
        if not stable and not data.native then return end

        local native = data.native or capture_native()
        local latest = find_checkpoint()
        data.native = native
        data.player_id = room.player_id
        data.protocol = C.PROTOCOL_VERSION
        data.mod_profile = C.mod_profile and C.mod_profile() or nil
        data.report_rounds = C.state.report_rounds
        data.ante = G.GAME.round_resets.ante
        data.saved_at = os.date("%Y-%m-%d %H:%M")
        if not room.room_server and C.runtime then data.cloud_address = cloud_address(room.lobby.ip) end
        data.generation = latest and latest.generation + 1 or 1
        local ok = native and write_table(checkpoint_path(1 + data.generation % 2), data)
        room.checkpoint_write_ok = ok == true
        room.last_checkpoint = ok and data.checkpoint or room.last_checkpoint
        if ok then
            room.pending_checkpoint = nil
            confirm_save(data.run_id, data.checkpoint)
        else
            data.write_failed = true
            C.log.info("Unable to write co-op checkpoint")
        end
    end

    function C.save_coop_session()
        C.update_coop_checkpoint(true)
        local room = C.state.room
        local key = room.checkpoint_write_ok and room.last_checkpoint
        if key and room.lobby_launch then confirm_save(room.lobby_launch.run_id, key) end
        room.lobby.status = C.tr(not key and "No recent shared checkpoint could be saved."
            or room.cloud_checkpoint == key and "Both players have saved this checkpoint and the private server has recorded it."
            or "Latest shared checkpoint is saved on this device.")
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
        local solo = force_load and room.restore_offer and room.restore_offer[2] == "SOLO"
            and room.solo_data and C.can_resume_room(room.restore_offer)
        if not in_run then
            if solo then
                saved = room.solo_data
            elseif force_load and data.checkpoint == "legacy" then
                if not room.restore_offer or C.can_resume_room(room.restore_offer) then
                    saved = legacy_save(id, data.seed, data.stake, data.decks[id])
                end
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
            if room.checkpoint_write_ok and room.last_checkpoint then
                confirm_save(data.run_id, room.last_checkpoint)
            end
            C.send_message("READY_SYNC")
        else
            game.committed_blind_context = nil
            game.committed_shop_round = nil
            game.shop_ready_round = nil
            game.blind_ready_context = nil
            game.last_host_focus_signature = nil
            C.state.report_rounds = saved.report_rounds or {}
            local native = saved.native
            native.GAME.balatro_coop_run = data.run_id
            if saved.legacy then native.GAME.seeded = nil end
            G.SAVED_GAME = native
            room.last_checkpoint = saved.checkpoint
            room.checkpoint_write_ok = not saved.legacy
            if solo then
                local latest = find_checkpoint()
                data.native, data.stats = native, C.state.stats
                data.player_id, data.protocol, data.ante = id, C.PROTOCOL_VERSION, native.GAME.round_resets.ante
                data.mod_profile = C.mod_profile and C.mod_profile() or nil
                data.saved_at = os.date("%Y-%m-%d %H:%M")
                if not room.room_server and C.runtime then data.cloud_address = cloud_address(room.lobby.ip) end
                data.generation = latest and latest.generation + 1 or 1
                room.checkpoint_write_ok = write_table(checkpoint_path(1 + data.generation % 2), data)
                room.last_checkpoint = room.checkpoint_write_ok and data.checkpoint or nil
                room.solo_data = nil
            end
            room.lobby_launch = {
                stake = data.stake, seed = data.seed, deck = data.decks[id], decks = data.decks,
                pending_start = true, resumed = true, run_id = data.run_id, player_id = id,
            }
            if room.checkpoint_write_ok and room.last_checkpoint then
                confirm_save(data.run_id, room.last_checkpoint)
            end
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
            report_rounds = C.state.report_rounds,
            details = C.report_player_snapshot and C.report_player_snapshot(),
            saved_at = os.date("%Y-%m-%d %H:%M"),
        })
        history.generation = history.generation + 1
        local path = profile_path("bcoop-results-" .. (1 + history.generation % 2) .. ".jkr")
        if not write_table(path, history) then C.log.info("Unable to save co-op result") end
    end

    function C.close_coop_checkpoint()
        C.state.room.pending_checkpoint = nil
        for _, slot in ipairs({ 1, 2, "shared" }) do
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
