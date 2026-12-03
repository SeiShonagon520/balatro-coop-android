
local C = {
    MOD_VERSION = "0.4.3",
    is_zh = function() return true end,
    state = {room = { player_id = 2, lobby_launch = { seed = "QA-LIVE", stake = 1 } }, stats = {} },
}
SMODS = { current_mod = {id = "BalatroCoop"}, load_file = function(path)
    return loadfile("Mods/BalatroCoop/" .. path)
end }
G = { GAME = { round_resets = {ante = 5} } }
dofile("Mods/BalatroCoop/src/stats_report.lua")(C)
SMODS.current_mod = nil -- Steamodded only sets this during initial mod loading.
C.state.room.player_id = 1
C.state.game = { players = { [2] = { dollars = -3, jokers = {{key = "j_joker", name = "Peer <Joker>", edition = "foil"}} } } }
G.GAME.dollars = 19
G.jokers = { cards = {{ config = { center = { key = "j_joker", name = "Local Joker" } }, edition = { holo = true } }} }
local current = C.coop_report()
assert(current.players[1].money == 19 and current.players[2].money == -3)
assert(current.players[1].jokers[1].name == "Local Joker" and current.players[2].jokers[1].edition == "闪箔")
local player_html = C.render_coop_report(current)
assert(player_html:find('href="#player-1"', 1, true) and player_html:find('href="#player-2"', 1, true))
assert(player_html:find("Peer &lt;Joker&gt;",1,true) and player_html:find("−$3",1,true))
local blank = C.coop_report()
assert(blank.ante == 5 and not blank.mvp and not blank.players[1].share and #blank.medals == 0)
assert(C.render_coop_report(blank):find("暂未记录分数", 1, true))
assert(C.render_coop_report(blank):find("暂无已结算回合记录", 1, true))
C.record_coop_round(1)
assert(not C.state.report_rounds)
C.state.report_stats_synced = true
C.state.stats = {p1_total = 120, p2_total = 80}
C.record_coop_round(1)
C.record_coop_round(1)
C.state.stats = {p1_total = 560, p2_total = 150}
C.record_coop_round(3)
assert(#C.state.report_rounds == 2 and C.state.report_rounds[2].round == 3)
assert(C.state.report_rounds[1].p1 == 120 and C.state.report_rounds[2].p2 == 150)
assert(not C.render_coop_report(blank):find("50.0%", 1, true))

local saved = {
    outcome = "WIN", player_id = 1, ante = 8, stake = 3,
    seed = '<script>alert("seed")</script>', saved_at = "2026-12-03 12:34",
    report_rounds = {
        {round = 1, p1 = 320, p2 = 245, p1_money = 8, p2_money = 7},
        {round = 2, p1 = 1410, p2 = 940, p1_money = 11, p2_money = 12},
        {round = 4, p1 = 17738, p2 = 10820}, {round = 5, p1 = 81500, p2 = 45220},
        {round = 6, p1 = 241982, p2 = 120438},
    },
    details = {
        { money = 48, jokers = {{key = "j_joker", name = "Joker", edition = "基础版"}} },
        { money = 27, jokers = {{key = "j_blueprint", name = "Blueprint", edition = "闪箔"}} },
    },
    stats = { p1_total = 241982, p2_total = 120438, p1_hands = 13, p2_hands = 11,
        p1_best = 88240, p2_best = 41397, p1_best_hand = "<Flush> & straight",
        p2_best_hand = "Pair", p1_mvps = 5, p2_mvps = 2 },
}
local report = C.coop_report(nil, saved)
assert(report.total == 362420 and report.mvp == 1 and report.players[2].caption == "队友")
assert(math.abs(report.players[1].share + report.players[2].share - 100) < 1e-9)
assert(report.players[1].average == 241982 / 13 and #report.medals == 7)
local html = C.render_coop_report(report)
assert(html:find("双人联机战报", 1, true) and html:find("携手通关", 1, true))
assert(html:find("&lt;script&gt;", 1, true) and html:find("&lt;Flush&gt; &amp; straight", 1, true))
assert(not html:find("<script", 1, true) and not html:find("https://", 1, true))
assert(html:find("data:font/woff2;base64,", 1, true))
assert(html:find('id="contribution"', 1, true) and html:find('id="comparison"', 1, true))
assert(html:find('id="trend"', 1, true) and html:find('id="radar"', 1, true))
assert(html:find('id="economy"', 1, true) and html:find("Blueprint", 1, true))
assert(html:find('$48', 1, true) and html:find('$12', 1, true))
assert(html:find('class="radar-edge', 1, true) and html:find('class="chart-table"', 1, true))
local _, segments = html:gsub('<i class="trend%-segment ', "")
assert(segments == 6, "Missing rounds must interrupt the line for both players")
assert(html:find("<tr><td>4</td><td>17738</td><td>10820</td></tr>", 1, true))

local historical = C.coop_report(nil, {stats = { p1_total = 27, p2_total = 27, p2_best = 12 }})
assert(not historical.seed and not historical.ante and historical.mvp == 2)
assert(historical.players[1].share == 50 and historical.players[2].share == 50)

local written, opened
love = {
    filesystem = {
        createDirectory = function(path) assert(path == "reports"); return true end,
        getSaveDirectory = function() return "C:\\Game Saves" end,
        write = function(path, bytes)
            assert(path:match("^reports/BalatroCoop%-.+%.html$"))
            assert(bytes:find("双人联机战报", 1, true))
            written = path
            return true
        end,
    },
    system = { getOS = function() return "Windows" end, openURL = function(url) opened = url end },
}
assert(C.export_coop_report(nil, saved):find("HTML 战报已保存", 1, true))
assert(opened == "file:///C:/Game%20Saves/" .. written)
print("PASS: live and historical scores, MVP, escaped self-contained HTML, and Windows file opening")
