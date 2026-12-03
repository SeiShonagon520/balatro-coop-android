-- Run from the repository root with Lua 5.1 or LuaJIT.
local function install(name, coop)
    dofile("Mods/BalatroCoop/src/" .. name .. ".lua")(coop)
end

local function noop() end
local function make_client(id)
    local coop = {
        PROTOCOL_VERSION = "BCOOP_3", MOD_VERSION = "0.3.0",
        Room = {}, tr = function(s) return s end, log = { debug = noop },
        socket = { bind = function() return { settimeout = noop } end, gettime = function() return 1 end },
        state = {
            room = { player_id = id, tcp = true, lobby = {} },
            game = { players = {}, committed_shop_round = 16, committed_blind_context = "6|Small" },
            market = {}, ui = {},
        },
        stop_auto_reconnect = noop,
    }
    coop.Room.__index = coop.Room
    for _, module in ipairs({ "protocol", "codec", "coop_save", "stats", "server", "restore" }) do
        install(module, coop)
    end
    coop.connection_error = function(code) error(code) end
    return coop
end

G = {
    VERSION = "1.0.1o-FULL", STAGE = 0, STAGES = { RUN = 1 },
    STATES = { SELECTING_HAND = 1, SHOP = 5, BLIND_SELECT = 7 },
    SETTINGS = { profile = 1 },
    P_CENTERS = { b_red = { key = "b_red" }, c_base = {}, j_test = {} },
    P_CARDS = { S_A = {} }, P_BLINDS = { bl_small = {} },
    FUNCS = {},
}
SMODS = { Scoring_Calculations = { default = {} } }
function get_deck_from_name() return G.P_CENTERS.b_red end

local solo_body = [[return {
    VERSION = "1.0.1o-FULL", STATE = 1, BACK = { name = "Red Deck" },
    BLIND = { config_blind = "bl_small", name = "Small Blind", chips = 100 },
    SCORING_CALC = { key = "default" },
    GAME = { round = 16, round_resets = { ante = 6 }, current_round = { hands_left = 2 }, chips = 25,
        pseudorandom = { seed = "SOLO" }, stake = 2, dollars = 37, seeded = true },
    cardAreas = {
        deck = { config = {}, cards = { { save_fields = { center = "c_base", card = "S_A" } } } },
        jokers = { config = {}, cards = { { save_fields = { center = "j_test" } } } },
        hand = { config = {}, cards = { { save_fields = { center = "c_base", card = "S_A" } } } },
    },
}]]
solo_body = solo_body:gsub('dollars = 37', 'dollars = 37, test_padding = "' .. string.rep("x", 30000) .. '"')

function get_compressed(path)
    if path == "1/save.jkr" then return solo_body end
