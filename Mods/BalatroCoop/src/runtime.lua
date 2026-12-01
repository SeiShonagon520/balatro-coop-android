return function(C)
    local R = { port = 22122 }
    C.runtime = R
    local loaded, backend = pcall(require, "socket")
    if loaded and type(backend) == "table" and type(backend.tcp) == "function"
        and type(backend.bind) == "function" and type(backend.gettime) == "function" then
        C.socket = backend
    else
        R.backend_error = tostring(backend)
        C.log.info("Networking unavailable; single-player remains available")
        C.log.debug(R.backend_error)
    end

    local function version_parts(value)
        local core, suffix = tostring(value):gsub("^v", ""):match("^(%d+%.%d+%.%d+)(.*)$")
        if not core then return nil end
        local parts = {}
        for part in core:gmatch("%d+") do parts[#parts + 1] = tonumber(part) end
        return parts, suffix
    end

    local function compare_versions(left, right)
        for i = 1, 3 do
            if left[i] ~= right[i] then return left[i] < right[i] and -1 or 1 end
        end
        return 0
    end

    function R.dependency_status(smods, lovely)
        local policy = C.release_config
        local versions = {steamodded = tostring(smods):gsub("^v", ""), lovely = tostring(lovely):gsub("^v", "")}
        for _, entry in ipairs(policy.compatibility.known_incompatible) do
            if (entry.steamodded or entry.lovely)
                and (not entry.steamodded or entry.steamodded == versions.steamodded)
                and (not entry.lovely or entry.lovely == versions.lovely) then
                return "Incompatible", entry.reason or "Known incompatible dependency version."
            end
        end
        local unverified, newer = false, false
        for _, name in ipairs({"steamodded", "lovely"}) do
            local limits = policy.compatibility[name]
            local parts, suffix = version_parts(versions[name])
            if not parts then
                unverified = true
            elseif compare_versions(parts, version_parts(limits.minimum)) < 0 then
                return "Incompatible", name .. " requires at least " .. limits.minimum .. ". Update it using its original installer."
            else
                if compare_versions(parts, version_parts(limits.supported_through)) > 0 then newer = true end
                if suffix ~= "" then unverified = true end
            end
        end
        if newer then return "Unverified", "Newer version detected — compatibility not yet verified" end
        if unverified then return "Unverified", "Version format or prerelease detected — compatibility not yet verified" end
        for _, profile in ipairs(policy.profiles) do
            if profile.status == "VERIFIED" and profile.steamodded == versions.steamodded and profile.lovely == versions.lovely then
                return "Verified", "Actual game use recorded; see dependency evidence for test scope."
            end
        end
        return "Supported", "Within the supported range; this exact combination has not been verified."
    end

    function R.check()
        local policy = C.release_config
        local lovely_ok, lovely = pcall(require, "lovely")
        local lovely_version = lovely_ok and type(lovely) == "table" and tostring(lovely.version) or "missing"
        local love_version = "unknown"
        if love and love.getVersion then
            local major, minor = love.getVersion()
            love_version = major .. "." .. minor
        end
        local game_version = G and G.VERSION or "unknown"
        local smods_version = tostring(SMODS and SMODS.version or "unknown")
        local system = love and love.system and love.system.getOS and love.system.getOS() or "unknown"
        local arch = jit and jit.arch or "unknown"
        local issues = {}
        if not C.socket then
            issues[#issues + 1] = "Network unavailable: LuaSocket is missing in this game runtime."
        else
            local ok, tcp = pcall(C.socket.tcp)
            if ok and tcp then
                tcp:close()
            else
                issues[#issues + 1] = "Could not open a network socket. Restart the game and check permissions/firewall."
            end
        end
        local is_windows = (system == "Windows" and arch == "x64")
        local is_android = (system == "Android" and (arch == "arm64" or arch == "arm" or arch == "x64" or arch == "x86"))
        if (not is_windows and not is_android) or _VERSION ~= "Lua 5.1" then
            issues[#issues + 1] = "Unsupported runtime: requires Windows x64 or Android (Lua 5.1)."
        end
        if love_version ~= policy.love then
            issues[#issues + 1] = "Unsupported game runtime (" .. tostring(love_version) .. "). Expected LOVE " .. tostring(policy.love)
        end
        if tostring(game_version) ~= policy.balatro then
            issues[#issues + 1] = "Balatro version differs from this alpha's supported version: " .. policy.balatro
        end
        local status, detail = R.dependency_status(smods_version, lovely_version)
        if not SMODS or not lovely_ok or type(lovely) ~= "table" then
            issues[#issues + 1] = "Missing Steamodded or Lovely. Repair the dependency using its original installer."
        end
        if status == "Incompatible" then issues[#issues + 1] = detail end
        R.compatibility_status = status
        R.compatibility_detail = detail
        R.report = {
            "BalatroCoop " .. C.MOD_VERSION .. " ALPHA / " .. C.PROTOCOL_VERSION,
            "Steamodded " .. smods_version .. " / Lovely " .. lovely_version,
            "Balatro " .. tostring(game_version) .. " / LOVE " .. love_version,
            "Network: " .. (C.socket and tostring(C.socket._VERSION or "LuaSocket") or "unavailable"),
            "Runtime: " .. tostring(jit and jit.version or _VERSION) .. " / " .. arch .. " / " .. system,
            "Dependencies: " .. status,
            detail,
        }
        R.issues = issues
        R.ready = #issues == 0
        return R.ready
    end

    function R.valid_ip(ip)
        if type(ip) ~= "string" then return false end
        local a, b, c, d = ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
        if not a then return false end
        for _, part in ipairs({a, b, c, d}) do
            if #part > 3 or tonumber(part) > 255 or (#part > 1 and part:sub(1, 1) == "0") then return false end
        end
        a = tonumber(a)
        return a > 0 and a < 224 and not (a == 127 and ip ~= "127.0.0.1")
            and ip ~= "255.255.255.255"
    end

    function R.parse_address(address)
        if type(address) ~= "string" then return nil end
        address = address:match("^%s*(.-)%s*$")
        local ip, port = address:match("^([%d.]+):(%d+)$")
        if ip then
            if #port > 5 then return nil end
            port = tonumber(port)
            if port < 1 or port > 65535 then return nil end
        else
            ip, port = address, R.port
        end
        if not R.valid_ip(ip) then return nil end
        return ip, port
    end

    function R.copy_diagnostics()
        R.check()
        local report = table.concat(R.report, "\n") .. "\n" .. table.concat(R.issues, "\n")
        if love.system and love.system.setClipboardText then
            love.system.setClipboardText(report)
        end
        return report
    end
end
