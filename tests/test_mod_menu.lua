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

-- End-to-end regression suite for real Thunderstore/Steamodded/Lovely ZIP layouts,
-- constraints, native disabled dependency detection, and one-shot recovered status.
do
    local vfiles, zip_files = {}, {}
    local blacklist = {}
    local function json_decode(s)
        local i = 1
        local function skip()
            while i <= #s and s:sub(i, i):match("%s") do i = i + 1 end
        end
        local parse
        local function str()
            i = i + 1
            local start = i
            while i <= #s and s:sub(i, i) ~= '"' do
                if s:sub(i, i) == "\\" then i = i + 2 else i = i + 1 end
            end
            local out = s:sub(start, i - 1)
            i = i + 1
            return out
        end
        parse = function()
            skip()
            local ch = s:sub(i, i)
            if ch == '"' then return str() end
            if ch == "{" then
                i = i + 1
                local obj = {}
                skip()
                if s:sub(i, i) == "}" then i = i + 1; return obj end
                while true do
                    skip()
                    local k = str()
                    skip(); i = i + 1
                    obj[k] = parse()
                    skip()
                    if s:sub(i, i) == "," then i = i + 1 else i = i + 1; break end
                end
                return obj
            end
            if ch == "[" then
                i = i + 1
                local arr = {}
                skip()
                if s:sub(i, i) == "]" then i = i + 1; return arr end
                while true do
                    arr[#arr + 1] = parse()
                    skip()
                    if s:sub(i, i) == "," then i = i + 1 else i = i + 1; break end
                end
                return arr
            end
            if s:sub(i, i + 3) == "true" then i = i + 4; return true end
            if s:sub(i, i + 4) == "false" then i = i + 5; return false end
            if s:sub(i, i + 3) == "null" then i = i + 4; return nil end
            local num = s:sub(i):match("^%-?%d+%.?%d*")
            i = i + #num
            return tonumber(num)
        end
        return parse()
    end
    local function json_encode(v)
        if type(v) == "string" then return '"' .. v:gsub('\\', '\\\\'):gsub('"', '\\"') .. '"' end
        if type(v) == "number" or type(v) == "boolean" then return tostring(v) end
        if type(v) ~= "table" then return "null" end
        if #v > 0 then
            local parts = {}
            for k = 1, #v do parts[k] = json_encode(v[k]) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local parts = {}
        for k, val in pairs(v) do parts[#parts + 1] = json_encode(tostring(k)) .. ":" .. json_encode(val) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    JSON = { decode = json_decode, encode = json_encode }
    package.preload["https"] = function()
        return {
            asyncRequest = function(_, _, cb) cb(200, "PKZIPMOCK") end,
        }
    end
    package.preload["lovely"] = function() return { version = "0.10.0" } end
    package.preload["SMODS.preflight.loader"] = function()
        return {
            addToBlacklist = function(name) blacklist[name] = true end,
            removeFromBlacklist = function(name) blacklist[name] = nil end,
        }
    end
    local function list_dir(dir)
        local prefix = dir == "" and "" or (dir .. "/")
        local seen, items = {}, {}
        for k in pairs(vfiles) do
            if k:sub(1, #prefix) == prefix then
                local rest = k:sub(#prefix + 1)
                local head = rest:match("^([^/]+)")
                if head and not seen[head] then
                    seen[head] = true
                    items[#items + 1] = head
                end
            end
        end
        table.sort(items)
        return items
    end
    local function path_info(path, filter)
        if vfiles[path] ~= nil then
            if filter and filter ~= "file" then return nil end
            return { type = "file", size = #vfiles[path] }
        end
        local prefix = path .. "/"
        for k in pairs(vfiles) do
            if k:sub(1, #prefix) == prefix then
                if filter and filter ~= "directory" then return nil end
                return { type = "directory", size = 0 }
            end
        end
        return nil
    end
    local mounted = false
    local orig_rename = os.rename
    os.rename = function(old_p, new_p)
        local prefix = "@save/"
        if old_p:sub(1, #prefix) ~= prefix or new_p:sub(1, #prefix) ~= prefix then
            return orig_rename(old_p, new_p)
        end
        local src, dst = old_p:sub(#prefix + 1), new_p:sub(#prefix + 1)
        local moved, sub = false, src .. "/"
        local snap = {}
        for k, v in pairs(vfiles) do snap[k] = v end
        for k, v in pairs(snap) do
            if k == src then
                vfiles[k] = nil; vfiles[dst] = v; moved = true
            elseif k:sub(1, #sub) == sub then
                vfiles[k] = nil; vfiles[dst .. "/" .. k:sub(#sub + 1)] = v; moved = true
            end
        end
        return moved or nil
    end
    love = {
        system = { getOS = function() return "Windows" end, getClipboardText = function() return "" end },
        timer = { getTime = function() return 100 end },
        data = {
            hash = function() return "0123456789abcdef" end,
            encode = function(_, _, d) return d end,
        },
        filesystem = {
            getSaveDirectory = function() return "@save" end,
            getInfo = path_info,
            getDirectoryItems = list_dir,
            read = function(path)
                if path == "Mods/lovely/blacklist.txt" then
                    local out = {}
                    for k in pairs(blacklist) do out[#out + 1] = k end
                    return table.concat(out, "\n")
                end
                local data = vfiles[path]
                if data == nil then return nil, "missing" end
                return data, #data
            end,
            write = function(path, value) vfiles[path] = value; return true end,
            remove = function(path)
                vfiles[path] = nil
                local prefix = path .. "/"
                for k in pairs(vfiles) do
                    if k:sub(1, #prefix) == prefix then vfiles[k] = nil end
                end
                return true
            end,
            createDirectory = function() return true end,
            mount = function(_, target)
                mounted = target
                for k, v in pairs(zip_files) do vfiles[target .. "/" .. k] = v end
                return true
            end,
            unmount = function()
                if mounted then
                    local prefix = mounted .. "/"
                    for k in pairs(vfiles) do
                        if k:sub(1, #prefix) == prefix then vfiles[k] = nil end
                    end
                    mounted = false
                end
                return true
            end,
        },
        keyboard = { setTextInput = function() end },
    }
    SMODS = {
        version = "26.829.0",
        current_mod = { id = "BalatroCoop" },
        Mods = {
            BalatroCoop = { can_load = true, version = "0.4.6" },
            Amulet = { can_load = true, version = "1.2.0" },
        },
        provided_mods = {
            Talisman = { { version = "2.2.0", mod = { can_load = true } } },
        },
        load_file = function(path) return assert(loadfile("Mods/BalatroCoop/" .. path)) end,
    }
    G.VERSION = "1.0.1o-FULL"
    local C2 = { is_zh = function() return true end, state = { room = {}, ui = {}, market = {} }, hooks = {} }
    dofile("Mods/BalatroCoop/src/mod_center.lua")(C2)
    local M2 = C2.mod_center
    dofile("Mods/BalatroCoop/src/mod_center_ui.lua")(C2)
    C2.install_mod_center_ui()

    local function install_zip(pkg, ver, tree)
        zip_files = tree
        local done_called, err_out = false, nil
        M2.install(pkg, ver, function(err) done_called = true; err_out = err end)
        M2.poll()
        assert(done_called, "expected install callback")
        return err_out
    end

    -- 1. Subdirectory main_file + UTF-8 BOM + OR dependency (`Talisman | Amulet`) + __MACOSX skip
    local err1 = install_zip(
        { full_name = "BakersDozenBagels-Bakery", owner = "BakersDozenBagels", name = "Bakery" },
        { version_number = "1.0.0", file_size = 1024, dependencies = {} },
        {
            ["Bakery/Bakery.json"] = "\239\187\191" .. '{"id":"Bakery","main_file":"src/main.lua","dependencies":["Talisman | Amulet (>=1.0.0)","Steamodded (>>1.0.0)","Steamodded (>=26.829.0)","Balatro (>=1.0.1n)"]}',
            ["Bakery/src/main.lua"] = "return {}",
            ["__MACOSX/._Bakery.json"] = "junk",
        }
    )
    assert(not err1, "Expected Bakery subpath/BOM/OR/>> to install, got: " .. tostring(err1))
    assert(vfiles["Mods/bcoop_BakersDozenBagels-Bakery/src/main.lua"] == "return {}")
    assert(not vfiles["Mods/bcoop_BakersDozenBagels-Bakery/__MACOSX/._Bakery.json"])
    vfiles["bcoop-mod-center/pending"] = nil

    -- 2. Same-directory duplicate JSON manifests (Paperback metadata.json + paperback.json)
    local err2 = install_zip(
        { full_name = "PaperbackedProjects-Paperback", owner = "PaperbackedProjects", name = "Paperback" },
        { version_number = "0.9.1", file_size = 1024, dependencies = {} },
        {
            ["metadata.json"] = '{"id":"paperback","main_file":"paperback.lua","dependencies":["Steamodded (>=26.829.0)"]}',
            ["paperback.json"] = '{"id":"paperback","main_file":"paperback.lua","dependencies":["Steamodded (>=26.829.0)"]}',
            ["paperback.lua"] = "return {}",
        }
    )
    assert(not err2, "Expected dual-JSON same-id mod (Paperback) to install, got: " .. tostring(err2))
    vfiles["bcoop-mod-center/pending"] = nil

    -- 3. Non-alphanumeric Steamodded mod ID with spaces + dot (`FNAF Balatro`)
    local err3 = install_zip(
        { full_name = "YUORKI-Fazbears", owner = "YUORKI", name = "Fazbears" },
        { version_number = "1.0.0", file_size = 1024, dependencies = {} },
        {
            ["manifest.json"] = '{"id":"FNAF Balatro","main_file":"core.lua"}',
            ["core.lua"] = "return {}",
        }
    )
    assert(not err3, "Expected space in manifest id to install, got: " .. tostring(err3))
    vfiles["bcoop-mod-center/pending"] = nil

    -- 4. Legacy --- STEAMODDED HEADER mod without JSON manifest
    local err4 = install_zip(
        { full_name = "Mikadoe-MikasMod", owner = "Mikadoe", name = "MikasMod" },
        { version_number = "1.2.0", file_size = 1024, dependencies = {} },
        {
            ["MikasMod/MikasMod.lua"] = "--- STEAMODDED HEADER\r\n--- MOD_NAME: Mika\r\n--- MOD_ID: MikasMod\r\n--- MOD_AUTHOR: [Mikadoe]\r\n--- MOD_DESCRIPTION: Legacy mod\r\n--- DEPENDENCIES: [Steamodded>=1.0.0]\r\nreturn {}",
        }
    )
    assert(not err4, "Expected legacy header mod to install, got: " .. tostring(err4))
    vfiles["bcoop-mod-center/pending"] = nil

    -- 5. Lovely-only mod (lovely/patch.toml) maps to Steamodded lovely-compat id
    local err5 = install_zip(
        { full_name = "MathIsFun0-Ankh", owner = "MathIsFun0", name = "Ankh" },
        { version_number = "1.0.0", file_size = 1024, dependencies = {} },
        {
            ["lovely/patch.toml"] = "[manifest]\nversion = \"1.0.0\"",
        }
    )
    assert(not err5, "Expected lovely-only mod to install, got: " .. tostring(err5))
    local ankh_meta = json_decode(vfiles["Mods/bcoop_MathIsFun0-Ankh/.bcoop-package"])
    assert(ankh_meta.id == "lovely-compat-bcoop_MathIsFun0-Ankh")
    vfiles["bcoop-mod-center/pending"] = nil

    -- 6. Wildcard version constraint (`26.1002.*`) + disabled dependency blocker
    local err6 = install_zip(
        { full_name = "AIJTeam-All_in_Jest", owner = "AIJTeam", name = "All_in_Jest" },
        { version_number = "1.0.0", file_size = 1024, dependencies = {} },
        {
            ["AIJ.json"] = '{"id":"AllInJest","main_file":"main.lua","dependencies":["Steamodded (>=26.1002.*)"]}',
            ["main.lua"] = "return {}",
        }
    )
    assert(err6 == "Requires Steamodded (>=26.1002.*)", "Expected wildcard failure, got: " .. tostring(err6))

    blacklist["bcoop_BakersDozenBagels-Bakery"] = true
    local blocker = M2.install_blocker(
        { full_name = "Author-Addon", owner = "Author", name = "Addon" },
        { version_number = "1.0.0", file_size = 1024, dependencies = { "BakersDozenBagels-Bakery-1.0.0" } }
    )
    assert(blocker == "Requires BakersDozenBagels-Bakery-1.0.0", "Expected blacklisted dependency to block, got: " .. tostring(blocker))

    -- 7. Crash-recovery notice displays once and removes bcoop-mod-center/recovered
    vfiles["bcoop-mod-center/recovered"] = "1"
    M2.busy, M2.status, M2.open = false, nil, false
    M2.show()
    assert(vfiles["bcoop-mod-center/recovered"] == nil, "Expected recovered marker to be consumed")
    assert(text_on_screen("上次启动未完成，已恢复之前的 Mod 状态。"))
    G.FUNCS.coop_mod_tab({ config = { ref_table = { value = "installed" } } })
    assert(not text_on_screen("上次启动未完成，已恢复之前的 Mod 状态。"))
    os.rename = orig_rename
    print("PASS: mod center supports subpaths, dual manifests, spaced IDs, legacy headers, lovely mods, wildcards, and one-shot recovery")
end
