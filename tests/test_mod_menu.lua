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
    read = function(path) return path == "Mods/lovely/blacklist.txt" and blacklisted and folder or files[path] end,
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
