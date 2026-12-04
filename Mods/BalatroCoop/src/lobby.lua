return function(C)
    local socket = C.socket
    local Room = C.Room
    local S = C.state.market
    local N = C.state.ui.shop
    local split = C.protocol.split
    local finite = C.protocol.finite

    C.state.room.lobby = {
        ip = "",
        seed = "",
        seed_display = "",
        status = "Create a room or enter the host IP or IP:port",
        p1 = "P1: waiting",
        p2 = "P2: waiting",
        stake = 1,
        decks = { "b_red", "b_red" },
        ready = { false, false },
    }
    local function tr(text)
        return C.tr and C.tr(text) or text
    end
    local function row_text(text, scale)
        return {
            n = G.UIT.R,
            config = { align = "cm", padding = 0.04 },
            nodes = {
                { n = G.UIT.T, config = { text = tr(text), scale = scale or 0.32, colour = G.C.UI.TEXT_LIGHT } },
            },
        }
    end
    local function bound_text(key)
        return {
            n = G.UIT.R,
            config = { align = "cm", padding = 0.04 },
            nodes = {
                {
                    n = G.UIT.T,
                    config = {
                        ref_table = C.state.room.lobby,
                        ref_value = key,
                        scale = 0.28,
                        colour = G.C.UI.TEXT_LIGHT,
                    },
                },
            },
        }
    end
    function C.leave_room()
        local room = C.state.room
        if room.tcp and room.lobby_launch and not room.session_ended then
            C.update_coop_checkpoint(true)
            C.send_message("COOP_LEAVE|" .. room.lobby_launch.run_id)
            C.flush_outgoing()
        end
        C.disconnect_transport()
        C.state.room.connection_error = nil
        N.clear()
        N.collections = {}
        N.last_collection = nil
        N.peer_cursor = nil
        N.next_cursor = nil
        N.last_cursor_packet = nil
        N.cursor_heartbeat = nil
        S.owner = nil
        S.remote_tag_counts = nil
        S.tag_pending = 0
        S.deferred_vouchers = {}
        S.opening_pack = nil
        S.shop = nil
        S.epoch = nil
        S.items = nil
        S.tx = nil
        S.selected = nil
        S.request_pending = nil
        S.hud = {}
        S.applied = {}
        if C.state.room.room_server then
            C.state.room.room_server:close()
        end
        C.state.room.room_server = nil
        C.state.room.player_id = nil
        C.state.room.server_protocol = nil
        C.state.game.active_round_id = nil
        C.state.game.shared_blind_target = 0
        C.state.room.outgoing = ""
        C.state.room.recv_partial = ""
        C.state.room.lobby_launched = false
        C.state.room.lobby_launch = nil
        room.pending_checkpoint = nil
        room.checkpoint_write_ok = nil
        room.last_checkpoint = nil
        room.cloud_checkpoint = nil
        room.mod_profile_status = nil
        room.recovery_slot = nil
        room.restore_offer = nil
        C.clear_solo_transfer()
        room.session_ended = nil
        room.reconnect_key = nil
        room.result_definition = nil
        room.result_outcome = nil
        C.state.game.pending_hand = nil
        C.state.game.last_meta = nil
        C.state.room.peer_disconnected = false
        for id in pairs(C.state.game.players) do
            C.clear_remote_card_sprites(id)
        end
        C.state.game.players = {}
        C.clear_player_nameplates()
        C.state.game.pending_remote_run_setup = nil
        C.state.game.pending_blind_ready_state = nil
        C.state.game.pending_shop_ready_state = nil
        C.state.game.pending_blind_focus = nil
        C.state.game.pending_remote_boss_reroll = nil
        C.state.game.pending_local_boss_reroll = nil
        C.state.game.shared_achievements_sent = {}
        C.state.game.applying_remote_achievement = false
        C.state.game.pending_shared_win = false
        C.state.game.pending_shared_loss = false
        C.state.game.pending_host_run_sync = nil
        C.state.game.pending_action = nil
        C.state.game.committed_blind_context = nil
        C.state.game.committed_shop_round = nil
        C.state.game.shop_ready_round = nil
        C.state.game.blind_ready_context = nil
        C.state.game.last_host_focus_signature = nil
        C.state.game.animation_idle_since = nil
        C.state.room.lobby.ready = { false, false }
        C.state.room.lobby.seed = ""
        C.state.room.lobby.seed_display = ""
        C.state.room.auto_reconnect = nil
        C.state.room.reconnect_toast = nil
        if C.reset_coop_stats then C.reset_coop_stats() end
        C.state.room.lobby.status = tr("Disconnected")
    end
    function C.connect_room(address, silent)
        local ip, port = C.runtime.parse_address(address)
        if not ip then
            if not silent then C.connection_error("INVALID_IP") end
            return false
        end
        if not C.runtime.check() then
            if not silent then C.connection_error("NETWORK_ERROR") end
            return false
        end
        local created, tcp, reason = pcall(socket.tcp)
        if not created or not tcp then
            if not silent then C.connection_error("NETWORK_ERROR", reason) end
            return false
        end
        tcp:settimeout(0)
        local ok, err = tcp:connect(ip, port)
        C.state.room.connection_error = nil
        if ok then
            C.finish_connect(tcp)
        elseif err == "timeout" or err == "Operation already in progress" or err == "Operation now in progress" then
            C.state.room.connecting = { tcp = tcp, ip = ip, port = port, silent = silent, deadline = love.timer.getTime() + (silent and 4 or 8) }
            if not silent then
                C.state.room.lobby.status = tr("Connecting to Host...")
            end
        else
            tcp:close()
            if not silent then C.connection_error(C.classify_network_error(err), err) end
            return false
        end
        return true
    end
    function C.deck_options()
        local keys, names = {}, {}
        for _, back in ipairs(G.P_CENTER_POOLS.Back or {}) do
            if back.unlocked ~= false then
                keys[#keys + 1] = back.key
                names[#names + 1] = localize({ type = "name_text", set = "Back", key = back.key })
            end
        end
        if #keys == 0 then
            keys = { "b_red" }
            names = { "Red Deck" }
        end
        return keys, names
    end
    function C.show_lobby()
        C.state.ui.lobby_open = true
        local l = C.state.room.lobby
        if l.status == "Create a room or enter the host IP or IP:port" then
            l.status = tr(l.status)
        end
        local healthy = C.runtime.check()
        local lan = C.lan.refresh()
        local nodes = {
            row_text("BALATRO CO-OP / LAN", 0.5),
            row_text("ALPHA " .. C.MOD_VERSION .. " / " .. C.PROTOCOL_VERSION, 0.25),
            bound_text("status"),
        }
        local function button(label, callback, colour)
            nodes[#nodes + 1] = UIBox_button({
                label = { tr(label) },
                button = callback,
                minw = 6,
                minh = 0.5,
                scale = 0.35,
                colour = colour or G.C.BLUE,
            })
        end
        local function address_panel(hosting)
            if lan.selected then
                if hosting then
                    nodes[#nodes + 1] = {
                        n = G.UIT.R, config = { align = "cm", padding = 0.05 }, nodes = {
                            { n = G.UIT.T, config = { text = lan.selected .. ":" .. C.runtime.port,
                                scale = 0.35, colour = G.C.UI.TEXT_LIGHT } },
                            UIBox_button({ label = { tr("Copy IP") }, button = "coop_copy_ip",
                                minw = 1.8, minh = 0.42, scale = 0.28, colour = G.C.BLUE, col = true }),
                        },
                    }
                else
                    nodes[#nodes + 1] = row_text("Your LAN IP: " .. lan.selected, 0.35)
                    nodes[#nodes + 1] = row_text("If you create a room, the other player enters this IP.", 0.23)
                end
                if not hosting then button("Copy IP", "coop_copy_ip") end
            else
                nodes[#nodes + 1] = row_text("Your LAN IP: " .. (#lan.entries > 0 and "choose an address" or "not detected"), 0.32)
                if hosting then nodes[#nodes + 1] = row_text("TCP " .. C.runtime.port, 0.3) end
            end
            if #lan.entries > 1 or (not lan.primary and #lan.entries > 0) then
                button("Show all addresses", "coop_addresses", G.C.GREY)
            elseif #lan.entries == 0 then
                nodes[#nodes + 1] = row_text("Check your Wi-Fi / Ethernet connection.", 0.25)
                button("Refresh IP", "coop_refresh_ip", G.C.GREY)
            end
        end
        button("Environment check", "coop_environment", G.C.GREY)
        if not healthy then
            nodes[#nodes + 1] = row_text("Co-op unavailable. Open Environment check to resolve dependencies.", 0.23)
        elseif C.state.room.session_ended then
            if not C.state.room.room_server and #l.ip > 0 then
                button("Return to the private server lobby", "coop_recover_lobby", G.C.GREEN)
            end
            button("Leave room", "coop_leave", G.C.GREY)
        elseif C.state.room.connecting then
            button("Cancel connection", "coop_cancel_connect", G.C.GREY)
        elseif not C.state.room.tcp and C.state.room.lobby_launched then
            -- Mid-run disconnect: allow seamless reconnect to host without leaving run!
            nodes[#nodes + 1] = create_text_input({
                ref_table = l,
                ref_value = "ip",
                coop_ipv4 = true,
                extended_corpus = true,
                max_length = 21,
                w = 5,
                prompt_text = tr("Host IP or IP:port"),
            })
            nodes[#nodes + 1] = {
                n = G.UIT.R,
                config = { align = "cm", padding = 0.04 },
                nodes = {
                    UIBox_button({ label = { tr("Keypad") }, button = "coop_keypad", minw = 1.9, minh = 0.42, scale = 0.28, colour = G.C.ORANGE, col = true }),
                    UIBox_button({ label = { tr("Paste IP") }, button = "coop_paste_ip", minw = 2.0, minh = 0.42, scale = 0.28, colour = G.C.GREY, col = true }),
                    UIBox_button({ label = { tr("Clear") }, button = "coop_clear_ip", minw = 1.4, minh = 0.42, scale = 0.28, colour = G.C.GREY, col = true }),
                },
            }
            button("Reconnect", "coop_reconnect", G.C.GREEN)
            button("Check co-op save", "coop_save", G.C.BLUE)
            button("Leave room", "coop_leave", G.C.GREY)
        elseif not C.state.room.tcp then
            address_panel(false)
            local has_save, save_data = C.has_coop_save()
            if has_save and save_data then
                local summary = C.is_zh()
                    and ("已有存档：底注 " .. tostring(save_data.ante or 1) .. " · 第 " .. tostring(save_data.round or 0) .. " 回合 (" .. tostring(save_data.saved_at or "") .. ")")
                    or ("Saved: Ante " .. tostring(save_data.ante or 1) .. " / Round " .. tostring(save_data.round or 0) .. " (" .. tostring(save_data.saved_at or "") .. ")")
                nodes[#nodes + 1] = row_text(summary, 0.23)
                nodes[#nodes + 1] = {
                    n = G.UIT.R,
                    config = { align = "cm", padding = 0.04 },
                    nodes = {
                        UIBox_button({ label = { tr("Create room") }, button = "coop_create", minw = 2.9, minh = 0.48, scale = 0.32, colour = G.C.GREEN, col = true }),
                        UIBox_button({ label = { tr("Resume saved room") }, button = "coop_create_resume", minw = 3.0, minh = 0.48, scale = 0.32, colour = G.C.ORANGE, col = true }),
                    },
                }
            else
                button("Create room", "coop_create", G.C.GREEN)
            end
            button("Co-op history", "coop_history", G.C.BLUE)
            nodes[#nodes + 1] = row_text("Join another player's room", 0.28)
            nodes[#nodes + 1] = row_text("LAN / public IPv4; optional :port", 0.23)
            nodes[#nodes + 1] = create_text_input({
                ref_table = l,
                ref_value = "ip",
                coop_ipv4 = true,
                extended_corpus = true,
                max_length = 21,
                w = 5,
                prompt_text = tr("Host IP or IP:port"),
            })
            nodes[#nodes + 1] = {
                n = G.UIT.R,
                config = { align = "cm", padding = 0.04 },
                nodes = {
                    UIBox_button({ label = { tr("Keypad") }, button = "coop_keypad", minw = 1.9, minh = 0.42, scale = 0.28, colour = G.C.ORANGE, col = true }),
                    UIBox_button({ label = { tr("Paste IP") }, button = "coop_paste_ip", minw = 2.0, minh = 0.42, scale = 0.28, colour = G.C.GREY, col = true }),
                    UIBox_button({ label = { tr("Clear") }, button = "coop_clear_ip", minw = 1.4, minh = 0.42, scale = 0.28, colour = G.C.GREY, col = true }),
                },
            }
            button("Join room", "coop_join")
        else
            if C.state.room.room_server then
                address_panel(true)
            end
            nodes[#nodes + 1] = bound_text("p1")
            nodes[#nodes + 1] = bound_text("p2")
            if not C.state.room.lobby_launched then
                if C.state.room.mod_profile_status == "MISMATCH" then
                    nodes[#nodes + 1] = row_text("Enabled Mods differ between players.", 0.26)
                end
                local offer = C.state.room.restore_offer
                if offer and offer[2] == "LEGACY" then
                    nodes[#nodes + 1] = row_text("Legacy saves may be out of sync.", 0.25)
                    nodes[#nodes + 1] = row_text("Confirm both saves before pressing Ready.", 0.25)
                end
                if offer and offer[2] == "SOLO" then
                    nodes[#nodes + 1] = row_text("Both players start with a copy of the solo save.", 0.25)
                end
                if not offer and C.state.room.player_id == 1 then
                    nodes[#nodes + 1] = {
                        n = G.UIT.R, config = { align = "cm", padding = 0.05 }, nodes = {
                            UIBox_button({ label = { tr("Resume co-op save") }, button = "coop_offer_resume",
                                minw = 3.7, minh = 0.5, scale = 0.31, colour = G.C.ORANGE, col = true }),
                            UIBox_button({ label = { tr("Import solo save") }, button = "coop_offer_solo",
                                minw = 3.7, minh = 0.5, scale = 0.31, colour = G.C.ORANGE, col = true }),
                        },
                    }
                end
                if not offer then
                    local keys, names = C.deck_options()
                    C.state.room.deck_keys = keys
                    local selected = 1
                    for i, k in ipairs(keys) do
                        if k == l.decks[C.state.room.player_id or 1] then
                            selected = i
                        end
                    end
                    nodes[#nodes + 1] = create_option_cycle({
                        label = tr("Your deck"),
                        options = names,
                        current_option = selected,
                        opt_callback = "coop_deck",
                        w = 6,
                        scale = 0.7,
                    })
                    if C.state.room.player_id == 1 then
                        local stake_opts = {
                            tr("White"), tr("Red"), tr("Green"), tr("Black"),
                            tr("Blue"), tr("Purple"), tr("Orange"), tr("Gold"),
                        }
                        nodes[#nodes + 1] = create_option_cycle({
                            label = tr("Stake / difficulty"),
                            options = stake_opts,
                            current_option = l.stake,
                            opt_callback = "coop_stake",
                            w = 6,
                            scale = 0.7,
                        })
                        if not (C.state.room.room_server and C.state.room.room_server.resume_save) then
                            nodes[#nodes + 1] = {
                                n = G.UIT.R,
                                config = { align = "cm", padding = 0.04 },
                                nodes = {
                                    create_text_input({
                                        ref_table = l,
                                        ref_value = "seed",
                                        coop_seed = true,
                                        extended_corpus = true,
                                        max_length = 16,
                                        w = 3.2,
                                        prompt_text = tr("Seed (optional)"),
                                    }),
                                    UIBox_button({ label = { tr("Paste Seed") }, button = "coop_paste_seed", minw = 1.6, minh = 0.42, scale = 0.26, colour = G.C.GREY, col = true }),
                                    UIBox_button({ label = { tr("Clear Seed") }, button = "coop_clear_seed", minw = 1.0, minh = 0.42, scale = 0.26, colour = G.C.GREY, col = true }),
                                },
                            }
                        end
                    else
                        nodes[#nodes + 1] = bound_text("difficulty")
                        nodes[#nodes + 1] = bound_text("seed_display")
                    end
                else
                    nodes[#nodes + 1] = bound_text("difficulty")
                    nodes[#nodes + 1] = bound_text("seed_display")
                end
                if offer and offer[2] == "SOLO" and not C.state.room.solo_confirmed then
                    nodes[#nodes + 1] = row_text("Copying the solo save to your partner...", 0.28)
                else
                    button("Ready / Cancel ready", "coop_ready", G.C.GREEN)
                    if C.state.room.player_id == 1 then
                        local start_lbl = offer and "Resume together" or "Start together"
                        button(start_lbl, "coop_launch", G.C.RED)
                    end
                end
            else
                button("Check co-op save", "coop_save", G.C.GREEN)
                if not C.state.room.room_server and C.state.room.cloud_checkpoint then
                    button("Recover from a shared checkpoint", "coop_recover", G.C.ORANGE)
                end
            end
            button("Leave room", "coop_leave", G.C.GREY)
        end
        G.FUNCS.overlay_menu({
            definition = create_UIBox_generic_options({
                back_func = "coop_close",
                contents = nodes,
            }),
        })
    end
    function C.show_ip_keypad()
        local l = C.state.room.lobby
        l.ip_display = (#l.ip > 0) and l.ip or tr("Enter Host IP or IP:port")
        local function krow(keys)
            local row = {}
            for _, item in ipairs(keys) do
                row[#row + 1] = UIBox_button({
                    label = { tr(item[1]) },
                    button = item[2],
                    minw = item[3] or 1.6,
                    minh = 0.55,
                    scale = 0.36,
                    colour = item[4] or G.C.BLUE,
                    col = true,
                })
            end
            return { n = G.UIT.R, config = { align = "cm", padding = 0.05 }, nodes = row }
        end
        local join_btn = C.state.room.lobby_launched and "coop_reconnect" or "coop_join"
        local join_lbl = C.state.room.lobby_launched and "Reconnect" or "Join room"
        local nodes = {
            row_text("ENTER HOST IP / PORT", 0.42),
            {
                n = G.UIT.R,
                config = { align = "cm", padding = 0.08, r = 0.1, minw = 5.4, colour = G.C.BLACK },
                nodes = {
                    {
                        n = G.UIT.T,
                        config = {
                            ref_table = l,
                            ref_value = "ip_display",
                            scale = 0.42,
                            colour = G.C.UI.TEXT_LIGHT,
                        },
                    },
                },
            },
            krow({ { "1", "coop_kp_1" }, { "2", "coop_kp_2" }, { "3", "coop_kp_3" } }),
            krow({ { "4", "coop_kp_4" }, { "5", "coop_kp_5" }, { "6", "coop_kp_6" } }),
            krow({ { "7", "coop_kp_7" }, { "8", "coop_kp_8" }, { "9", "coop_kp_9" } }),
            krow({ { ".", "coop_kp_dot", 1.6, G.C.ORANGE }, { "0", "coop_kp_0" }, { ":", "coop_kp_colon", 1.6, G.C.ORANGE } }),
            krow({
                { "Paste", "coop_kp_paste", 1.6, G.C.GREY },
                { "Del", "coop_kp_del", 1.6, G.C.RED },
                { "Clear", "coop_kp_clear", 1.6, G.C.GREY },
            }),
            UIBox_button({
                label = { tr(join_lbl) },
                button = join_btn,
                minw = 5.2,
                minh = 0.55,
                scale = 0.38,
                colour = G.C.GREEN,
            }),
        }
        G.FUNCS.overlay_menu({
            definition = create_UIBox_generic_options({
                back_func = "coop_lobby",
                contents = nodes,
            }),
        })
    end
    function C.show_lan_addresses()
        local lan = C.lan.refresh()
        local labels = { tr("Choose your shared LAN") }
        local selected = 1
        for i, entry in ipairs(lan.entries) do
            labels[#labels + 1] = entry.ip .. " (" .. entry.label .. ")"
            if entry.ip == lan.selected then selected = i + 1 end
        end
        local nodes = {
            row_text("LAN addresses", 0.45),
            row_text("Choose the network shared with the other player.", 0.26),
            create_option_cycle({label = tr("Your LAN IP"), options = labels, current_option = selected,
                opt_callback = "coop_address_choice", w = 6, scale = 0.7}),
            UIBox_button({label = { tr("Refresh IP") }, button = "coop_refresh_addresses", minw = 6}),
        }
        G.FUNCS.overlay_menu({definition = create_UIBox_generic_options({back_func = "coop_lobby", contents = nodes})})
    end
    function C.install_lobby()
        if not G or not G.FUNCS then
            return
        end
        if G.FUNCS.text_input_key and G.FUNCS.text_input_key ~= C.hooks.ip_input_wrapper then
            local original = G.FUNCS.text_input_key
            C.hooks.ip_input_wrapper = function(args)
                local hook = G.CONTROLLER and G.CONTROLLER.text_input_hook
                local config = hook and hook.config and hook.config.ref_table
                if not config or (not config.coop_ipv4 and not config.coop_seed) then
                    return original(args)
                end
                local key = args and args.key or ""
                if config.coop_seed then
                    key = key:match("^kp(%d)$") or key
                    if key:match("^[a-zA-Z0-9]$") then
                        local ch = key:upper()
                        local text = config.text
                        TRANSPOSE_TEXT_INPUT(0)
                        if #text.ref_table[text.ref_value] < config.max_length then
                            MODIFY_TEXT_INPUT({ letter = ch, text_table = text, pos = text.current_position + 1 })
                            TRANSPOSE_TEXT_INPUT(1)
                            C.send_message("LOBBY_SEED|" .. tostring(C.state.room.lobby.seed or ""))
                        end
                        return
                    end
                    if key == "backspace" or key == "delete" or key == "left" or key == "right" or key == "return" then
                        local res = original(args)
                        C.send_message("LOBBY_SEED|" .. tostring(C.state.room.lobby.seed or ""))
                        return res
                    end
                    return
                end
                key = key:match("^kp(%d)$") or key
                if key == "kp." or key == "kpdecimal" or key == "period" then
                    key = "."
                end
                if key == "colon" or ((key == ";" or key == "semicolon")
                    and love.keyboard and love.keyboard.isDown("lshift", "rshift")) then
                    key = ":"
                end
                if key:match("^[0-9.:]$") then
                    -- Native seed entry turns 0 into O; insert IPv4/port characters directly.
                    local text = config.text
                    TRANSPOSE_TEXT_INPUT(0)
                    if #text.ref_table[text.ref_value] < config.max_length then
                        MODIFY_TEXT_INPUT({ letter = key, text_table = text, pos = text.current_position + 1 })
                        TRANSPOSE_TEXT_INPUT(1)
                    end
                    return
                end
                if
                    key == "backspace"
                    or key == "delete"
                    or key == "left"
                    or key == "right"
                    or key == "return"
                then
                    return original(args)
                end
            end
            G.FUNCS.text_input_key = C.hooks.ip_input_wrapper
        end
        if love and (not C.hooks.textinput_wrapper or love.textinput ~= C.hooks.textinput_wrapper) then
            local original_ti = love.textinput
            C.hooks.textinput_wrapper = function(text)
                if C.mod_center and C.mod_center.insert_search_text
                    and C.mod_center.insert_search_text(text)
                then
                    return
                end
                local hook = G.CONTROLLER and G.CONTROLLER.text_input_hook
                local config = hook and hook.config and hook.config.ref_table
                if config and (config.coop_ipv4 or config.coop_seed) and type(text) == "string" then
                    local pat = config.coop_seed and "[a-zA-Z0-9]" or "[0-9.:]"
                    for ch in text:gmatch(pat) do
                        if G.FUNCS and G.FUNCS.text_input_key then
                            G.FUNCS.text_input_key({ key = ch })
                        end
                    end
                    return
                end
                if original_ti then
                    return original_ti(text)
                end
            end
            love.textinput = C.hooks.textinput_wrapper
        end
        if G.FUNCS.go_to_menu and G.FUNCS.go_to_menu ~= C.hooks.menu_exit_wrapper then
            local original = G.FUNCS.go_to_menu
            C.hooks.menu_exit_wrapper = function(...)
                if C.state.room.lobby_launched or C.state.room.tcp or C.state.room.room_server then
                    C.leave_room()
                end
                return original(...)
            end
            G.FUNCS.go_to_menu = C.hooks.menu_exit_wrapper
        end
        G.FUNCS.coop_inspect = function()
            C.show_opponent_info()
        end
        G.FUNCS.coop_stats = function()
            if C.show_coop_stats then
                C.show_coop_stats()
            end
        end
        G.FUNCS.coop_export_html = function(e)
            local view = e.config.ref_table
            local ok, status = pcall(C.export_coop_report, view.outcome, view.record)
            if not ok then
                C.log.info("Unable to export the co-op report")
                status = C.report_text("Report could not be saved")
            end
            C.show_coop_stats(view.outcome, view.record, view.back, status)
        end
        G.FUNCS.coop_result_stats = function()
            C.show_coop_stats(C.state.room.result_outcome, nil, "coop_result_back")
        end
        G.FUNCS.coop_result_back = function()
            local room = C.state.room
            room.result_overlay_return = true
            local definition = room.result_definition()
            room.result_overlay_return = nil
            G.FUNCS.overlay_menu({ definition = definition, config = { no_esc = true } })
        end
        G.FUNCS.coop_history = function() C.show_coop_history(1) end
        G.FUNCS.coop_history_page = function(e) C.show_coop_history(e.config.ref_table.page) end
        G.FUNCS.coop_history_entry = function(e)
            local data = e.config.ref_table
            C.show_coop_stats(data.outcome, data, "coop_history_back")
        end
        G.FUNCS.coop_history_back = function() C.show_coop_history(C.state.ui.history_page or 1) end
        G.FUNCS.coop_paste_seed = function()
            local text = (G.F_LOCAL_CLIPBOARD and G.CLIPBOARD) or (love.system and love.system.getClipboardText and love.system.getClipboardText()) or ""
            local cleaned = tostring(text):upper():gsub("[^A-Z0-9]", ""):sub(1, 16)
            if #cleaned > 0 then
                C.state.room.lobby.seed = cleaned
                C.send_message("LOBBY_SEED|" .. cleaned)
            else
                C.state.room.lobby.status = tr("Clipboard has no valid seed.")
            end
            if G.CONTROLLER then G.CONTROLLER.text_input_hook = nil end
            C.show_lobby()
        end
        G.FUNCS.coop_clear_seed = function()
            C.state.room.lobby.seed = ""
            C.send_message("LOBBY_SEED|")
            if G.CONTROLLER then G.CONTROLLER.text_input_hook = nil end
            C.show_lobby()
        end
        G.FUNCS.coop_info_prev = function()
            C.state.ui.opponent_page = math.max(1, (C.state.ui.opponent_page or 1) - 1)
            C.state.ui.opponent_popup_revision = nil
        end
        G.FUNCS.coop_info_next = function()
            C.state.ui.opponent_page = (C.state.ui.opponent_page or 1) + 1
            C.state.ui.opponent_popup_revision = nil
        end
        G.FUNCS.coop_copy_ip = function()
            local lan = C.state.ui.lan
            if lan and lan.selected and love.system and love.system.setClipboardText then
                love.system.setClipboardText(lan.selected)
                C.state.room.lobby.status = tr("Your LAN IP copied. Share it when hosting.")
            end
        end
        local function update_ip_display()
            local l = C.state.room.lobby
            l.ip_display = (#l.ip > 0) and l.ip or tr("Enter Host IP or IP:port")
        end
        local function append_ip_char(ch)
            local l = C.state.room.lobby
            if #l.ip < 21 then
                l.ip = l.ip .. ch
                update_ip_display()
            end
        end
        G.FUNCS.coop_keypad = function()
            if G.CONTROLLER then G.CONTROLLER.text_input_hook = nil end
            C.show_ip_keypad()
        end
        for d = 0, 9 do
            local digit = tostring(d)
            G.FUNCS["coop_kp_" .. digit] = function() append_ip_char(digit) end
        end
        G.FUNCS.coop_kp_dot = function() append_ip_char(".") end
        G.FUNCS.coop_kp_colon = function() append_ip_char(":") end
        G.FUNCS.coop_kp_del = function()
            local l = C.state.room.lobby
            if #l.ip > 0 then
                l.ip = l.ip:sub(1, -2)
                update_ip_display()
            end
        end
        G.FUNCS.coop_kp_clear = function()
            C.state.room.lobby.ip = ""
            update_ip_display()
        end
        G.FUNCS.coop_kp_paste = function()
            local text = (G.F_LOCAL_CLIPBOARD and G.CLIPBOARD) or (love.system and love.system.getClipboardText and love.system.getClipboardText()) or ""
            local cleaned = tostring(text):gsub("%s+", ""):gsub("[^0-9.:]", ""):sub(1, 21)
            if #cleaned > 0 then
                C.state.room.lobby.ip = cleaned
                C.state.room.lobby.status = tr("Pasted IP: " .. cleaned)
            else
                C.state.room.lobby.status = tr("Clipboard has no IPv4 address.")
            end
            update_ip_display()
        end
        G.FUNCS.coop_clear_ip = function()
            C.state.room.lobby.ip = ""
            update_ip_display()
            if G.CONTROLLER then G.CONTROLLER.text_input_hook = nil end
            C.show_lobby()
        end
        G.FUNCS.coop_paste_ip = function()
            local text = (G.F_LOCAL_CLIPBOARD and G.CLIPBOARD) or (love.system and love.system.getClipboardText and love.system.getClipboardText()) or ""
            local cleaned = tostring(text):gsub("%s+", ""):gsub("[^0-9.:]", ""):sub(1, 21)
            if #cleaned > 0 then
                C.state.room.lobby.ip = cleaned
                C.state.room.lobby.status = tr("Pasted IP: " .. cleaned)
            else
                C.state.room.lobby.status = tr("Clipboard has no IPv4 address.")
            end
            update_ip_display()
            if G.CONTROLLER then G.CONTROLLER.text_input_hook = nil end
            C.show_lobby()
        end
        G.FUNCS.coop_addresses = C.show_lan_addresses
        G.FUNCS.coop_address_choice = function(args)
            local lan = C.state.ui.lan
            local entry = lan and lan.entries[args.to_key - 1]
            if entry then
                lan.selected, lan.manual = entry.ip, true
                C.state.room.host_address = entry.ip
                C.show_lobby()
            end
        end
        G.FUNCS.coop_refresh_ip = function()
            C.lan.refresh(true)
            C.show_lobby()
        end
        G.FUNCS.coop_refresh_addresses = function()
            C.lan.refresh(true)
            C.show_lan_addresses()
        end
        G.FUNCS.coop_diagnostics = function()
            C.runtime.copy_diagnostics()
        end
        G.FUNCS.coop_environment = function()
            C.runtime.check()
            local rows = { row_text("Environment check", 0.45) }
            for _, line in ipairs(C.runtime.report) do
                rows[#rows + 1] = row_text(line, 0.27)
            end
            for _, line in ipairs(C.runtime.issues) do
                rows[#rows + 1] = row_text(line, 0.22)
            end
            if C.runtime.ready then rows[#rows + 1] = row_text("Ready for LAN co-op", 0.3) end
            rows[#rows + 1] = UIBox_button({ label = { tr("Copy diagnostics") }, button = "coop_diagnostics", minw = 5 })
            G.FUNCS.overlay_menu({definition = create_UIBox_generic_options({
                back_func = "coop_lobby", contents = rows,
            })})
        end
        G.FUNCS.coop_lobby = function()
            if not C.state.ui.environment_seen then
                C.state.ui.environment_seen = true
                G.FUNCS.coop_environment()
                return
            end
            C.show_lobby()
        end
        G.FUNCS.coop_close = function()
            if C.state.room.session_ended then return G.FUNCS.coop_leave() end
            C.state.ui.lobby_open = false
            G.FUNCS.exit_overlay_menu()
        end
        G.FUNCS.coop_create = function()
            C.leave_room()
            if not C.runtime.check() then
                C.connection_error("NETWORK_ERROR")
                C.show_lobby()
                return
            end
            local server, err = C.Room.new(C.runtime.port)
            if not server then
                C.state.room.lobby.status = tr("Port 22122 unavailable: close the old server")
                C.show_lobby()
                return
            end
            C.state.room.room_server = server
            C.lan.refresh(true)
            if not C.connect_room("127.0.0.1") then
                server:close()
                C.state.room.room_server = nil
            end
            C.show_lobby()
        end
        local function create_resume(confirm_legacy)
            local has_save, save_data = C.has_coop_save()
            if not has_save or not save_data then
                C.state.room.lobby.status = tr("No saved co-op run found.")
                C.show_lobby()
                return
            end
            if save_data.legacy and not confirm_legacy then
                G.FUNCS.overlay_menu({ definition = create_UIBox_generic_options({
                    back_func = "coop_lobby", contents = {
                        row_text("Legacy saves may be out of sync.", 0.31),
                        row_text("Confirm both saves before pressing Ready.", 0.26),
                        UIBox_button({ label = { tr("Load legacy save") }, button = "coop_confirm_legacy", minw = 5 }),
                    },
                }) })
                return
            end
            C.leave_room()
            if not C.runtime.check() then
                C.connection_error("NETWORK_ERROR")
                C.show_lobby()
                return
            end
            local server, err = C.Room.new(C.runtime.port, save_data)
            if not server then
                C.state.room.lobby.status = tr("Port 22122 unavailable: close the old server")
                C.show_lobby()
                return
            end
            C.state.room.room_server = server
            C.lan.refresh(true)
            if not C.connect_room("127.0.0.1") then
                server:close()
                C.state.room.room_server = nil
            end
            C.show_lobby()
        end
        G.FUNCS.coop_offer_resume = function() C.send_restore_offer(false) end
        G.FUNCS.coop_offer_solo = function() C.send_restore_offer(true) end
        G.FUNCS.coop_create_resume = function() create_resume(false) end
        G.FUNCS.coop_confirm_legacy = function() create_resume(true) end
        G.FUNCS.coop_join = function()
            C.leave_room()
            local room = C.state.room
            room.recovery_slot = C.cloud_recovery_slot(room.lobby.ip)
            C.connect_room(room.lobby.ip)
            C.show_lobby()
        end
        G.FUNCS.coop_recover = function()
            local ante, phase = C.cloud_checkpoint_position()
            local kind = phase and phase:match("^BLIND:%d+:(%a+)$")
            local phase_labels = { Small = "Small Blind selection", Big = "Big Blind selection", Boss = "Boss Blind selection" }
            local stage = phase == "EVAL" and "Round settlement" or phase_labels[kind]
            local position = ante and stage and string.format(tr("Restore to Ante %d · %s"), ante, tr(stage))
                or tr("Restore to the last shared checkpoint")
            G.FUNCS.overlay_menu({ definition = create_UIBox_generic_options({
                back_func = "coop_lobby", contents = {
                    row_text(position, 0.36),
                    row_text("Progress since the shared checkpoint will be lost.", 0.3),
                    UIBox_button({
                        label = { tr("Confirm recovery") }, button = "coop_confirm_recovery",
                        minw = 4, minh = 0.5, colour = G.C.ORANGE,
                    }),
                },
            }) })
        end
        G.FUNCS.coop_confirm_recovery = function()
            local room = C.state.room
            if room.cloud_checkpoint and room.lobby_launch then
                C.send_message("COOP_RECOVER|" .. room.lobby_launch.run_id)
            end
        end
        G.FUNCS.coop_recover_lobby = function()
            local room = C.state.room
            local slot = room.lobby_launch and room.lobby_launch.player_id or room.recovery_slot or room.player_id
            C.leave_room()
            room.recovery_slot = slot
            C.connect_room(C.state.room.lobby.ip)
            C.show_lobby()
        end
        G.FUNCS.coop_reconnect = function()
            C.disconnect_transport()
            C.connect_room(C.state.room.lobby.ip)
            C.show_lobby()
        end
        G.FUNCS.coop_cancel_connect = function()
            C.disconnect_transport()
            C.state.room.lobby.status = tr("Disconnected")
            C.show_lobby()
        end
        G.FUNCS.coop_save = function()
            C.save_coop_session()
            C.show_lobby()
        end
        G.FUNCS.coop_leave = function()
            local in_run = G.STAGE == G.STAGES.RUN
            C.leave_room()
            if in_run then
                C.state.ui.lobby_open = false
                G.FUNCS.exit_overlay_menu()
                G.FUNCS.go_to_menu()
            else
                C.show_lobby()
            end
        end
        G.FUNCS.coop_deck = function(args)
            C.send_message("LOBBY_DECK|" .. C.state.room.deck_keys[args.to_key])
        end
        G.FUNCS.coop_stake = function(args)
            C.send_message("LOBBY_STAKE|" .. args.to_key)
        end
        local function can_ready_mods()
            local room = C.state.room
            if (C.mod_center and C.mod_center.pending()) or room.mod_profile_status == "MISMATCH"
                or (C.mod_profile and C.mod_profile() ~= "-" and room.mod_profile_status ~= "MATCH")
            then
                C.connection_error("MOD_PROFILE_MISMATCH")
                C.show_lobby()
                return false
            end
            return true
        end
        G.FUNCS.coop_ready = function()
            local id = C.state.room.player_id
            if not id then return end
            local ready = not C.state.room.lobby.ready[id]
            if ready and not can_ready_mods() then return end
            local offer = C.state.room.restore_offer
            if ready and offer and not C.can_resume_room(offer) then
                C.connection_error("CHECKPOINT_MISMATCH")
                C.show_lobby()
                return
            end
            C.send_message("LOBBY_READY|" .. (ready and "1" or "0") .. (offer and "|MATCH" or ""))
        end
        G.FUNCS.coop_launch = function()
            if not can_ready_mods() then return end
            C.send_message("LOBBY_START")
        end
        if create_UIBox_options and create_UIBox_options ~= C.hooks.options_wrapper then
            local original = create_UIBox_options
            C.hooks.options_wrapper = function(...)
                local definition = original(...)
                if (C.state.room.tcp or C.state.room.lobby_launched) and definition.nodes then
                    table.insert(
                        definition.nodes,
                        UIBox_button({
                            label = { tr("CO-OP ROOM") },
                            button = "coop_lobby",
                            minw = 3,
                            minh = 0.5,
                            scale = 0.3,
                        })
                    )
                    if G.STAGE == G.STAGES.RUN then
                        table.insert(
                            definition.nodes,
                            UIBox_button({
                                label = { tr("VIEW PARTNER") },
                                button = "coop_inspect",
                                minw = 3,
                                minh = 0.5,
                                scale = 0.3,
                            })
                        )
                        table.insert(
                            definition.nodes,
                            UIBox_button({
                                label = { tr("CO-OP STATS") },
                                button = "coop_stats",
                                minw = 3,
                                minh = 0.5,
                                scale = 0.3,
                            })
                        )
                    end
                end
                return definition
            end
            create_UIBox_options = C.hooks.options_wrapper
        end
        if create_UIBox_main_menu_buttons and create_UIBox_main_menu_buttons ~= C.hooks.menu_wrapper then
            local original = create_UIBox_main_menu_buttons
            C.hooks.menu_wrapper = function(...)
                local definition = original(...)
                local column = definition.nodes and definition.nodes[1]
                if column and column.nodes then
                    table.insert(
                        column.nodes,
                        1,
                        UIBox_button({ label = { tr("CO-OP / LAN") }, button = "coop_lobby",
                            colour = G.C.GREEN, minw = 6, minh = 0.6, scale = 0.4 })
                    )
                end
                return definition
            end
            create_UIBox_main_menu_buttons = C.hooks.menu_wrapper
        end
    end
    local function handle(message)
        local p = split(message)
        local k = p[1]
        local l = C.state.room.lobby
        if k == "MOD_PROFILE_CHECK" then
            C.state.room.mod_profile_status = p[2]
            C.state.ui.refresh_lobby = true
            return true
        end
        if k == "ROOM_ERROR" then
            C.connection_error(p[2] or "NETWORK_ERROR")
            if not C.state.room.restore_offer then C.clear_solo_transfer() end
            if p[2] == "PROTOCOL_MISMATCH" or p[2] == "VERSION_MISMATCH" or p[2] == "ROOM_FULL" then
                C.disconnect_transport()
            end
            return true
        end
        if k == "PLAYER_SLOT" then
            C.state.room.player_id = tonumber(p[2])
            return true
        end
        if k == "ROOM_KEY" then
            C.state.room.recovery_slot = nil
            C.state.room.reconnect_key = p[2]
            return true
        end
        if k == "ROOM_RESTORE" then
            if p[2] == "NONE" then
                C.state.room.restore_offer = nil
                C.clear_solo_transfer()
            else
                C.state.room.restore_offer = p
                C.state.room.connection_error = nil
            end
            C.state.ui.refresh_lobby = true
            return true
        end
        if k == "ROOM_ENDED" then
            C.state.room.session_ended = true
            C.stop_auto_reconnect(false)
            C.disconnect_transport()
            l.status = tr(p[2] or "This co-op room has ended.")
            C.state.room.restore_offer = nil
            G.SETTINGS.paused = true
            C.show_lobby()
            return true
        end
        if k == "PEER_LEFT" then
            if C.state.room.session_ended or C.state.game.pending_shared_loss or G.STATE == G.STATES.GAME_OVER then return true end
            if C.state.room.lobby_launched then
                l.status = tr("Other player disconnected. Leave room to restart.")
                C.state.room.peer_disconnected = true
                G.SETTINGS.paused = true
                C.show_lobby()
            else
                C.state.room.peer_disconnected = false
                l.ready = { false, false }
                C.state.ui.refresh_lobby = true
            end
            return true
        end
        if k == "PEER_REJOINED" then
            if C.state.room.session_ended then return true end
            C.state.room.peer_disconnected = false
            C.state.game.last_meta = nil
            l.status = tr("Partner reconnected! Resuming run...")
            if C.state.room.lobby_launched then
                if G.SETTINGS then G.SETTINGS.paused = false end
                if C.state.ui.lobby_open and G.OVERLAY_MENU and G.FUNCS and G.FUNCS.exit_overlay_menu then
                    C.state.ui.lobby_open = false
                    G.FUNCS.exit_overlay_menu()
                end
            end
            return true
        end
        if k == "COOP_PONG" then
            return true
        end
        if k == "LOBBY_SEED" then
            local s = tostring(p[2] or "")
            l.seed = s
            l.seed_display = tr("Shared Seed") .. ": " .. (#s > 0 and s or tr("Random Seed"))
            return true
        end
        if k == "COOP_CHECKPOINT_CONFIRMED" then
            local room = C.state.room
            if room.lobby_launch and room.lobby_launch.run_id == p[2] and C.keep_cloud_checkpoint(p[2], p[3]) then
                room.cloud_checkpoint = p[3]
                C.state.ui.refresh_lobby = true
            end
            return true
        end
        if k == "COOP_CHECKPOINT" then
            C.queue_coop_checkpoint(p)
            return true
        end
        if k == "REJOIN_STATE" then
            return C.apply_session_state(p, false)
        end
        if k == "LOBBY_RESUME" then
            return C.apply_session_state(p, true)
        end
        if k == "LOBBY_STATE" then
            l.stake = tonumber(p[2]) or 1
            l.decks = { p[3], p[4] }
            l.ready = { p[5] == "1", p[6] == "1" }
            if p[8] == "0" then
                C.state.room.peer_disconnected = false
            end
            l.difficulty = tr("Stake: " .. l.stake)
            local function name(key)
                if G.P_CENTERS[key] then
                    return localize({ type = "name_text", set = "Back", key = key })
                end
                return key
            end
            local r_yes = C.is_zh() and " [已准备]" or " [READY]"
            local r_no = C.is_zh() and " [未准备]" or " [NOT READY]"
            local p2_wait = C.is_zh() and "P2：等待队友加入…" or "P2: waiting for player"
            l.p1 = "P1: " .. name(p[3]) .. (l.ready[1] and r_yes or r_no)
            l.p2 = p[7] == "1" and ("P2: " .. name(p[4]) .. (l.ready[2] and r_yes or r_no)) or p2_wait
            if not C.state.room.peer_disconnected then
                if C.state.room.player_id == 1 then
                    local msg = (C.state.room.room_server and C.state.room.room_server.resume_save)
                        and "Saved room created. Waiting for both players to be ready."
                        or "Room created. Waiting for both players to be ready."
                    l.status = tr(msg)
                else
                    l.status = tr("Joined " .. l.ip)
                end
            end
            return true
        end
        if k == "LOBBY_LAUNCH" then
            local id = C.state.room.player_id
            local deck = p[id == 1 and 4 or 5]
            if not G.P_CENTERS[deck] then
                l.status = "Missing deck: " .. tostring(deck)
                return true
            end
            C.state.room.lobby_launch = {
                stake = tonumber(p[2]),
                seed = p[3],
                deck = deck,
                decks = { p[4], p[5] },
                pending_start = true, run_id = p[6], player_id = id,
            }
            C.state.report_rounds = {}
            C.state.room.lobby_launched = true
            C.state.room.peer_disconnected = false
            C.state.ui.lobby_open = false
            C.state.game.last_meta = nil
            if G.OVERLAY_MENU then
                G.FUNCS.exit_overlay_menu()
            end
            G.FUNCS.start_run(nil, { stake = tonumber(p[2]), seed = p[3] })
            return true
        end
        if k == "PLAYER_META" then
            local id = tonumber(p[2])
            if id ~= 1 and id ~= 2 then
                return true
            end
            if p[3] == "ACH" then
                if id ~= C.state.room.player_id and C.apply_remote_achievement then
                    C.apply_remote_achievement(p[4], id)
                end
                return true
            end
            if p[3] == "BOSS_REROLL" then
                if
                    C.state.room.player_id == 1
                    and id ~= 1
                    and p[4]
                    and p[4]:match("^%d+$")
                    and p[5]
                    and p[5]:match("^bl_[%w_]+$")
                then
                    C.state.game.pending_remote_boss_reroll = {
                        ante = tonumber(p[4]),
                        boss = p[5],
                    }
                end
                return true
            end
            local money = finite(p[3])
            if not money then
                return true
            end
            C.state.game.players[id] = C.state.game.players[id] or {}
            local data = C.state.game.players[id]
            data.dollars = money
            data.jokers = {}
            for item in (p[4] or ""):gmatch("[^,]+") do
                local key, edition = item:match("^([%w_]+)~([%w_]*)$")
                if key then
                    data.jokers[#data.jokers + 1] = { key = key, edition = edition }
                end
                if #data.jokers >= 40 then
                    break
                end
            end
            data.consumables = {}
            for item in (p[5] or ""):gmatch("[^,]+") do
                local key, edition = item:match("^([%w_]+)~([%w_]*)$")
                if key then
                    data.consumables[#data.consumables + 1] = { key = key, edition = edition }
                end
                if #data.consumables >= 40 then
                    break
                end
            end
            data.meta_revision = message
            return true
        end
        return false
    end

    C.protocol.register(
        "client",
        { "MOD_PROFILE_CHECK", "COOP_PONG", "COOP_CHECKPOINT", "COOP_CHECKPOINT_CONFIRMED", "ROOM_RESTORE", "ROOM_ENDED", "PLAYER_SLOT", "ROOM_KEY", "LOBBY_LAUNCH", "LOBBY_RESUME", "LOBBY_SEED", "LOBBY_STATE", "PEER_LEFT", "PEER_REJOINED", "PLAYER_META", "REJOIN_STATE", "ROOM_ERROR" },
        handle
    )
end