end
local writes = {}
STR_PACK = function(data) return data end
love = {
    data = { compress = function(_, _, data) return data end },
    filesystem = { write = function(path, value)
        assert(path:match("^1/bcoop%-checkpoint%-[12]%.jkr$") or path == "1/bcoop-checkpoint-shared.jkr", path)
        writes[#writes + 1] = value
        return true
    end },
}

local p1, p2 = make_client(1), make_client(2)
local validation = loadstring(solo_body)()
validation.ACTION = { type = "use_card" }
assert(not p1.describe_solo_save(validation))
validation.ACTION = nil
validation.STATE = G.STATES.BLIND_SELECT
assert(p1.describe_solo_save(validation).round == 0)
validation.STATE = G.STATES.SHOP
for _, group in ipairs({ "shop_jokers", "shop_booster", "shop_vouchers" }) do
    validation.cardAreas[group] = { config = {}, cards = {} }
end
assert(p1.describe_solo_save(validation).settled)
local server = assert(p1.Room.new(0))
server.clients = { { out = "" }, { out = "" } }
local function send(index, message)
    server:message(index, message)
end
p1.send_message = function(message) return send(1, message) end
p2.send_message = function(message) return send(2, message) end
send(1, "COOP_HELLO|BCOOP_3|0.3.0|saved:latest,saved:common")
send(2, "COOP_HELLO|BCOOP_3|0.3.0|saved:common")
local function take(index, prefix)
    local found
    for message in server.clients[index].out:gmatch("[^\n]+") do
        if message:sub(1, #prefix) == prefix then found = message end
    end
    return assert(found, prefix)
end

local candidates = {
    { mode = "CHECKPOINT", run_id = "saved", checkpoint = "latest",
        seed = "ASDF", stake = 1, decks = { "b_red", "b_red" } },
    { mode = "CHECKPOINT", run_id = "saved", checkpoint = "common",
        seed = "ASDF", stake = 1, decks = { "b_red", "b_red" } },
}
local chosen = assert(p1.select_restore(p1.state.market.encode(candidates), ",saved:latest,saved:common,", ",saved:common,"))
assert(chosen.checkpoint == "common")
send(1, "LOBBY_LOAD|" .. p1.state.market.encode(candidates))
assert(take(2, "ROOM_RESTORE|CHECKPOINT|") == "ROOM_RESTORE|CHECKPOINT|saved|common")
send(1, "LOBBY_READY|1|MATCH")
send(2, "LOBBY_READY|1|MATCH")
send(1, "LOBBY_START")
assert(take(2, "LOBBY_RESUME|"):match("|saved|common|"))
print("PASS: LAN checkpoint fallback picks and starts the newest matching save")

server = assert(p1.Room.new(0))
server.clients = { { out = "" }, { out = "" } }
send(1, "COOP_HELLO|BCOOP_3|0.3.0|")
send(2, "COOP_HELLO|BCOOP_3|0.3.0|")
p1.send_restore_offer(true)
for id, client in ipairs({ p1, p2 }) do
    client.state.room.restore_offer = client.protocol.split(take(id, "ROOM_RESTORE|SOLO|"))
end
local sent = 0
while p1.state.room.solo_upload do
    p1.update_solo_transfer()
    sent = sent + 1
    assert(sent < 10, "Solo upload failed to finish")
end
assert(sent > 2)
local messages = server.clients[2].out
for message in messages:gmatch("[^\n]+") do
    if message:match("^SOLO_SAVE_") then p2.handle_message(message) end
end
p1.handle_message(take(1, "SOLO_SAVE_READY"))
assert(p1.state.room.solo_confirmed and p2.state.room.solo_data)
send(1, "LOBBY_READY|1|MATCH")
send(2, "LOBBY_READY|1|MATCH")
send(1, "LOBBY_START")
local state = p1.protocol.split(take(2, "LOBBY_RESUME|"))
for _, client in ipairs({ p1, p2 }) do
    G.FUNCS.start_run = function(_, args) client.loaded = args.savetext end
    assert(client.apply_session_state(state, true))
    assert(client.loaded.GAME.dollars == 37 and client.loaded.GAME.seeded)
    assert(#client.loaded.cardAreas.deck.cards == 1 and #client.loaded.cardAreas.jokers.cards == 1)
    assert(client.state.game.active_round_id == 16 and client.state.game.shared_blind_score == 25)
    assert(not client.state.game.committed_blind_context and not client.state.game.committed_shop_round)
end
assert(#writes == 2 and writes[1].checkpoint == "import" and writes[2].checkpoint == "import")
assert(writes[1].player_id == 1 and writes[2].player_id == 2)
p1.loaded.GAME.dollars = 1
assert(p2.loaded.GAME.dollars == 37)
assert(loadstring(get_compressed("1/save.jkr"))().GAME.dollars == 37)
print("PASS: LAN sends a multi-part solo save, starts both copies, and writes separate co-op checkpoints")

local function saved_record(checkpoint, generation)
    return ("return { protocol = 'BCOOP_3', run_id = 'run', checkpoint = '%s', generation = %d,"
        .. " ante = %d, checkpoint_phase = 'BLIND:%d:Boss',"
        .. " player_id = 1, native = { GAME = { balatro_coop_run = 'run' } } }")
        :format(checkpoint, generation, generation, generation)
end
local checkpoint_files = { ["1/bcoop-checkpoint-1.jkr"] = saved_record("shared", 1) }
function get_compressed(path) return checkpoint_files[path] end
assert(p1.keep_cloud_checkpoint("run", "shared"))
assert(writes[3].checkpoint == "shared")
checkpoint_files["1/bcoop-checkpoint-shared.jkr"] = saved_record("shared", 1)
checkpoint_files["1/bcoop-checkpoint-1.jkr"] = saved_record("newer", 3)
checkpoint_files["1/bcoop-checkpoint-2.jkr"] = saved_record("new", 2)
local restore_candidates = p1.resume_candidates()
assert(#restore_candidates == 3 and restore_candidates[1].checkpoint == "newer" and restore_candidates[3].checkpoint == "shared")
assert(p1.can_resume_room({ "ROOM_RESTORE", "CHECKPOINT", "run", "shared" }))
print("PASS: protected checkpoint stays available after both rotating slots are replaced")
local room = p1.state.room
local launch = room.lobby_launch
room.lobby_launch, room.cloud_checkpoint = { run_id = "run" }, "shared"
local ante, phase = p1.cloud_checkpoint_position()
assert(ante == 1 and phase == "BLIND:1:Boss", "The recovery preview must describe the confirmed save, not the latest local write")
room.lobby_launch, room.cloud_checkpoint = launch, nil

local room_with_mods = assert(p1.Room.new(0))
room_with_mods.clients = { { out = "" }, { out = "" } }
local profile = string.rep("a", 64)
room_with_mods:message(1, "COOP_HELLO|BCOOP_3|0.3.0||||||" .. profile)
room_with_mods:message(2, "COOP_HELLO|BCOOP_3|0.3.0||||||" .. string.rep("b", 64))
room_with_mods:message(1, "LOBBY_READY|1")
assert(not room_with_mods.ready[1])
assert(room_with_mods.clients[1].out:find("ROOM_ERROR|MOD_PROFILE_MISMATCH", 1, true))
room_with_mods.clients[2] = { out = "" }
room_with_mods:message(2, "COOP_HELLO|BCOOP_3|0.3.0||||||" .. profile)
room_with_mods:message(1, "LOBBY_READY|1")
room_with_mods:message(2, "LOBBY_READY|1")
room_with_mods:message(1, "LOBBY_START")
assert(room_with_mods.started and room_with_mods.run_profiles[2] == profile)
print("PASS: LAN blocks mismatched Mod profiles and starts matching players")
