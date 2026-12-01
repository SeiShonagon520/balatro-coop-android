return function(C)
    local S = C.state.market
    local function now()
        return love.timer.getTime()
    end

    local function row_text(text, scale)
        return {
            n = G.UIT.R,
            config = { align = "cm", padding = 0.04 },
            nodes = {
                { n = G.UIT.T, config = { text = text, scale = scale or 0.32, colour = G.C.UI.TEXT_LIGHT } },
            },
        }
    end

    -- Remove only blind-selection UI, including detached option boxes left by
    -- a rebuild during the native asynchronous transition.
    function C.clear_blind_selection_ui()
        if not G then
            return
        end
        local registry = G.I and G.I.UIBOX
        local candidates = {}
        -- Parents first: removing a UIBox also removes nested UIBox objects.
        if G.blind_select then
            candidates[#candidates + 1] = G.blind_select
        end
        if G.blind_prompt_box then
            candidates[#candidates + 1] = G.blind_prompt_box
        end
        for _, box in pairs(registry or {}) do
            if
                box ~= G.blind_select
                and box ~= G.blind_prompt_box
                and (
                    box.get_UIE_by_ID
                    and (box:get_UIE_by_ID("select_blind_button") or box:get_UIE_by_ID("prompt_dynatext1"))
                )
            then
                candidates[#candidates + 1] = box
            end
        end
        for _, box in ipairs(candidates) do
            -- A parent removal can already have removed a child from the registry.
            local alive = false
            for _, registered in pairs(registry or {}) do
                if registered == box then
                    alive = true
                    break
                end
            end
            if alive then
                box:remove()
            end
        end
        if not registry then
            if G.blind_select then
                G.blind_select:remove()
            end
            if G.blind_prompt_box then
                G.blind_prompt_box:remove()
            end
        end
        G.blind_select = nil
        G.blind_prompt_box = nil
        G.blind_select_opts = nil
        C.state.ui.ready_blind_button = nil
    end

    function C.cleanup_playing_ui()
        if not G or not G.STATES or not G.STAGES or G.STAGE ~= G.STAGES.RUN then
            return
        end
        local playing = G.STATE == G.STATES.DRAW_TO_HAND
            or G.STATE == G.STATES.SELECTING_HAND
            or G.STATE == G.STATES.HAND_PLAYED
        if
            playing
            and (
                C.state.ui.last_ui_state ~= G.STATE
                or G.blind_select
                or G.blind_prompt_box
                or G.blind_select_opts
            )
        then
            C.clear_blind_selection_ui()
        end
        C.state.ui.last_ui_state = G.STATE
    end

    function C.remote_card_layout(count)
        local room = G.ROOM and G.ROOM.T
        if not room then
            return
        end
        local width = math.min(5.0, room.w * 0.26)
        local scale = math.min(0.56, width / (G.CARD_W + math.max(0, count - 1) * 1.02))
        local card_w, card_h = G.CARD_W * scale, G.CARD_H * scale
        local gap = count > 1 and math.min(card_w * 0.82, (width - card_w) / (count - 1)) or 0
        local total = card_w + math.max(0, count - 1) * gap
        return {
            x = room.w - 0.30 - total,
            y = room.h * 0.32,
            w = card_w,
            h = card_h,
            gap = gap,
            width = total,
        }
    end

    function C.refresh_blind_select_ui()
        if not G or not G.GAME or not G.hand or not G.jokers or not G.ROOM then
            return false
        end

        if G.STATE ~= G.STATES.BLIND_SELECT then
            return false
        end

        C.clear_blind_selection_ui()

        G.blind_select_opts = {}

        G.blind_select = UIBox({
            definition = create_UIBox_blind_select(),

            config = {
                align = "bmi",

                offset = {
                    x = 0,
                    y = G.ROOM.T.y + 29,
                },

                major = G.hand,
                bond = "Weak",
            },
        })

        G.blind_select.alignment.offset.y = 0.8 - (G.hand.T.y - G.jokers.T.y) + G.blind_select.T.h

        G.blind_select.alignment.offset.x = 0

        C.log.debug("[BalatroCoop] Blind select UI rebuilt")

        return true
    end
    function C.get_card_key(value, suit)
        local suit_code = {
            Hearts = "H",
            Diamonds = "D",
            Clubs = "C",
            Spades = "S",
        }

        local value_code = {
            ["2"] = "2",
            ["3"] = "3",
            ["4"] = "4",
            ["5"] = "5",
            ["6"] = "6",
            ["7"] = "7",
            ["8"] = "8",
            ["9"] = "9",
            ["10"] = "T",
            Jack = "J",
            Queen = "Q",
            King = "K",
            Ace = "A",
        }

        local s = suit_code[suit]
        local v = value_code[value]

        if not s or not v then
            return nil
        end

        return s .. "_" .. v
    end

    function C.clear_remote_card_sprites(player_id)
        local data = C.state.game.players[player_id]

        if not data or not data.remote_sprites then
            return
        end

        for _, visual in ipairs(data.remote_sprites) do
            if visual.center and visual.center.remove then
                visual.center:remove()
            end

            if visual.front and visual.front.remove then
                visual.front:remove()
            end
        end

        data.remote_sprites = nil
    end

    function C.build_remote_card_sprites(player_id)
        local data = C.state.game.players[player_id]

        if not data or not data.last_cards then
            return
        end

        C.clear_remote_card_sprites(player_id)

        data.remote_sprites = {}

        local layout = C.remote_card_layout(#data.last_cards)
        if not layout then
            return
        end
        local start_x, target_y = layout.x, layout.y
        local scale = layout.w / G.CARD_W
        local gap = layout.gap
        local spawn_x, spawn_y = start_x, target_y + 0.9

        -- Animation settings
        local start_scale = 0.96
        local animation_duration = 0.24
        local card_delay = 0.045

        -- Scoring-card pop animation
        local pop_interval = 0.12
        local pop_duration = 0.28
        local pop_amount = 0.18

        local animation_start = love.timer.getTime()

        local all_cards_arrive_delay = animation_duration + math.max(0, #data.last_cards - 1) * card_delay

        local scoring_order = 0

        for i, card_data in ipairs(data.last_cards) do
            local card_key = C.get_card_key(card_data.value, card_data.suit)

            local front = card_key and G.P_CARDS[card_key] or nil

            if front then
                local front_atlas, front_pos = get_front_spriteinfo(front)

                local center = G.P_CENTERS[card_data.center_key or "c_base"] or G.P_CENTERS.c_base

                local center_atlas = G.ASSET_ATLAS[center.atlas or "centers"]

                -- Final position
                local target_x = start_x + (i - 1) * gap

                local card_w = G.CARD_W * scale

                local card_h = G.CARD_H * scale

                -- Initial position
                local initial_x = spawn_x + (i - 1) * gap

                local initial_y = spawn_y

                local initial_w = card_w * start_scale

                local initial_h = card_h * start_scale

                local center_sprite =
                    Sprite(initial_x, initial_y, initial_w, initial_h, center_atlas, center.pos)

                local front_sprite =
                    Sprite(initial_x, initial_y, initial_w, initial_h, front_atlas, front_pos)
                local sprites = {
                    center_sprite,
                    front_sprite,
                }

                for _, sprite in ipairs(sprites) do
                    sprite.states.hover.can = false

                    sprite.states.click.can = false

                    sprite.states.drag.can = false

                    sprite.states.collide.can = false
                end
                local pop_order = nil

                if card_data.scoring then
                    scoring_order = scoring_order + 1

                    pop_order = scoring_order
                end

                table.insert(data.remote_sprites, {
                    center = center_sprite,

                    front = front_sprite,

                    scoring = card_data.scoring,
                    debuffed = card_data.debuffed,

                    start_x = initial_x,

                    start_y = initial_y,

                    target_x = target_x,

                    target_y = target_y,

                    target_w = card_w,

                    target_h = card_h,

                    start_scale = start_scale,

                    animation_start = animation_start,

                    delay = (i - 1) * card_delay,

                    duration = animation_duration,

                    pop_order = pop_order,

                    pop_start_delay = pop_order and (all_cards_arrive_delay + (pop_order - 1) * pop_interval)
                        or nil,

                    pop_duration = pop_duration,

                    pop_amount = pop_amount,
                })
            end
        end

        -- Show hand result after all scoring-card pops finish
        local result_delay = all_cards_arrive_delay

        if scoring_order > 0 then
            result_delay = result_delay + (scoring_order - 1) * pop_interval + pop_duration
        end

        data.remote_result_start = animation_start + result_delay + 0.08

        data.remote_result_end = data.remote_result_start + 1.2

        data.remote_result_sound = false
        data.remote_exit_start = data.remote_result_end
        data.remote_animation_end = data.remote_exit_start
            + 0.32
            + math.max(0, #data.remote_sprites - 1) * 0.035

        data.remote_cards_dirty = false
    end

    function C.draw_remote_card_sprites()
        if not C.state.room.player_id then
            return
        end

        if not G or not G.STAGES or G.STAGE ~= G.STAGES.RUN then
            return
        end

        for id, data in pairs(C.state.game.players) do
            -- Do not draw your own remote cards
            if id ~= C.state.room.player_id then
                if data.remote_cards_dirty then
                    C.build_remote_card_sprites(id)
                end

                if data.remote_sprites then
                    local layout = C.remote_card_layout(#data.remote_sprites)
                    for index, visual in ipairs(data.remote_sprites) do
                        if layout then
                            visual.target_x = layout.x + (index - 1) * layout.gap
                            visual.target_y = layout.y
                            visual.target_w, visual.target_h = layout.w, layout.h
                            visual.start_x = visual.target_x
                            visual.start_y = layout.y + 0.9
                        end

                        local now = love.timer.getTime()

                        local elapsed = now - visual.animation_start - visual.delay

                        -- Do not show this card
                        -- until its delay has passed
                        if elapsed >= 0 then
                            local t = elapsed / visual.duration

                            if t < 0 then
                                t = 0
                            elseif t > 1 then
                                t = 1
                            end

                            -- Ease-out cubic
                            local eased = 1 - ((1 - t) ^ 3)

                            local x = visual.start_x + (visual.target_x - visual.start_x) * eased

                            local y = visual.start_y + (visual.target_y - visual.start_y) * eased

                            local score_pulse = 0
                            local rotation = (index % 2 == 0 and 0.045 or -0.045) * (1 - eased)
                            if data.remote_exit_start and now >= data.remote_exit_start then
                                local exit_t = math.max(
                                    0,
                                    math.min(1, (now - data.remote_exit_start - (index - 1) * 0.035) / 0.32)
                                )
                                local room_width = G.ROOM.T.w
                                x = x + (room_width + visual.target_w - visual.target_x) * exit_t ^ 2
                                y = y - math.sin(exit_t * math.pi) * 0.20 + exit_t ^ 2 * 0.65
                                rotation = rotation + exit_t * 0.30
                            end
                            if t >= 1 and not visual.arrival_played then
                                visual.arrival_played = true
                                if play_sound then
                                    play_sound("card1", 0.95 + index * 0.025, 0.20)
                                end
                            end
                            local size_factor = visual.start_scale + (1 - visual.start_scale) * eased

                            local w = visual.target_w * size_factor

                            local h = visual.target_h * size_factor

                            -- Second phase:
                            -- scoring cards pop after all cards arrive
                            if visual.pop_order and visual.pop_start_delay then
                                local pop_elapsed = now - visual.animation_start - visual.pop_start_delay

                                if pop_elapsed >= 0 and pop_elapsed <= visual.pop_duration then
                                    local p = pop_elapsed / visual.pop_duration

                                    -- 0 -> 1 -> 0
                                    local bump = math.sin(p * math.pi)

                                    score_pulse = bump
                                    y = y - bump * 0.22
                                    rotation = rotation + math.sin(p * math.pi * 2) * 0.055
                                    if not visual.scoring_played then
                                        visual.scoring_played = true
                                        if play_sound then
                                            play_sound("chips1", 0.95 + visual.pop_order * 0.05, 0.22)
                                        end
                                    end
                                    local pop_scale = 1 + bump * visual.pop_amount

                                    local new_w = w * pop_scale

                                    local new_h = h * pop_scale

                                    -- Keep the card centred while enlarging
                                    x = x - (new_w - w) / 2

                                    y = y - (new_h - h) / 2

                                    w = new_w
                                    h = new_h
                                end
                            end

                            local sprites = {
                                visual.center,
                                visual.front,
                            }

                            for _, sprite in ipairs(sprites) do
                                if sprite then
                                    sprite.T.r = rotation
                                    sprite.T.x = x
                                    sprite.T.y = y
                                    sprite.T.w = w
                                    sprite.T.h = h

                                    if sprite.VT then
                                        sprite.VT.r = rotation
                                        sprite.VT.x = x
                                        sprite.VT.y = y
                                        sprite.VT.w = w
                                        sprite.VT.h = h
                                    end
                                end
                            end

                            love.graphics.push("all")
                            if visual.center and visual.center.translate_container then
                                visual.center:translate_container()
                            end
                            -- Draw in the same room/canvas transform as native cards.
                            if visual.center then
                                visual.center:draw_shader("dissolve")
                            end
                            if visual.front then
                                visual.front:draw_shader("dissolve")
                            end

                            if visual.debuffed then
                                -- The debuff pass is translucent. It needs the
                                -- normal card underneath and the same time
                                -- uniforms used by Card:draw for the red X.
                                local now_real = G.TIMERS.REAL
                                local shader_args = {
                                    now_real / 28,
                                    now_real,
                                }
                                if visual.center then
                                    visual.center:draw_shader("debuff", nil, shader_args)
                                end
                                if visual.front then
                                    visual.front:draw_shader("debuff", nil, shader_args)
                                end
                            end

                            love.graphics.pop()
                        end
                    end
                end
            end
        end
        C.draw_player_cards()
        C.draw_remote_hand_result()
    end

    function C.draw_remote_hand_result()
        -- Native attention_text owns rendering, backdrop, animation and cleanup.
    end

    function C.emit_remote_score(data)
        if
            data.remote_result_sound
            or not data.remote_result_start
            or love.timer.getTime() < data.remote_result_start
        then
            return
        end
        local visual = data.remote_sprites and data.remote_sprites[math.ceil(#data.remote_sprites / 2)]
        if not visual or not attention_text then
            return
        end
        data.remote_result_sound = true
        attention_text({
            text = "+" .. number_format(data.last_score or 0),
            scale = 0.95,
            hold = 0.8,
            backdrop_colour = G.C.CHIPS,
            align = "tm",
            major = visual.center,
            offset = { x = 0, y = -0.12 },
        })
        if play_sound then
            play_sound("chips2", 1.05, 0.30)
        end
    end

    function C.update_remote_animations()
        if not G or not G.STAGES or G.STAGE ~= G.STAGES.RUN then
            return
        end
        for id, data in pairs(C.state.game.players) do
            if id ~= C.state.room.player_id then
                if data.remote_cards_dirty then
                    C.build_remote_card_sprites(id)
                end
                C.emit_remote_score(data)
                if data.remote_animation_end and love.timer.getTime() >= data.remote_animation_end then
                    C.clear_remote_card_sprites(id)
                    data.remote_animation_end = nil
                    data.remote_exit_start = nil
                    data.remote_result_start = nil
                    data.remote_result_end = nil
                end
            end
        end
    end

    function C.update_local_play_completion()
        if
            C.state.game.local_animation_busy
            and C.state.game.local_scoring_finished
            and G.STATE == G.STATES.HAND_PLAYED
            and not G.STATE_COMPLETE
            and (not G.play or not G.play.cards or #G.play.cards == 0)
        then
            C.state.game.local_animation_busy = false
        end
    end

    function C.round_animations_finished()
        if
            C.state.game.local_animation_busy
            or C.state.game.waiting_for_hand
            or (G.play and G.play.cards and #G.play.cards > 0)
        then
            return false
        end
        local idle = G.STATE == G.STATES.NEW_ROUND
            or G.STATE == G.STATES.SELECTING_HAND
            or (G.STATE == G.STATES.HAND_PLAYED and not G.STATE_COMPLETE)
        if not idle then
            return false
        end
        for id, data in pairs(C.state.game.players) do
            if id ~= C.state.room.player_id and (data.remote_cards_dirty or data.remote_sprites) then
                return false
            end
        end
        return true
    end

    function C.draw_button_ready_marker(element, phase, choice)
        if not G or not G.STATES or not C.state.room.player_id then
            return
        end
        if
            (phase == "BLIND" and G.STATE ~= G.STATES.BLIND_SELECT)
            or (phase == "SHOP" and G.STATE ~= G.STATES.SHOP)
        then
            return
        end
        local states = phase == "BLIND" and C.state.game.blind_ready or C.state.game.shop_ready
        local labels = {}
        for id = 1, 2 do
            if states[id] == choice then
                labels[#labels + 1] = "p" .. id
            end
        end
        if #labels == 0 then
            return
        end

        local size = element.VT or element.T
        if not size or not prep_draw then
            return
        end
        local label = table.concat(labels, " ")
        love.graphics.push("all")
        local font = love.graphics.getFont()
        -- Use the very same transform as UIElement:draw_self. layered_parallax
        -- is a small tile offset, NOT the button's screen position.
        prep_draw(element, 1)
        local text_height = math.min(0.18, size.h * 0.28)
        local scale = text_height / font:getHeight()
        local x = size.w - font:getWidth(label) * scale - 0.06
        local y = size.h - text_height - 0.025
        love.graphics.setColor(0, 0, 0, 0.9)
        love.graphics.print(label, x + 0.008, y + 0.008, 0, scale, scale)
        love.graphics.setColor(0.88, 1, 0.78, 1)
        love.graphics.print(label, x, y, 0, scale, scale)
        love.graphics.pop() -- prep_draw
        love.graphics.pop()
    end

    function C.attach_ready_marker(element, phase, choice)
        if not element or element.__coop_marker_draw_children then
            return
        end
        local draw_children = element.draw_children
        if not draw_children then
            return
        end
        element.__coop_marker_draw_children = draw_children
        element.draw_children = function(self, ...)
            local result = draw_children(self, ...)
            C.draw_button_ready_marker(self, phase, choice)
            return result
        end
    end

    function C.install_ready_markers()
        if not G or not G.STATES then
            return
        end
        if G.STATE == G.STATES.BLIND_SELECT then
            local _, kind = C.get_blind_context()
            local opts = kind and G.blind_select_opts and G.blind_select_opts[string.lower(kind)]
            if not opts then
                return
            end
            C.attach_ready_marker(opts:get_UIE_by_ID("select_blind_button"), "BLIND", "SELECT")
            if kind ~= "Boss" then
                local tag = opts:get_UIE_by_ID("tag_" .. kind)
                C.attach_ready_marker(tag and tag.children and tag.children[2], "BLIND", "SKIP")
            end
        elseif G.STATE == G.STATES.SHOP then
            C.attach_ready_marker(G.shop and G.shop:get_UIE_by_ID("next_round_button"), "SHOP", "NEXT")
        end
    end
    function C.draw_native_text(text, x, y, width, height, alpha, colour)
        local spec = G.LANG and G.LANG.font or G.FONTS and G.FONTS[1]
        local font = spec and spec.FONT or love.graphics.getFont()
        if love.graphics.setFont then
            love.graphics.setFont(font)
        end
        local scale = height / font:getHeight()
        if font.getWidth then
            scale = math.min(scale, width / math.max(1, font:getWidth(text)))
        end
        love.graphics.setColor(0, 0, 0, 0.45 * (alpha or 1))
        love.graphics.printf(text, x + 0.018, y + 0.022, width / scale, "center", 0, scale, scale)
        local c = colour or { 1, 1, 1 }
        love.graphics.setColor(c[1], c[2], c[3], alpha or 1)
        love.graphics.printf(text, x, y, width / scale, "center", 0, scale, scale)
    end

    function C.clear_player_nameplates()
        C.clear_opponent_popup()
        for _, box in ipairs(C.state.ui.nameplates or {}) do
            box:remove()
        end
        C.state.ui.nameplates = nil
        C.state.ui.nameplate_owner = nil
    end

    function C.update_player_nameplates()
        if not G or not G.ROOM or not C.state.room.player_id or G.STAGE ~= G.STAGES.RUN then
            C.clear_player_nameplates()
            return
        end
        if not UIBox or not G.UIT then
            return
        end
        if C.state.ui.nameplate_owner ~= G.GAME then
            C.clear_player_nameplates()
        end
        C.state.ui.nameplate_values = C.state.ui.nameplate_values or { { score = "0" }, { score = "0" } }
        if not C.state.ui.nameplates then
            C.state.ui.nameplate_owner = G.GAME
            C.state.ui.nameplates = {}
            for id = 1, 2 do
                local accent = id == 1 and G.C.BLUE or G.C.RED
                local label = "P" .. id .. (id == C.state.room.player_id and " (YOU)" or " [VIEW]")
                local box = UIBox({
                    T = { x = 0, y = 0, w = 0, h = 0 },
                    config = { align = "a", parent = G.ROOM, can_collide = false },
                    definition = {
                        n = G.UIT.ROOT,
                        config = {
                            align = "cm",
                            colour = G.C.BLACK,
                            r = 0.10,
                            padding = 0.035,
                            minh = 0.46,
                            emboss = 0.035,
                            outline = 1,
                            outline_colour = G.C.UI.TEXT_INACTIVE,
                        },
                        nodes = {
                            {
                                n = G.UIT.C,
                                config = {
                                    align = "cm",
                                    colour = accent,
                                    r = 0.07,
                                    padding = 0.035,
                                    minw = 1.05,
                                },
                                nodes = {
                                    {
                                        n = G.UIT.T,
                                        config = {
                                            text = label,
                                            scale = 0.25,
                                            colour = G.C.UI.TEXT_LIGHT,
                                            shadow = true,
                                        },
                                    },
                                },
                            },
                            {
                                n = G.UIT.C,
                                config = { align = "cm", minw = 1.30, padding = 0.035 },
                                nodes = {
                                    {
                                        n = G.UIT.T,
                                        config = {
                                            ref_table = C.state.ui.nameplate_values[id],
                                            ref_value = "score",
                                            scale = 0.28,
                                            colour = G.C.CHIPS,
                                            shadow = true,
                                            id = "coop_score",
                                        },
                                    },
                                },
                            },
                        },
                    },
                })
                -- A manually positioned HUD must be a Major. Otherwise move_with_major
                -- restores the room offset before input, while drawing uses another position.
                box:set_role({ role_type = "Major" })
                -- The overlay is informational; never steal clicks or hover from cards.
                local function passive(node)
                    if node.states then
                        for _, key in ipairs({ "collide", "click", "hover", "drag" }) do
                            if node.states[key] then
                                node.states[key].can = false
                            end
                        end
                    end
                    for _, child in pairs(node.children or {}) do
                        passive(child)
                    end
                end
                passive(box)
                C.install_opponent_hover(box, id)
                C.state.ui.nameplates[id] = box
            end
        end
        local total = C.state.ui.nameplates[1].T.w + C.state.ui.nameplates[2].T.w + 0.16
        local x = (G.ROOM.T.w - total) / 2
        -- Cancel the room's vertical inset: this is the top of the game canvas.
        local y = -G.ROOM.T.y + 0.015
        for id, box in ipairs(C.state.ui.nameplates) do
            local data = C.state.game.players[id] or {}
            local popup = love.timer.getTime() < (data.score_popup_until or 0)
            local value = popup and (data.score_delta or 0) or (data.total_score or 0)
            local text = (popup and "+" or "") .. (number_format and number_format(value) or tostring(value))
            C.state.ui.nameplate_values[id].score = text
            local score = box:get_UIE_by_ID("coop_score")
            if score then
                score.config.scale = math.min(0.28, 1.8 / math.max(1, #text))
            end
            if box.T.x ~= x or box.T.y ~= y then
                box:hard_set_T(x, y, box.T.w, box.T.h)
                box:recalculate()
                box.UIRoot:initialize_VT(true)
            end
            x = x + box.T.w + 0.16
        end
    end

    function C.draw_player_cards()
        if not G or G.STAGE ~= G.STAGES.RUN then
            return
        end
        for _, box in ipairs(C.state.ui.nameplates or {}) do
            love.graphics.push("all")
            box:translate_container()
            box:draw()
            love.graphics.pop()
        end
        if C.state.ui.opponent_popup then
            love.graphics.push("all")
            C.state.ui.opponent_popup:translate_container()
            C.state.ui.opponent_popup:draw()
            love.graphics.pop()
        end
    end
    function C.opponent_tooltip(id)
        local data = C.state.game.players[id] or {}
        local jokers, consumables = data.jokers or {}, data.consumables or {}
        local pages = math.max(1, math.ceil(#jokers / 4), math.ceil(#consumables / 4))
        local page = math.min(pages, math.max(1, C.state.ui.opponent_page or 1))
        C.state.ui.opponent_page = page
        local nodes = {
            {
                n = G.UIT.R,
                config = { align = "cm", padding = 0.05 },
                nodes = {
                    {
                        n = G.UIT.T,
                        config = { text = "P" .. id .. "  /  ", scale = 0.28, colour = G.C.UI.TEXT_LIGHT },
                    },
                    {
                        n = G.UIT.T,
                        config = {
                            text = "$" .. tostring(data.dollars or "?"),
                            scale = 0.32,
                            colour = G.C.MONEY,
                            shadow = true,
                        },
                    },
                },
            },
        }
        local function section(title, items, known)
            nodes[#nodes + 1] = row_text((C.tr and C.tr(title) or title) .. " (" .. #items .. ")", 0.22)
            if not known then
                nodes[#nodes + 1] = row_text(C.tr and C.tr("Waiting for player info...") or "Waiting for player info...", 0.22)
                return
            end
            if #items == 0 then
                nodes[#nodes + 1] = row_text("—", 0.22)
                return
            end
            local section_page = math.min(page, math.max(1, math.ceil(#items / 4)))
            local cells = {}
            for i = (section_page - 1) * 4 + 1, math.min(#items, section_page * 4) do
                local item = items[i]
                local center = G.P_CENTERS[item.key]
                local name = center
                        and localize({ type = "name_text", set = center.set or "Joker", key = item.key })
                    or item.key
                local content = {}
                local atlas = center
                    and G.ASSET_ATLAS[center.atlas or (center.set == "Joker" and "Joker" or "Tarot")]
                if atlas then
                    local sprite = Sprite(0, 0, 0.40, 0.56, atlas, center.pos)
                    sprite.states.drag.can = false
                    sprite.states.hover.can = false
                    sprite.states.collide.can = false
                    content[#content + 1] = {
                        n = G.UIT.R,
                        config = { align = "cm" },
                        nodes = {
                            { n = G.UIT.O, config = { object = sprite } },
                        },
                    }
                end
                content[#content + 1] = row_text(name, math.min(0.18, 2.4 / math.max(1, #name)))
                if item.edition ~= "base" then
                    content[#content + 1] = row_text(item.edition, 0.15)
                end
                cells[#cells + 1] =
                    { n = G.UIT.C, config = { align = "cm", minw = 0.86, padding = 0.025 }, nodes = content }
            end
            nodes[#nodes + 1] = { n = G.UIT.R, config = { align = "cm", padding = 0.04 }, nodes = cells }
        end
        section("Jokers", jokers, data.jokers ~= nil)
        section("Consumables", consumables, data.consumables ~= nil)
        if pages > 1 then
            nodes[#nodes + 1] = {
                n = G.UIT.R,
                config = { align = "cm", padding = 0.04 },
                nodes = {
                    UIBox_button({
                        label = { "<" },
                        button = "coop_info_prev",
                        minw = 0.45,
                        minh = 0.3,
                        scale = 0.2,
                        col = true,
                    }),
                    {
                        n = G.UIT.C,
                        config = { align = "cm" },
                        nodes = {
                            {
                                n = G.UIT.T,
                                config = {
                                    text = page .. "/" .. pages,
                                    scale = 0.2,
                                    colour = G.C.UI.TEXT_LIGHT,
                                },
                            },
                        },
                    },
                    UIBox_button({
                        label = { ">" },
                        button = "coop_info_next",
                        minw = 0.45,
                        minh = 0.3,
                        scale = 0.2,
                        col = true,
                    }),
                },
            }
        end
        return {
            n = G.UIT.ROOT,
            config = { align = "cm", colour = G.C.BLACK, r = 0.1, padding = 0.08, emboss = 0.04 },
            nodes = nodes,
        }
    end
    -- Pointer hit testing uses the same game-space cursor and collision transform
    -- as the native controller, without depending on passive UI hover dispatch.
    function C.install_opponent_hover(box, id)
        box.coop_player_id = id
        if id == C.state.room.player_id then
            return
        end
        -- Re-enable the entire native button chain, including the parent UIBox.
        box.states.collide.can = true
        local function button(node)
            if node.states then
                node.states.collide.can = true
                node.states.hover.can = true
                node.states.click.can = true
                node.states.drag.can = false
            end
            if node.config then
                node.config.button = "coop_inspect"
                node.config.hover = true
            end
            for _, child in pairs(node.children or {}) do
                button(child)
            end
        end
        button(box.UIRoot)
    end
    function C.clear_opponent_popup()
        if C.state.ui.opponent_popup then
            C.state.ui.opponent_popup:remove()
        end
        C.state.ui.opponent_popup = nil
        C.state.ui.opponent_popup_revision = nil
        C.state.ui.opponent_info_open = false
    end
    function C.update_opponent_popup()
        if not C.state.ui.opponent_info_open then
            return
        end
        local id = C.state.room.player_id == 1 and 2 or 1
        local anchor = C.state.ui.nameplates and C.state.ui.nameplates[id]
        if not anchor or G.STAGE ~= G.STAGES.RUN or G.OVERLAY_MENU then
            C.clear_opponent_popup()
            return
        end
        local data = C.state.game.players[id] or {}
        local revision = (data.meta_revision or "waiting") .. ":" .. (C.state.ui.opponent_page or 1)
        if not C.state.ui.opponent_popup or revision ~= C.state.ui.opponent_popup_revision then
            if C.state.ui.opponent_popup then
                C.state.ui.opponent_popup:remove()
            end
            C.state.ui.opponent_popup = UIBox({
                definition = C.opponent_tooltip(id),
                config = {
                    align = "bm",
                    offset = { x = 0, y = 0.06 },
                    parent = anchor.UIRoot,
                    can_collide = true,
                },
            })
            C.state.ui.opponent_popup_revision = (data.meta_revision or "waiting")
                .. ":"
                .. C.state.ui.opponent_page
        end
    end
    function C.show_opponent_info()
        if not C.state.room.player_id or G.STAGE ~= G.STAGES.RUN then
            return
        end
        if G.OVERLAY_MENU then
            G.FUNCS.exit_overlay_menu()
        end
        if C.state.ui.opponent_info_open then
            C.clear_opponent_popup()
            return
        end
        C.state.ui.opponent_info_open = true
        C.state.ui.opponent_page = 1
        C.update_opponent_popup()
    end
end
