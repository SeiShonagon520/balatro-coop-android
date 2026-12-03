
local css = [=[
.report-charts{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1.2fr);gap:16px;margin-bottom:32px}
.report-charts section{margin:0;min-width:0}
#contribution{display:flex;flex-direction:column}
#contribution .chart-pair{flex:1}
.chart-pair{display:grid;grid-template-columns:auto minmax(0,1fr);align-items:center;gap:24px}
.donut{margin:0;width:160px;aspect-ratio:1;border-radius:50%;display:grid;place-items:center;background:var(--line)}
.donut[data-filled]{background:conic-gradient(var(--p1) 0 var(--share),var(--p2) var(--share) 100%)}
.donut-center{border-radius:50%;width:128px;aspect-ratio:1;background:var(--panel);display:grid;place-content:center;text-align:center;gap:4px}
.donut-center strong{font-size:1.5rem;line-height:2rem}
.donut-center small,.chart-note,.bar-labels,.round-data,.axis-text{font-size:.75rem;line-height:1rem;color:var(--muted)}
.share-player{display:grid;grid-template-columns:1fr auto;align-items:baseline;gap:4px 8px;padding:8px 0}
.share-player strong{font-variant-numeric:tabular-nums;color:var(--accent);font-size:1.125rem;line-height:1.75rem}
.share-player small{color:var(--muted);grid-column:1 / -1;overflow-wrap:anywhere}
.compare-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}
.compare-metric{background:var(--raised);padding:12px;border-radius:4px;min-width:0}
.compare-metric h3{font-size:.875rem;line-height:1.25rem}
.bar-pair,.bar-labels{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px}
.bar-pair{height:56px;align-items:end;border-bottom:1px solid var(--line);margin-top:8px}
.bar-pair span{background:var(--accent);border-radius:4px 4px 0 0;height:var(--bar);display:block}
.bar-labels{margin-top:4px;overflow-wrap:anywhere}
.bar-labels strong{color:var(--accent);display:block;font-variant-numeric:tabular-nums}
.chart-note{margin:8px 0 0}
.trend-wrapper{display:grid;grid-template-columns:auto minmax(0,1fr);column-gap:8px}
.trend-axis{display:flex;flex-direction:column;justify-content:space-between;text-align:right}
.trend-plot{position:relative;aspect-ratio:2 / 1;border-bottom:1px solid var(--line);min-width:0}
.trend-grid{position:absolute;left:0;right:0;top:var(--y);border-top:1px solid var(--line)}
.trend-segment,.trend-dot{position:absolute;top:var(--y);left:var(--x);background:var(--accent)}
.trend-segment{height:2px;width:var(--w);transform:rotate(var(--angle));transform-origin:left center}
.trend-dot{width:8px;height:8px;border-radius:50%;transform:translate(-50%,-50%)}
.trend-x{grid-column:2;display:flex;justify-content:space-between;margin-top:8px}
.trend-key{display:flex;gap:16px;margin:12px 0 0;color:var(--muted);font-size:.875rem;line-height:1.25rem}
.round-data{margin-top:12px;padding:8px 12px}
.round-data table{width:100%;border-collapse:collapse;font-variant-numeric:tabular-nums;text-align:right;margin-top:8px;table-layout:fixed}
.round-data th,.round-data td{border-top:1px solid var(--line);padding:4px 8px;overflow-wrap:anywhere}
.round-data th:first-child,.round-data td:first-child{text-align:left}
.radar{position:relative;width:100%;max-width:240px;margin:0 auto}
.radar::before{content:"";display:block;padding-top:100%}
.radar-edge,.radar-dot{position:absolute;left:var(--x);top:var(--y);background:var(--accent)}
.radar-edge{width:var(--w);height:2px;transform-origin:left center;transform:rotate(var(--angle))}
.radar-edge.ring{height:1px;background:#4a4a4a}
.radar-dot{width:6px;height:6px;border-radius:50%;transform:translate(-50%,-50%)}
.chart-table{border-collapse:collapse;width:100%;margin:12px 0 0;font-variant-numeric:tabular-nums;font-size:.875rem}
.chart-table th,.chart-table td{border-top:1px solid var(--line);padding:8px;text-align:right}
.chart-table th:first-child{text-align:left}
.chart-table td{color:var(--accent,var(--ink))}
.radar-label{position:absolute;left:var(--x);top:var(--y);transform:translate(-50%,-50%);white-space:nowrap}
@media(max-width:900px){.report-charts{grid-template-columns:1fr}}
@media(max-width:480px){.donut{width:112px}.donut-center{width:88px}.chart-pair{gap:16px}}
@media print{.donut,.bar-pair,.trend-plot,.radar{print-color-adjust:exact;-webkit-print-color-adjust:exact}}
]=]

