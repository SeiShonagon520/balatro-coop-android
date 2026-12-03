-- Runs before Steamodded on Android and is also used by the manager.
return function()
    local fs = love.filesystem
    local root = "bcoop-mod-center"
    local pending = root .. "/pending"
    local booting = root .. "/booting"
    local paths = { root = root }

    function paths.active(key) return "Mods/bcoop_" .. key end
    function paths.disabled(key) return root .. "/disabled/" .. key end
    function paths.backup(key) return root .. "/backup/" .. key end
    function paths.trash(key) return root .. "/removed/" .. key end

    function paths.move(from, to)
        local save = fs.getSaveDirectory() .. "/"
        return os.rename(save .. from, save .. to)
    end

    function paths.prepare()
        for _, name in ipairs({ "disabled", "backup", "removed", "staging" }) do
            assert(fs.createDirectory(root .. "/" .. name))
        end
    end

    function paths.clear(path)
        local info = fs.getInfo(path)
        if not info then return end
        if info.type == "directory" then
            for _, child in ipairs(fs.getDirectoryItems(path)) do paths.clear(path .. "/" .. child) end
        end
        assert(fs.remove(path), "Cannot clear temporary Mod files")
    end

    function paths.pending() return fs.getInfo(pending) ~= nil end

    function paths.arm(key, previous)
        assert(fs.write(pending, key .. "|" .. previous))
        fs.remove(booting)
    end

    function paths.finish()
        fs.remove(pending)
        fs.remove(booting)
    end

    function paths.boot()
        local record = fs.read(pending)
        if not record then return end
        local key, previous = record:match("^([%w_%-]+)|([adn])$")
        if not key then return end
        local active, disabled, backup = paths.active(key), paths.disabled(key), paths.backup(key)
        if not fs.getInfo(booting) then
            if previous == "a" and not fs.getInfo(active) and fs.getInfo(backup) then
                assert(paths.move(backup, active))
                assert(fs.write(root .. "/recovered", key))
                paths.finish()
                return true
            end
            assert(fs.write(booting, record))
            return false
        end
        local relocated = false
        if previous == "a" and fs.getInfo(backup) then
            paths.clear(disabled)
            if fs.getInfo(active) then assert(paths.move(active, disabled)) end
            assert(paths.move(backup, active))
            relocated = true
        elseif previous ~= "a" and fs.getInfo(active) then
            paths.clear(disabled)
            assert(paths.move(active, disabled))
            relocated = true
        end
        assert(fs.write(root .. "/recovered", key))
        paths.finish()
        -- Lovely has already discovered this process's Mod paths.
        return relocated
    end

    function paths.mark_started()
        if fs.getInfo(booting) then paths.finish() end
    end

    return paths
end
