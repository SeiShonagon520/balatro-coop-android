return function(C)
    local M = C.mod_center
    local query_limit = 44
    local font_setting = "bcoop-mod-font-size.txt"
    local sizes = {
        { scale = 1, rows = 3, key = "font_standard" },
        { scale = 1.12, rows = 3, key = "font_large" },
        { scale = 1.25, rows = 2, key = "font_largest" },
    }
    local saved_text = love.filesystem.read(font_setting)
    local saved_size = tonumber(saved_text)
    local size_index = sizes[saved_size] and saved_size or 2

    local function font_scale(scale)
        return scale * sizes[size_index].scale
    end
    local editing_overlay
    local summaries = assert(SMODS.load_file("src/mod_center_zh.lua", SMODS.current_mod.id))()
    local zh = {
        title = "Mod 管理", entry = "发现与管理", discover = "发现", installed = "已安装", search = "搜索",
        paste = "粘贴", clear = "清空", refresh = "刷新目录", prev = "上一页", next = "下一页",
        search_hint = "名称、作者或简介", untranslated = "暂无中文简介",
        type_query = "输入搜索关键词", dependency = "需要 %s", dependency_available = "（当前 %s）",
        unsupported = "此包的格式不受支持", too_large = "下载包超出 96 MiB 上限",
        install = "安装此版本", enable = "启用", disable = "禁用", remove = "删除",
        restore = "恢复为禁用", rollback = "恢复上一版", restart = "退出并重开",
        back = "返回", empty = "没有匹配的 Mod", wait = "正在下载…",
        current = "退出游戏后重新打开即可生效", confirm = "确认", dependencies = "依赖",
        unknown = "安卓未验证 · 联机未验证", android = "安卓加载已验证 · 联机未验证",
        enabled = "已启用", not_loaded = "已启用 · 未加载", disabled = "已禁用", removed = "已删除", saved = "已处理",
        author = "作者", delete_hint = "删除后可恢复文件，含此 Mod 内容的存档请先备份。",
        recovered = "上次启动未完成，已恢复之前的 Mod 状态。",
        font_standard = "字号 标准", font_large = "字号 大", font_largest = "字号 特大",
        font_error = "字号设置未能保存。",
        connecting = "正在连接下载服务器…", installing = "下载完成，正在校验并安装…",
        progress_bytes = "%d%% · %.1f / %.1f MiB", progress_unknown = "已下载 %.1f MiB",
    }
    local en = {
        title = "Mod Manager", entry = "Discover & manage", discover = "Discover", installed = "Installed", search = "Search",
        paste = "Paste", clear = "Clear", refresh = "Refresh", prev = "Previous", next = "Next",
        search_hint = "Name or author",
        type_query = "Type to search", dependency = "Requires %s", dependency_available = " (have %s)",
        unsupported = "Unsupported package", too_large = "Package exceeds the 96 MiB download limit",
        install = "Install this version", enable = "Enable", disable = "Disable", remove = "Delete",
        restore = "Restore as disabled", rollback = "Restore previous", restart = "Close to apply",
        back = "Back", empty = "No matching mods", wait = "Downloading…",
        current = "Close and reopen the game to apply changes", confirm = "Confirm", dependencies = "Dependencies",
        unknown = "Android unverified · Co-op unverified", android = "Android load verified · Co-op unverified",
        enabled = "Enabled", not_loaded = "Enabled · not loaded", disabled = "Disabled", removed = "Deleted", saved = "Done",
        author = "Author", delete_hint = "You can restore the files. Back up saves that use this mod first.",
        recovered = "The previous startup was interrupted. The Mod change was rolled back.",
        font_standard = "Text M", font_large = "Text L", font_largest = "Text XL",
        font_error = "Text size could not be saved.",
        connecting = "Connecting to download server…", installing = "Downloaded. Checking and installing…",
        progress_bytes = "%d%% · %.1f / %.1f MiB", progress_unknown = "%.1f MiB downloaded",
    }

    local function t(key)
        return (C.is_zh() and zh or en)[key] or key
    end

    local function row(nodes)
        return { n = G.UIT.R, config = { align = "cm", padding = 0.04 }, nodes = nodes }
    end

    local function label(text, scale)
        return row({ { n = G.UIT.T, config = { text = tostring(text), scale = font_scale(scale or 0.33), colour = G.C.UI.TEXT_LIGHT } } })
    end

    local function text_prefix(text, length)
        local count = 0
        for position in text:gmatch("()[^\128-\191]") do
            if count == length then return text:sub(1, position - 1) end
            count = count + 1
        end
        return text
    end

    local function summary_lines(text, scale, tiles)
        if type(text) ~= "string" then return {} end
        text = text:gsub("%s+", " "):gsub("%c", ""):match("^ *(.-) *$")
        if text == "" then return {} end
        local font = G.LANG.font
        local width = (tiles or 7.4) * G.TILESIZE / (font.squish * font_scale(scale) * font.FONTSCALE)
        local _, lines = font.FONT:getWrap(text, width)
        return lines
    end

    local function search_active()
        return editing_overlay ~= nil and G.OVERLAY_MENU == editing_overlay
    end

    local function update_search_display()
        local lines = summary_lines(M.query, 0.34, 3.25)
        if #lines > 1 then
            M.query_display = "…" .. lines[#lines]
        else
            M.query_display = lines[1] or t(search_active() and "type_query" or "search_hint")
        end
    end

    local function stop_search_input()
        if not editing_overlay then return end
        editing_overlay = nil
        love.keyboard.setTextInput(false)
        update_search_display()
    end

    function M.insert_search_text(text)
        if not search_active() then return false end
        M.query = text_prefix(M.query .. text:gsub("%c", ""), query_limit)
        update_search_display()
        return true
    end

    local function search_field()
        return {
            n = G.UIT.C,
            config = {
                align = "cm", minw = 3.5, maxw = 3.7, minh = 0.56, r = 0.1, padding = 0.04,
                colour = G.C.BLUE, hover = true, shadow = true, button = "coop_mod_focus_search",
            },
            nodes = { row({ {
                n = G.UIT.T,
                config = { ref_table = M, ref_value = "query_display", scale = font_scale(0.34), colour = G.C.UI.TEXT_LIGHT },
            } }) },
        }
    end

    local function preferred_version(pkg)
        for i, version in ipairs(pkg.versions) do
            if M.android_verified(pkg, version) then return i end
        end
        return 1
    end

    local function blocker_text(reason, available)
        local dep = reason:match("^Requires (.+)$")
        if dep then
            dep = dep:gsub("^Steamodded%-Steamodded%-", "Steamodded ")
                :gsub("^Steamopollys%-Steamodded%-", "Steamodded ")
                :gsub("^Thunderstore%-lovely%-", "Lovely ")
            return string.format(t("dependency"), dep)
                .. (available and string.format(t("dependency_available"), tostring(available)) or "")
        end
        return t(reason == "Package exceeds the 96 MiB download limit" and "too_large" or "unsupported")
    end

    local function button(key, callback, payload, width, lines)
        return UIBox_button({
            label = lines or { t(key) }, button = callback, minw = width or 1.65, minh = 0.50,
            scale = font_scale(0.34), colour = G.C.BLUE, col = true,
            ref_table = payload ~= nil and { value = payload } or nil,
        })
    end

    local function fitted_lines(text, scale, tiles, max_lines)
        local lines = summary_lines(text, scale, tiles)
        if #lines <= max_lines then return lines end
        local line = lines[max_lines]
        while line ~= "" and #summary_lines(line .. "…", scale, tiles) > 1 do
            line = line:gsub("[^\128-\191][\128-\191]*$", "")
        end
        lines[max_lines] = line .. "…"
        for i = #lines, max_lines + 1, -1 do lines[i] = nil end
        return lines
    end

    local function add_lines(items, text, scale, max_lines)
        for _, line in ipairs(fitted_lines(text, scale, 7.4, max_lines)) do
            items[#items + 1] = label(line, scale)
        end
    end

    local function overlay(items, back)
        G.FUNCS.overlay_menu({ definition = create_UIBox_generic_options({
            back_func = back or "coop_mod_close", contents = items,
        }) })
    end

    local function download_status(items)
        local p = M.progress
        if not p then return end
        if p.phase ~= "downloading" then
            items[#items + 1] = label(t(p.phase), 0.33)
            return
        end
        local received, total = (p.received or 0) / 1048576, (p.total or 0) / 1048576
        if total <= 0 then
            items[#items + 1] = label(string.format(t("progress_unknown"), received), 0.33)
            return
        end
        local fraction = math.min(1, received / total)
        items[#items + 1] = label(string.format(t("progress_bytes"), math.floor(fraction * 100), received, total), 0.33)
        local fill, width = {}, 6.8
        if fraction > 0 then
            fill[#fill + 1] = { n = G.UIT.C, config = { colour = G.C.GREEN, minw = width * fraction, minh = 0.14 } }
        end
        if fraction < 1 then
            fill[#fill + 1] = { n = G.UIT.C, config = { colour = G.C.GREY, minw = width * (1 - fraction), minh = 0.14 } }
        end
        items[#items + 1] = row(fill)
    end

    function M.show()
        M.open = true
        local editing = search_active()
        if not M.busy and love.filesystem.read("bcoop-mod-center/recovered") then
            if love.filesystem.remove then love.filesystem.remove("bcoop-mod-center/recovered") end
            M.status = M.status or t("recovered")
        end
        local status = M.busy and not M.progress and t("wait") or M.status
        if not status and M.pending() then status = t("current") end
        local items = {
            label(t("title"), 0.44),
            row({
                button("discover", "coop_mod_tab", "discover", 2.15),
                button("installed", "coop_mod_tab", "installed", 2.15),
                button(sizes[size_index].key, "coop_mod_font_size", nil, 2.35),
            }),
        }
        if status and not M.progress then add_lines(items, status, 0.32, 2) end
        download_status(items)
        if M.pending() then items[#items + 1] = row({ button("restart", "coop_mod_restart", nil, 4) }) end
        if M.tab ~= "installed" then
            update_search_display()
            items[#items + 1] = row({
                search_field(),
                button("search", "coop_mod_search", nil, 1.25),
                button("paste", "coop_mod_paste", nil, 1.25),
                button("clear", "coop_mod_clear", nil, 1.25),
            })
        end

        local chinese = C.is_zh()
        local matches = {}
        if M.tab == "installed" then
            matches = M.installed()
        else
            local query = M.query:lower():match("^%s*(.-)%s*$")
            local groups = { {}, {}, {} }
            for _, pkg in ipairs(M.catalog or {}) do
                local summary = chinese and summaries[pkg.full_name]
                if pkg.full_name:lower():find(query, 1, true) or (summary and summary:lower():find(query, 1, true)) then
                    local version = pkg.versions[preferred_version(pkg)]
                    local group = M.install_blocker(pkg, version) and groups[3]
                        or M.android_verified(pkg, version) and groups[1] or groups[2]
                    group[#group + 1] = pkg
                end
            end
            for _, group in ipairs(groups) do
                for _, pkg in ipairs(group) do matches[#matches + 1] = pkg end
            end
        end
        local page_size = sizes[size_index].rows
        local pages = math.max(1, math.ceil(#matches / page_size))
        M.page = math.min(M.page, pages)
        for i = (M.page - 1) * page_size + 1, math.min(M.page * page_size, #matches) do
            local entry = matches[i]
            local title = entry.state and (entry.name .. " · " .. t(entry.state)) or entry.full_name
            local title_lines = fitted_lines(title, 0.34, 6.85, 2)
            items[#items + 1] = row({ button(title, "coop_mod_details", entry, 7.05, title_lines) })
            if chinese then
                local summary = summaries[entry.full_name or entry.key] or t("untranslated")
                add_lines(items, summary, 0.33, 1)
            end
        end
        if #matches == 0 and not M.busy and (M.tab == "installed" or M.catalog) then
            items[#items + 1] = label(t("empty"))
        end
        local nav = {
            button("prev", "coop_mod_page", -1),
            button(M.page .. " / " .. pages, "coop_mod_search"),
            button("next", "coop_mod_page", 1),
        }
        if M.tab ~= "installed" then nav[#nav + 1] = button("refresh", "coop_mod_refresh") end
        items[#items + 1] = row(nav)
        overlay(items)
        if editing then editing_overlay = G.OVERLAY_MENU end
    end

    local function localized_status(error_text)
        if error_text and C.is_zh() then
            error_text = error_text:gsub("^Requires ", "需要先安装或启用 ")
                :gsub("^Download failed", "下载失败")
                :gsub("^Invalid catalog$", "目录数据无法读取")
                :gsub("^Download timed out or could not start$", "下载超时或未能启动")
                :gsub("^Package exceeds the 96 MiB download limit$", zh.too_large)
                :gsub("^Unsupported package$", zh.unsupported)
                :gsub("^Response too large$", zh.too_large)
                :gsub("^Package download was incomplete$", "下载不完整，请重试")
                :gsub("^Cannot write downloaded Mod$", "无法写入下载文件，请检查可用空间")
                :gsub("^Invalid ZIP archive$", "下载内容不是可读取的 ZIP 压缩包")
                :gsub("^ZIP has too many entries$", "压缩包文件数量过多")
                :gsub("^ZIP expands beyond the size limit$", "压缩包解包体积超过 320 MiB")
                :gsub("^ZIP must contain one Steamodded Mod with a JSON manifest$", "压缩包需要包含一个有效的 Steamodded 或 Lovely MOD")
                :gsub("^ZIP must contain one Steamodded or Lovely Mod$", "压缩包需要包含一个有效的 Steamodded 或 Lovely MOD")
                :gsub("^ZIP folder depth exceeded$", "压缩包目录层级过深")
                :gsub("^Unsafe ZIP path$", "压缩包包含不安全的路径名")
                :gsub("^ZIP includes unsupported executable files$", "压缩包包含不受支持的可执行文件")
                :gsub("^Built%-in Mod is protected$", "内置核心 Mod 受保护，无法覆盖")
                :gsub("^Android HTTPS library missing$", "缺少安卓 HTTPS 下载组件")
                :gsub("^HTTPS unavailable$", "当前环境不支持 HTTPS 下载")
                :gsub("^A copy of (.+) is already installed$", "检测到 %1 已存在其他副本，请勿重复安装")
                :gsub("^Mod no longer available$", "该 Mod 文件已不存在或不可用")
                :gsub("^Installed directory is unmanaged$", "Mods 目录中存在同名手动安装的 Mod，无法覆盖")
                :gsub("^Disabled directory is unmanaged$", "禁用目录中存在同名未受管 Mod，无法覆盖")
                :gsub("^Unable to update the Mods list$", "无法更新 Mod 启用状态列表")
                :gsub("^Enabled Mod already exists$", "Mods 目录中已存在启用的同名 Mod")
                :gsub("^A copy of the Mod already exists$", "该 Mod 已存在活动或禁用副本")
                :gsub("^No backup available$", "没有可供回滚的上一版本备份")
                :gsub("^Cannot restore previous version$", "无法恢复上一版本")
                :gsub("^Cannot update the disabled Mod$", "无法更新处于禁用状态的 Mod")
                :gsub("^Restart before making another change$", "请先重启游戏，再进行下一项更改")
                :gsub("^Return to the main menu before installing a Mod$", "请先回到游戏主菜单，再安装 Mod")
        end
        return error_text
    end

    local function finish(error_text)
        M.status = localized_status(error_text) or t("saved")
        M.busy = false
        if M.open and G.OVERLAY_MENU then M.show() end
    end

    local function refresh()
        if M.busy then return end
        M.busy, M.status = true, nil
        M.show()
        M.fetch(function(err)
            M.busy, M.status = false, localized_status(err)
            if M.open and G.OVERLAY_MENU then M.show() end
        end)
    end

    local function details()
        local entry = M.selected
        if not entry then return M.show() end
        local items = {}
        add_lines(items, entry.full_name or entry.name, 0.39, 2)
        local chinese = C.is_zh()
        local summary = chinese and summaries[entry.full_name or entry.key]
        if summary then
            add_lines(items, summary, 0.33, 5)
        end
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
            if not summary then
                if chinese then items[#items + 1] = label(t("untranslated")) end
                add_lines(items, ver.description, 0.33, 4)
            end
            add_lines(items, t("author") .. " " .. tostring(entry.owner) .. " · " .. tostring(ver.version_number), 0.33, 2)
            items[#items + 1] = label(t(M.android_verified and M.android_verified(entry, ver) and "android" or "unknown"))
            items[#items + 1] = label(string.format("%.1f MB", (tonumber(ver.file_size) or 0) / 1048576))
            if type(ver.dependencies) == "table" and #ver.dependencies > 0 then
                items[#items + 1] = label(t("dependencies"))
                for i = 1, math.min(#ver.dependencies, 3) do
                    add_lines(items, tostring(ver.dependencies[i]), 0.32, 1)
                end
            end
            local blocker, available = M.install_blocker(entry, ver)
            if blocker then
                add_lines(items, blocker_text(blocker, available), 0.33, 2)
            end
            local actions = {}
            if M.version_index > 1 then actions[#actions + 1] = button("<", "coop_mod_version", -1) end
            if not blocker then actions[#actions + 1] = button("install", "coop_mod_install", nil, 4) end
            if M.version_index < #entry.versions then actions[#actions + 1] = button(">", "coop_mod_version", 1) end
            if #actions > 0 then items[#items + 1] = row(actions) end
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
            stop_search_input()
            M.open = false
            G.FUNCS.mods_button()
        end
        M.on_progress = function()
            if M.open and G.OVERLAY_MENU then M.show() end
        end
        G.FUNCS.coop_mod_show = M.show
        G.FUNCS.coop_mod_font_size = function()
            stop_search_input()
            local first = (M.page - 1) * sizes[size_index].rows
            size_index = size_index % #sizes + 1
            M.page = math.floor(first / sizes[size_index].rows) + 1
            if not love.filesystem.write(font_setting, tostring(size_index)) then M.status = t("font_error") end
            M.show()
        end
        G.FUNCS.coop_mod_tab = function(e)
            stop_search_input()
            M.page, M.tab, M.status = 1, e.config.ref_table.value, nil
            if M.tab == "discover" and not M.catalog and not M.busy then refresh() else M.show() end
        end
        G.FUNCS.coop_mod_search = function()
            stop_search_input()
            M.page = 1
            M.show()
        end
        G.FUNCS.coop_mod_focus_search = function()
            editing_overlay = G.OVERLAY_MENU
            update_search_display()
            love.keyboard.setTextInput(true)
        end
        local keypressed = love.keypressed
        love.keypressed = function(key, ...)
            if search_active() then
                if key == "backspace" then
                    M.query = M.query:gsub("[^\128-\191][\128-\191]*$", "")
                    update_search_display()
                elseif key == "return" or key == "kpenter" then
                    G.FUNCS.coop_mod_search()
                elseif key == "escape" or key == "acback" then
                    stop_search_input()
                end
                return
            end
            if editing_overlay then stop_search_input() end
            if keypressed then return keypressed(key, ...) end
        end
        G.FUNCS.coop_mod_paste = function()
            local query = (love.system.getClipboardText() or ""):gsub("%c", ""):match("^%s*(.-)%s*$")
            M.query = text_prefix(query, query_limit)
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
            stop_search_input()
            local entry = e.config.ref_table.value
            M.selected, M.version_index = entry, entry.state and 1 or preferred_version(entry)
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
            local items = {}
            add_lines(items, t("delete_hint"), 0.33, 4)
            items[#items + 1] = row({ button("confirm", "coop_mod_change", "remove", 3) })
            overlay(items, "coop_mod_show")
        end
        G.FUNCS.coop_mod_restart = function()
            if not M.busy then
                if SMODS.save_all_config then SMODS.save_all_config() end
                -- Finishing the Android activity can retain an unusable SDL process.
                os.exit(0)
            end
        end
    end
end
