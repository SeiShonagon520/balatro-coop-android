-- Run from the repository root with Lua 5.1 or LuaJIT.
local function install(name, coop)
    dofile("Mods/BalatroCoop/src/" .. name .. ".lua")(coop)
end

local function check_equal(actual, expected)
    assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end

local function noop() end
local function new_coop()
    return {
        hooks = {},
        protocol = {},
        state = {
            room = { tcp = true, lobby_launched = true, player_id = 1, lobby = {} },
            game = { active_round_id = 25, shared_blind_score = 639112, players = {} },
            market = { epoch = "25.1" },
            ui = {},
        },
    }
end

local states = { SHOP = 5, PLAY_TAROT = 6, MENU = 11, SMODS_REDEEM_VOUCHER = 998, SMODS_BOOSTER_OPENED = 999 }
love = { timer = { getTime = function() return 1 end } }

local function test_shared_voucher()
    local coop = new_coop()
    local market = coop.state.market
    G = {
        STATES = states, STAGE = 1, STAGES = { RUN = 1 },
        STATE = states.SMODS_BOOSTER_OPENED,
        GAME = { used_vouchers = {}, PACK_INTERRUPT = states.SHOP, current_round = { voucher = { spawn = {} } },
            modifiers = {} },
        P_CENTERS = { v_clearance_sale = {} },
        shop = {}, shop_vouchers = {}, pack_cards = {},
    }
    install("market", coop)
    market.items = { { group = "voucher", save = { save_fields = { center = "v_clearance_sale" } } } }
    market.card_from_save = function()
        return {
            config = { center = { discovered = true }, center_key = "v_clearance_sale" },
            states = { hover = {} },
            ability = { set = "Voucher" },
            apply_to_run = function() G.GAME.discount_percent = 25 end,
            redeem = native_redeem or function(self)
                G.STATE = states.SMODS_REDEEM_VOUCHER
                G.GAME.used_vouchers[self.config.center_key] = true
                self:apply_to_run()
            end,
        }
    end
    local handle, sent
    coop.protocol.register = function(_, _, callback) handle = callback end
    coop.protocol.split = function(message)
        local fields = {}
        for field in message:gmatch("[^|]+") do fields[#fields + 1] = field end
        return fields
    end
    coop.send_message = function(message) sent = message end
    coop.log = { debug = function(message) error(message) end }
    install("client_market", coop)
    local function redeem_from_p2(id)
        market.applied = {}
        handle("MARKET_PREPARE|25.1|" .. id .. "|BUY|1|10|2")
        check_equal(sent, "MARKET_VOTE|25.1|" .. id .. "|YES")
        handle("MARKET_COMMIT|25.1|" .. id)
        handle("MARKET_FINISH|25.1|" .. id)
    end
    -- Opening from the shared shop sets the flag. Steamodded tag packs need
    -- the state check even without that flag.
    for id, opening in ipairs({ true, false }) do
        market.opening_pack = opening
        G.GAME.used_vouchers.v_clearance_sale = nil
        G.GAME.discount_percent = nil
        local pack_cards = G.pack_cards
        redeem_from_p2(id)
        check_equal(G.STATE, states.SMODS_BOOSTER_OPENED)
        check_equal(G.GAME.PACK_INTERRUPT, states.SHOP)
        check_equal(G.pack_cards, pack_cards)
        check_equal(G.GAME.discount_percent, 25)
        check_equal(G.GAME.used_vouchers.v_clearance_sale, true)
        assert(market.in_pack() and not market.visible())
    end
end

local function test_hud()
    local coop = new_coop()
    G = { GAME = {}, FUNCS = { chip_UI_set = noop }, SETTINGS = {}, TIMERS = { REAL = 1 } }
    number_format = function(n)
        if n == 639112 then return "639,112" end
        if n == 25672.9 then return "25,673" end
        return tostring(n)
    end
    scale_number = function() return 0.9 end
    install("round", coop)
    coop.install_action_hooks()

    local element = { config = {}, juice_up = native_juice_up or function(e) e.VT.scale = 0.91 end }
    G.FUNCS.chip_UI_set(element)
    check_equal(G.GAME.chips_text, "639,112")
    check_equal(element.config.scale, 0.8)
    coop.state.game.shared_blind_score = 25672.9
    G.FUNCS.chip_UI_set({ config = {}, juice_up = element.juice_up })
    check_equal(G.GAME.chips_text, "25,673")
    element.VT = {}
    coop.state.game.shared_blind_score = 639115
    G.FUNCS.chip_UI_set(element)
    assert(element.VT.scale < 1)
end

local function test_recover_legacy_save()
    local coop = new_coop()
    coop.PROTOCOL_VERSION = "BCOOP_3"
    G = {
        STATES = states, STAGE = 0, STAGES = { RUN = 1 }, SETTINGS = { profile = 1 },
        P_CENTERS = { b_red = {} },
        FUNCS = { start_run = function(_, args) coop.started = args.savetext end },
    }
    function get_deck_from_name() return G.P_CENTERS.b_red end
    local files = {
        ["balatro_coop_save.lua"] = [[return {
            protocol = "BCOOP_2", player_id = 1, seed = "PACKTEST", stake = 1, ante = 9, decks = { "b_red", "b_red" }
        }]],
        ["1/save.jkr"] = [[return {
            STATE = 998, ACTION = { type = "use_card" }, BACK = {}, BLIND = {}, SCORING_CALC = {},
            GAME = { pseudorandom = { seed = "PACKTEST" }, stake = 1, round_resets = { ante = 9 },
                won = true, PACK_INTERRUPT = 5, STOP_USE = 2, dollars = 17, used_vouchers = { v_clearance_sale = true } },
            cardAreas = { deck = { cards = { { playing_card = 1 } } },
                hand = { cards = { { playing_card = 2, facing = "front", highlighted = true } } },
                play = { cards = { { ability = { set = "Booster" } } } },
                pack_cards = { cards = { {} } }, jokers = { cards = { {} } } }
        }]],
    }
    function get_compressed(path) return files[path] end
    function STR_UNPACK(body) return assert(loadstring(body))() end
    love.filesystem = { getInfo = get_compressed }
    install("coop_save", coop)
    local function load()
        if coop.load_native_run_save then
            coop.apply_session_state({ "REJOIN_STATE", "1", "PACKTEST", "b_red", "b_red", "25" })
            return coop.started
        end
        local available, data = coop.has_coop_save()
        return available and data.native
    end

    local saved = assert(load())
    check_equal(saved.STATE, states.SHOP)
    check_equal(saved.ACTION, nil)
    check_equal(saved.GAME.STOP_USE, 0)
    check_equal(saved.GAME.PACK_INTERRUPT, nil)
    check_equal(saved.GAME.won, true)
    check_equal(saved.GAME.dollars, 17)
    check_equal(saved.GAME.used_vouchers.v_clearance_sale, true)
    check_equal(saved.cardAreas.pack_cards, nil)
    check_equal(#saved.cardAreas.deck.cards, 2)
    check_equal(saved.cardAreas.deck.cards[1].playing_card, 2)
    check_equal(saved.cardAreas.deck.cards[1].facing, "back")
    check_equal(#saved.cardAreas.hand.cards, 0)
    check_equal(#saved.cardAreas.play.cards, 0)
    check_equal(#saved.cardAreas.jokers.cards, 1)
    if coop.can_resume_room then
        assert(coop.can_resume_room({ "ROOM_RESTORE", "LEGACY", "PACKTEST", "1", "b_red", "b_red", "9", "5", "" }))
        assert(not coop.can_resume_room({ "ROOM_RESTORE", "LEGACY", "PACKTEST", "1", "b_red", "b_red", "8", "5", "" }))
    end

    files["1/save.jkr"] = files["1/save.jkr"]:gsub("STATE = 998", "STATE = 5")
    check_equal(assert(load()).GAME.STOP_USE, 2)

    coop.started = nil
    coop.leave_room = noop
    coop.connection_error = noop
    coop.show_lobby = noop
    files["1/save.jkr"] = files["1/save.jkr"]:gsub("STATE = 5", "STATE = 998"):gsub("PACK_INTERRUPT = 5", "PACK_INTERRUPT = 7")
    assert(not load())
end

local failures = {}
for name, test in pairs({
    ["shared voucher during a booster"] = test_shared_voucher,
    ["resumed HUD with a six-digit score"] = test_hud,
    ["interrupted legacy shop save"] = test_recover_legacy_save,
}) do
    local ok, failure = pcall(test)
    print((ok and "PASS: " or "FAIL: ") .. name .. (ok and "" or " (" .. tostring(failure) .. ")"))
    if not ok then failures[#failures + 1] = name end
end
assert(#failures == 0, table.concat(failures, ", "))
