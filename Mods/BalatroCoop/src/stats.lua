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

    C.state.stats = default_stats()

    function C.reset_coop_stats()
        C.state.stats = default_stats()
    end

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

    local function fmt(n)
        n = tonumber(n) or 0
        if number_format then
            return number_format(n)
        end
        return tostring(math.floor(n))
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

    function C.show_coop_stats(outcome, record, back_func)
        local st = record and record.stats or C.state.stats or default_stats()
        local player_id = record and record.player_id or C.state.room.player_id
        local sum = (st.p1_total or 0) + (st.p2_total or 0)
        local p1_pct = sum > 0 and math.floor((st.p1_total / sum) * 100 + 0.5) or 50
        local p2_pct = sum > 0 and (100 - p1_pct) or 50

        local mvp_id = 0
        if (st.p1_total or 0) > (st.p2_total or 0) then
            mvp_id = 1
        elseif (st.p2_total or 0) > (st.p1_total or 0) then
            mvp_id = 2
        elseif (st.p1_best or 0) > (st.p2_best or 0) then
            mvp_id = 1
        elseif (st.p2_best or 0) > (st.p1_best or 0) then
            mvp_id = 2
        end

        local zh = C.is_zh and C.is_zh()
        local title = tr("CO-OP STATS / MVP")
        if outcome == "WIN" then
            title = zh and "双人通关 · 战绩结算" or "CO-OP VICTORY / STATS"
        elseif outcome == "LOSS" then
            title = zh and "对局结束 · 战绩结算" or "CO-OP GAME OVER / STATS"
        end

        local mvp_line
        if mvp_id == 0 then
            mvp_line = zh and "本局 MVP：势均力敌（平分秋色）" or "MVP: Tie!"
        else
            local tag = (player_id == mvp_id) and (zh and "（你）" or " (You)") or (zh and "（队友）" or " (Partner)")
            mvp_line = (zh and ("本局 MVP：玩家 P" .. mvp_id .. tag) or ("MVP: Player P" .. mvp_id .. tag))
        end

        local function player_card(id, total, pct, hands, best, best_hand, mvps)
            local is_me = player_id == id
            local is_mvp = mvp_id == id
            local header = "P" .. id .. (is_me and (zh and " (我方)" or " (You)") or (zh and " (队友)" or " (Partner)")) .. (is_mvp and " [MVP]" or "")
            local lines = {
                row_text(header, 0.34, is_mvp and G.C.GOLD or G.C.UI.TEXT_LIGHT),
                row_text((zh and "累计贡献：" or "Total Score: ") .. fmt(total) .. " (" .. pct .. "%)", 0.27),
                row_text((zh and "最高单手：" or "Best Hand: ") .. fmt(best) .. " (" .. tostring(best_hand or "-") .. ")", 0.24),
                row_text((zh and "出牌次数：" or "Hands Played: ") .. tostring(hands or 0) .. (zh and "  ·  单轮 MVP：" or "  ·  Round MVPs: ") .. tostring(mvps or 0), 0.24),
            }
            return {
                n = G.UIT.R,
                config = {
                    align = "cm",
                    padding = 0.1,
                    r = 0.1,
                    minw = 6.2,
                    colour = is_mvp and G.C.DYN_UI.MAIN or G.C.BLACK,
                    outline = is_mvp and 1 or 0,
                    outline_colour = G.C.GOLD,
                },
                nodes = {
                    { n = G.UIT.C, config = { align = "cm", padding = 0.03 }, nodes = lines },
                },
            }
        end

        local nodes = {
            row_text(title, 0.48, outcome == "WIN" and G.C.GOLD or G.C.UI.TEXT_LIGHT),
            row_text(mvp_line, 0.36, G.C.GOLD),
            row_text((zh and "双人合力总分：" or "Combined Total: ") .. fmt(sum), 0.28),
            player_card(1, st.p1_total, p1_pct, st.p1_hands, st.p1_best, st.p1_best_hand, st.p1_mvps),
            player_card(2, st.p2_total, p2_pct, st.p2_hands, st.p2_best, st.p2_best_hand, st.p2_mvps),
        }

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
            return true
        end
        return false
    end

    C.protocol.register("client", { "STATS_SYNC" }, handle)
end
