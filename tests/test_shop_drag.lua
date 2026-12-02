-- Run with Lua 5.1 or LuaJIT from the repository root.
local function noop() end
local width, height = 1280, 720
local pointer_x, pointer_y
local zone, text = nil, {}
local font = { getHeight = function() return 20 end, getWidth = function(_, s) return #s * 10 end }
love = {
    mouse = { getPosition = function() return pointer_x, pointer_y end },
    graphics = setmetatable({
        getDimensions = function() return width, height end,
        getFont = function() return font end,
        rectangle = function(mode, x, y, w, h)
            if mode == "fill" then zone = { x = x, y = y, w = w, h = h } end
        end,
        printf = function(label) text[#text + 1] = label end,
    }, { __index = function() return noop end }),
}
local first = { sort_id = 1, sell_cost = 3, ability = {}, can_sell_card = function() return true end }
local second = { sort_id = 2, sell_cost = 1, ability = {}, can_sell_card = function() return true end }
local consumable = { sort_id = 3, sell_cost = 2, ability = {}, can_sell_card = function() return true end }
G = {
    C = { RED = { 1, 0.2, 0.2 } }, SETTINGS = { language = "zh_CN" },
    jokers = { cards = { first, second } }, consumeables = { cards = { consumable } },
}

local S = { epoch = "shop", idle = function() return true end, visible = function() return true end }
local N = { scene = {}, huds = { {} }, areas = {}, inventory = { left = {}, right = {} } }
local C = { protocol = {}, state = { market = S, room = { player_id = 1 }, ui = { shop = N }, game = {} } }
dofile("Mods/BalatroCoop/src/market.lua")(C)
S.visible = function() return true end
S.idle = function() return true end
dofile("Mods/BalatroCoop/src/shop_ui.lua")(C)
N.draw_box, N.draw_drag, N.draw_cursor = noop, noop, noop

local requests = {}
S.request = function(...) requests[#requests + 1] = { ... } end

local function screen_coords(x, y)
    local scale, ox, oy = S.viewport(width, height)
    return x * scale + ox, y * scale + oy
end

local function item(card, group, owner, x)
    local preview = { coop_owner = owner, coop_group = group, coop_real_id = card.sort_id, highlight = noop }
    return { x = x, y = 65, w = 70, h = 100, kind = "card", card = preview }
end

local function press(hit)
    N.hits = { hit }
    local x, y = screen_coords(hit.x + 15, hit.y + 15)
    S.click(x, y, 1)
    pointer_x, pointer_y = x, y
end

local function drag_to_zone()
    local _, _, _, w, h = S.viewport(width, height)
    zone, text = nil, {}
    pointer_x, pointer_y = screen_coords(w - 108, h * 0.44 + 40)
    S.draw()
end

for i, size in ipairs({ {1280, 720}, {2340, 1080}, {1080, 1800} }) do
    width, height = size[1], size[2]
    local card = i == 2 and consumable or first
    press(item(card, card == first and "jokers" or "consumables", 1, 300))
    drag_to_zone()
    local _, _, _, display_width, display_height = S.viewport(width, height)
    assert(zone and zone.w == 172 and zone.h == 92)
    assert(zone.x + zone.w < display_width and zone.x > display_width * 0.7)
    assert(zone.y == display_height * 0.44)
    assert(text[1] == "拖到此处出售" and text[2] == "$" .. card.sell_cost)
    assert(#requests == i - 1)
    N.release_drag(pointer_x, pointer_y, 1)
    N.release_drag(pointer_x, pointer_y, 1)
    assert(#requests == i and requests[i][1] == "SELL" and requests[i][2] == card.sort_id)
end

first.ability.eternal = true
press(item(first, "jokers", 1, 300))
drag_to_zone()
assert(not zone)
N.release_drag(pointer_x, pointer_y, 1)
first.ability.eternal = nil
press(item(first, "jokers", 2, 300))
drag_to_zone()
assert(not zone)
N.release_drag(pointer_x, pointer_y, 1)

press(item(first, "jokers", 1, 300))
drag_to_zone()
S.tx = {}
N.release_drag(pointer_x, pointer_y, 1)
S.tx = nil
press(item(first, "jokers", 1, 300))
drag_to_zone()
G.OVERLAY_MENU = {}
N.release_drag(pointer_x, pointer_y, 1)
G.OVERLAY_MENU = nil

press(item(first, "jokers", 1, 300))
N.hits = { item(second, "jokers", 1, 450) }
local x, y = screen_coords(460, 80)
N.release_drag(x, y, 1)
assert(G.jokers.cards[2] == first and #requests == 3)
print("PASS: drop sells owned jokers or consumables once, blocks invalid drops, and preserves reordering")
