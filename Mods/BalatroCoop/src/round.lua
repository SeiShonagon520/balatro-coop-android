return function(C)
    local function now()
        return love.timer.getTime()
    end

    function C.coop_blind_multiplier(decks)
        local multiplier = 2
        for _, key in ipairs(decks) do
            if key == "b_plasma" then
                multiplier = multiplier + 1
            end
        end
        return multiplier
    end

    function C.update_host_blind_sync()
        if
            C.state.room.player_id ~= 1
            or not G
            or not G.STATES
            or not G.GAME
            or not G.GAME.blind
            or not G.GAME.round_resets
            or C.state.game.pending_host_run_sync
        then
            return
        end

        local state = G.STATE
        if
            state ~= G.STATES.DRAW_TO_HAND
            and state ~= G.STATES.SELECTING_HAND
            and state ~= G.STATES.HAND_PLAYED
        then
            return
        end

        local blind = G.GAME.blind
        local resets = G.GAME.round_resets
        local blind_key = blind.config and blind.config.blind and blind.config.blind.key
            or (resets.blind_choices and resets.blind_choices[G.GAME.blind_on_deck])
        local target = tonumber(blind.chips)
        if not blind_key or not target or target <= 0 then
            return
        end

        local signature = tostring(resets.ante) .. "|" .. tostring(blind_key)
        if C.state.game.last_host_blind_signature ~= signature then
            C.state.game.last_host_blind_signature = signature
            C.send_message("START_BLIND|" .. tostring(blind_key) .. "|" .. tostring(target))
            C.log.debug("[BalatroCoop] Host blind started: " .. signature)
        end
    end

    function C.update_host_phase_sync()
        if
            C.state.room.player_id ~= 1
            or not C.state.game.active_round_id
            or not G
            or not G.STATES
            or not G.GAME
        then
            return
        end
        if
            G.STATE == G.STATES.ROUND_EVAL
            and C.state.game.reported_host_win_round ~= C.state.game.active_round_id
        then
            C.state.game.reported_host_win_round = C.state.game.active_round_id
            C.send_message(
                "HOST_BLIND_WON|" .. C.state.game.active_round_id .. "|" .. tostring(G.GAME.chips or 0)
            )
        end
    end

    function C.update_run_sync()
        if
            not G
            or not G.GAME
            or not G.GAME.round_resets
            or not G.STATES
            or G.STATE ~= G.STATES.BLIND_SELECT
            or not G.blind_select
        then
            return
        end

        local resets = G.GAME.round_resets
        if not resets.blind_choices or not resets.blind_tags then
            return
        end

        if C.state.room.player_id == 1 then
            local choices, tags = resets.blind_choices, resets.blind_tags
            local small, big, boss = choices.Small, choices.Big, choices.Boss
            local small_tag, big_tag = tags.Small, tags.Big
            if small and big and boss and small_tag and big_tag then
                local setup_fields = tostring(small)
                    .. "|"
                    .. tostring(big)
                    .. "|"
                    .. tostring(boss)
                    .. "|"
                    .. tostring(small_tag)
                    .. "|"
                    .. tostring(big_tag)
                local signature = tostring(resets.ante) .. "|" .. setup_fields
                if C.state.game.pending_host_run_sync then
                    C.state.game.pending_host_run_sync = false
                    C.state.game.last_host_setup_signature = signature
                    C.send_message("RUN_START|" .. setup_fields)
                elseif C.state.game.last_host_setup_signature ~= signature then
                    C.state.game.last_host_setup_signature = signature
                    C.send_message("BLIND_SETUP|" .. signature)
                end
                local kind = G.GAME.blind_on_deck
                local key = kind and choices[kind]
                if key then
                    local focus = tostring(resets.ante) .. "|" .. tostring(kind)
                    if C.state.game.last_host_focus_signature ~= focus then
                        C.state.game.last_host_focus_signature = focus
                        C.send_message("BLIND_FOCUS|" .. focus .. "|" .. tostring(key))
                    end
                end
            end
        end

        local setup = C.state.game.pending_remote_run_setup
        if setup and (not setup.ante or setup.ante == resets.ante) then
            resets.blind_choices.Small = setup.small
            resets.blind_choices.Big = setup.big
            resets.blind_choices.Boss = setup.boss
            resets.blind_tags.Small = setup.small_tag
            resets.blind_tags.Big = setup.big_tag

            if C.refresh_blind_select_ui() then
                C.state.game.pending_remote_run_setup = nil
                C.log.debug("[BalatroCoop] Host blind and tag setup applied")
            end
        end
    end

    function C.get_blind_context()
        if not G or not G.GAME or not G.GAME.round_resets then
            return
        end
        local resets = G.GAME.round_resets
        local kind = G.GAME.blind_on_deck
        local key = resets.blind_choices and resets.blind_choices[kind]
        if not resets.ante or not kind or not key then
            return
        end
        return tostring(resets.ante), tostring(kind), tostring(key)
    end

    function C.toggle_blind_ready(choice, button)
        if not C.state.room.player_id or not C.state.room.tcp then
            return
        end
        local ante, kind, key = C.get_blind_context()
        if not ante or (choice == "SKIP" and kind == "Boss") then
            return
        end
        local context = ante .. "|" .. kind
        if C.state.game.blind_ready_context ~= context then
            C.state.game.blind_ready_context = context
            C.state.game.blind_ready = { [1] = "NONE", [2] = "NONE" }
        end
        local current = C.state.game.blind_ready[C.state.room.player_id]
        local next_choice = current == choice and "NONE" or choice
        if not C.send_message("READY|BLIND|" .. context .. "|" .. key .. "|" .. next_choice) then
            return
        end
        C.state.game.blind_ready[C.state.room.player_id] = next_choice
        C.state.ui.ready_blind_button = button
        C.log.debug("[BalatroCoop] Blind ready: " .. next_choice .. " " .. context)
    end

    function C.toggle_shop_ready(button)
        local market = C.state.market
        if
            market
            and market.active()
            and (market.tx or market.request_pending or not market.epoch or not market.idle())
        then
            return
        end
        if
            not C.state.room.player_id
            or not C.state.room.tcp
            or not (C.state.game.shop_ready_round or C.state.game.active_round_id)
        then
            C.log.debug("[BalatroCoop] Waiting for shared round before NEXT")
            return
        end
        local round_id = C.state.game.shop_ready_round or C.state.game.active_round_id
        if C.state.game.shop_ready_round ~= round_id then
            C.state.game.shop_ready_round = round_id
            C.state.game.shop_ready = { [1] = "NONE", [2] = "NONE" }
        end
        local current = C.state.game.shop_ready[C.state.room.player_id]
        local next_choice = current == "NEXT" and "NONE" or "NEXT"
        if not C.send_message("READY|SHOP|" .. round_id .. "|" .. next_choice) then
            return
        end
        C.state.game.shop_ready[C.state.room.player_id] = next_choice
        C.state.ui.ready_shop_button = button
        C.log.debug("[BalatroCoop] Shop ready: " .. next_choice .. " " .. round_id)
    end

    function C.install_action_hooks()
        if not G or not G.FUNCS then
            return
        end
        local funcs = G.FUNCS
        if
            funcs.draw_from_play_to_discard
            and funcs.draw_from_play_to_discard ~= C.hooks.finish_play_wrapper
        then
            local original = funcs.draw_from_play_to_discard
            C.hooks.finish_play_wrapper = function(...)
                local result = original(...)
                if not C.state.room.lobby_launched or not C.state.room.tcp then
                    return result
                end
                C.state.game.local_scoring_finished = true
                return result
            end
            funcs.draw_from_play_to_discard = C.hooks.finish_play_wrapper
        end
        if funcs.chip_UI_set and funcs.chip_UI_set ~= C.hooks.chip_ui_wrapper then
            local original = funcs.chip_UI_set
            C.hooks.chip_ui_wrapper = function(e)
                if
                    not C.state.room.lobby_launched
                    or not C.state.room.tcp
                    or not C.state.game.active_round_id
                then
                    return original(e)
                end
                local popup = love.timer.getTime() < (C.state.game.shared_score_popup_until or 0)
                local value = popup and C.state.game.shared_score_delta or C.state.game.shared_blind_score
                local text = (popup and "+" or "") .. number_format(value or 0)
                if G.GAME.chips_text ~= text then
                    G.GAME.chips_text = text
                    e.config.scale = math.min(0.8, scale_number(value or 0, popup and 0.95 or 1.1))
                    -- UIBox calls this while laying out a freshly loaded HUD.
                    if e.VT and e.juice_up then
                        e:juice_up(0.15, 0.1)
                    end
                end
            end
            funcs.chip_UI_set = C.hooks.chip_ui_wrapper
        end
        -- Do not begin another hand/discard after the shared blind has been won.
        for _, name in ipairs({ "play_cards_from_highlighted", "discard_cards_from_highlighted" }) do
            C.hooks.round_input_wrappers = C.hooks.round_input_wrappers or {}
            if funcs[name] and funcs[name] ~= C.hooks.round_input_wrappers[name] then
                local original = funcs[name]
                local wrapper = function(...)
                    if not C.state.room.lobby_launched then
                        return original(...)
                    end
                    if
                        not C.state.room.tcp or C.state.room.session_ended or C.state.room.peer_disconnected
                        or (C.state.game.active_round_id and C.state.game.pending_shared_win)
                    then
                        return
                    end
                    local tracked = C.state.game.active_round_id and name == "play_cards_from_highlighted"
                    if tracked then
                        C.state.game.local_animation_busy = true
                        C.state.game.local_scoring_finished = false
                        C.state.game.local_native_finished = false
                        C.state.game.waiting_for_hand = true
                        C.state.game.animation_done_sent = false
                        C.state.game.animation_idle_since = nil
                    end
                    if name == "play_cards_from_highlighted" then
                        C.state.ui.local_play_visuals = {}
                        for _, card in ipairs(G.hand and G.hand.highlighted or {}) do
                            table.insert(C.state.ui.local_play_visuals, card)
                        end
                    end
                    local result = original(...)
                    return result
                end
                C.hooks.round_input_wrappers[name] = wrapper
                funcs[name] = wrapper
            end
        end
        if funcs.select_blind and funcs.select_blind ~= C.hooks.select_wrapper then
            C.hooks.original_select_blind = funcs.select_blind
            C.hooks.select_wrapper = function(e)
                if C.state.room.lobby_launched and C.state.room.tcp and G.STATE == G.STATES.BLIND_SELECT then
                    C.rearm_button(e, "select_blind")
                    C.toggle_blind_ready("SELECT", e)
                    return
                end
                return C.hooks.original_select_blind(e)
            end
            funcs.select_blind = C.hooks.select_wrapper
        end
        if funcs.skip_blind and funcs.skip_blind ~= C.hooks.skip_wrapper then
            C.hooks.original_skip_blind = funcs.skip_blind
            C.hooks.skip_wrapper = function(e)
                if C.state.room.lobby_launched and C.state.room.tcp and G.STATE == G.STATES.BLIND_SELECT then
                    C.rearm_button(e, "skip_blind")
                    C.toggle_blind_ready("SKIP", e)
                    return
                end
                return C.hooks.original_skip_blind(e)
            end
            funcs.skip_blind = C.hooks.skip_wrapper
        end
        if funcs.toggle_shop and funcs.toggle_shop ~= C.hooks.shop_wrapper then
            C.hooks.original_toggle_shop = funcs.toggle_shop
            C.hooks.shop_wrapper = function(e)
                if C.state.room.lobby_launched and C.state.room.tcp and G.STATE == G.STATES.SHOP then
                    C.rearm_button(e, "toggle_shop")
                    C.toggle_shop_ready(e)
                    return
                end
                return C.hooks.original_toggle_shop(e)
            end
            funcs.toggle_shop = C.hooks.shop_wrapper
        end
    end

    function C.rearm_button(element, callback)
        if element and element.config then
            element.disable_button = false
            element.config.one_press = false
            element.config.button = callback
        end
    end

    function C.keep_ready_buttons_clickable()
        if not C.state.room.lobby_launched or not C.state.room.tcp then
            return
        end
        if not G or not G.STATES then
            return
        end
        if G.STATE == G.STATES.BLIND_SELECT then
            local ante, kind = C.get_blind_context()
            if not ante or C.state.game.committed_blind_context == ante .. "|" .. kind then
                return
            end
            local opts = G.blind_select_opts and G.blind_select_opts[string.lower(kind)]
            local select_button = opts and opts:get_UIE_by_ID("select_blind_button")
            C.rearm_button(select_button, "select_blind")
            if kind ~= "Boss" then
                local tag = opts and opts:get_UIE_by_ID("tag_" .. kind)
                C.rearm_button(tag and tag.children and tag.children[2], "skip_blind")
            end
        elseif
            G.STATE == G.STATES.SHOP
            and C.state.game.committed_shop_round ~= C.state.game.shop_ready_round
        then
            local button = G.shop and G.shop:get_UIE_by_ID("next_round_button")
            C.rearm_button(button, "toggle_shop")
        end
    end

    function C.refresh_ready_context()
        if not G or not G.STATES then
            return
        end
        if G.STATE == G.STATES.BLIND_SELECT then
            local focus = C.state.game.pending_blind_focus
            if
                focus
                and C.state.room.player_id == 2
                and G.GAME
                and G.GAME.round_resets
                and tostring(G.GAME.round_resets.ante) == focus.ante
            then
                local resets = G.GAME.round_resets
                local changed = G.GAME.blind_on_deck ~= focus.kind
                    or resets.blind_choices[focus.kind] ~= focus.key
                G.GAME.blind_on_deck = focus.kind
                resets.blind_choices[focus.kind] = focus.key
                if changed and not C.refresh_blind_select_ui() then
                    return
                end
                C.state.game.pending_blind_focus = nil
            end
            local ante, kind, key = C.get_blind_context()
            if ante then
                local context = ante .. "|" .. kind
                if context ~= C.state.game.blind_ready_context then
                    C.state.game.blind_ready_context = context
                    C.state.game.blind_ready = { [1] = "NONE", [2] = "NONE" }
                end
                local pending = C.state.game.pending_blind_ready_state
                if pending and pending.context == context then
                    C.state.game.blind_ready = pending.choices
                    C.state.game.pending_blind_ready_state = nil
                end
            end
        elseif G.STATE == G.STATES.SHOP then
            local pending = C.state.game.pending_shop_ready_state
            if pending then
                C.state.game.shop_ready_round = pending.round
                C.state.game.shop_ready = pending.choices
                C.state.game.pending_shop_ready_state = nil
            elseif C.state.game.active_round_id and not C.state.game.shop_ready_round then
                C.state.game.shop_ready_round = C.state.game.active_round_id
                C.state.game.shop_ready = { [1] = "NONE", [2] = "NONE" }
            end
        end
    end

    function C.update_ready_commit()
        if not G or not G.STATES then
            return
        end
        local action = C.state.game.pending_action
        if not action then
            return
        end

        if action.phase == "BLIND" then
            if G.STATE ~= G.STATES.BLIND_SELECT or C.state.game.pending_remote_run_setup then
                return
            end
            if action.choice == "SELECT" and not G.blind_select then
                return
            end
            local ante, kind, key = C.get_blind_context()
            if ante ~= action.ante or kind ~= action.kind then
                return
            end
            if key ~= action.key and C.state.room.player_id ~= 1 then
                G.GAME.round_resets.blind_choices[kind] = action.key
                if not C.refresh_blind_select_ui() then
                    return
                end
            elseif key ~= action.key then
                return
            end
            local opts = G.blind_select_opts and G.blind_select_opts[string.lower(kind)]
            local button
            if action.choice == "SELECT" then
                button = opts and opts:get_UIE_by_ID("select_blind_button")
            elseif action.choice == "SKIP" then
                local tag = opts and opts:get_UIE_by_ID("tag_" .. kind)
                button = tag and tag.children and tag.children[2]
            end
            if not button then
                return
            end
            C.state.game.pending_action = nil
            C.state.game.committed_blind_context = ante .. "|" .. kind
            C.state.game.blind_ready = { [1] = "NONE", [2] = "NONE" }
            if button.config then
                button.config.one_press = true
            end
            if action.choice == "SELECT" then
                C.hooks.original_select_blind(button)
            else
                C.hooks.original_skip_blind(button)
            end
            C.log.debug("[BalatroCoop] Executed shared " .. action.choice)
            C.send_message("ACTION_DONE|BLIND|" .. ante .. "|" .. kind .. "|" .. action.choice)
        elseif action.phase == "SHOP" then
            if G.STATE ~= G.STATES.SHOP or not G.shop or not C.hooks.original_toggle_shop then
                return
            end
            local locks = G.CONTROLLER and G.CONTROLLER.locks
            if locks and locks.toggle_shop then
                return
            end
            C.state.game.pending_action = nil
            C.state.game.committed_shop_round = action.round
            C.state.game.shop_ready = { [1] = "NONE", [2] = "NONE" }
            if C.hooks.original_toggle_shop then
                local button = G.shop:get_UIE_by_ID("next_round_button")
                if button and button.config then
                    button.config.one_press = true
                end
                C.hooks.original_toggle_shop(button)
                C.log.debug("[BalatroCoop] Executed shared NEXT")
                C.send_message("ACTION_DONE|SHOP|" .. tostring(action.round) .. "|NEXT")
            end
        end
    end
    function C.update_shared_progress()
        if
            not C.state.game.active_round_id
            or C.state.game.shared_blind_target <= 0
            or not G
            or not G.GAME
            or not G.GAME.blind
            or not G.STATES
        then
            return
        end

        local state = G.STATE
        local playing = state == G.STATES.NEW_ROUND
            or state == G.STATES.SELECTING_HAND
            or state == G.STATES.DRAW_TO_HAND
            or state == G.STATES.HAND_PLAYED
        if not playing then
            return
        end

        G.GAME.blind.chips = C.state.game.shared_blind_target
        if number_format then
            G.GAME.blind.chip_text = number_format(C.state.game.shared_blind_target)
        end

        if not C.state.game.waiting_for_hand then
            G.GAME.chips = C.state.game.shared_blind_score
        end

        if C.state.game.pending_shared_win then
            if C.round_animations_finished() then
                C.state.game.animation_idle_since = C.state.game.animation_idle_since or love.timer.getTime()
                if
                    love.timer.getTime() - C.state.game.animation_idle_since >= 0.35
                    and not C.state.game.animation_done_sent
                then
                    C.state.game.animation_done_sent = C.send_message(
                        "ROUND_ANIM_DONE|"
                            .. C.state.game.active_round_id
                            .. "|"
                            .. C.state.game.score_revision
                    )
                end
            else
                C.state.game.animation_idle_since = nil
            end
            if not C.state.game.settlement_authorized or not C.round_animations_finished() then
                return
            end
        end

        if
            (state == G.STATES.SELECTING_HAND or state == G.STATES.HAND_PLAYED)
            and not C.state.game.waiting_for_hand
            and C.round_animations_finished()
            and (C.state.game.pending_shared_win or C.state.game.pending_shared_loss)
        then
            G.GAME.chips = C.state.game.shared_blind_score
            C.state.game.settlement_authorized = true
            G.STATE = G.STATES.NEW_ROUND
            G.STATE_COMPLETE = false
            C.state.game.pending_shared_win = false
            C.state.game.pending_shared_loss = false
            C.log.debug("[BalatroCoop] Entering shared round settlement")
        end
    end
    function C.update_player_metadata()
        if
            not C.state.room.tcp
            or not C.state.room.lobby_launched
            or G.STAGE ~= G.STAGES.RUN
            or not G.jokers
        then
            return
        end
        local now = love.timer.getTime()
        if now < (C.state.game.next_meta_time or 0) then
            return
        end
        C.state.game.next_meta_time = now + 0.35
        local items = {}
        for _, card in ipairs(G.jokers.cards) do
            local key = card.config and card.config.center and card.config.center.key
            if key then
                local ed = card.edition or {}
                local edition = ed.negative and "negative"
                    or ed.polychrome and "polychrome"
                    or ed.holo and "holo"
                    or ed.foil and "foil"
                    or "base"
                items[#items + 1] = key .. "~" .. edition
            end
        end
        local consumables = {}
        for _, card in ipairs(G.consumeables and G.consumeables.cards or {}) do
            local center = card.config and card.config.center
            if center then
                local ed = card.edition or {}
                local edition = ed.negative and "negative"
                    or ed.polychrome and "polychrome"
                    or ed.holo and "holo"
                    or ed.foil and "foil"
                    or "base"
                consumables[#consumables + 1] = center.key .. "~" .. edition
            end
        end
        local message = "PLAYER_META|"
            .. tostring(G.GAME.dollars or 0)
            .. "|"
            .. table.concat(items, ",")
            .. "|"
            .. table.concat(consumables, ",")
        if message ~= C.state.game.last_meta then
            C.send_message(message)
            C.state.game.last_meta = message
        end
    end
end