return function(C, report, icon, esc)
    local a, b = report.players[1], report.players[2]
    local tr, fmt = C.report_text, C.report_score
    local function section(id, title, glyph)
        return '<section id="' .. id .. '" class="panel"><h2>' .. icon(glyph) .. tr(title) .. '</h2>'
    end
    local legend = '<div class="trend-key" aria-hidden="true"><span class="p1"><i class="dot"></i>P1</span>'
        .. '<span class="p2"><i class="dot"></i>P2</span></div>'

    local shares = {}
    for _, player in ipairs(report.players) do
        shares[#shares + 1] = '<div class="share-player p' .. player.id .. '"><span><i class="dot" aria-hidden="true"></i>'
            .. player.label .. '</span><strong>' .. C.report_percent(player) .. '</strong><small>'
            .. esc(fmt(player.total)) .. '</small></div>'
    end
    local leader = a.total >= b.total and a or b
    local center = a.share and '<strong>' .. C.report_percent(leader) .. '</strong><small>' .. leader.label .. '</small>'
        or '<small>' .. tr("No score recorded yet") .. '</small>'
    local fill = a.share and string.format(' data-filled style="--share:%.1f%%"', a.share) or ""
    local contribution = section("contribution", "Score contribution", "chart-pie") .. '<div class="chart-pair">'
        .. '<figure aria-hidden="true" class="donut"' .. fill .. '><div class="donut-center">' .. center
        .. '</div></figure><div>' .. table.concat(shares) .. '</div></div></section>'

    local metrics = {
        {"Best single hand", "best", "lightning"}, {"Average per hand", "average", "trend-up"},
        {"Scored hands", "hands", "cards"}, {"Round MVPs", "mvps", "medal"},
    }
    local groups = {}
    for _, metric in ipairs(metrics) do
        local field = metric[2]
        local peak = math.max(a[field] or 0, b[field] or 0)
        local bars, labels = {}, {}
        for _, player in ipairs(report.players) do
            local value = player[field]
            bars[#bars + 1] = string.format('<span class="p%d" style="--bar:%.1f%%"></span>',
                player.id, peak > 0 and (value or 0) / peak * 100 or 0)
            labels[#labels + 1] = '<span class="p' .. player.id .. '">' .. player.label .. '<strong>'
                .. esc(fmt(value)) .. '</strong></span>'
        end
        groups[#groups + 1] = '<article class="compare-metric"><h3>' .. icon(metric[3]) .. ' ' .. tr(metric[1])
            .. '</h3><div class="bar-pair" aria-hidden="true">' .. table.concat(bars)
            .. '</div><div class="bar-labels">' .. table.concat(labels) .. '</div></article>'
    end
    local comparison = section("comparison", "Player comparison", "cards") .. '<div class="compare-grid">'
        .. table.concat(groups) .. '</div></section>'

    local function trend()
        local header = section("trend", "Cumulative score by round", "trend-up")
        local points = report.rounds
        if #points == 0 then return header .. '<p class="subhead">' .. tr("No settled round records available") .. '</p></section>' end
        local first, last, peak = points[1].round, points[#points].round, 0
        local grid = { '<div class="trend-grid" style="--y:4%"></div>', '<div class="trend-grid" style="--y:50%"></div>' }
        local rows = {}
        for _, point in ipairs(points) do
            peak = math.max(peak, point.p1, point.p2)
            rows[#rows + 1] = '<tr><td>' .. esc(point.round) .. '</td><td>' .. esc(fmt(point.p1))
                .. '</td><td>' .. esc(fmt(point.p2)) .. '</td></tr>'
        end
        for id = 1, 2 do
            local previous_x, previous_y, previous_round
            for _, point in ipairs(points) do
                local value = id == 1 and point.p1 or point.p2
                local x = first == last and 50 or 3 + (point.round - first) / (last - first) * 94
                local y = peak > 0 and 96 - value / peak * 92 or 96
                if previous_round and point.round == previous_round + 1 then
                    -- The responsive plot has a 2:1 aspect ratio.
                    local dx, dy = x - previous_x, (y - previous_y) / 2
                    grid[#grid + 1] = string.format('<i class="trend-segment p%d" style="--x:%.2f%%;--y:%.2f%%;--w:%.2f%%;--angle:%.2fdeg"></i>',
                        id, previous_x, previous_y, math.sqrt(dx * dx + dy * dy), math.deg(math.atan2(dy, dx)))
                end
                grid[#grid + 1] = string.format('<i class="trend-dot p%d" style="--x:%.2f%%;--y:%.2f%%"></i>', id, x, y)
                previous_x, previous_y, previous_round = x, y, point.round
            end
        end
        return header .. '<div class="trend-wrapper" aria-hidden="true"><div class="trend-axis axis-text"><span>'
            .. esc(fmt(peak)) .. '</span><span>' .. esc(fmt(peak / 2)) .. '</span><span>0</span></div><div class="trend-plot">'
            .. table.concat(grid) .. '</div><div class="trend-x axis-text"><span>' .. tr("Round") .. ' ' .. esc(first) .. '</span>'
            .. (last ~= first and '<span>' .. tr("Round") .. ' ' .. esc(last) .. '</span>' or '')
            .. '</div></div>' .. legend .. '<details class="round-data"><summary>' .. tr("Round details")
            .. '</summary><table><thead><tr><th scope="col">' .. tr("Round")
            .. '</th><th scope="col">P1</th><th scope="col">P2</th></tr></thead><tbody>'
            .. table.concat(rows) .. '</tbody></table></details></section>'
    end


    local function economy()
        local header = section("economy", "Balance by round", "trend-up")
        local rows = {}
        for _, point in ipairs(report.rounds) do
            if point.p1_money ~= nil or point.p2_money ~= nil then
                rows[#rows + 1] = '<tr><td>' .. esc(point.round) .. '</td><td class="p1">'
                    .. esc(C.report_balance(point.p1_money)) .. '</td><td class="p2">'
                    .. esc(C.report_balance(point.p2_money)) .. '</td></tr>'
            end
        end
        if #rows == 0 then
            return header .. '<p class="subhead">' .. tr("Balance not recorded") .. '</p></section>'
        end
        return header .. '<table class="chart-table"><thead><tr><th scope="col">' .. tr("Round")
            .. '</th><th scope="col">P1</th><th scope="col">P2</th></tr></thead><tbody>'
            .. table.concat(rows) .. '</tbody></table></section>'
    end

    local function radar()
        local axes = {{"Total", "total"}, {"Hands", "hands"}, {"Average", "average"}, {"Best", "best"}, {"Round MVPs", "mvps"}}
        local function xy(index, radius)
            local angle = ((index - 1) * 2 / #axes - 0.5) * math.pi
            return { x = 50 + math.cos(angle) * radius, y = 50 + math.sin(angle) * radius }
        end
        local function edge(from, to, style)
            local dx, dy = to.x - from.x, to.y - from.y
            return string.format('<i class="radar-edge %s" style="--x:%.2f%%;--y:%.2f%%;--w:%.2f%%;--angle:%.2fdeg"></i>',
                style, from.x, from.y, math.sqrt(dx * dx + dy * dy), math.deg(math.atan2(dy, dx)))
        end
        local function polygon(layers, points, style)
            for index, point in ipairs(points) do
                layers[#layers + 1] = edge(point, points[index % #points + 1], style)
            end
        end

        local layers, values = {}, {}
        for ring = 1, 3 do
            local points = {}
            for index = 1, #axes do points[index] = xy(index, 12 * ring) end
            polygon(layers, points, "ring")
        end
        for index, axis in ipairs(axes) do
            layers[#layers + 1] = edge({ x = 50, y = 50 }, xy(index, 36), "ring")
            local label = xy(index, 45)
            layers[#layers + 1] = string.format('<span class="radar-label axis-text" style="--x:%.2f%%;--y:%.2f%%">%s</span>',
                label.x, label.y, tr(axis[1]))
            values[#values + 1] = '<tr><th scope="row">' .. tr(axis[1]) .. '</th><td class="p1">'
                .. esc(fmt(a[axis[2]])) .. '</td><td class="p2">' .. esc(fmt(b[axis[2]])) .. '</td></tr>'
        end
        for _, player in ipairs(report.players) do
            local points = {}
            for index, axis in ipairs(axes) do
                local field = axis[2]
                local peak = math.max(a[field] or 0, b[field] or 0)
                points[index] = xy(index, peak > 0 and 36 * ((player[field] or 0) / peak) or 0)
            end
            local style = "p" .. player.id
            polygon(layers, points, style)
            for _, point in ipairs(points) do
                layers[#layers + 1] = string.format('<i class="radar-dot %s" style="--x:%.2f%%;--y:%.2f%%"></i>',
                    style, point.x, point.y)
            end
        end
        return section("radar", "Performance radar", "target") .. '<figure class="radar" aria-hidden="true">'
            .. table.concat(layers) .. '</figure>' .. legend .. '<p class="chart-note">' .. tr("Radar scale") .. '</p>'
            .. '<table class="chart-table"><thead><tr><th scope="col">' .. tr("Round figures") .. '</th>'
            .. '<th scope="col">P1</th><th scope="col">P2</th></tr></thead><tbody>'
            .. table.concat(values) .. '</tbody></table></section>'
    end

    return '<div class="report-charts">' .. contribution .. comparison .. '</div><div class="report-charts">'
        .. trend() .. radar() .. '</div>' .. economy(), css
end
