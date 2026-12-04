local opened_urls = {}
local orig_pressed_calls = 0
local orig_released_calls = 0

SMODS = {
    current_mod = { version = "0.4.7", config = {} },
}

local font_stub = {
    getHeight = function() return 20 end,
    getWidth = function(_, s) return #tostring(s) * 10 end,
}

G = {
    STATES = { MENU = 11, SHOP = 5, BLIND_SELECT = 7, GAME_OVER = 4 },
    STATE = 11,
    MAIN_MENU_UI = true,
    OVERLAY_MENU = nil,
    screenwipe = nil,
    SETTINGS = { language = "zh_CN" },
    FONTS = { [2] = { FONT = font_stub } },
    FUNCS = {
        buy_from_shop = function() end,
        use_card = function() end,
        reroll_shop = function() end,
    },
    CONTROLLER = { HID = { touch = false }, is_cursor_down = false },
}

Game = {
    start_run = function() end,
    update = function() end,
    update_hand_played = function() end,
    update_shop = function() end,
    draw = function() end,
}

love = {
    graphics = {
        getDimensions = function() return 1280, 720 end,
        push = function() end,
        pop = function() end,
        origin = function() end,
        setShader = function() end,
        setFont = function() end,
        setColor = function() end,
        setLineWidth = function() end,
        rectangle = function() end,
        print = function() end,
    },
    mouse = {
        getPosition = function() return 0, 0 end,
    },
    system = {
        getOS = function() return "Android" end,
        openURL = function(url)
            opened_urls[#opened_urls + 1] = url
            return true
        end,
    },
    timer = {
        getTime = function() return 10 end,
    },
    mousepressed = function() orig_pressed_calls = orig_pressed_calls + 1 end,
    mousereleased = function() orig_released_calls = orig_released_calls + 1 end,
    keypressed = function() end,
    wheelmoved = function() end,
}

local C = {}
dofile("Mods/BalatroCoop/src/bootstrap.lua")(C)
C.is_zh = function() return true end
C.update_lobby_network = function() end
C.install_action_hooks = function() end
C.poll_network = function() end
C.update_solo_transfer = function() end
C.mod_center = { poll = function() end, started = function() end }
C.install_ready_markers = function() end
C.install_save_hooks = function() end
C.install_result_hooks = function() end
C.install_lobby = function() end
C.install_mod_center_ui = function() end
C.state.market = {
    visible = function() return false end,
    update = function() end,
}
C.state.ui = {
    shop = {
        update = function() end,
        install = function() end,
        cursor_mode = function() return nil end,
        release_drag = function() end,
    },
}

dofile("Mods/BalatroCoop/src/hooks.lua")(C)

Game:update(0.016)
Game:draw()

local label = "BalatroCoop v0.4.7  ·  安卓移植：诺子小姐  ·  GitHub"
local bx = 1280 - math.floor(720 * 0.11) - (#label * 10 * (math.max(10, math.floor(720 * 0.024)) / 20))
local by = math.floor(720 * 0.112)
local cx, cy = bx + 20, by + 5

-- 1. Standard click opens GitHub repo and swallows event
love.mousepressed(cx, cy, 1, false)
love.mousereleased(cx, cy, 1, false)
assert(#opened_urls == 1 and opened_urls[1] == "https://github.com/SeiShonagon520/balatro-coop-android")
assert(orig_pressed_calls == 0 and orig_released_calls == 0)

-- 2. Same-frame fast tap (mousereleased before mousepressed) still opens GitHub repo
love.mousereleased(cx, cy, 1, true)
love.mousepressed(cx, cy, 1, true)
assert(#opened_urls == 2)

-- 3. Press inside, release outside cancels
Game:update(0.016)
love.mousepressed(cx, cy, 1, false)
love.mousereleased(10, 10, 1, false)
assert(#opened_urls == 2)

-- 4. Drag from outside onto badge while cursor is down forwards release
Game:update(0.016)
G.CONTROLLER.is_cursor_down = true
love.mousereleased(cx, cy, 1, false)
assert(#opened_urls == 2 and orig_released_calls == 1)
G.CONTROLLER.is_cursor_down = false

-- 5. Overlay open blocks badge click and forwards to original mouse handler
G.OVERLAY_MENU = true
Game:update(0.016)
Game:draw()
love.mousepressed(cx, cy, 1, false)
love.mousereleased(cx, cy, 1, false)
assert(#opened_urls == 2 and orig_pressed_calls == 1 and orig_released_calls == 2)

print("PASS: Release version badge and GitHub click tests")
