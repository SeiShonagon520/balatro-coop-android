return function(C)
    local M = C.mod_center
    local zh = {
        title = "Mod 管理", entry = "发现与管理", discover = "发现", installed = "已安装", search = "搜索",
        paste = "粘贴", clear = "清空", refresh = "刷新目录", prev = "上一页", next = "下一页",
        install = "安装此版本", enable = "启用", disable = "禁用", remove = "删除",
        restore = "恢复为禁用", rollback = "恢复上一版", restart = "重启游戏",
        back = "返回", empty = "没有匹配的 Mod", wait = "正在下载…",
        current = "需要重启才会生效", confirm = "确认", dependencies = "依赖",
        unknown = "安卓未验证 · 联机未验证", android = "安卓加载已验证 · 联机未验证",
        enabled = "已启用", not_loaded = "已启用 · 未加载", disabled = "已禁用", removed = "已删除", saved = "已处理",
        author = "作者", delete_hint = "删除后可恢复文件，含此 Mod 内容的存档请先备份。",
        recovered = "上次启动未完成，已恢复之前的 Mod 状态。",
    }
    local en = {
        title = "Mod Manager", entry = "Discover & manage", discover = "Discover", installed = "Installed", search = "Search",
        paste = "Paste", clear = "Clear", refresh = "Refresh catalog", prev = "Previous", next = "Next",
        install = "Install this version", enable = "Enable", disable = "Disable", remove = "Delete",
        restore = "Restore as disabled", rollback = "Restore previous", restart = "Restart game",
        back = "Back", empty = "No matching mods", wait = "Downloading…",
        current = "Restart to apply changes", confirm = "Confirm", dependencies = "Dependencies",
        unknown = "Android unverified · Co-op unverified", android = "Android load verified · Co-op unverified",
        enabled = "Enabled", not_loaded = "Enabled · not loaded", disabled = "Disabled", removed = "Deleted", saved = "Done",
        author = "Author", delete_hint = "You can restore the files. Back up saves that use this mod first.",
        recovered = "The previous startup was interrupted. The Mod change was rolled back.",
    }

    local function t(key)
        return (C.is_zh() and zh or en)[key] or key
    end

    local function row(nodes)
        return { n = G.UIT.R, config = { align = "cm", padding = 0.04 }, nodes = nodes }
    end

    local function label(text, scale)
        return row({ { n = G.UIT.T, config = { text = tostring(text), scale = scale or 0.25, colour = G.C.UI.TEXT_LIGHT } } })
    end

    local function button(key, callback, payload, width)
        return UIBox_button({
            label = { t(key) }, button = callback, minw = width or 2, minh = 0.43,
            scale = 0.28, colour = G.C.BLUE, col = true, ref_table = payload ~= nil and { value = payload } or nil,
        })
    end

    local function overlay(items, back)
        G.FUNCS.overlay_menu({ definition = create_UIBox_generic_options({
            back_func = back or "coop_mod_close", contents = items,
        }) })
    end

    function M.show()
        M.open = true
        local status = M.busy and t("wait") or M.status
        if not status and M.pending() then status = t("current") end
        local recovered = love.filesystem.read("bcoop-mod-center/recovered")
        if not status and recovered then status = t("recovered") end
        local items = {
            label(t("title"), 0.44),
            row({
                button("discover", "coop_mod_tab", "discover", 2.7),
                button("installed", "coop_mod_tab", "installed", 2.7),
            }),
        }
        if status then items[#items + 1] = label(status:sub(1, 108), 0.23) end
        if M.pending() then items[#items + 1] = row({ button("restart", "coop_mod_restart", nil, 4) }) end
        if M.tab ~= "installed" then
            items[#items + 1] = row({
                create_text_input({
                    ref_table = M, ref_value = "query", extended_corpus = true,
                    max_length = 44, w = 4, id = "bcoop_mod_query", prompt_text = t("search"),
                }),
                button("search", "coop_mod_search"),
                button("paste", "coop_mod_paste"),
                button("clear", "coop_mod_clear"),
            })
        end

        local matches = {}
        if M.tab == "installed" then
            matches = M.installed()
        else
            local query = M.query:lower()
            for _, pkg in ipairs(M.catalog or {}) do
                if pkg.full_name:lower():find(query, 1, true) then matches[#matches + 1] = pkg end
            end
        end
        local pages = math.max(1, math.ceil(#matches / 4))
        M.page = math.min(M.page, pages)
        for i = (M.page - 1) * 4 + 1, math.min(M.page * 4, #matches) do
            local entry = matches[i]
            local title = entry.state and (entry.name .. " · " .. t(entry.state)) or entry.full_name
            items[#items + 1] = row({ button(title:sub(1, 56), "coop_mod_details", entry, 7) })
        end
        if #matches == 0 and not M.busy then items[#items + 1] = label(t("empty")) end
        local nav = {
            button("prev", "coop_mod_page", -1),
            button(M.page .. " / " .. pages, "coop_mod_search"),
            button("next", "coop_mod_page", 1),
        }
        if M.tab ~= "installed" then nav[#nav + 1] = button("refresh", "coop_mod_refresh") end
        items[#items + 1] = row(nav)
        overlay(items)
    end

    local function finish(error_text)
        if error_text and C.is_zh() then
            error_text = error_text:gsub("^Requires ", "需要先安装或启用 ")
                :gsub("^Download failed", "下载失败")
                :gsub("^Invalid catalog$", "目录数据无法读取")
                :gsub("^Restart before making another change$", "请先重启游戏，再进行下一项更改")
                :gsub("^Return to the main menu before installing a Mod$", "请先回到游戏主菜单，再安装 Mod")
        end
        M.status = error_text or t("saved")
        M.busy = false
        if M.open and G.OVERLAY_MENU then M.show() end
    end

    local function refresh()
        if M.busy then return end
        M.busy, M.status = true, nil
        M.show()
        M.fetch(function(err)
            M.busy, M.status = false, err
            if M.open and G.OVERLAY_MENU then M.show() end
        end)
    end

    local function details()
        local entry = M.selected
        if not entry then return M.show() end
        local items = { label((entry.full_name or entry.name):sub(1, 64), 0.4) }
        if entry.state then
            local state = entry.state == "enabled" and not entry.loaded and not M.pending() and "not_loaded" or entry.state
            items[#items + 1] = label(entry.version .. " · " .. t(state))
            local buttons = {}
            if entry.state == "enabled" then
                buttons[#buttons + 1] = button("disable", "coop_mod_change", "disable")
                if M.has_backup(entry) then buttons[#buttons + 1] = button("rollback", "coop_mod_change", "rollback") end
            elseif entry.state == "disabled" then
                buttons[#buttons + 1] = button("enable", "coop_mod_change", "enable")
            else
                buttons[#buttons + 1] = button("restore", "coop_mod_change", "restore", 3)
            end
            if entry.state ~= "removed" then buttons[#buttons + 1] = button("remove", "coop_mod_ask_remove") end
            items[#items + 1] = row(buttons)
        else
            local ver = entry.versions[M.version_index]
            items[#items + 1] = label(t("author") .. " " .. tostring(entry.owner) .. " · " .. tostring(ver.version_number))
            items[#items + 1] = label(t(M.android_verified and M.android_verified(entry, ver) and "android" or "unknown"))
            items[#items + 1] = label(string.format("%.1f MB", (tonumber(ver.file_size) or 0) / 1048576))
            if type(ver.dependencies) == "table" and #ver.dependencies > 0 then
                items[#items + 1] = label(t("dependencies"))
                for i = 1, math.min(#ver.dependencies, 3) do
                    items[#items + 1] = label(tostring(ver.dependencies[i]):sub(1, 72), 0.22)
                end
            end
            items[#items + 1] = row({
                button("<", "coop_mod_version", -1), button("install", "coop_mod_install", nil, 4),
                button(">", "coop_mod_version", 1),
            })
        end
        overlay(items, "coop_mod_show")
    end

    function C.install_mod_center_ui()
        if not G.FUNCS or love.system.getOS() ~= "Android" then return end
        local native_list = SMODS.GUI and SMODS.GUI.staticModListContent
        if native_list then
            SMODS.GUI.staticModListContent = function(...)
                local definition = native_list(...)
                local row = definition.nodes and definition.nodes[1]
                local column = row and row.nodes and row.nodes[1]
                local title = column and column.nodes and column.nodes[1]
                if title and title.nodes then
                    title.nodes[#title.nodes + 1] = button("entry", "coop_mod_open", nil, 4.0)
                end
                return definition
            end
        end
        G.FUNCS.coop_mod_open = function()
            if G.STAGE ~= G.STAGES.MAIN_MENU or C.state.room.tcp or C.state.room.connecting then
                return
            end
            SMODS.IN_MODS_TAB = nil
            M.page, M.tab, M.status = 1, M.tab or "discover", nil
            if not M.catalog and M.tab == "discover" then refresh() else M.show() end
        end
        G.FUNCS.coop_mod_close = function()
            M.open = false
            G.FUNCS.mods_button()
        end
        G.FUNCS.coop_mod_show = M.show
        G.FUNCS.coop_mod_tab = function(e)
            M.page, M.tab, M.status = 1, e.config.ref_table.value, nil
            if M.tab == "discover" and not M.catalog and not M.busy then refresh() else M.show() end
        end
        G.FUNCS.coop_mod_search = function() M.page = 1; M.show() end
        G.FUNCS.coop_mod_paste = function()
            M.query = (love.system.getClipboardText() or ""):gsub("[%c]", ""):sub(1, 44)
            G.FUNCS.coop_mod_search()
        end
        G.FUNCS.coop_mod_clear = function()
            M.query = ""
            G.FUNCS.coop_mod_search()
        end
        G.FUNCS.coop_mod_refresh = refresh
        G.FUNCS.coop_mod_page = function(e) M.page = math.max(1, M.page + e.config.ref_table.value); M.show() end
        G.FUNCS.coop_mod_details = function(e)
            if M.busy then return end
            M.selected, M.version_index = e.config.ref_table.value, 1
            details()
        end
        G.FUNCS.coop_mod_version = function(e)
            M.version_index = math.max(1, math.min(#M.selected.versions, M.version_index + e.config.ref_table.value))
            details()
        end
        G.FUNCS.coop_mod_install = function()
            if M.busy then return end
            M.busy, M.status = true, nil
            local entry = M.selected
            M.show()
            M.install(entry, entry.versions[M.version_index], finish)
        end
        G.FUNCS.coop_mod_change = function(e)
            local problem = M.change(M.selected, e.config.ref_table.value)
            finish(problem)
        end
        G.FUNCS.coop_mod_ask_remove = function()
            overlay({ label(t("delete_hint"), 0.25), row({ button("confirm", "coop_mod_change", "remove", 3) }) }, "coop_mod_show")
        end
        G.FUNCS.coop_mod_restart = function()
            if not M.busy then
                if SMODS.save_all_config then SMODS.save_all_config() end
                SMODS.restart_game()
            end
        end
    end
end
