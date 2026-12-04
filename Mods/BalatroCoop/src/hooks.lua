return function(C)
    local S = C.state.market
    local N = C.state.ui.shop

    local native_start_run = Game.start_run

    function Game:start_run(args)
        local launch = C.state.room.lobby_launch
        if not (launch and launch.pending_start) and (C.state.room.tcp or C.state.room.lobby_launched) then
            -- A normal new-run/continue action must not inherit a prior LAN run.
            C.leave_room()
        end
        if C.state.room.lobby_launch then
            local resumed = C.state.room.lobby_launch.resumed
            C.state.room.lobby_launch.pending_start = nil
            args = args or {}
            if not args.savetext then
                args.stake = C.state.room.lobby_launch.stake
                args.seed = C.state.room.lobby_launch.seed
                args.balatro_coop_run = C.state.room.lobby_launch.run_id
                self.GAME.viewed_back = Back(G.P_CENTERS[C.state.room.lobby_launch.deck])
            end
            C.state.room.lobby_launch.resumed = nil
            local result = native_start_run(self, args)
            if C.state.room.lobby_launched and C.state.room.tcp and C.state.room.player_id == 1 and not resumed then
                C.state.game.pending_host_run_sync = true
                C.state.game.last_host_blind_signature = nil
            end
            return result
        end
        local result = native_start_run(self, args)

        if C.state.room.lobby_launched and C.state.room.tcp and C.state.room.player_id == 1 then
            -- The blind-select UI is created later. Do not hold the event queue
            -- waiting for it; Game:update will check when it is ready.
            C.state.game.pending_host_run_sync = true
            C.state.game.last_host_blind_signature = nil
        end

        return result
    end
    local release_badge_box
    local release_badge_pressed
    local same_frame_badge_release

    local function in_release_badge(x, y, extra_pad)
        local box = release_badge_box
        if not box or not x or not y or G.STATE ~= G.STATES.MENU or not G.MAIN_MENU_UI or G.screenwipe or G.OVERLAY_MENU then
            return false
        end
        local hit_pad = extra_pad or 0
        return x >= box.x - hit_pad and x <= box.x + box.w + hit_pad
            and y >= box.y - hit_pad and y <= box.y + box.h + hit_pad
    end

    local function trigger_release_badge()
        if play_sound then
            pcall(play_sound, "button", 1, 0.35)
        end
        if C.open_github_repo then
            return C.open_github_repo()
        end
        return false
    end

    local native_update = Game.update

    function Game:update(dt)
        same_frame_badge_release = nil
        if G.STATE ~= G.STATES.MENU or not G.MAIN_MENU_UI or G.screenwipe or G.OVERLAY_MENU then
            release_badge_pressed = nil
        end
        C.update_lobby_network()
        C.install_action_hooks()
        C.poll_network()
        C.update_solo_transfer()
        C.mod_center.poll()
        if
            C.state.room.server_protocol == C.PROTOCOL_VERSION
            and C.state.room.tcp
            and (G.STATE == G.STATES.BLIND_SELECT or G.STATE == G.STATES.SHOP)
            and love.timer.getTime() - C.state.room.last_ready_sync >= 1
        then
            C.state.room.last_ready_sync = love.timer.getTime()
            C.send_message("READY_SYNC")
        end
        local result = native_update(self, dt)
        if G.STATE == G.STATES.MENU and G.MAIN_MENU_UI then C.mod_center.started() end
        if C.state.room.lobby_launched and C.state.room.tcp and not C.state.room.session_ended then
            C.cleanup_playing_ui()
            C.update_run_sync()
            C.refresh_ready_context()
            C.install_ready_markers()
            C.keep_ready_buttons_clickable()
            C.update_coop_checkpoint()
            C.update_ready_commit()
            C.update_host_blind_sync()
            C.update_player_metadata()
            C.update_player_nameplates()
            C.update_opponent_popup()
            C.update_remote_animations()
            C.update_local_play_completion()
            C.update_shared_progress()
        end
        S.install()
        S.update()
        N.update()
        return result
    end

    local native_hand_played = Game.update_hand_played

    function Game:update_hand_played(dt)
        if
            not C.state.room.lobby_launched
            or not C.state.game.active_round_id
            or C.state.game.shared_blind_target <= 0
        then
            return native_hand_played(self, dt)
        end
        -- Never enqueue vanilla's score-based transition: its delayed callback can
        -- run after a network score update and bypass the settlement barrier.
        if self.buttons then
            self.buttons:remove()
            self.buttons = nil
        end
        if self.shop then
            self.shop:remove()
            self.shop = nil
        end
        if C.state.room.peer_disconnected or not C.round_animations_finished() then
            return
        end
        if C.state.game.pending_shared_win or C.state.game.pending_shared_loss then
            return
        end
        if G.GAME.current_round.hands_left <= 0 then
            return
        end
        G.GAME.chips = C.state.game.shared_blind_score
        G.STATE = G.STATES.DRAW_TO_HAND
        G.STATE_COMPLETE = false
    end

    local native_new_round = Game.update_new_round
    function Game:update_new_round(dt)
        if
            C.state.room.lobby_launched
            and C.state.room.tcp
            and C.state.game.active_round_id
            and not C.state.game.pending_shared_loss
        then
            if not C.state.game.settlement_authorized or not C.round_animations_finished() then
                return
            end
        end
        return native_new_round(self, dt)
    end
    function S.draw_native_background(callback, game)
        -- Compose on the native canvas BEFORE its CRT/bloom/scanline pass.
        local previous = G.debug_UI_toggle
        local background = G.SPLASH_BACK
        local original = background and background.draw
        local painted = false
        if original then
            background.draw = function(object, ...)
                original(object, ...)
                if not painted then
                    painted = true
                    S.in_native_canvas = true
                    S.draw()
                    S.in_native_canvas = nil
                end
            end
        end
        G.debug_UI_toggle = true
        local ok, result = pcall(callback, game)
        G.debug_UI_toggle = previous
        S.in_native_canvas = nil
        if background then
            background.draw = original
        end
        if not ok then
            error(result, 0)
        end
        return result
    end
    local native_draw = Game.draw
    local function draw(game)
        C.install_ready_markers()
        return native_draw(game)
    end
    local function draw_release_credit()
        if G.STATE ~= G.STATES.MENU or not G.MAIN_MENU_UI or G.screenwipe or G.OVERLAY_MENU then
            release_badge_box = nil
            return
        end
        local font = G.FONTS and G.FONTS[2] and G.FONTS[2].FONT
        if not font then
            release_badge_box = nil
            return
        end

        local lg = love.graphics
        local width, height = lg.getDimensions()
        local credit = C.is_zh() and "安卓移植：诺子小姐" or "Android port: 诺子小姐"
        local label = "BalatroCoop v" .. C.MOD_VERSION .. "  ·  " .. credit .. "  ·  GitHub"
        local scale = math.max(10, math.floor(height * 0.024)) / font:getHeight()
        local pad = math.max(5, math.floor(height * 0.009))
        local text_w = font:getWidth(label) * scale
        local text_h = font:getHeight() * scale
        local x = width - math.floor(height * 0.11) - text_w
        local y = math.floor(height * 0.112)
        local bx, by, bw, bh = x - pad, y - pad, text_w + 2 * pad, text_h + 2 * pad
        release_badge_box = { x = bx, y = by, w = bw, h = bh }

        local is_touch = G.CONTROLLER and G.CONTROLLER.HID and G.CONTROLLER.HID.touch
        local hovered = release_badge_pressed ~= nil
        if not hovered and not is_touch and love.mouse and love.mouse.getPosition then
            local mx, my = love.mouse.getPosition()
            hovered = in_release_badge(mx, my, 0)
        end

        lg.push("all")
        lg.origin()
        lg.setShader()
        lg.setFont(font)
        lg.setColor(hovered and 0.11 or 0.06, hovered and 0.18 or 0.1, hovered and 0.24 or 0.13, hovered and 0.94 or 0.87)
        lg.rectangle("fill", bx, by, bw, bh, pad, pad)
        lg.setColor(0.45, 0.74, 0.98, hovered and 0.92 or 0.38)
        lg.setLineWidth(1.5)
        lg.rectangle("line", bx, by, bw, bh, pad, pad)
        lg.setColor(1, hovered and 0.94 or 0.89, hovered and 0.78 or 0.69, 1)
        lg.print(label, x, y, 0, scale, scale)
        lg.pop()
    end

    function Game:draw()
        if S.visible() and not G.OVERLAY_MENU and not G.screenwipe then
            S.draw_native_background(draw, self)
            if G.CURSOR then
                love.graphics.push("all")
                love.graphics.origin()
                love.graphics.setShader()
                G.CURSOR:translate_container()
                love.graphics.translate(
                    -G.CURSOR.T.w * G.TILESCALE * G.TILESIZE * 0.5,
                    -G.CURSOR.T.h * G.TILESCALE * G.TILESIZE * 0.5
                )
                G.CURSOR:draw()
                love.graphics.pop()
            end
        else
            draw(self)
        end
        if S.visible() and not G.OVERLAY_MENU then
            N.draw_bars()
        elseif N.cursor_mode() == "BLIND" then
            N.draw_cursor("BLIND", false)
        end
        draw_release_credit()
        if C.draw_reconnect_banner then
            C.draw_reconnect_banner()
        end
    end
    function S.install()
        N.install()
        if not S.native_buy and G.FUNCS.buy_from_shop and G.FUNCS.use_card and G.FUNCS.reroll_shop then
            S.native_buy = G.FUNCS.buy_from_shop
            S.native_use = G.FUNCS.use_card
            S.native_reroll = G.FUNCS.reroll_shop
            -- Native controller hotkeys must not bypass the server transaction.
            for _, name in ipairs({
                "buy_from_shop",
                "reroll_shop",
                "redeem_from_shop",
                "open_booster",
                "sell_card",
                "use_card",
            }) do
                local original = G.FUNCS[name]
                if original then
                    G.FUNCS[name] = function(...)
                        local event = select(1, ...)
                        local card = type(event) == "table" and event.config and event.config.ref_table
                        if card and card.from_tag then
                            return original(...)
                        end
                        if S.visible() and not G.OVERLAY_MENU then
                            return
                        end
                        return original(...)
                    end
                end
            end
        end
        if not S.input_installed and love.mousepressed and love.mousereleased and love.keypressed then
            S.input_installed = true
            local pressed, released, key, wheel =
                love.mousepressed, love.mousereleased, love.keypressed, love.wheelmoved
            love.mousepressed = function(x, y, button, ...)
                if button == 1 and in_release_badge(x, y, 6) then
                    if same_frame_badge_release then
                        same_frame_badge_release = nil
                        release_badge_pressed = nil
                        trigger_release_badge()
                        return
                    end
                    release_badge_pressed = true
                    return
                end
                if S.visible() and not G.OVERLAY_MENU then
                    S.click(x, y, button)
                    S.swallow_release = true
                    return
                end
                return pressed(x, y, button, ...)
            end
            love.mousereleased = function(x, y, button, ...)
                N.release_drag(x, y, button)
                if release_badge_pressed and button == 1 then
                    release_badge_pressed = nil
                    if in_release_badge(x, y, 6) then
                        trigger_release_badge()
                    end
                    return
                end
                if button == 1 and in_release_badge(x, y, 6) and not (G.CONTROLLER and G.CONTROLLER.is_cursor_down) then
                    same_frame_badge_release = true
                    return
                end
                if S.swallow_release then
                    S.swallow_release = nil
                    return
                end
                if S.visible() and not G.OVERLAY_MENU then
                    return
                end
                return released(x, y, button, ...)
            end
            love.keypressed = function(k, ...)
                if S.visible() and not G.OVERLAY_MENU and k ~= "escape" then
                    return
                end
                return key(k, ...)
            end
            if wheel then
                love.wheelmoved = function(x, y, ...)
                    if S.visible() and not G.OVERLAY_MENU then
                        local mx, my = S.pointer(love.mouse.getPosition())
                        if S.selected and mx >= 246 and mx < 936 and my >= 744 and my < 858 then
                            local pages = math.max(1, math.ceil(#(S.description or {}) / 4))
                            S.description_page =
                                math.max(1, math.min(pages, (S.description_page or 1) - (y > 0 and 1 or -1)))
                            return
                        end
                        local pages = math.max(1, math.ceil(#(S.items or {}) / 12))
                        S.page = math.max(1, math.min(pages, S.page - (y > 0 and 1 or -1)))
                        return
                    end
                    return wheel(x, y, ...)
                end
            end
            local orig_focus = love.focus
            love.focus = function(focused)
                if focused then
                    local room = C.state.room
                    if room.auto_reconnect and room.auto_reconnect.active then
                        room.auto_reconnect.next_try = 0
                    elseif room.tcp and not room.room_server then
                        local now = love.timer.getTime()
                        if room.last_rx_time then
                            room.last_rx_time = math.max(room.last_rx_time, now - 11)
                        end
                        room.last_ping_time = 0
                        C.send_message("COOP_PING|resume")
                    end
                end
                if orig_focus then
                    return orig_focus(focused)
                end
            end
        end
    end

    C.install_save_hooks()
    C.install_result_hooks()
    C.install_lobby()
    C.install_mod_center_ui()
    S.install()
end
