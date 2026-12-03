local function new_env(player_id)
    local sent = {}
    local C = {
        MOD_VERSION = "0.4.0",
        WIRE_VERSION = "0.4.0",
        PROTOCOL_VERSION = "BCOOP_3",
        Room = {},
        log = { debug = function() end, info = function() end, warn = function() end, error = function() end },
        hooks = {},
        state = {
            room = {
                player_id = player_id,
                tcp = true,
                lobby_launched = true,
            },
            game = {
                players = { [1] = {}, [2] = {} },
                blind_ready = { [1] = "NONE", [2] = "NONE" },
                shop_ready = { [1] = "NONE", [2] = "NONE" },
            },
            ui = {},
            market = nil,
        },
        sent = sent,
    }
    function C.send_message(msg)
        sent[#sent + 1] = msg
        return true
    end
    function C.refresh_blind_select_ui()
        if G.CONTROLLER and G.CONTROLLER.locks and G.CONTROLLER.locks.boss_reroll then
            return false
        end
        C.ui_refreshes = (C.ui_refreshes or 0) + 1
        return true
    end
    assert(loadfile("Mods/BalatroCoop/src/protocol.lua"))()(C)
    assert(loadfile("Mods/BalatroCoop/src/round.lua"))()(C)
    assert(loadfile("Mods/BalatroCoop/src/client_round.lua"))()(C)
    return C
end

local function make_g(boss_key)
    local selected = 0
    local button = { config = {} }
    local opts_boss = {
        get_UIE_by_ID = function(_, id)
            if id == "select_blind_button" then
                return button
            end
        end,
    }
    G = {
        STATES = {
            BLIND_SELECT = 7,
            DRAW_TO_HAND = 1,
            SELECTING_HAND = 2,
            HAND_PLAYED = 3,
            NEW_ROUND = 4,
            SHOP = 5,
        },
        STATE = 7,
        CONTROLLER = { locks = {} },
        blind_select = true,
        blind_select_opts = { boss = opts_boss },
        FUNCS = {
            select_blind = function()
                selected = selected + 1
            end,
            skip_blind = function() end,
            toggle_shop = function() end,
            reroll_boss = function()
                G.GAME.round_resets.blind_choices.Boss = "bl_wheel"
            end,
        },
        GAME = {
            blind_on_deck = "Boss",
            round_resets = {
                ante = 2,
                blind_choices = { Small = "bl_small", Big = "bl_big", Boss = boss_key },
                blind_tags = { Small = "tag_uncommon", Big = "tag_rare" },
            },
        },
    }
    return function()
        return selected
    end
end

love = { timer = { getTime = function() return 0 end } }

-- 1. Host rerolling Boss updates BLIND_FOCUS and lets Host commit & enter.
do
    local get_selected = make_g("bl_hook")
    local host = new_env(1)
    host.install_action_hooks()
    host.update_run_sync()
    assert(host.sent[#host.sent] == "BLIND_FOCUS|2|Boss|bl_hook", "expected initial BLIND_FOCUS")

    -- Simulate P1 clicking Ready then rerolling Boss
    host.toggle_blind_ready("SELECT", { config = {} })
    assert(host.state.game.blind_ready[1] == "SELECT")
    G.FUNCS.reroll_boss()
    assert(host.state.game.blind_ready[1] == "NONE", "reroll should clear local ready vote")

    host.update_run_sync()
    local saw_setup, saw_focus = false, false
    for _, msg in ipairs(host.sent) do
        if msg == "BLIND_SETUP|2|bl_small|bl_big|bl_wheel|tag_uncommon|tag_rare" then
            saw_setup = true
        elseif msg == "BLIND_FOCUS|2|Boss|bl_wheel" then
            saw_focus = true
        end
    end
    assert(saw_setup, "expected BLIND_SETUP with rerolled boss")
    assert(saw_focus, "expected BLIND_FOCUS with rerolled boss")

    -- Server commits bl_wheel; Host enters cleanly
    host.handle_message("ACTION_COMMIT|BLIND|2|Boss|bl_wheel|SELECT")
    host.update_ready_commit()
    assert(get_selected() == 1, "host should enter match after boss reroll")
end

-- 2. Host race-condition safety: even if ACTION_COMMIT arrives with old key, Host aligns instead of deadlocking.
do
    local get_selected = make_g("bl_wheel")
    local host = new_env(1)
    host.install_action_hooks()
    host.handle_message("ACTION_COMMIT|BLIND|2|Boss|bl_hook|SELECT")
    G.CONTROLLER.locks.boss_reroll = true
    host.update_ready_commit()
    assert(get_selected() == 0, "must wait while boss_reroll lock is active")
    G.CONTROLLER.locks.boss_reroll = nil
    host.update_ready_commit()
    assert(G.GAME.round_resets.blind_choices.Boss == "bl_hook", "host should align to committed boss key")
    assert(get_selected() == 1, "host must not deadlock on mismatched action key")
end

-- 3. Client (P2) rerolling Boss sends BOSS_REROLL, and Host applies it and re-syncs BLIND_FOCUS.
do
    local get_selected_p2 = make_g("bl_hook")
    local client = new_env(2)
    client.install_action_hooks()
    G.FUNCS.reroll_boss()
    client.update_run_sync()
    local sent_reroll = false
    for _, msg in ipairs(client.sent) do
        if msg == "BOSS_REROLL|2|bl_wheel" then
            sent_reroll = true
        end
    end
    assert(sent_reroll, "client should send BOSS_REROLL after manual reroll")
    assert(get_selected_p2() == 0)

    local get_selected_p1 = make_g("bl_hook")
    local host = new_env(1)
    host.install_action_hooks()
    host.update_run_sync()
    host.handle_message("BOSS_REROLL|2|bl_wheel|2")
    host.update_run_sync()
    assert(G.GAME.round_resets.blind_choices.Boss == "bl_wheel", "host should apply client boss reroll")
    assert(host.sent[#host.sent] == "BLIND_FOCUS|2|Boss|bl_wheel", "host should broadcast updated BLIND_FOCUS")
    assert(get_selected_p1() == 0)
end

-- 4. Stale READY_STATE for old boss key does not overwrite ready state for new boss key.
do
    make_g("bl_wheel")
    local client = new_env(2)
    client.refresh_ready_context()
    client.handle_message("READY_STATE|BLIND|2|Boss|bl_hook|SELECT|NONE")
    assert(client.state.game.blind_ready[1] == "NONE", "stale READY_STATE for old boss must not apply")
    client.handle_message("READY_STATE|BLIND|2|Boss|bl_wheel|SELECT|NONE")
    assert(client.state.game.blind_ready[1] == "SELECT", "matching READY_STATE for new boss should apply")
end

-- 5. A conflicting late commit cannot override the first one on either client.
do
    local selected = make_g("bl_hook")
    local client = new_env(2)
    client.install_action_hooks()
    client.handle_message("ACTION_COMMIT|BLIND|2|Boss|bl_hook|SELECT")
    client.handle_message("BLIND_FOCUS|2|Boss|bl_wheel")
    client.handle_message("ACTION_COMMIT|BLIND|2|Boss|bl_wheel|SELECT")
    client.refresh_ready_context()
    client.update_ready_commit()
    assert(G.GAME.round_resets.blind_choices.Boss == "bl_hook" and selected() == 1)
end

-- 6. The reroll toast is shown once and the rebuilt selection waits for the animation.
do
    make_g("bl_hook")
    local client = new_env(2)
    local notices = 0
    client.show_boss_changed = function() notices = notices + 1 end
    client.refresh_ready_context()
    G.CONTROLLER.locks.boss_reroll = true
    client.handle_message("BLIND_FOCUS|2|Boss|bl_wheel")
    client.refresh_ready_context()
    assert(G.GAME.round_resets.blind_choices.Boss == "bl_hook" and notices == 0)
    G.CONTROLLER.locks.boss_reroll = nil
    client.refresh_ready_context()
    client.refresh_ready_context()
    assert(G.GAME.round_resets.blind_choices.Boss == "bl_wheel" and notices == 1)
    assert(client.ui_refreshes == 1)
end

-- 7. The LAN server freezes its commit and retains only early votes for the exact key.
do
    local host = new_env(1)
    host.Room.__index = host.Room
    host.socket = {
        bind = function() return { settimeout = function() end } end,
        gettime = function() return 0 end,
    }
    host.encode_session_state = function() return "COOP_CHECKPOINT" end
    assert(loadfile("Mods/BalatroCoop/src/server.lua"))()(host)
    local room = assert(host.Room.new(0))
    room.started = true
    room.clients = {
        [1] = { version = host.WIRE_VERSION, out = "" },
        [2] = { version = host.WIRE_VERSION, out = "" },
    }
    room:handle_round(1, "BLIND_FOCUS|2|Boss|bl_hook")
    room:handle_round(1, "READY|BLIND|2|Boss|bl_hook|SELECT")
    room:handle_round(2, "READY|BLIND|2|Boss|bl_hook|SELECT")
    assert(room.blindcommit == "SELECT")
    room:handle_round(1, "BLIND_FOCUS|2|Boss|bl_wheel")
    assert(room.focus == "2|Boss|bl_hook")
    assert(not room.clients[2].out:find("ACTION_COMMIT|BLIND|2|Boss|bl_wheel", 1, true))

    room:handle_round(1, "BLIND_FOCUS|3|Small|bl_small")
    room:handle_round(1, "READY|BLIND|3|Boss|bl_hook|SELECT")
    room:handle_round(2, "READY|BLIND|3|Boss|bl_wheel|SELECT")
    room:handle_round(1, "BLIND_FOCUS|3|Boss|bl_wheel")
    assert(not room.blindcommit and room.blindready[1] == nil and room.blindready[2] == "SELECT")
    room:handle_round(1, "READY|BLIND|3|Boss|bl_wheel|SELECT")
    assert(room.blindcommit == "SELECT")
end

print("test_boss_reroll: ok")
