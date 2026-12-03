return function(C)
    local function handle(message)
        message = message:gsub("\r$", "")
        local revision_round, revision = message:match("^SCORE_REVISION|(%d+)|(%d+)$")
        if revision_round then
            if tonumber(revision_round) == C.state.game.active_round_id then
                C.state.game.score_revision = tonumber(revision)
                C.state.game.animation_done_sent = false
                C.state.game.animation_idle_since = nil
                C.state.game.settlement_authorized = false
            end
            return
        end
        local settle_round, settle_revision = message:match("^ROUND_SETTLE|(%d+)|(%d+)$")
        if settle_round then
            if
                tonumber(settle_round) == C.state.game.active_round_id
                and tonumber(settle_revision) == C.state.game.score_revision
            then
                C.state.game.settlement_authorized = true
                if C.record_coop_round then C.record_coop_round(tonumber(settle_round)) end
            end
            return
        end
        local protocol = message:match("^COOP_PROTOCOL|(.+)$")
        if protocol then
            if protocol ~= C.PROTOCOL_VERSION then
                C.connection_error("PROTOCOL_MISMATCH")
                C.disconnect_transport()
                return
            end
            C.state.room.handshake_deadline = nil
            C.state.room.server_protocol = protocol
            C.log.debug("[BalatroCoop] Server protocol: " .. protocol)
            return
        end
        if message:match("^READY_STATE|") or message:match("^ACTION_COMMIT|") then
            if C.state.game.last_ready_received ~= message then
                C.state.game.last_ready_received = message
                C.log.debug("[BalatroCoop] Received: " .. message)
            end
        end
        local player_id, hand_type, hand_score, player_total, cards_string =
            message:match("^PLAYER_HAND|([^|]+)|([^|]+)|([^|]+)|([^|]+)|(.*)$")

        if player_id then
            local id = tonumber(player_id)

            C.state.game.players[id] = C.state.game.players[id] or {}

            C.state.game.players[id].last_hand = hand_type

            C.state.game.players[id].last_score = tonumber(hand_score)

            C.state.game.players[id].last_cards = {}

            for card_data in string.gmatch(cards_string or "", "([^,]+)") do
                local value, suit, scoring, debuffed, center_key =
                    card_data:match("^([^~]+)~([^~]+)~([^~]+)~([^~]+)~([^~]+)$")

                if value and suit then
                    table.insert(C.state.game.players[id].last_cards, {
                        value = value,
                        suit = suit,
                        scoring = scoring == "1",
                        debuffed = debuffed == "1",
                        center_key = center_key,
                    })
                end
            end

            C.state.game.players[id].remote_cards_dirty = true

            C.log.debug("[BalatroCoop] Cards received: " .. tostring(cards_string))

            C.state.game.players[id].hand_popup_until = love.timer.getTime() + 1.8

            C.log.debug(
                "[BalatroCoop] Player "
                    .. tostring(id)
                    .. " played "
                    .. tostring(hand_type)
                    .. " for "
                    .. tostring(hand_score)
                    .. " | total "
                    .. tostring(player_total)
            )

            return
        end

        -- PLAYER_SCORE goes here
        local score_player_id, total_score = message:match("^PLAYER_SCORE|([^|]+)|([^|]+)$")

        if score_player_id then
            local id = tonumber(score_player_id)
            local new_total = tonumber(total_score) or 0

            C.state.game.players[id] = C.state.game.players[id] or {}

            local old_total = C.state.game.players[id].total_score or 0

            local delta = new_total - old_total

            C.state.game.players[id].total_score = new_total

            if delta > 0 then
                C.state.game.players[id].score_delta = delta

                C.state.game.players[id].score_popup_until = love.timer.getTime() + 0.7
            end

            return
        end

        local shared_score, shared_target = message:match("^BLIND_SCORE|([^|]+)|([^|]+)$")

        if shared_score then
            local new_score = tonumber(shared_score) or 0

            local old_score = C.state.game.shared_blind_score or 0

            local delta = new_score - old_score

            C.state.game.shared_blind_score = new_score
            if delta > 0 then
                C.state.game.shared_score_delta = delta

                C.state.game.shared_score_popup_until = love.timer.getTime() + 0.7
            end
            C.state.game.shared_blind_target = tonumber(shared_target)
            if
                C.state.game.active_round_id
                and C.state.game.shared_blind_target
                and C.state.game.shared_blind_target > 0
                and new_score >= C.state.game.shared_blind_target
            then
                C.state.game.pending_shared_win = true
            end

            C.log.debug(
                "[BalatroCoop] Shared Blind: "
                    .. tostring(C.state.game.shared_blind_score)
                    .. " / "
                    .. tostring(C.state.game.shared_blind_target)
            )

            return
        end

        local result_player, result_score, result_target, result_round, attempt =
            message:match("^HAND_RESULT|([^|]+)|([^|]+)|([^|]+)|([^|]+)|(%d+)$")
        if result_player then
            if tonumber(result_round) == C.state.game.active_round_id then
                C.state.game.shared_blind_score = tonumber(result_score) or 0
                C.state.game.shared_blind_target = tonumber(result_target) or 0
                if
                    C.state.game.shared_blind_target > 0
                    and C.state.game.shared_blind_score >= C.state.game.shared_blind_target
                then
                    C.state.game.pending_shared_win = true
                end
                local pending = C.state.game.pending_hand
                if tonumber(result_player) == C.state.room.player_id and pending and pending.sequence == tonumber(attempt) then
                    C.state.game.pending_hand = nil
                    C.state.game.waiting_for_hand = false
                end
            end
            return
        end

        local won_score, won_target, won_round = message:match("^BLIND_WON|([^|]+)|([^|]+)|([^|]+)$")
        if won_score then
            if tonumber(won_round) == C.state.game.active_round_id then
                C.state.game.shared_blind_score = tonumber(won_score) or 0
                C.state.game.shared_blind_target = tonumber(won_target) or 0
                C.state.game.pending_shared_win = true
                -- An in-flight local hand still needs its own HAND_RESULT ack.
                C.log.debug("[BalatroCoop] Shared blind won")
            end
            return
        end

        local lost_score, lost_target, lost_round = message:match("^BLIND_LOST|([^|]+)|([^|]+)|([^|]+)$")
        if lost_score then
            if tonumber(lost_round) == C.state.game.active_round_id then
                C.state.game.shared_blind_score = tonumber(lost_score) or 0
                C.state.game.shared_blind_target = tonumber(lost_target) or 0
                C.state.game.pending_shared_loss = true
                C.state.game.waiting_for_hand = false
                C.log.debug("[BalatroCoop] Both players ran out of hands")
            end
            return
        end

        local reroll_ante, reroll_boss, reroll_sender =
            message:match("^BOSS_REROLL|([^|]+)|([^|]+)|([^|]+)$")
        if reroll_ante then
            local sender_id = tonumber(reroll_sender)
            if C.state.room.player_id == 1 and sender_id ~= 1 then
                C.state.game.pending_remote_boss_reroll = {
                    ante = tonumber(reroll_ante),
                    boss = reroll_boss,
                }
            end
            return
        end

        local focus_ante, focus_type, focus_key = message:match("^BLIND_FOCUS|([^|]+)|([^|]+)|([^|]+)$")
        if focus_ante then
            if C.state.room.player_id ~= 1 then
                C.state.game.pending_blind_focus = {
                    ante = focus_ante,
                    kind = focus_type,
                    key = focus_key,
                }
            end
            return
        end

        local ready_ante, ready_type, ready_key, ready_p1, ready_p2 =
            message:match("^READY_STATE|BLIND|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)$")
        if ready_ante then
            if C.state.game.committed_blind_context == ready_ante .. "|" .. ready_type then
                return
            end
            local state = {
                context = ready_ante .. "|" .. ready_type .. "|" .. ready_key,
                choices = { [1] = ready_p1, [2] = ready_p2 },
            }
            local ante, kind, key = C.get_blind_context()
            if ante == ready_ante and kind == ready_type and key == ready_key then
                C.state.game.blind_ready_context = state.context
                C.state.game.blind_ready = state.choices
                C.state.game.pending_blind_ready_state = nil
            else
                C.state.game.pending_blind_ready_state = state
            end
            return
        end

        local shop_round_state, shop_p1, shop_p2 = message:match("^READY_STATE|SHOP|([^|]+)|([^|]+)|([^|]+)$")
        if shop_round_state then
            if C.state.game.committed_shop_round == tonumber(shop_round_state) then
                return
            end
            local state = {
                round = tonumber(shop_round_state),
                choices = { [1] = shop_p1, [2] = shop_p2 },
            }
            if G and G.STATES and G.STATE == G.STATES.SHOP then
                C.state.game.shop_ready_round = state.round
                C.state.game.shop_ready = state.choices
                C.state.game.pending_shop_ready_state = nil
            else
                C.state.game.pending_shop_ready_state = state
            end
            return
        end

        local commit_ante, commit_type, commit_key, commit_choice =
            message:match("^ACTION_COMMIT|BLIND|([^|]+)|([^|]+)|([^|]+)|([^|]+)$")
        if commit_ante then
            local pending = C.state.game.pending_action
            if C.state.game.committed_blind_context == commit_ante .. "|" .. commit_type
                or (pending and pending.phase == "BLIND" and pending.ante == commit_ante and pending.kind == commit_type)
            then
                return
            end
            C.state.game.pending_action = {
                phase = "BLIND",
                ante = commit_ante,
                kind = commit_type,
                key = commit_key,
                choice = commit_choice,
            }
            C.state.game.blind_ready = { [1] = commit_choice, [2] = commit_choice }
            C.log.debug("[BalatroCoop] Both confirmed " .. commit_choice .. " " .. commit_type)
            return
        end

        local commit_round = message:match("^ACTION_COMMIT|SHOP|(%d+)|NEXT$")
        if commit_round then
            if C.state.game.committed_shop_round == tonumber(commit_round) then
                return
            end
            C.state.game.pending_action = {
                phase = "SHOP",
                round = tonumber(commit_round),
                choice = "NEXT",
            }
            C.state.game.shop_ready = { [1] = "NEXT", [2] = "NEXT" }
            C.log.debug("[BalatroCoop] Both confirmed NEXT")
            return
        end

        local small, big, boss, small_tag, big_tag =
            message:match("^RUN_START|" .. "([^|]+)|" .. "([^|]+)|" .. "([^|]+)|" .. "([^|]+)|" .. "([^|]+)$")

        if small then
            for id, data in pairs(C.state.game.players) do
                C.clear_remote_card_sprites(id)
                data.last_cards = nil
                data.remote_cards_dirty = false
                data.remote_result_start = nil
                data.remote_result_end = nil
            end
            C.state.ui.last_ui_state = nil
            C.state.game.active_round_id = nil
            C.state.game.shared_blind_score = 0
            C.state.game.shared_blind_target = 0
            C.state.game.waiting_for_hand = false
            C.state.game.pending_shared_win = false
            C.state.game.settlement_authorized = false
            C.state.game.animation_done_sent = false
            C.state.game.score_revision = 0
            C.state.game.local_animation_busy = false
            C.state.game.local_scoring_finished = false
            C.state.game.animation_idle_since = nil
            C.state.ui.local_play_visuals = nil
            C.state.game.pending_shared_loss = false
            C.state.game.blind_ready = { [1] = "NONE", [2] = "NONE" }
            C.state.game.shop_ready = { [1] = "NONE", [2] = "NONE" }
            C.state.game.blind_ready_context = nil
            C.state.game.shop_ready_round = nil
            C.state.game.pending_blind_ready_state = nil
            C.state.game.pending_shop_ready_state = nil
            C.state.game.pending_blind_focus = nil
            C.state.game.pending_remote_boss_reroll = nil
            C.state.game.pending_local_boss_reroll = nil
            C.state.game.shared_achievements_sent = {}
            C.state.game.applying_remote_achievement = false
            C.state.game.last_host_focus_signature = nil
            C.state.game.pending_action = nil
            C.state.game.committed_blind_context = nil
            C.state.game.committed_shop_round = nil
            C.state.game.last_host_blind_signature = nil

            C.log.debug("[BalatroCoop] Received RUN_START")

            C.log.debug("[BalatroCoop] Small = " .. tostring(small))

            C.log.debug("[BalatroCoop] Big = " .. tostring(big))

            C.log.debug("[BalatroCoop] Boss = " .. tostring(boss))

            C.log.debug("[BalatroCoop] Small tag = " .. tostring(small_tag))

            C.log.debug("[BalatroCoop] Big tag = " .. tostring(big_tag))

            if C.state.room.player_id ~= 1 then
                C.state.game.pending_remote_run_setup = {
                    small = small,
                    big = big,
                    boss = boss,
                    small_tag = small_tag,
                    big_tag = big_tag,
                }

                if G.OVERLAY_MENU then
                    G.FUNCS.exit_overlay_menu()
                end

                C.log.debug("[BalatroCoop] Client starting run...")

                if not C.state.room.lobby_launched then
                    G.FUNCS.start_run(nil, { stake = 1 })
                end
            end

            return
        end

        local setup_ante, setup_small, setup_big, setup_boss, setup_small_tag, setup_big_tag =
            message:match("^BLIND_SETUP|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)$")
        if setup_ante then
            if C.state.room.player_id ~= 1 then
                C.state.game.pending_remote_run_setup = {
                    ante = tonumber(setup_ante),
                    small = setup_small,
                    big = setup_big,
                    boss = setup_boss,
                    small_tag = setup_small_tag,
                    big_tag = setup_big_tag,
                }
            end
            return
        end

        local blind_key, target, round_id = message:match("^START_BLIND|([^|]+)|([^|]+)|([^|]+)$")
        if blind_key then
            C.state.game.active_round_id = tonumber(round_id)
            C.state.game.hand_sequence = 0
            C.state.game.pending_hand = nil
            C.state.game.shared_blind = blind_key
            C.state.game.shared_blind_score = 0
            C.state.game.shared_blind_target = tonumber(target) or 0
            C.state.game.waiting_for_hand = false
            C.state.game.pending_shared_win = false
            C.state.game.settlement_authorized = false
            C.state.game.animation_done_sent = false
            C.state.game.score_revision = 0
            C.state.game.local_animation_busy = false
            C.state.game.local_scoring_finished = false
            C.state.game.animation_idle_since = nil
            C.state.ui.local_play_visuals = nil
            C.state.game.pending_shared_loss = false
            C.state.game.blind_ready = { [1] = "NONE", [2] = "NONE" }
            C.state.game.blind_ready_context = nil
            C.state.game.pending_blind_ready_state = nil
            C.state.game.pending_blind_focus = nil
            C.state.game.pending_remote_boss_reroll = nil
            C.state.game.pending_local_boss_reroll = nil
            C.state.game.shop_ready = { [1] = "NONE", [2] = "NONE" }
            C.state.game.shop_ready_round = nil
            C.state.game.pending_shop_ready_state = nil
            C.state.game.committed_shop_round = nil
            C.log.debug("[BalatroCoop] Starting shared blind " .. blind_key .. " (round " .. round_id .. ")")
            return
        end

        local message_type, value = message:match("^([^|]+)|(.+)$")

        if not message_type then
            return
        end

        if message_type == "WELCOME" then
            C.state.room.player_id = tonumber(value)
            local room = C.state.room
            local launch = room.lobby_launch
            local slot = launch and launch.player_id or room.recovery_slot or room.player_id
            C.send_message(table.concat({
                "COOP_HELLO", C.PROTOCOL_VERSION, C.WIRE_VERSION or C.MOD_VERSION,
                C.checkpoint_list(slot),
                launch and launch.run_id or "", launch and launch.player_id or "", room.reconnect_key or "",
                room.recovery_slot and ("RECOVER:" .. room.recovery_slot) or "",
                C.mod_profile and C.mod_profile() or "-",
            }, "|"))
            C.state.ui.refresh_lobby = true

            C.log.debug("[BalatroCoop] I am Player " .. tostring(C.state.room.player_id))
        end
    end

    C.protocol.register("client", {
        "WELCOME",
        "ACTION_COMMIT",
        "BLIND_FOCUS",
        "BLIND_LOST",
        "BLIND_SCORE",
        "BLIND_SETUP",
        "BLIND_WON",
        "BOSS_REROLL",
        "COOP_PROTOCOL",
        "HAND_RESULT",
        "PLAYER_HAND",
        "PLAYER_SCORE",
        "READY_STATE",
        "ROUND_SETTLE",
        "RUN_START",
        "SCORE_REVISION",
        "START_BLIND",
    }, handle)
end
