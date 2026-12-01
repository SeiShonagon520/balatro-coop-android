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
        C.state.ui.stats_shown_for_run = false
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

    function C.show_coop_stats(outcome)
        local st = C.state.stats or default_stats()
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
            local tag = (C.state.room.player_id == mvp_id) and (zh and "（你）" or " (You)") or (zh and "（队友）" or " (Partner)")
            mvp_line = (zh and ("本局 MVP：玩家 P" .. mvp_id .. tag) or ("MVP: Player P" .. mvp_id .. tag))
        end

        local function player_card(id, total, pct, hands, best, best_hand, mvps)
            local is_me = C.state.room.player_id == id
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
                back_func = "exit_overlay_menu",
                contents = nodes,
            }),
        })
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
