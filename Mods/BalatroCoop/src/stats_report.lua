
return function(C)
    local mod_id = SMODS.current_mod.id
    local icons = assert(SMODS.load_file("src/report_icons.lua", mod_id))()
    local render_charts = assert(SMODS.load_file("src/report_charts.lua", mod_id))()

    local labels = {
        ["Co-op match report"] = "双人联机战报",
        ["Match in progress"] = "对局进行中",
        ["Victory"] = "双人通关",
        ["Defeat"] = "对局结束",
        ["Export HTML report"] = "导出 HTML 战报",
        ["No score recorded yet"] = "暂未记录分数",
        ["Score contribution"] = "得分贡献",
        ["Scored hands"] = "出牌次数",
        ["Combined score"] = "双人累计得分",
        ["Best single hand"] = "最高单手",
        ["Average per hand"] = "每手平均",
        ["Round MVPs"] = "单轮 MVP",
        ["Match MVP"] = "本局 MVP",
        ["Match medals"] = "本局勋章",
        ["Player details"] = "玩家详情",
        ["You"] = "你",
        ["Partner"] = "队友",
        ["Joint leaders"] = "并列领先",
        ["Ante"] = "底注",
        ["Stake"] = "赌注等级",
        ["Seed"] = "种子",
        ["Scoring details"] = "统计口径",
        ["Player comparison"] = "双人对比",
        ["Cumulative score by round"] = "逐轮累计得分",
        ["Performance radar"] = "表现雷达图",
        ["Recorded balance"] = "记录余额",
        ["Balance by round"] = "逐轮资金",
        ["Joker lineup"] = "小丑牌阵容",
        ["No Jokers held"] = "当前没有小丑牌",
        ["Lineup not recorded"] = "这场对局没有记录阵容",
        ["Balance not recorded"] = "暂无资金记录",
        ["Record uses the latest synced balance and lineup."] = "余额与阵容来自最近一次同步。",
        ["Base edition"] = "基础版",
        ["Foil"] = "闪箔",
        ["Holographic"] = "全息",
        ["Polychrome"] = "多彩",
        ["Negative"] = "负片",
        ["Round figures"] = "本局数据",
        ["Jokers held"] = "持有小丑牌",
        ["No settled round records available"] = "暂无已结算回合记录",
        ["Round details"] = "逐轮明细",
        ["Round"] = "回合",
        ["Total"] = "总分",
        ["Hands"] = "出牌",
        ["Average"] = "均分",
        ["Best"] = "单手峰值",
        ["Radar scale"] = "每项以本局两人中的较高值作为外圈",
        ["Round charts use recorded settlements. Gaps show rounds without a local record."] =
            "折线按实际结算记录绘制，断开的地方表示本机缺少对应回合记录。",
        ["Share of the two players’ recorded score. Card effects and support actions are reflected in the score they help produce."] =
            "贡献占比按两位玩家记录的累计得分计算。卡牌效果和辅助操作体现在它们带来的得分里。",
        ["No medals earned yet"] = "本局暂未获得勋章",
        ["Co-op clear"] = "携手通关",
        ["Highest team score contribution"] = "本局累计得分领先",
        ["Tied on total score, led on best hand"] = "累计得分持平，最高单手领先",
        ["Highest scoring hand"] = "单手高光",
        ["Highest single hand of the match"] = "打出全场分数最高的一手",
        ["Round standout"] = "轮次焦点",
        ["Led at least one completed round"] = "至少获得一次单轮 MVP",
        ["Steady hands"] = "稳定输出",
        ["Played at least ten scoring hands"] = "累计打出至少十手牌",
        ["Both players cleared the run"] = "双方共同完成通关",
        ["Saved to Downloads"] = "已保存到下载目录",
        ["Saved in the game files"] = "已保存到游戏文件",
        ["Report could not be saved"] = "无法保存战报",
        ["HTML report saved"] = "HTML 战报已保存",
        ["Match report navigation"] = "战报导航",
        ["Skip to report"] = "跳到战报正文",
    }

    function C.report_text(text)
        return C.is_zh and C.is_zh() and labels[text] or text
    end

    local tr = C.report_text

    local function positive(value)
        local number = tonumber(value)
        return number and number > 0 and number < math.huge and number or 0
    end

    local function balance(value)
        local amount = tonumber(value)
        if amount and amount == amount and math.abs(amount) < math.huge then return amount end
    end

    local function edition_label(key)
        local kind = type(key) == "string" and key:gsub("^e_", "") or "base"
        local labels = { base = "Base edition", foil = "Foil", holo = "Holographic", polychrome = "Polychrome", negative = "Negative" }
        return labels[kind] and tr(labels[kind]) or kind
    end

    local function joker_lineup(cards, native)
        if type(cards) ~= "table" then return end
        local lineup = {}
        for _, card in ipairs(cards) do
            if #lineup == 80 then break end
            if type(card) == "table" then
                local current = native and card.config and card.config.center
                local key = current and current.key or card.key
                if type(key) == "string" and key:match("^j_[%w_%-]+$") then
                    local centers = G and G.P_CENTERS
                    local center = current or centers and centers[key]
                    local name = center and center.name or card.name or key
                    if center and localize then
                        local translated = localize({ type = "name_text", set = center.set, key = key })
                        if type(translated) == "string" and translated ~= "" and translated ~= "ERROR" then name = translated end
                    end
                    local edition = card.edition
                    if native and type(edition) == "table" then
                        edition = edition.key or edition.type or (edition.foil and "foil") or (edition.holo and "holo")
                            or (edition.polychrome and "polychrome") or (edition.negative and "negative")
                    end
                    lineup[#lineup + 1] = { key = key, name = tostring(name), edition = edition_label(edition) }
                end
            end
        end
        return lineup
    end

    function C.report_player_snapshot()
        local details = {}
        local local_id = C.state.room.player_id
        local received = C.state.game and C.state.game.players or {}
        for id = 1, 2 do
            local player = received[id] or {}
            local local_game = id == local_id and G and G.GAME
            local wallet = local_game and balance(local_game.dollars) or balance(player.dollars)
            local jokers
            if local_game and G.jokers then
                jokers = joker_lineup(G.jokers.cards, true)
            else
                jokers = joker_lineup(player.jokers)
            end
            details[id] = { money = wallet, jokers = jokers }
        end
        return details
    end

    function C.report_balance(amount)
        amount = balance(amount)
        if amount == nil then return "—" end
        return (amount < 0 and "−$" or "$") .. C.report_score(math.abs(amount))
    end

    function C.record_coop_round(round)
        if not C.state.report_stats_synced then return end
        local points = C.state.report_rounds or {}
        if points[#points] and points[#points].round >= round then return end
        local stats = C.state.stats
        local local_id = C.state.room.player_id
        local received = C.state.game and C.state.game.players or {}
        local function money(id)
            if id == local_id and G and G.GAME then return balance(G.GAME.dollars) end
            return balance(received[id] and received[id].dollars)
        end
        points[#points + 1] = {
            round = round, p1 = positive(stats.p1_total), p2 = positive(stats.p2_total),
            p1_money = money(1), p2_money = money(2),
        }
        if #points > 64 then table.remove(points, 1) end
        C.state.report_rounds = points
    end

    function C.report_score(value)
        if not value or value == math.huge then return "—" end
        if number_format then return tostring(number_format(value)) end
        return value >= 1e12 and string.format("%.4g", value) or string.format("%.0f", value)
    end

    function C.report_percent(player)
        return player.share and string.format("%.1f%%", player.share) or "—"
    end

    function C.coop_report(outcome, record)
        local room = C.state.room
        local run = room.lobby_launch
        local game = G and G.GAME
        local stats = (record and record.stats or not record and C.state.stats) or {}
        local details = (record and record.details or not record and C.report_player_snapshot()) or {}
        local report = {
            outcome = outcome or (record and record.outcome),
            date = record and record.saved_at or os.date("%Y-%m-%d %H:%M"),
            players = {},
            medals = {},
        }
        if record then
            report.player_id, report.seed, report.stake, report.ante = record.player_id, record.seed, record.stake, record.ante
        else
            report.player_id = room.player_id
            report.seed, report.stake = run and run.seed, run and run.stake
            report.ante = game and game.round_resets and game.round_resets.ante
        end
        local points = record and record.report_rounds or (not record and C.state.report_rounds)
        report.rounds = {}
        if type(points) == "table" then
            for _, point in ipairs(points) do
                local round = type(point) == "table" and positive(point.round) or 0
                local previous = report.rounds[#report.rounds]
                if round > 0 and (not previous or round > previous.round) then
                    report.rounds[#report.rounds + 1] = {
                        round = round, p1 = positive(point.p1), p2 = positive(point.p2),
                        p1_money = balance(point.p1_money), p2_money = balance(point.p2_money),
                    }
                end
            end
        end
        report.title = tr(report.outcome == "WIN" and "Victory" or report.outcome == "LOSS" and "Defeat" or "Match in progress")
        for id = 1, 2 do
            local prefix = "p" .. id .. "_"
            local total, hands = positive(stats[prefix .. "total"]), positive(stats[prefix .. "hands"])
            local hand = stats[prefix .. "best_hand"]
            local caption = report.player_id and tr(id == report.player_id and "You" or "Partner")
            local snapshot = details[id] or {}
            report.players[id] = {
                id = id, total = total, hands = hands,
                money = balance(snapshot.money), jokers = snapshot.jokers,
                best = positive(stats[prefix .. "best"]), mvps = positive(stats[prefix .. "mvps"]),
                best_hand = type(hand) == "string" and hand ~= "" and hand or "—",
                average = hands > 0 and total / hands or nil,
                label = "P" .. id, caption = caption,
            }
        end
        local first, second = report.players[1], report.players[2]
        report.total = first.total + second.total
        local largest = math.max(first.total, second.total)
        if largest > 0 then
            local a, b = first.total / largest, second.total / largest
            first.share = math.floor(1000 * a / (a + b) + 0.5) / 10
            second.share = 100 - first.share
            if first.total ~= second.total then
                report.mvp = first.total > second.total and 1 or 2
            elseif first.best ~= second.best then
                report.mvp = first.best > second.best and 1 or 2
            end
        end

        local function award(icon, title, reason, owner)
            report.medals[#report.medals + 1] = { icon = icon, title = tr(title), reason = tr(reason), owner = owner }
        end
        if report.outcome == "WIN" then award("flag-checkered", "Co-op clear", "Both players cleared the run") end
        if report.mvp then
            local reason = first.total == second.total and "Tied on total score, led on best hand" or "Highest team score contribution"
            award("trophy", "Match MVP", reason, report.mvp)
        end
        if first.best ~= second.best then
            award("lightning", "Highest scoring hand", "Highest single hand of the match", first.best > second.best and 1 or 2)
        end
        for _, player in ipairs(report.players) do
            if player.mvps > 0 then award("medal", "Round standout", "Led at least one completed round", player.id) end
            if player.hands >= 10 then award("cards", "Steady hands", "Played at least ten scoring hands", player.id) end
        end
        return report
    end

    local function esc(value)
        return (tostring(value):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
            :gsub('"', "&quot;"):gsub("'", "&#39;"))
    end

    local css = [=[
:root{color-scheme:dark;--bg:#131209;--panel:#181818;--raised:#1f1f1f;--line:#313131;--ink:#faf5e9;--muted:#bdb7ad;--gold:#f7cf78;--p1:#78d8bb;--p2:#c1a3f0}
*,*::before,*::after{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);font:1rem/1.5rem Geist,system-ui,sans-serif;text-wrap:pretty}
main,.top{max-width:1120px;margin-inline:auto;padding-inline:24px}
.top{display:flex;align-items:center;justify-content:space-between;gap:16px;padding-block:24px;color:var(--muted)}
nav{display:flex;gap:8px;flex-wrap:wrap}
a,summary{color:inherit}
nav a{font-size:.875rem;line-height:1.25rem;text-decoration:none;padding:8px 12px;border-radius:8px}
nav a:hover,summary:hover{background:var(--raised);color:var(--ink)}
a:focus-visible,summary:focus-visible{outline:2px solid var(--gold);outline-offset:4px}
.skip{position:absolute;top:8px;left:16px;transform:translateY(-160%);background:var(--panel);padding:8px 12px}
.skip:focus{transform:translateY(0)}
.hero{display:grid;grid-template-columns:1.5fr 1fr;align-items:center;gap:32px;padding:32px 0 40px}
.hero h1{font-size:3.75rem;line-height:1;margin:8px 0 16px;max-width:680px;text-wrap:balance}
@supports(background-clip:text){.hero h1{background:linear-gradient(90deg,#fff,#b5b5b5);background-clip:text;color:transparent}}
.eyebrow,.meta,.subhead,.legend,.metric dt,.badge p,footer{color:var(--muted)}
.eyebrow,.legend,.metric dt,.status,footer{font-size:.875rem;line-height:1.25rem}
.eyebrow,.tag,.status{display:inline-flex;align-items:center;gap:8px}
.status{color:var(--gold);font-weight:600}
.meta{display:flex;gap:8px 16px;flex-wrap:wrap;margin:16px 0 0;font-size:.875rem;line-height:1.25rem}
.meta span{display:inline-flex;align-items:center;gap:4px;overflow-wrap:anywhere}
.total,.panel,.player,.badge,details{background:var(--panel);border:1px solid var(--line);border-radius:16px}
.total,.panel,.player,details{padding:24px}
.total p,.total strong{margin:0;display:block}
.total strong{font-size:2.25rem;line-height:2.5rem;margin-block:8px;font-variant-numeric:tabular-nums;overflow-wrap:anywhere}
.total .icon{color:var(--gold)}
section{margin-bottom:32px;scroll-margin-top:24px}
h2{font-size:1.5rem;line-height:2rem;margin:0 0 16px;display:flex;gap:8px;align-items:center;text-wrap:balance}
h3{font-size:1.125rem;line-height:1.75rem;margin:0}
.player:target{border-color:var(--accent)}
.player-jokers{margin-top:24px}
.player-jokers ul{list-style:none;margin:8px 0 0;padding:0;display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,120px),1fr));gap:8px}
.player-jokers li{display:grid;gap:4px;padding:12px;background:var(--raised);border-radius:4px;overflow-wrap:anywhere;font-size:.875rem}
.player-jokers small{font-size:.75rem;color:var(--muted)}
.player-jokers .icon{color:var(--accent)}
.icon{font-family:BCPhosphor;font-weight:400;display:inline-flex;align-items:center;justify-content:center;flex:none}
.p1{--accent:var(--p1)}
.p2{--accent:var(--p2)}
.dot{display:inline-block;width:8px;height:8px;border-radius:50%;background:var(--accent);margin-inline-end:8px}
.players,.badges{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:16px}
.player-head{display:flex;align-items:center;gap:12px}
.emblem,.badge-icon{display:grid;place-items:center;background:var(--raised);color:var(--accent,var(--gold));border-radius:8px;width:48px;height:48px;font-size:1.5rem;line-height:2rem;flex:none}
.subhead{font-size:.875rem;line-height:1.25rem}
.tag{margin-left:auto;color:var(--gold);background:var(--raised);padding:4px 8px;border-radius:8px;font-size:.75rem;line-height:1rem;white-space:nowrap}
.player strong.score{display:block;color:var(--accent);font-size:2.25rem;line-height:2.5rem;overflow-wrap:anywhere;margin:16px 0 0}
.metrics{margin:16px 0 0;display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:16px}
.metric{background:var(--raised);padding:12px;border-radius:4px;min-width:0;overflow-wrap:anywhere}
.metric dd{margin:4px 0 0;font-size:1.125rem;line-height:1.75rem;font-variant-numeric:tabular-nums}
.metric small{display:block;color:var(--muted);font-size:.75rem;line-height:1rem}
.badge{padding:16px;display:flex;align-items:center;gap:12px}
.badge-icon{--accent:var(--gold)}
.badge.p1 .badge-icon{--accent:var(--p1)}
.badge.p2 .badge-icon{--accent:var(--p2)}
.badge p,details p{margin:4px 0 0;font-size:.875rem;line-height:1.25rem}
.badge .owner{color:var(--accent,var(--gold));font-size:.75rem;line-height:1rem}
details summary{cursor:pointer;font-weight:600;border-radius:4px}
footer{margin-block:24px 40px}
@media(max-width:720px){main,.top{padding-inline:16px}.top{align-items:flex-start;flex-wrap:wrap;padding-block:16px}.hero,.players,.badges{grid-template-columns:1fr}.hero{padding-block:16px 24px;gap:16px}.hero h1{font-size:2.25rem;line-height:2.5rem}.total,.panel,.player,details{padding:16px}section{margin-bottom:24px}}
@media print{body,.total,.panel,.player,.badge,details,.metric{background:#fff;color:#111}nav,.skip{display:none}.hero h1,.score,.player strong.score{background:none;color:#111}.eyebrow,.meta,.subhead,.legend,.metric dt,.metric small,.badge p,footer{color:#444}.legend strong,.status,.tag{color:#111}.player,.badge{break-inside:avoid}}
]=]

    function C.render_coop_report(report)
        local function icon(name)
            return '<span class="icon" aria-hidden="true">&#x' .. icons.glyphs[name] .. ';</span>'
        end

        local function metric(title, value, glyph, detail)
            return '<div class="metric"><dt>' .. icon(glyph) .. ' ' .. tr(title) .. '</dt><dd>' .. esc(value)
                .. (detail and '<small>' .. esc(detail) .. '</small>' or '') .. '</dd></div>'
        end
        local function player_card(player)
            local role = player.caption and '<div class="subhead">' .. esc(player.caption) .. '</div>' or ""
            local badge = report.mvp == player.id and '<span class="tag">' .. icon("trophy") .. " MVP</span>" or ""
            local jokers = {}
            for _, joker in ipairs(player.jokers or {}) do
                jokers[#jokers + 1] = '<li>' .. icon("cards") .. '<strong>' .. esc(joker.name)
                    .. '</strong><small>' .. esc(joker.edition) .. '</small></li>'
            end
            local lineup = #jokers > 0 and '<ul>' .. table.concat(jokers) .. '</ul>'
                or '<p class="subhead">' .. tr(player.jokers and "No Jokers held" or "Lineup not recorded") .. '</p>'
            return '<article id="player-' .. player.id .. '" class="player p' .. player.id .. '"><div class="player-head"><span class="emblem">'
                .. icon(player.id == 1 and "spade" or "heart") .. '</span><div><h3>' .. player.label .. '</h3>' .. role
                .. '</div>' .. badge .. '</div><strong class="score">' .. esc(C.report_score(player.total))
                .. '</strong><span class="subhead">' .. tr("Score contribution") .. ' · ' .. C.report_percent(player)
                .. '</span><dl class="metrics">'
                .. metric("Scored hands", player.hands, "cards")
                .. metric("Average per hand", C.report_score(player.average), "trend-up")
                .. metric("Best single hand", C.report_score(player.best), "lightning", player.best_hand)
                .. metric("Round MVPs", player.mvps, "medal")
                .. metric("Recorded balance", C.report_balance(player.money), "trend-up")
                .. metric("Jokers held", player.jokers and #player.jokers or "—", "cards")
                .. '</dl><section class="player-jokers"><h3>' .. tr("Joker lineup") .. '</h3>' .. lineup .. '</section></article>'
        end

        local a, b = report.players[1], report.players[2]
        local charts, chart_css = render_charts(C, report, icon, esc)
        local medals = {}
        for _, award in ipairs(report.medals) do
            medals[#medals + 1] = '<article class="badge' .. (award.owner and ' p' .. award.owner or '') .. '"><span class="badge-icon">'
                .. icon(award.icon) .. '</span><div>' .. (award.owner and '<div class="owner">P' .. award.owner .. '</div>' or "")
                .. '<h3>' .. esc(award.title) .. '</h3><p>' .. esc(award.reason) .. '</p></div></article>'
        end
        local meta = { '<span>' .. icon("clock") .. ' ' .. esc(report.date) .. '</span>' }
        for _, item in ipairs({{"Ante", report.ante, "flag-checkered"}, {"Stake", report.stake, "shield-star"}, {"Seed", report.seed, "sparkle"}}) do
            if item[2] and item[2] ~= "" then
                meta[#meta + 1] = '<span>' .. icon(item[3]) .. ' ' .. tr(item[1]) .. ' ' .. esc(item[2]) .. '</span>'
            end
        end
        local title = tr("Co-op match report")
        return table.concat({
            '<!doctype html><html lang="' .. (C.is_zh and C.is_zh() and "zh-CN" or "en") .. '"><head><meta charset="utf-8">',
            '<meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex,nofollow">',
            '<title>' .. title .. '</title><meta name="description" content="' .. title .. '">',
            '<style>@font-face{font-family:BCPhosphor;src:url(data:font/woff2;base64,' .. icons.font .. ') format("woff2");font-display:block}',
            css, chart_css, '</style><!-- ' .. icons.license .. ' --></head><body>',
            '<a class="skip" href="#report">' .. tr("Skip to report") .. '</a>',
            '<header class="top"><span class="tagline">Balatro Co-op</span><nav aria-label="' .. tr("Match report navigation") .. '">',
            '<a href="#player-1">P1</a><a href="#player-2">P2</a><a href="#economy">' .. tr("Balance by round")
                .. '</a><a href="#radar">' .. tr("Performance radar") .. '</a><a href="#medals">' .. tr("Match medals") .. '</a></nav></header>',
            '<main id="report"><header class="hero"><div><span class="status">' .. icon(report.outcome == "WIN" and "trophy" or "flag-checkered")
                .. esc(report.title) .. '</span><h1>' .. title .. '</h1><div class="meta">' .. table.concat(meta) .. '</div></div>',
            '<aside class="total"><p class="eyebrow">' .. icon("users") .. esc(tr("Combined score")) .. '</p><strong>'
                .. esc(C.report_score(report.total)) .. '</strong><p class="subhead">' .. icon("cards") .. ' ' .. tr("Scored hands")
                .. ' · ' .. esc(a.hands + b.hands) .. '</p></aside></header>',
            '<section id="players"><h2>' .. icon("users") .. tr("Player details") .. '</h2><div class="players">'
                .. player_card(a) .. player_card(b) .. '</div><p class="subhead">'
                .. tr("Record uses the latest synced balance and lineup.") .. '</p></section>',
            charts,
            '<section id="medals"><h2>' .. icon("medal") .. tr("Match medals") .. '</h2>'
                .. (#medals > 0 and '<div class="badges">' .. table.concat(medals) .. '</div>'
                    or '<div class="panel subhead">' .. tr("No medals earned yet") .. '</div>') .. '</section>',
            '<details><summary>' .. tr("Scoring details") .. '</summary><p>'
                .. tr("Share of the two players’ recorded score. Card effects and support actions are reflected in the score they help produce.")
                .. '</p><p>' .. tr("Round charts use recorded settlements. Gaps show rounds without a local record.") .. '</p></details>',
            '<footer>Balatro Co-op ' .. esc(C.MOD_VERSION) .. '</footer></main></body></html>',
        }, "\n")
    end

    local sequence = 0
    local function next_name()
        sequence = sequence + 1
        return "BalatroCoop-" .. os.date("%Y%m%d-%H%M%S") .. "-" .. sequence .. ".html"
    end

    local android_exporter
    local function publish_android(name, html)
        local ffi = require("ffi")
        if not android_exporter then
            ffi.cdef("int bcoop_publish_report(const char *name, const char *html, int length);")
            local native = love.filesystem.read("bcoop-report-native/" .. ffi.arch .. ".so")
            assert(native, "Missing Android report exporter")
            love.filesystem.createDirectory("bcoop-report-native")
            local relative = "bcoop-report-native/" .. C.MOD_VERSION .. "-" .. ffi.arch .. ".so"
            if love.filesystem.read(relative) ~= native then assert(love.filesystem.write(relative, native)) end
            android_exporter = ffi.load(love.filesystem.getSaveDirectory() .. "/" .. relative)
        end
        return android_exporter.bcoop_publish_report(name, html, #html)
    end

    function C.export_coop_report(outcome, record)
        local report = C.coop_report(outcome, record)
        local html = C.render_coop_report(report)
        local name = next_name()
        if love.system.getOS() == "Android" then
            local ok, result = pcall(publish_android, name, html)
            if ok and result >= 2 then
                local public = result < 4
                local message = public and "Saved to Downloads" or "Saved in the game files"
                return tr(message) .. " · " .. (public and "Download/BalatroCoop/" or "BalatroCoop/reports/") .. name
            end
            if not ok then C.log.info("Android export bridge unavailable") end
        end
        local relative = "reports/" .. name
        if not love.filesystem.createDirectory("reports") or not love.filesystem.write(relative, html) then
            return tr("Report could not be saved")
        end
        if love.system.getOS() ~= "Android" then
            local path = (love.filesystem.getSaveDirectory() .. "/" .. relative):gsub("\\", "/")
            local prefix = path:sub(1, 1) == "/" and "file://" or "file:///"
            local url = path:gsub("[^a-zA-Z0-9%-%._~/:]", function(char) return string.format("%%%02X", char:byte()) end)
            love.system.openURL(prefix .. url)
        end
        return tr("HTML report saved") .. " · " .. relative
    end
end
