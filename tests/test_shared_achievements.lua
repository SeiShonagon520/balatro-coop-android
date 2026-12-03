local function new_env(player_id)
    local sent = {}
    local C = {
        MOD_VERSION = "0.4.1",
        WIRE_VERSION = "0.3.0",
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
                shared_achievements_sent = {},
                applying_remote_achievement = false,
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
    assert(loadfile("Mods/BalatroCoop/src/protocol.lua"))()(C)
    assert(loadfile("Mods/BalatroCoop/src/round.lua"))()(C)
    assert(loadfile("Mods/BalatroCoop/src/lobby.lua"))()(C)
    return C
end

love = { timer = { getTime = function() return 10 end } }

-- 1. P1 triggers unlock_achievement -> broadcasts PLAYER_META|ACH|10k -> P2 unlocks it without echoing back.
do
    local unlocked = {}
    unlock_achievement = function(name)
        unlocked[#unlocked + 1] = name
        G.SETTINGS.ACHIEVEMENTS_EARNED[name] = true
        if G.ACHIEVEMENTS[name] then
            G.ACHIEVEMENTS[name].earned = true
        end
    end

    G = {
        STAGES = { RUN = 2 },
        STAGE = 2,
        SETTINGS = { profile = 1, ACHIEVEMENTS_EARNED = {} },
        PROFILES = { [1] = {} },
        ACHIEVEMENTS = {
            ["10k"] = { earned = false },
            ["flushed"] = { earned = false },
        },
        GAME = { seeded = true, dollars = 10 },
        jokers = { cards = {} },
        consumeables = { cards = {} },
        FUNCS = {},
    }

    local p1 = new_env(1)
    p1.install_action_hooks()
    p1.update_player_metadata()
    assert(G.GAME.seeded == nil, "co-op run should clear seeded flag so achievements can trigger")

    unlock_achievement("10k")
    assert(#unlocked == 1 and unlocked[1] == "10k")
    local saw_ach = false
    for _, msg in ipairs(p1.sent) do
        if msg == "PLAYER_META|ACH|10k" then
            saw_ach = true
        end
    end
    assert(saw_ach, "P1 should broadcast PLAYER_META|ACH|10k")

    -- P2 receives PLAYER_META|1|ACH|10k on a fresh profile and unlocks it without re-broadcasting.
    unlocked = {}
    G.SETTINGS.ACHIEVEMENTS_EARNED = {}
    G.ACHIEVEMENTS["10k"].earned = false
    unlock_achievement = function(name)
        unlocked[#unlocked + 1] = name
        G.SETTINGS.ACHIEVEMENTS_EARNED[name] = true
        G.ACHIEVEMENTS[name].earned = true
    end
    local p2 = new_env(2)
    p2.install_action_hooks()
    p2.handle_message("PLAYER_META|1|ACH|10k")
    assert(#unlocked == 1 and unlocked[1] == "10k", "P2 should unlock shared achievement from P1")
    assert(#p2.sent == 0, "P2 must not echo remote achievement back to server")

    -- Duplicate message or already-earned achievement does not re-trigger.
    p2.handle_message("PLAYER_META|1|ACH|10k")
    assert(#unlocked == 1, "already earned achievement must not re-trigger")

    -- Unknown achievement key is ignored safely.
    p2.handle_message("PLAYER_META|1|ACH|nonexistent_fake_ach")
    assert(#unlocked == 1, "unknown achievement key must be ignored")

    -- P2 triggers flushed -> broadcasts to P1.
    unlock_achievement("flushed")
    assert(#p2.sent == 1 and p2.sent[1] == "PLAYER_META|ACH|flushed", "P2 should broadcast its own achievement to P1")
end

-- 2. PLAYER_META|BOSS_REROLL fallback lets Host apply P2 reroll even on 0.3.0 cloud server.
do
    local p1 = new_env(1)
    p1.handle_message("PLAYER_META|2|BOSS_REROLL|3|bl_psychic")
    assert(
        p1.state.game.pending_remote_boss_reroll
            and p1.state.game.pending_remote_boss_reroll.ante == 3
            and p1.state.game.pending_remote_boss_reroll.boss == "bl_psychic",
        "Host should accept PLAYER_META|BOSS_REROLL from P2"
    )
end

print("test_shared_achievements: ok")
