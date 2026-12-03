local folder = "bcoop_Author-TestMod"
local files = { ["Mods/" .. folder .. "/.bcoop-package"] = "package" }
local blacklisted = false
JSON = { decode = function(value)
    assert(value == "package")
    return { id = "TestMod", key = "Author-TestMod", name = "Test Mod", version = "1.0.0", dependencies = {}, runtime = {} }
end }
love = { system = { getOS = function() return "Android" end }, filesystem = {
    getInfo = function(path) return files[path] and { type = "file" } end,
    getDirectoryItems = function(path) return path == "Mods" and { folder } or {} end,
    read = function(path)
        local data = path == "Mods/lovely/blacklist.txt" and blacklisted and folder or files[path]
        if data == nil then return nil, "File does not exist" end
        return data, #data
    end,
    write = function(path, value) files[path] = value; return true end,
    remove = function(path) files[path] = nil; return true end,
    createDirectory = function() return true end,
} }
package.preload["SMODS.preflight.loader"] = function()
    return {
        addToBlacklist = function(name) assert(name == folder); blacklisted = true end,
        removeFromBlacklist = function(name) assert(name == folder); blacklisted = false end,
    }
end
SMODS = {
    version = "26.829.0",
    current_mod = { id = "BalatroCoop" },
    Mods = { TestMod = { can_load = true, blacklist_name = folder } },
    load_file = function(path) return assert(loadfile("Mods/BalatroCoop/" .. path)) end,
    GUI = { staticModListContent = function()
        return { nodes = { { nodes = { { nodes = { { nodes = { { native = true } } } } } } } } }
    end },
}
G = { FUNCS = {}, C = { BLUE = {} } }
local C = {}
dofile("Mods/BalatroCoop/src/mod_center.lua")(C)
local M = C.mod_center
local info = M.installed()[1]
assert(info.state == "enabled" and info.in_mods)
assert(not M.change(info, "disable"))
assert(M.pending() and M.installed()[1].state == "disabled")
assert(SMODS.Mods.TestMod.should_enable == false)
love.filesystem.remove("bcoop-mod-center/pending")
assert(not M.change(M.installed()[1], "enable"))
assert(not blacklisted and SMODS.Mods.TestMod.should_enable == true)
assert(M.installed()[1].state == "enabled")
require("SMODS.preflight.loader").addToBlacklist(folder)
assert(M.installed()[1].state == "disabled")

C.is_zh = function() return true end
G.FUNCS.mods_button = function() G.stock_returned = true end
function UIBox_button(args) return args end
dofile("Mods/BalatroCoop/src/mod_center_ui.lua")(C)
C.install_mod_center_ui()
local title = SMODS.GUI.staticModListContent().nodes[1].nodes[1].nodes[1]
assert(title.nodes[1].native and title.nodes[2].button == "coop_mod_open")
G.FUNCS.coop_mod_close()
assert(G.stock_returned)
print("PASS: manager and the stock Mods menu share enable state and navigation")

local cartomancer_version = { version_number = "4.17.9", description = "Quality of life features and optimizations", file_size = 4096 }
local cartomancer = { full_name = "stupxd-Cartomancer", owner = "stupxd", name = "Cartomancer", versions = {
    { version_number = "4.18.0", file_size = 4096 }, cartomancer_version,
} }
local new_mod = { full_name = "Author-NewMod", owner = "Author", name = "NewMod", versions = {
    { version_number = "1.0.0", description = "A new mod from the catalog.", file_size = 4096 },
} }
local blocked_mod = { full_name = "0_ERROR_team-0_ERROR", owner = "0_ERROR_team", name = "0_ERROR", versions = {
    { version_number = "1.0.0", file_size = 4096, dependencies = { "Steamodded-Steamodded-26.1002.0" } },
} }
M.catalog = { blocked_mod, new_mod, cartomancer }
C.state = { room = {}, ui = {}, market = {} }
C.hooks = {}
C.protocol = { register = function() end }
assert(not love.textinput, "Stock Android entry point does not register textinput")
dofile("Mods/BalatroCoop/src/lobby.lua")(C)
C.install_lobby()
assert(type(love.textinput) == "function")
G.STAGES = { MAIN_MENU = 1 }
G.STAGE = G.STAGES.MAIN_MENU
G.UIT = { R = "row", T = "text", C = "column" }
G.C.UI = { TEXT_LIGHT = {} }
G.TILESIZE = 20
G.LANG = { font = {
    FONT = { getWrap = function(_, text, width)
        assert(width > 120, "the wrapping width must be converted from tiles to font units")
        return #text, { text }
    end },
    FONTSCALE = 1, squish = 1,
} }
local screen
function create_UIBox_generic_options(args) return args end
function create_text_input(args) return args end
G.FUNCS.overlay_menu = function(args) G.OVERLAY_MENU = args; screen = args.definition.contents end
local editing
love.keyboard = { setTextInput = function(active) editing = active end }

local function text_on_screen(text)
    for _, item in ipairs(screen) do
        for _, node in ipairs(item.nodes or {}) do
            if node.config and node.config.text == text then return true end
        end
    end
    return false
end

