return function(C)
    C.MOD_VERSION = SMODS.current_mod.version
    C.PROTOCOL_VERSION = "BCOOP_3"
    C.WIRE_VERSION = "0.3.0"
    C.GITHUB_URL = "https://github.com/SeiShonagon520/balatro-coop-android"
    function C.open_github_repo()
        if love and love.system and love.system.openURL then
            local ok, opened = pcall(love.system.openURL, C.GITHUB_URL)
            return ok and opened ~= false
        end
        return false
    end
    C.DEBUG = SMODS.current_mod.config and SMODS.current_mod.config.debug == true or false
    C.state = {
        room = {},
        game = {},
        market = {
            status = "Waiting for both players...",
            page = 1,
            inventory_pages = { 1, 1 },
            applied = {},
        },
        ui = {
            shop = {
                values = { status = "", left = "", right = "", ready = "P1 —   P2 —" },
                collections = {},
            },
        },
    }
    C.hooks = {}
    C.Room = {}
    C.Room.__index = C.Room
    C.log = {}
    function C.log.info(message)
        print("[BalatroCoop " .. C.MOD_VERSION .. "] " .. tostring(message))
    end
    function C.log.debug(message)
        if C.DEBUG then
            C.log.info(message)
        end
    end
    function C.log.warn(message)
        print("[BalatroCoop " .. C.MOD_VERSION .. " WARN] " .. tostring(message))
    end
    function C.log.error(message)
        print("[BalatroCoop " .. C.MOD_VERSION .. " ERROR] " .. tostring(message))
    end
    C.log.info("protocol " .. C.PROTOCOL_VERSION)
    C.state.room.server_protocol = nil
    C.state.room.last_ready_sync = 0

    C.state.game.players = {}

    C.state.room.tcp = nil

    C.state.room.player_id = nil
    C.state.room.recv_partial = ""

    C.state.game.shared_blind_score = 0
    C.state.game.shared_blind_target = 0
    C.state.game.shared_score_delta = 0
    C.state.game.shared_score_popup_until = 0
    C.state.game.shared_blind = nil
    C.state.game.active_round_id = nil
    C.state.game.waiting_for_hand = false
    C.state.game.pending_shared_win = false
    C.state.game.settlement_authorized = false
    C.state.game.animation_done_sent = false
    C.state.game.score_revision = 0
    C.state.game.local_animation_busy = false
    C.state.game.local_scoring_finished = false
    C.state.game.animation_idle_since = nil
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
end
