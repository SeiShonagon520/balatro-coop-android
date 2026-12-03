local files = {}
local function seed()
    files = {}
    for _, path in ipairs({ "Mods", "bcoop-mod-center", "bcoop-mod-center/disabled", "bcoop-mod-center/backup" }) do
        files[path] = true
    end
end

love = { filesystem = {
    getInfo = function(path)
        if files[path] == nil then return nil end
        return { type = files[path] == true and "directory" or "file" }
    end,
    read = function(path) return files[path] end,
    write = function(path, body) files[path] = body; return true end,
    remove = function(path) files[path] = nil; return true end,
    getSaveDirectory = function() return "/test" end,
    getDirectoryItems = function(path)
        local items = {}
        for name in pairs(files) do
            if name:sub(1, #path + 1) == path .. "/" then
                local relative = name:sub(#path + 2)
                if not relative:find("/", 1, true) then items[#items + 1] = relative end
            end
        end
        return items
    end,
} }
os.rename = function(from, to)
    from, to = from:sub(7), to:sub(7)
    if not files[from] or files[to] then return nil end
    local moved = {}
    for path, value in pairs(files) do
        if path == from or path:sub(1, #from + 1) == from .. "/" then
            moved[to .. path:sub(#from + 1)] = value
            files[path] = nil
        end
    end
    for path, value in pairs(moved) do files[path] = value end
    return true
end

local paths = dofile("Mods/BalatroCoop/src/mod_boot.lua")()
local key = "Example-Mod"
local active, disabled, backup = paths.active(key), paths.disabled(key), paths.backup(key)

seed()
files[active], files[active .. "/main.lua"] = true, "new"
paths.arm(key, "n")
assert(paths.boot() == false)
assert(paths.pending() and files[active .. "/main.lua"] == "new")
assert(paths.boot() == true)
assert(not paths.pending() and not files[active] and files[disabled .. "/main.lua"] == "new")

seed()
files[active], files[active .. "/main.lua"] = true, "new"
files[backup], files[backup .. "/main.lua"] = true, "old"
paths.arm(key, "a")
paths.boot()
paths.boot()
assert(not paths.pending() and files[active .. "/main.lua"] == "old" and files[disabled .. "/main.lua"] == "new")

seed()
files[active], files[active .. "/main.lua"] = true, "healthy"
paths.arm(key, "d")
paths.boot()
paths.mark_started()
paths.boot()
assert(not paths.pending() and files[active .. "/main.lua"] == "healthy")

seed()
files[backup], files[backup .. "/main.lua"] = true, "old"
paths.arm(key, "a")
assert(paths.boot() == true)
assert(not paths.pending() and files[active .. "/main.lua"] == "old")

seed()
files["bcoop-mod-center/pending"] = "../unsafe|a"
paths.boot()
assert(files["bcoop-mod-center/booting"] == nil)
print("PASS: Mod boot rollback, healthy restart and unsafe record rejection")