local function details_button(pkg)
    for _, item in ipairs(screen) do
        for _, node in ipairs(item.nodes or {}) do
            if node.button == "coop_mod_details" and node.ref_table.value == pkg then return node end
        end
    end
end

G.FUNCS.coop_mod_open()
assert(text_on_screen("提供操作便利功能和性能优化。"), "Chinese discovery needs a readable synopsis")
assert(text_on_screen("暂无中文简介"), "packages added later must still appear")
local first
for _, item in ipairs(screen) do
    for _, node in ipairs(item.nodes or {}) do
        if not first and node.button == "coop_mod_details" then first = node.ref_table.value end
    end
end
assert(first == cartomancer, "Android-verified packages should lead the catalogue")
G.FUNCS.coop_mod_details({ config = { ref_table = assert(details_button(blocked_mod)).ref_table } })
assert(text_on_screen("需要 Steamodded 26.1002.0（当前 26.829.0）"))
for _, item in ipairs(screen) do
    for _, node in ipairs(item.nodes or {}) do assert(node.button ~= "coop_mod_install") end
end
M.show()
G.FUNCS.coop_mod_focus_search()
assert(editing)
love.textinput("0_ERROR")
love.keypressed("return")
assert(not editing and details_button(blocked_mod) and not details_button(cartomancer))
G.FUNCS.coop_mod_clear()
G.FUNCS.coop_mod_focus_search()
assert(editing)
love.textinput("性能优选")
love.keypressed("backspace")
assert(M.query == "性能优")
love.textinput("化")
love.keypressed("return")
assert(not editing and M.query == "性能优化" and details_button(cartomancer))
assert(not M.insert_search_text("不应写入"))

love.system.getClipboardText = function() return "  性能优化  " end
G.FUNCS.coop_mod_paste()
assert(M.query == "性能优化")
assert(not details_button(new_mod))
local result = assert(details_button(cartomancer))
assert(result.label[1] == cartomancer.full_name, "the official package name should remain visible")
G.FUNCS.coop_mod_details({ config = { ref_table = result.ref_table } })
assert(text_on_screen("提供操作便利功能和性能优化。"))
assert(text_on_screen("作者 stupxd · 4.17.9"))

local did_install = false
M.install = function(pkg, version, done)
    assert(pkg == cartomancer and version == cartomancer_version)
    did_install = true
    done()
end
G.FUNCS.coop_mod_install()
assert(did_install, "a translated search result should install the original package and version")

love.system.getClipboardText = function() return ("汉"):rep(45) end
G.FUNCS.coop_mod_paste()
assert(M.query == ("汉"):rep(44), "pasting a long search must preserve whole Chinese characters")
G.FUNCS.coop_mod_clear()
G.FUNCS.coop_mod_details({ config = { ref_table = assert(details_button(new_mod)).ref_table } })
assert(text_on_screen("暂无中文简介") and text_on_screen("A new mod from the catalog."))

C.is_zh = function() return false end
M.query = "CARTOMANCER"
G.FUNCS.coop_mod_search()
assert(not details_button(new_mod) and not text_on_screen("提供操作便利功能和性能优化。"))
G.FUNCS.coop_mod_details({ config = { ref_table = assert(details_button(cartomancer)).ref_table } })
assert(text_on_screen(cartomancer_version.description))
M.show()
local before_size = assert(details_button(cartomancer)).scale
G.FUNCS.coop_mod_font_size()
assert(files["bcoop-mod-font-size.txt"] == "3")
assert(assert(details_button(cartomancer)).scale > before_size)
G.FUNCS.coop_mod_font_size()
assert(files["bcoop-mod-font-size.txt"] == "1")
M.progress = { phase = "downloading", received = 17 * 1048576, total = 34 * 1048576 }
M.busy = true
M.show()
assert(text_on_screen("50% · 17.0 / 34.0 MiB"))
M.progress, M.busy = nil, false
local config_saved, closed = false, false
SMODS.save_all_config = function() config_saved = true end
local original_exit = os.exit
os.exit = function(status) assert(config_saved and status == 0); closed = true end
G.FUNCS.coop_mod_restart()
os.exit = original_exit
assert(closed, "Android mod changes should exit the process for a fresh launch")
print("PASS: discovery supports Chinese search and English fallback without changing package identity")
-- A new session must also accept the byte count returned by a successful read.
files["bcoop-mod-font-size.txt"] = "3"
dofile("Mods/BalatroCoop/src/mod_center_ui.lua")(C)
M.show()
assert(math.abs(assert(details_button(cartomancer)).scale - 0.34 * 1.25) < 0.0001)
files["bcoop-mod-font-size.txt"] = "corrupt"
dofile("Mods/BalatroCoop/src/mod_center_ui.lua")(C)
M.show()
assert(math.abs(assert(details_button(cartomancer)).scale - 0.34 * 1.12) < 0.0001)
G.SETTINGS = { language = "zh_CN" }
dofile("Mods/BalatroCoop/src/i18n.lua")(C)
C.cloud_checkpoint_position = function() return 7, "BLIND:7:Boss" end
G.FUNCS.coop_recover()
assert(text_on_screen("恢复到第 7 底注 · Boss 盲注选关"))
