return function(C)
    local split = C.protocol.split

    local function default_stats()
        return {
            p1_total = 0,
            p2_total = 0,
            p1_hands = 0,
            p2_hands = 0,
            p1_best = 0,
            p1_best_hand = "-",
            p2_best = 0,
            p2_best_hand = "-",
            p1_mvps = 0,
            p2_mvps = 0,
        }
    end

    function C.reset_coop_stats()
        C.state.stats = default_stats()
        C.state.report_rounds = {}
        C.state.report_stats_synced = nil
    end

    C.reset_coop_stats()

    function C.encode_stats(st)
        st = st or default_stats()
        return table.concat({
            "STATS_SYNC",
            tostring(st.p1_total or 0),
            tostring(st.p2_total or 0),
            tostring(st.p1_hands or 0),
            tostring(st.p2_hands or 0),
            tostring(st.p1_best or 0),
            tostring((st.p1_best_hand or "-"):gsub("|", "/")),
            tostring(st.p2_best or 0),
            tostring((st.p2_best_hand or "-"):gsub("|", "/")),
            tostring(st.p1_mvps or 0),
            tostring(st.p2_mvps or 0),
        }, "|")
    end

    local function tr(text)
        return C.tr and C.tr(text) or text
    end

    local function row_text(text, scale, colour)
        return {
            n = G.UIT.R,
            config = { align = "cm", padding = 0.04 },
            nodes = {
                { n = G.UIT.T, config = { text = text, scale = scale or 0.30, colour = colour or G.C.UI.TEXT_LIGHT } },
            },
        }
    end

    function C.show_coop_stats(outcome, record, back_func, export_status)
        local report = C.coop_report(outcome, record)
        local text, fmt = C.report_text, C.report_score
        local colors = { { 0.47, 0.85, 0.73, 1 }, { 0.76, 0.63, 0.94, 1 } }

        local function player_card(player)
            local winner = report.mvp == player.id
            local header = player.label .. (player.caption and (" · " .. player.caption) or "")
                .. (winner and " · MVP" or "")
            return {
                n = G.UIT.C,
                config = {
                    align = "cm", padding = 0.16, r = 0.12, minw = 4.3,
                    colour = G.C.BLACK, outline = winner and 1 or 0, outline_colour = G.C.GOLD,
                },
                nodes = {
                    row_text(header, 0.32, winner and G.C.GOLD or colors[player.id]),
                    row_text(fmt(player.total), 0.42, colors[player.id]),
                    row_text(text("Score contribution") .. " · " .. C.report_percent(player), 0.25),
                    row_text(text("Best single hand") .. " · " .. fmt(player.best), 0.25),
                    row_text(player.best_hand, 0.21),
                    row_text(text("Scored hands") .. " · " .. player.hands
                        .. "    " .. text("Round MVPs") .. " · " .. player.mvps, 0.24),
                },
            }
        end

        local first, second = report.players[1], report.players[2]
        local headline = report.mvp and (text("Match MVP") .. " · P" .. report.mvp)
            or first.share and text("Joint leaders") or text("No score recorded yet")
        local nodes = {
            row_text(text("Co-op match report"), 0.45),
            row_text(report.title .. "  ·  " .. headline, 0.29, report.mvp and G.C.GOLD or nil),
            row_text(text("Combined score") .. " · " .. fmt(report.total), 0.28),
        }
        if first.share then
            local track = { n = G.UIT.R, config = { align = "cm", padding = 0 }, nodes = {} }
            for _, player in ipairs(report.players) do
                if player.share > 0 then
                    track.nodes[#track.nodes + 1] = {
                        n = G.UIT.B, config = { w = 8.6 * player.share / 100, h = 0.12, colour = colors[player.id] },
                    }
                end
            end
            nodes[#nodes + 1] = track
        end
        nodes[#nodes + 1] = {
            n = G.UIT.R, config = { align = "cm", padding = 0.08 },
            nodes = { player_card(first), player_card(second) },
        }
        nodes[#nodes + 1] = {
            n = G.UIT.R, config = { align = "cm", padding = 0.08 },
            nodes = { UIBox_button({
                label = { text("Export HTML report") }, button = "coop_export_html",
                ref_table = { outcome = outcome, record = record, back = back_func },
                colour = G.C.BLUE, minw = 4.2, minh = 0.55, scale = 0.29, col = true,
            }) },
        }
        if export_status then nodes[#nodes + 1] = row_text(export_status, 0.22) end

        G.FUNCS.overlay_menu({
            definition = create_UIBox_generic_options({
                back_func = back_func or "exit_overlay_menu",
                contents = nodes,
            }),
        })
    end

    function C.install_result_hooks()
        local native_win = create_UIBox_win
        local native_loss = create_UIBox_game_over
        local function add_result(native, outcome)
            local definition = native()
            local room = C.state.room
            if not room.lobby_launched or not room.lobby_launch
                or G.GAME.balatro_coop_run ~= room.lobby_launch.run_id
            then
                return definition
            end
            local display = outcome == "LOSS" and G.GAME.balatro_coop_won and "WIN" or outcome
            if not room.result_overlay_return then
                C.record_coop_outcome(display)
                if outcome == "WIN" then G.GAME.balatro_coop_won = true end
                if outcome == "LOSS" then
                    C.close_coop_checkpoint()
                    C.send_message("RUN_FINISHED|" .. room.lobby_launch.run_id)
                end
            end
            local column = definition.nodes[1].nodes[2]
            column.nodes[#column.nodes + 1] = UIBox_button({
                label = { tr("CO-OP STATS") }, button = "coop_result_stats",
                colour = G.C.BLUE, minw = 3, minh = 0.55, scale = 0.33,
            })
            room.result_definition = outcome == "WIN" and create_UIBox_win or create_UIBox_game_over
            room.result_outcome = display
            return definition
        end
        function create_UIBox_win() return add_result(native_win, "WIN") end
        function create_UIBox_game_over() return add_result(native_loss, "LOSS") end
    end

    function C.show_coop_history(page)
        local records = C.coop_results()
        local start = (page - 1) * 6 + 1
        local contents = { row_text(tr("Co-op history"), 0.42) }
        if #records == 0 then contents[#contents + 1] = row_text(tr("No finished co-op runs yet.")) end
        for i = start, math.min(start + 5, #records) do
            local data = records[i]
            local outcome = tr(data.outcome == "WIN" and "Victory" or "Defeat")
            contents[#contents + 1] = UIBox_button({
                label = { data.saved_at .. " · " .. outcome .. " · " .. tostring(data.seed) },
                button = "coop_history_entry", ref_table = data,
                minw = 6, minh = 0.45, scale = 0.3, col = true,
            })
        end
        local pages = { n = G.UIT.R, config = { align = "cm", padding = 0.1 }, nodes = {} }
        if page > 1 then
            pages.nodes[#pages.nodes + 1] = UIBox_button({
                label = { tr("Previous") }, button = "coop_history_page", ref_table = { page = page - 1 },
                minw = 2, minh = 0.4, scale = 0.28, col = true,
            })
        end
        if start + 5 < #records then
            pages.nodes[#pages.nodes + 1] = UIBox_button({
                label = { tr("Next") }, button = "coop_history_page", ref_table = { page = page + 1 },
                minw = 2, minh = 0.4, scale = 0.28, col = true,
            })
        end
        contents[#contents + 1] = pages
        C.state.ui.history_page = page
        G.FUNCS.overlay_menu({ definition = create_UIBox_generic_options({
            back_func = "coop_lobby", contents = contents,
        }) })
    end

    local function handle(message)
        local p = split(message)
        if p[1] == "STATS_SYNC" then
            C.state.stats = {
                p1_total = tonumber(p[2]) or 0,
                p2_total = tonumber(p[3]) or 0,
                p1_hands = tonumber(p[4]) or 0,
                p2_hands = tonumber(p[5]) or 0,
                p1_best = tonumber(p[6]) or 0,
                p1_best_hand = p[7] or "-",
                p2_best = tonumber(p[8]) or 0,
                p2_best_hand = p[9] or "-",
                p1_mvps = tonumber(p[10]) or 0,
                p2_mvps = tonumber(p[11]) or 0,
            }
            C.state.report_stats_synced = true
            return true
        end
        return false
    end

    C.protocol.register("client", { "STATS_SYNC" }, handle)
end
