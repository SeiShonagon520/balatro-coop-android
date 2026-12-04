return function(C)
    local fs = love.filesystem
    local M = { query = "", page = 1 }
    C.mod_center = M
    local paths = assert(SMODS.load_file("src/mod_boot.lua", SMODS.current_mod.id))()()
    local root = paths.root
    local catalog_url = "https://thunderstore.io/c/balatro/api/v1/package/"
    local max_zip = 96 * 1024 * 1024
    local serial = 0
    local retired = {}

    local function valid_key(key)
        return type(key) == "string" and #key <= 100 and key:match("^[%w_%-]+$") ~= nil
    end

    local function valid_mod_id(id)
        return type(id) == "string" and #id > 0 and #id <= 100 and not id:find("%c") and not id:match("^%s*$")
    end

    local function safe_main_file(path)
        if type(path) ~= "string" or #path == 0 or #path >= 180 or path:find("[%c\\:]") then return nil end
        local clean = path:gsub("^%./", "")
        if clean:sub(1, 1) == "/" or clean:find("//", 1, true) or not clean:match("%.lua$") then return nil end
        for seg in clean:gmatch("[^/]+") do
            if seg == "." or seg == ".." or seg:match("[%. ]$") then return nil end
        end
        return clean
    end

    local function trim(s)
        return type(s) == "string" and s:match("^%s*(.-)%s*$") or ""
    end

    local function decode(text)
        if type(text) ~= "string" then return end
        if text:sub(1, 3) == "\239\187\191" then text = text:sub(4) end
        local ok, data = pcall(JSON.decode, text)
        return ok and type(data) == "table" and data or nil
    end

    local function parse_ver(s)
        s = tostring(s or ""):match("^%s*[vV]?(.-)%s*$")
        local major, minor_dot, minor, patch_dot, patch, rev =
            s:match("^(%d+)(%.?([%d%*]*))(%.?([%d%*]*))(.*)$")
        if not major then return nil end
        if (minor_dot ~= "" and minor == "") or (patch_dot ~= "" and patch == "") then return nil end
        return {
            major = tonumber(major),
            minor = minor:find("*", 1, true) and -2 or tonumber(minor) or 0,
            patch = patch:find("*", 1, true) and -2 or tonumber(patch) or 0,
            rev = rev or "",
            beta = rev and rev:sub(1, 1) == "~" and -1 or 0,
        }
    end

    local function ver_eq(a, b)
        local minor_wild = a.minor == -2 or b.minor == -2
        local patch_wild = a.patch == -2 or b.patch == -2
        local beta_wild = a.rev == "~" or b.rev == "~"
        return a.major == b.major
            and (a.minor == b.minor or minor_wild)
            and (a.patch == b.patch or minor_wild or patch_wild)
            and (a.rev == b.rev or minor_wild or patch_wild or beta_wild)
            and (beta_wild or a.beta == b.beta)
    end

    local function norm_lt(v)
        return {
            major = v.major + (v.minor == -2 and 1 or 0),
            minor = v.minor == -2 and 0 or (v.minor + (v.patch == -2 and 1 or 0)),
            patch = v.patch == -2 and 0 or v.patch,
            beta = v.beta,
            rev = v.rev,
        }
    end

    local function ver_lt(a, b)
        a, b = norm_lt(a), norm_lt(b)
        if a.major ~= b.major then return a.major < b.major end
        if a.minor ~= b.minor then return a.minor < b.minor end
        if a.patch ~= b.patch then return a.patch < b.patch end
        if a.beta ~= b.beta then return a.beta < b.beta end
        return a.rev < b.rev
    end

    local function match_op(op, actual, minimum)
        local a, b = parse_ver(actual), parse_ver(minimum)
        if not a or not b then
            return (op == "==" or op == ">=" or op == "<=") and tostring(actual) == tostring(minimum) or false
        end
        if op == "==" then return ver_eq(a, b) end
        if op == ">=" then return ver_eq(a, b) or ver_lt(b, a) end
        if op == "<=" then return ver_eq(a, b) or ver_lt(a, b) end
        if op == ">" or op == ">>" then return not ver_eq(a, b) and ver_lt(b, a) end
        if op == "<" or op == "<<" then return not ver_eq(a, b) and ver_lt(a, b) end
        return false
    end

    local function at_least(actual, minimum)
        return match_op(">=", actual, minimum)
    end

    local function android_http(url, limit, callback, archive)
        local ffi = require("ffi")
        local binary = "mod-center-native/https-" .. ffi.arch .. ".so"
        local path = root .. "/https-" .. ffi.arch .. ".so"
        if not M.native_http_prepared then
            local contents = fs.read(binary)
            if contents then
                assert(fs.createDirectory(root))
                if fs.read(path) ~= contents then assert(fs.write(path, contents)) end
            elseif not fs.getInfo(path, "file") then
                callback(nil, "Android HTTPS library missing")
                return
            end
            M.native_http_prepared = true
        end
        serial = serial + 1
        local channel_name = "bcoop.mod-center.http." .. serial
        local worker = love.thread.newThread([[
            require "love.thread"
            require "love.filesystem"
            local path, url, limit, channel_name, destination = ...
            local channel = love.thread.getChannel(channel_name)
            local file
            local ok, result = pcall(function()
                local https = assert(package.loadlib(path, "luaopen_https"))()
                local function request(range)
                    local headers = { ["User-Agent"] = "BalatroCoop-ModCenter/0.4", ["Accept-Encoding"] = "identity" }
                    if range then headers.Range = range end
                    local status, body, response = https.request(url, {headers = headers, timeout = 45})
                    if status == 0 or status == 408 or (status and status >= 500) then
                        status, body, response = https.request(url, {headers = headers, timeout = 45})
                    end
                    return status, body, response
                end
                if not destination then
                    local status, body = request()
                    if type(body) == "string" and #body > limit then return { status = 0, body = "Response too large" } end
                    return { status = status, body = body }
                end

                file = assert(love.filesystem.newFile(destination, "w"))
                local chunk_size = 2 * 1024 * 1024
                local received, total = 0, nil
                repeat
                    local last = received + chunk_size - 1
                    if total then last = math.min(last, total - 1) end
                    local status, body, response = request("bytes=" .. received .. "-" .. last)
                    if status == 200 and received > 0 then error("Package download was incomplete") end
                    if status ~= 206 and status ~= 200 then return { status = status or 0, body = body } end
                    assert(type(body) == "string" and #body > 0, "Package download was incomplete")
                    if status == 200 then
                        total = #body
                    else
                        local range
                        for name, value in pairs(response or {}) do
                            if name:lower() == "content-range" then range = value; break end
                        end
                        local first, current_last, reported
                        if type(range) == "string" then
                            first, current_last, reported = range:match("^bytes (%d+)%-(%d+)/(%d+)$")
                        end
                        first, current_last, reported = tonumber(first), tonumber(current_last), tonumber(reported)
                        assert(reported and first == received and current_last == received + #body - 1
                            and current_last <= last and current_last < reported and (not total or total == reported),
                            "Package download was incomplete")
                        total = reported
                    end
                    assert(total <= limit and received + #body <= limit, "Response too large")
                    assert(file:write(body), "Cannot write downloaded Mod")
                    received = received + #body
                    channel:push({ received = received, total = total })
                until received == total
                return { status = 200, file = destination }
            end)
            if file then file:close() end
            if not ok then result = { status = 0, body = tostring(result) } end
            if destination and not result.file then love.filesystem.remove(destination) end
            channel:push(result)
        ]])
        local channel = love.thread.getChannel(channel_name)
        local destination
        if archive then
            assert(fs.createDirectory(root))
            destination = root .. "/download-" .. serial .. ".zip"
        end
        M.http_request = { thread = worker, channel = channel, callback = callback, started = love.timer.getTime(), file = destination }
        worker:start(fs.getSaveDirectory() .. "/" .. path, url, limit, channel_name, destination)
    end

    local function progress(phase, received, total)
        M.progress = phase and { phase = phase, received = received, total = total } or nil
        if M.on_progress then M.on_progress() end
    end

    function M.poll()
        for i = #retired, 1, -1 do
            local request = retired[i]
            if not request.thread:isRunning() then
                if request.file then fs.remove(request.file) end
                table.remove(retired, i)
            end
        end
        if M.install_task then
            local install = M.install_task
            M.install_task = nil
            install()
            return
        end
        local request = M.http_request
        if not request then return end
        local result = request.channel:pop()
        while result and result.received do
            request.started = love.timer.getTime()
            progress("downloading", result.received, result.total)
            result = request.channel:pop()
        end
        if result then
            M.http_request = nil
            if result.status == 200 and (result.file or type(result.body) == "string") then
                request.callback(result.body, nil, result.file)
            else
                local problem = result.status == 0 and tostring(result.body or "") or ""
                local message = problem:match("^.-:%d+: (.+)$") or problem
                request.callback(nil, message ~= "" and message or ("Download failed (" .. tostring(result.status) .. ")"))
            end
        elseif request.thread:getError() or love.timer.getTime() - request.started > (request.file and 100 or 45) then
            M.http_request = nil
            retired[#retired + 1] = request
            request.callback(nil, "Download timed out or could not start")
        end
    end

    local function http(url, limit, callback, archive)
        if love.system.getOS() == "Android" then
            local ok, err = pcall(android_http, url, limit, callback, archive)
            if not ok then callback(nil, tostring(err)) end
            return
        end
        local ok, https = pcall(require, "https")
        if not ok or type(https) ~= "table" or not https.asyncRequest then
            local loader = love.filesystem.load("Mods/smods/libs/https/smods-https.lua")
            if not loader and SMODS.NFS and SMODS.path then
                local source = SMODS.NFS.read(SMODS.path .. "/libs/https/smods-https.lua")
                if source then loader = loadstring(source, "=ModCenterHTTP") end
            end
            if loader then ok, https = pcall(loader) end
        end
        if not ok or type(https) ~= "table" or not https.asyncRequest then
            callback(nil, "HTTPS unavailable")
            return
        end
        local started, err = pcall(https.asyncRequest, url, {
            headers = { ["User-Agent"] = "BalatroCoop-ModCenter/0.4" },
            timeout = 20,
        }, function(status, body)
            if status == 200 and type(body) == "string" and #body <= limit then callback(body)
            else callback(nil, "Download failed (" .. tostring(status) .. ")") end
        end)
        if not started then callback(nil, tostring(err)) end
    end

    local function package_meta(path)
        return decode(fs.read(path .. "/.bcoop-package") or fs.read(path .. "/.bcoop-package.json"))
    end

    local function native_disabled(key)
        local folder = "bcoop_" .. key
        for line in (fs.read("Mods/lovely/blacklist.txt") or ""):gmatch("[^\r\n]+") do
            if line == folder then return true end
        end
        return fs.getInfo(paths.active(key) .. "/.lovelyignore", "file") ~= nil
    end

    local function native_toggle(key, meta, enabled)
        local folder = "bcoop_" .. key
        local loader = require "SMODS.preflight.loader"
        if enabled then
            if fs.getInfo(paths.active(key) .. "/.lovelyignore", "file") then
                assert(fs.remove(paths.active(key) .. "/.lovelyignore"))
            end
            loader.removeFromBlacklist(folder)
        elseif not native_disabled(key) then
            loader.addToBlacklist(folder)
        end
        assert(native_disabled(key) == not enabled, "Unable to update the Mods list")
        local mod = SMODS.Mods[meta.id]
        if mod and mod.blacklist_name == folder then
            mod.should_enable, mod.blacklisted = enabled, not enabled
        end
    end

    function M.android_verified(pkg, version)
        return pkg.full_name == "stupxd-Cartomancer" and version.version_number == "4.17.9"
    end

    function M.installed()
        local installed = {}
        for _, parent in ipairs({ "Mods", root .. "/disabled", root .. "/removed" }) do
            for _, dir in ipairs(fs.getDirectoryItems(parent)) do
                local key = parent == "Mods" and dir:match("^bcoop_(.+)$") or dir
                if valid_key(key) and (parent ~= "Mods" or dir == "bcoop_" .. key) then
                    local meta = package_meta(parent .. "/" .. dir)
                    if meta and meta.key == key then
                        meta.in_mods = parent == "Mods"
                        meta.state = meta.in_mods and (native_disabled(key) and "disabled" or "enabled")
                            or parent == root .. "/disabled" and "disabled" or "removed"
                        local ids = type(meta.ids) == "table" and #meta.ids > 0 and meta.ids or { meta.id }
                        local is_loaded = false
                        for _, id in ipairs(ids) do
                            local loaded = SMODS.Mods[id]
                            if loaded and loaded.can_load and not loaded.disabled then
                                is_loaded = true
                                break
                            end
                        end
                        meta.loaded = is_loaded
                        installed[#installed + 1] = meta
                    end
                end
            end
        end
        table.sort(installed, function(a, b) return a.key < b.key end)
        return installed
    end

    function M.fetch(done)
        http(catalog_url, 8 * 1024 * 1024, function(body, err)
            local result = decode(body)
            if not result then done(err or "Invalid catalog"); return end
            local index = {}
            for _, pkg in ipairs(result) do
                if valid_key(pkg.full_name) and not pkg.is_deprecated and not pkg.has_nsfw_content
                    and type(pkg.versions) == "table" and #pkg.versions > 0
                    and pkg.full_name ~= "Steamodded-Steamodded" and pkg.full_name ~= "Steamopollys-Steamodded"
                    and pkg.full_name ~= "Thunderstore-lovely"
                then index[#index + 1] = pkg end
            end
            table.sort(index, function(a, b) return a.full_name:lower() < b.full_name:lower() end)
            M.catalog = index
            done()
        end)
    end

    local function dependencies(list)
        for _, dep in ipairs(list or {}) do
            local name, ver = dep:match("^(.*)%-(%d+%.%d+%.%d+)$")
            local actual
            if name == "Steamodded-Steamodded" or name == "Steamopollys-Steamodded" then
                actual = SMODS.version
            elseif name == "Thunderstore-lovely" then
                local ok, lovely = pcall(require, "lovely")
                actual = ok and lovely.version
            elseif name then
                local meta = not native_disabled(name) and package_meta(paths.active(name))
                actual = meta and meta.version
            end
            if not ver or not actual or not at_least(actual, ver) then
                return "Requires " .. dep, actual
            end
        end
    end

    local function constraint_ops(item, id_len)
        local ops = {}
        for expr in item:gmatch("%((.-)%)") do
            local op, ver = expr:match("^%s*([><=][><=]?)%s*(.-)%s*$")
            if op and ver ~= "" then ops[#ops + 1] = { op = op, ver = ver } end
        end
        if #ops == 0 and #item > id_len then
            for op, ver in item:sub(id_len + 1):gmatch("([><=][><=]?)%s*([^%s,<>=]+)") do
                ops[#ops + 1] = { op = op, ver = ver }
            end
        end
        return ops
    end

    local function matches_ops(actual, ops)
        if not actual then return false end
        for _, rule in ipairs(ops) do
            if not match_op(rule.op, actual, rule.ver) then return false end
        end
        return true
    end

    local function constraints(meta, existing_ids)
        local ok, lovely = pcall(require, "lovely")
        local versions = { Steamodded = SMODS.version, Lovely = ok and lovely.version, Balatro = G.VERSION }
        for _, dependency in ipairs(meta.dependencies or {}) do
            if type(dependency) == "string" and trim(dependency) ~= "" then
                local satisfied = false
                for item in (dependency .. "|"):gmatch("(.-)|") do
                    local part = trim(item)
                    local raw_id = part:match("^([^(<>=]+)")
                    local id = trim(raw_id or "")
                    if id ~= "" then
                        local ops = constraint_ops(part, #(raw_id or ""))
                        local installed = SMODS.Mods[id]
                        local direct = versions[id] or installed and installed.can_load and not installed.disabled and (installed.version or "0.0.0")
                        if matches_ops(direct, ops) then
                            satisfied = true
                            break
                        end
                        for _, provided in ipairs(SMODS.provided_mods and SMODS.provided_mods[id] or {}) do
                            if provided.mod and provided.mod.can_load and not provided.mod.disabled
                                and matches_ops(provided.version or provided.mod.version or "0.0.0", ops)
                            then
                                satisfied = true
                                break
                            end
                        end
                        if satisfied then break end
                    end
                end
                if not satisfied then return "Requires " .. dependency end
            end
        end
        local ignored = {}
        if type(existing_ids) == "table" then
            for _, id in ipairs(existing_ids) do ignored[id] = true end
        elseif type(existing_ids) == "string" then
            ignored[existing_ids] = true
        end
        for _, id in ipairs(type(meta.ids) == "table" and #meta.ids > 0 and meta.ids or { meta.id }) do
            if id and not ignored[id] and SMODS.Mods[id] then
                return "A copy of " .. id .. " is already installed"
            end
        end
    end

    local function parse_legacy_header(content)
        if type(content) ~= "string" then return nil end
        if content:sub(1, 3) == "\239\187\191" then content = content:sub(4) end
        content = content:gsub("\r\n", "\n") .. "\n"
        if content:match("^(.-)\n") ~= "--- STEAMODDED HEADER" then return nil end
        local name = content:match("%-%-%- MOD_NAME: ([^\n]+)\n")
        local id = content:match("%-%-%- MOD_ID: ([^ \n]+)\n")
        local author = content:match("%-%-%- MOD_AUTHOR: %[(.-)%]\n")
        local description = content:match("%-%-%- MOD_DESCRIPTION: (.-)\n")
        if not name or not valid_mod_id(id) or not author or not description then return nil end
        local deps = {}
        local raw = content:match("%-%-%- DEPENDENCIES: %[(.-)%]\n")
            or content:match("%-%-%- DEPENDS: %[(.-)%]\n")
            or content:match("%-%-%- DEPS: %[(.-)%]\n")
        for dep in (raw or ""):gmatch("[^,]+") do
            local clean = trim(dep)
            if clean ~= "" then deps[#deps + 1] = clean end
        end
        return { id = id, name = trim(name), dependencies = deps }
    end

    local function inspect(mount, pkg_key)
        local count, size = 0, 0
        local json_by_dir, json_dirs = {}, {}
        local legacy_by_dir, legacy_dirs = {}, {}
        local lovely_dirs, lovely_list = {}, {}
        local native = { dll = true, exe = true, so = true, dylib = true, bat = true, ps1 = true, sh = true, apk = true }
        local function add_dir(map, order, dir, value)
            if not map[dir] then
                map[dir] = {}
                order[#order + 1] = dir
            end
            map[dir][#map[dir] + 1] = value
        end
        local function walk(path, depth, parent_name, parent_dir)
            assert(depth < 14, "ZIP folder depth exceeded")
            for _, name in ipairs(fs.getDirectoryItems(path)) do
                if name ~= "__MACOSX" and name ~= ".git" then
                    assert(name ~= "." and name ~= ".." and #name < 160 and not name:find("[/\\:%c]") and not name:match("^%.bcoop") and not name:match("[%. ]$"), "Unsafe ZIP path")
                    count = count + 1
                    assert(count <= 10000, "ZIP has too many entries")
                    local full = path .. "/" .. name
                    local item = assert(fs.getInfo(full))
                    if item.type == "directory" then
                        walk(full, depth + 1, name, path)
                    else
                        local ext = (name:match("%.([^.]+)$") or ""):lower()
                        assert(item.type == "file" and not native[ext], "ZIP includes unsupported executable files")
                        size = size + item.size
                        assert(size <= 320 * 1024 * 1024, "ZIP expands beyond the size limit")
                        if ext == "json" and item.size < 128 * 1024 then
                            local data = decode(fs.read(full))
                            local main_file = data and safe_main_file(data.main_file)
                            if data and valid_mod_id(data.id) and main_file and fs.getInfo(path .. "/" .. main_file, "file") then
                                add_dir(json_by_dir, json_dirs, path, { file = name, meta = data })
                            end
                        elseif ext == "lua" and item.size < 256 * 1024 then
                            local legacy = parse_legacy_header(fs.read(full))
                            if legacy then add_dir(legacy_by_dir, legacy_dirs, path, legacy) end
                        elseif name:lower() == "lovely.toml" then
                            if not lovely_dirs[path] then
                                lovely_dirs[path] = true
                                lovely_list[#lovely_list + 1] = path
                            end
                        elseif parent_name == "lovely" and ext == "toml" and parent_dir then
                            if not lovely_dirs[parent_dir] then
                                lovely_dirs[parent_dir] = true
                                lovely_list[#lovely_list + 1] = parent_dir
                            end
                        end
                    end
                end
            end
        end
        walk(mount, 0)
        if #json_dirs == 1 then
            local dir = json_dirs[1]
            local by_id, order = {}, {}
            for _, item in ipairs(json_by_dir[dir]) do
                local id = item.meta.id
                local prev = by_id[id]
                if not prev then
                    by_id[id] = item
                    order[#order + 1] = id
                elseif prev.file == "metadata.json" and item.file ~= "metadata.json" then
                    by_id[id] = item
                elseif not (type(prev.meta.dependencies) == "table" and #prev.meta.dependencies > 0)
                    and type(item.meta.dependencies) == "table" and #item.meta.dependencies > 0
                then
                    by_id[id] = item
                end
            end
            local ids, deps = {}, {}
            local primary = by_id[order[1]].meta
            for _, id in ipairs(order) do
                ids[#ids + 1] = id
                for _, dep in ipairs(by_id[id].meta.dependencies or {}) do deps[#deps + 1] = dep end
            end
            return {
                path = dir,
                meta = { id = primary.id, ids = ids, dependencies = deps },
            }
        end
        if #json_dirs == 0 and #legacy_dirs == 1 then
            local dir = legacy_dirs[1]
            local ids, seen, deps = {}, {}, {}
            for _, item in ipairs(legacy_by_dir[dir]) do
                if not seen[item.id] then
                    seen[item.id] = true
                    ids[#ids + 1] = item.id
                end
                for _, dep in ipairs(item.dependencies or {}) do deps[#deps + 1] = dep end
            end
            return {
                path = dir,
                meta = { id = ids[1], ids = ids, dependencies = deps },
            }
        end
        if #json_dirs == 0 and #legacy_dirs == 0 and #lovely_list == 1 then
            local id = "lovely-compat-" .. (pkg_key and ("bcoop_" .. pkg_key) or "mod")
            return {
                path = lovely_list[1],
                meta = { id = id, ids = { id }, dependencies = {}, lovely_only = true },
            }
        end
        error("ZIP must contain one Steamodded or Lovely Mod")
    end

    local function copy_tree(src, dst)
        assert(fs.createDirectory(dst))
        for _, name in ipairs(fs.getDirectoryItems(src)) do
            if name ~= "__MACOSX" and name ~= ".git" then
                local from, to = src .. "/" .. name, dst .. "/" .. name
                if fs.getInfo(from, "directory") then copy_tree(from, to)
                else assert(fs.write(to, assert(fs.read(from)))) end
            end
        end
    end

    function M.install_blocker(pkg, version)
        local need, available = dependencies(version.dependencies)
        if need then return need, available end
        if not valid_key(pkg.full_name) or type(pkg.owner) ~= "string" or not pkg.owner:match("^[%w_%-]+$")
            or type(pkg.name) ~= "string" or not pkg.name:match("^[%w_%-]+$")
            or type(version.version_number) ~= "string" or not version.version_number:match("^%d+%.%d+%.%d+$")
            or type(version.file_size) ~= "number"
        then return "Unsupported package" end
        if version.file_size > max_zip then return "Package exceeds the 96 MiB download limit" end
    end

    function M.install(pkg, version, done)
        if paths.pending() then done("Restart before making another change"); return end
        local blocker = M.install_blocker(pkg, version)
        if blocker then done(blocker); return end
        local url = "https://ccdn.thunderstore.io/live/repository/packages/"
            .. pkg.owner .. "-" .. pkg.name .. "-" .. version.version_number .. ".zip"
        progress("connecting", 0, version.file_size)
        local function finish(problem)
            M.progress = nil
            done(problem)
        end
        local function install(body, file)
            local room = C.state.room
            if room.tcp or room.connecting or G.STAGE ~= G.STAGES.MAIN_MENU then
                if file then fs.remove(file) end
                finish("Return to the main menu before installing a Mod")
                return
            end
            local zip, mount = file or root .. "/download.zip", "__bcoop_package__"
            local key = pkg.full_name
            local staged, active = root .. "/staging/" .. key, paths.active(key)
            local disabled, backup = paths.disabled(key), paths.backup(key)
            local committed, saved
            local ok, failure = pcall(function()
                paths.prepare()
                paths.clear(staged)
                if body then assert(fs.write(zip, body), "Cannot write downloaded Mod") end
                assert(fs.mount(zip, mount, false), "Invalid ZIP archive")
                local found = inspect(mount, key)
                for _, id in ipairs(found.meta.ids or { found.meta.id }) do
                    assert(id ~= "BalatroCoop" and id ~= "Steamodded" and id ~= "Lovely", "Built-in Mod is protected")
                end
                local existing = package_meta(active) or package_meta(disabled)
                local problem = constraints(found.meta, existing and (existing.ids or existing.id))
                assert(not problem, problem)
                copy_tree(found.path, staged)
                assert(fs.write(staged .. "/.bcoop-package", JSON.encode({
                    key = key, id = found.meta.id, ids = found.meta.ids, name = pkg.name, version = version.version_number,
                    dependencies = version.dependencies, runtime = found.meta.dependencies, lovely_only = found.meta.lovely_only,
                    fingerprint = love.data.encode("string", "hex", love.data.hash("sha256", body or assert(fs.newFileData(zip)))),
                })))
                if not fs.getInfo(active) and fs.getInfo(disabled, "directory") then
                    assert(package_meta(disabled), "Disabled directory is unmanaged")
                    paths.clear(backup)
                    assert(paths.move(disabled, backup))
                    saved = backup
                    if not paths.move(staged, disabled) then
                        paths.move(backup, disabled)
                        saved = nil
                        error("Cannot update the disabled Mod")
                    end
                    committed = true
                    return
                end
                if fs.getInfo(active, "directory") then
                    assert(package_meta(active), "Installed directory is unmanaged")
                    paths.clear(backup)
                    paths.arm(key, "a")
                    assert(paths.move(active, backup))
                    saved = backup
                else
                    paths.arm(key, "n")
                end
                assert(paths.move(staged, active))
                committed = true
                if fs.getInfo(disabled) then paths.clear(disabled) end
            end)
            fs.unmount(zip)
            fs.remove(zip)
            if not ok and not committed then
                if saved then paths.move(saved, active) end
                paths.finish()
            end
            pcall(paths.clear, staged)
            if ok then finish()
            else
                local message = tostring(failure)
                finish(message:match("^.-:%d+: (.+)$") or message)
            end
        end
        http(url, max_zip, function(body, err, file)
            if not body and not file then finish(err); return end
            progress("installing")
            M.install_task = function() install(body, file) end
        end, true)
    end

    function M.change(meta, action)
        if paths.pending() then return "Restart before making another change" end
        local key = meta.key
        if not valid_key(key) then return "Invalid Mod" end
        local active, disabled, removed, backup = paths.active(key), paths.disabled(key), paths.trash(key), paths.backup(key)
        local from = meta.in_mods and active or meta.state == "disabled" and disabled or removed
        local installed = package_meta(from)
        if not installed or installed.key ~= key then return "Mod no longer available" end
        local ok, err = pcall(function()
            paths.prepare()
            if action == "enable" then
                local problem = dependencies(installed.dependencies)
                    or constraints({ id = installed.id, ids = installed.ids, dependencies = installed.runtime },
                        meta.in_mods and (installed.ids or installed.id) or nil)
                assert(not problem, problem)
                assert(meta.in_mods or not fs.getInfo(active), "Enabled Mod already exists")
                paths.arm(key, "d")
                if not meta.in_mods then assert(paths.move(from, active)) end
                local ok_toggle, toggle_err = pcall(native_toggle, key, installed, true)
                if not ok_toggle then
                    if not meta.in_mods then paths.move(active, from) end
                    error(toggle_err, 0)
                end
            elseif action == "disable" then
                native_toggle(key, installed, false)
                paths.arm(key, "n")
            elseif action == "remove" then
                paths.clear(removed)
                assert(paths.move(from, removed))
                paths.arm(key, "n")
            elseif action == "restore" then
                assert(not fs.getInfo(active) and not fs.getInfo(disabled), "A copy of the Mod already exists")
                paths.arm(key, "n")
                assert(paths.move(from, active))
                local ok_toggle, toggle_err = pcall(native_toggle, key, installed, false)
                if not ok_toggle then
                    paths.move(active, from)
                    error(toggle_err, 0)
                end
            elseif action == "rollback" then
                assert(package_meta(backup), "No backup available")
                paths.arm(key, "a")
                local temp = root .. "/staging/" .. key
                paths.clear(temp)
                assert(paths.move(active, temp))
                if not paths.move(backup, active) then
                    paths.move(temp, active)
                    error("Cannot restore previous version")
                end
                assert(paths.move(temp, backup))
            end
        end)
        if not ok then paths.finish(); return tostring(err) end
    end

    function M.has_backup(meta)
        return package_meta(paths.backup(meta.key)) ~= nil
    end

    function M.started()
        paths.mark_started()
    end

    function M.pending()
        return paths.pending() or (SMODS.full_restart or 0) ~= 0
    end

    function C.mod_profile()
        local entries = {}
        for id, mod in pairs(SMODS.Mods or {}) do
            if id ~= "BalatroCoop" and id ~= "Steamodded" and id ~= "Lovely" and id ~= "Balatro" and mod.can_load and not mod.disabled then
                entries[#entries + 1] = id .. "@" .. tostring(mod.version or "?")
            end
        end
        if #entries == 0 then return "-" end
        local ok, lovely = pcall(require, "lovely")
        entries[#entries + 1] = "Steamodded@" .. tostring(SMODS.version)
        entries[#entries + 1] = "Lovely@" .. tostring(ok and lovely.version or "?")
        entries[#entries + 1] = "Balatro@" .. tostring(G.VERSION)
        table.sort(entries)
        return love.data.encode("string", "hex", love.data.hash("sha256", table.concat(entries, "\n")))
    end
end
