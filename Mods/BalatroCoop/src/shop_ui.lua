return function(C)
    local S = C.state.market
    local N = C.state.ui.shop

    local function wire(...)
        local t = { ... }
        for i = 1, #t do
            t[i] = tostring(t[i])
        end
        C.send_message(table.concat(t, "|"))
    end
    local market_zh = {
        ["CO-OP  /  GRAND MARKET"] = "联机 · 共享大商店",
        ["ONE STOCK  ·  TWO PLAYERS"] = "同一货架 · 两位玩家",
        ["SHARED STOCK"] = "共享货架",
        ["SHARED VOUCHER"] = "双方生效的优惠券",
        ["BOOSTER PACK"] = "补充包",
        ["CARD"] = "卡牌",
        ["FUNDS"] = "资金",
        ["ROUND SCORE"] = "本轮贡献",
        ["BLIND"] = "盲注",
        ["TARGET"] = "目标筹码",
        ["ANTE / ROUND"] = "底注 / 回合",
        ["HANDS / DISCARDS"] = "出牌 / 弃牌",
        ["STAKE"] = "赌注等级",
        ["CANCEL READY"] = "取消准备",
        ["NEXT ROUND"] = "下一回合",
        ["USE"] = "使用",
        ["Drop to sell"] = "拖到此处出售",
        ["Drop to confirm sale"] = "拖到此处确认",
        ["Selected card"] = "已选卡牌",
        ["SELL"] = "出售",
        ["CONFIRM SALE"] = "确认出售",
        ["CANCEL"] = "取消",
        ["Use unavailable"] = "暂不可用",
        ["ETERNAL"] = "永恒",
        ["Select a card to inspect or buy"] = "点击商品查看详情或购买",
        ["Click your cards above to sell, use or reorder"] = "选中自己的牌后可使用或出售，拖动可调整顺序",
        ["Shared stock / personal money / vouchers benefit both players"] = "库存共享，资金独立；优惠券购买后双方生效",
        ["Preparing shared shop..."] = "正在准备共享商店……",
        ["Waiting for both players..."] = "等待双方进入商店……",
        ["Waiting for room confirmation..."] = "等待房间确认……",
        ["Purchase complete"] = "操作已完成",
        ["Transaction in progress"] = "正在处理交易，请稍候",
        ["Already purchased"] = "该商品已经售出",
        ["Stock changed; try again"] = "库存已更新，请重新选择",
        ["Waiting for both players to return to the shop"] = "等待双方回到商店",
        ["Purchase unavailable: money, space or player busy"] = "交易未执行：请检查资金、空位，或等待对方结束操作",
        ["Player did not respond; no money charged"] = "对方未响应，交易已取消，没有扣款",
        ["Partner disconnected"] = "对方已断线",
        ["No response; check the connection"] = "房间未响应，请检查连接",
    }
    function S.ui_text(text)
        local language = G.SETTINGS and G.SETTINGS.language or ""
        if not language:match("^zh") then
            return text
        end
        if market_zh[text] then
            return market_zh[text]
        end
        return (
            text:gsub("JOKERS", "小丑牌")
                :gsub("CONSUMABLES", "消耗牌")
                :gsub("PLAYER", "玩家")
                :gsub(" / YOU", " / 我方")
                :gsub(" / PARTNER", " / 队友")
                :gsub("REROLL", "刷新")
                :gsub("SOLD /", "已售 /")
                :gsub("READY", "已准备")
                :gsub("BUY", "购买")
                :gsub("SELL", "出售")
                :gsub("ETERNAL", "永恒")
                :gsub("PERISHABLE", "易腐")
                :gsub("RENTAL", "租赁")
        )
    end
    function S.pointer(x, y)
        local w, h = love.graphics.getDimensions()
        local scale, ox, oy = S.transform(w, h)
        return (x - ox) / scale, (y - oy) / scale
    end
    local function copy(t)
        local o = {}
        for k, v in pairs(t or {}) do
            o[k] = v
        end
        return o
    end
    local function walk(node, fn)
        fn(node)
        for _, child in pairs(node.children or {}) do
            walk(child, fn)
        end
    end
    local function passive(box)
        walk(box, function(node)
            node.draw_boundingrect = function() end -- presentation copies have no debug outlines
            for _, s in ipairs({ "collide", "click", "hover", "drag" }) do
                if node.states and node.states[s] then
                    node.states[s].can = false
                end
            end
        end)
    end
    local function box(def)
        local b = UIBox({
            definition = def,
            config = { align = "a", parent = G.ROOM, can_collide = false },
            T = { x = 0, y = 0, w = 0, h = 0 },
        })
        b:set_role({ role_type = "Major" })
        b:hard_set_T(0, 0, b.T.w, b.T.h)
        b:recalculate()
        passive(b)
        return b
    end
    local function textrow(text, scale, ref, key, colour)
        return {
            n = G.UIT.R,
            config = { align = "cm", padding = 0.04 },
            nodes = {
                {
                    n = G.UIT.T,
                    config = {
                        text = not ref and text or nil,
                        ref_table = ref,
                        ref_value = key,
                        scale = scale or 0.3,
                        colour = colour or G.C.UI.TEXT_LIGHT,
                        shadow = true,
                    },
                },
            },
        }
    end
    function N.install()
        if not N.back_installed and Back and Back.apply_to_run then
            N.back_installed = true
            local original = Back.apply_to_run
            Back.apply_to_run = function(back, ...)
                local result = original(back, ...)
                local launch = C.state.room.lobby_launch
                if
                    not C.state.room.lobby_launched
                    or not C.state.room.tcp
                    or not launch
                    or not launch.decks
                    or G.GAME.coop_start_shared
                then
                    return result
                end
                G.GAME.coop_start_shared = true
                -- Replace the local deck's native scaling so Plasma is counted
                -- once per player, identically on both clients.
                G.GAME.starting_params.ante_scaling = C.coop_blind_multiplier(launch.decks)
                -- Own deck was applied by vanilla. Apply only missing starting
                -- vouchers from the other deck via vanilla's effect dispatcher.
                local seen = {}
                local spectral = G.GAME.spectral_rate or 0
                local own = back.effect and back.effect.config or {}
                local reroll = own.reroll_discount or 0
                for _, key in ipairs(launch.decks) do
                    local cfg = G.P_CENTERS[key] and G.P_CENTERS[key].config or {}
                    local vouchers = {}
                    if cfg.voucher then
                        vouchers[#vouchers + 1] = cfg.voucher
                    end
                    for _, v in ipairs(cfg.vouchers or {}) do
                        vouchers[#vouchers + 1] = v
                    end
                    for _, v in ipairs(vouchers) do
                        if not seen[v] and not G.GAME.used_vouchers[v] and G.P_CENTERS[v] then
                            G.GAME.used_vouchers[v] = true
                            G.GAME.starting_voucher_count = (G.GAME.starting_voucher_count or 0) + 1
                            -- Steamodded queues starting voucher effects until
                            -- Game:start_run has created G.vouchers. Match that
                            -- lifecycle instead of calling its patched API here.
                            local run, center = G.GAME, G.P_CENTERS[v]
                            G.E_MANAGER:add_event(Event({
                                func = function()
                                    if G.GAME ~= run then
                                        return true
                                    end
                                    Card.apply_to_run(nil, center)
                                    return true
                                end,
                            }))
                        end
                        seen[v] = true
                    end
                    spectral = math.max(spectral, cfg.spectral_rate or 0)
                    reroll = math.max(reroll, cfg.reroll_discount or 0)
                end
                G.GAME.spectral_rate = spectral
                G.GAME.starting_params.reroll_cost = G.GAME.starting_params.reroll_cost
                    - (reroll - (own.reroll_discount or 0))
                return result
            end
        end
        if not N.tags_installed and Tag and Tag.apply_to_run and Tag.yep and add_tag then
            N.tags_installed = true
            local native_add, native_apply, native_yep = add_tag, Tag.apply_to_run, Tag.yep
            local native_remove, native_nope = Tag.remove, Tag.nope
            local shared = { store_joker_create = true, store_joker_modify = true, voucher_add = true }
            Tag.apply_to_run = function(tag, context, ...)
                local kind = tag.config and tag.config.type
                local shop_effect = shared[kind] or kind == "shop_start" or kind == "shop_final_pass"
                local current = S.epoch
                    and S.epoch:match("^(%d+)%.") == tostring(C.state.game.active_round_id or 0)
                if
                    C.state.room.lobby_launched
                    and shop_effect
                    and context.type == kind
                    and current
                    and S.authority ~= C.state.room.player_id
                then
                    return
                end
                local triggered = tag.triggered
                local result = native_apply(tag, context, ...)
                if C.state.room.lobby_launched and shop_effect and not triggered and tag.triggered then
                    local counts = S.tag_counts()
                    counts[tag.key] = (counts[tag.key] or 0) + 1
                end
                return result
            end
            Tag.remove = function(tag, ...)
                if tag.ability and tag.ability.coop_shared_copy then
                    -- The partner's reward has no local HUD box to remove.
                    for i, v in ipairs(G.GAME.tags) do
                        if v == tag then
                            table.remove(G.GAME.tags, i)
                            break
                        end
                    end
                    return
                end
                return native_remove(tag, ...)
            end
            Tag.nope = function(tag, ...)
                if tag.ability and tag.ability.coop_shared_copy then
                    G.E_MANAGER:add_event(Event({
                        func = function()
                            tag:remove()
                            return true
                        end,
                    }))
                    return
                end
                return native_nope(tag, ...)
            end
            add_tag = function(tag, ...)
                tag.ability = tag.ability or {}
                if tag.ability.coop_shared_copy then
                    -- Also used when loading a saved run: no HUD and no Double
                    -- Tag reaction for the already-accounted partner reward.
                    G.GAME.tags[#G.GAME.tags + 1] = tag
                    return
                end
                local duplicate = C.state.room.lobby_launched
                    and not tag.ability.coop_shared_pair
                    and shared[tag.config and tag.config.type]
                if duplicate then
                    tag.ability.coop_shared_pair = true
                end
                local result = native_add(tag, ...)
                if duplicate then
                    local partner = Tag(tag.key)
                    partner.ability.coop_shared_copy = true
                    G.GAME.tags[#G.GAME.tags + 1] = partner
                end
                return result
            end
            Tag.yep = function(tag, message, colour, callback, ...)
                local kind = tag.config and tag.config.type
                if
                    not C.state.room.lobby_launched
                    or not (shared[kind] or kind == "shop_start" or kind == "shop_final_pass")
                then
                    return native_yep(tag, message, colour, callback, ...)
                end
                -- Keep vanilla's queued reward order. In particular, normal
                -- shop cards schedule edition tags after creation; running final
                -- pass rewards inline can publish a half-finished shop.
                -- Omit only the tag HUD animation delays, not the event ordering.
                local run = G.GAME
                local finished = false
                S.tag_pending = (S.tag_pending or 0) + 1
                G.E_MANAGER:add_event(Event({
                    func = function()
                        if G.GAME ~= run then
                            return true
                        end
                        local ok, result = pcall(callback)
                        if not ok or result ~= false then
                            if not finished then
                                S.tag_pending = math.max(0, (S.tag_pending or 1) - 1)
                                finished = true
                            end
                            if not ok then
                                error(result, 0)
                            end
                            return true
                        end
                        return false
                    end,
                }))
                G.E_MANAGER:add_event(Event({
                    func = function()
                        if G.GAME ~= run then
                            return true
                        end
                        if not finished then
                            return false
                        end
                        tag:remove()
                        return true
                    end,
                }))
                return true
            end
        end
        if not N.shuffle_installed and CardArea and CardArea.shuffle then
            N.shuffle_installed = true
            local shuffle = CardArea.shuffle
            CardArea.shuffle = function(area, seed, ...)
                if
                    C.state.room.lobby_launched
                    and G
                    and area == G.deck
                    and (C.state.room.player_id == 1 or C.state.room.player_id == 2)
                then
                    seed = tostring(seed or "shuffle") .. "_coop_deck_p" .. C.state.room.player_id
                end
                return shuffle(area, seed, ...)
            end
        end
        if N.installed or not G.UIDEF or not G.UIDEF.shop then
            return
        end
        N.installed = true
        local original = G.UIDEF.shop
        G.UIDEF.shop = function(...)
            if not C.state.room.lobby_launched or not C.state.room.tcp then
                return original(...)
            end
            S.reconcile_tags(true)
            local def = original(...)
            N.template = def
            N.backend = { cards = G.shop_jokers, voucher = G.shop_vouchers, pack = G.shop_booster }
            return def
        end
    end
    function N.clear()
        if N.hover then
            N.hover:stop_hover()
            N.hover = nil
        end
        N.selected = nil
        N.confirm_sell = nil
        N.action_press = nil
        N.drag = nil
        N.hits = {}
        for _, b in ipairs(N.boxes or {}) do
            b:remove()
        end
        N.boxes = {}
        N.scene = nil
        N.shop = nil
        N.inventory = nil
        N.proxies = nil
        N.stock_revision = nil
        N.inventory_revision = nil
    end
    function N.new_area(width, kind)
        return CardArea(
            0,
            0,
            width,
            1.05 * G.CARD_H,
            { card_limit = 1, type = kind or "shop", highlight_limit = 1, card_w = G.CARD_W }
        )
    end
    function N.preview(data, area)
        local key = data.save_fields.center
        if not G.P_CENTERS[key] then
            return
        end
        local used = G.GAME.used_jokers[key]
        local card = S.card_from_save(data, area)
        G.GAME.used_jokers[key] = used
        card.added_to_deck = false
        card.playing_card = nil
        card.ability.queue_negative_removal = nil
        card.add_to_deck = function() end
        card.remove_from_deck = function() end
        -- Preview teardown must not change voucher effects, negative slots, RNG
        -- pool membership or the real deck's playing-card IDs.
        card.remove = function(self)
            if self.removed then
                return
            end
            self.removed = true
            self.opening = true
            if self.area then
                self.area:remove_card(self)
            end
            remove_all(self.children)
            for i = #G.I.CARD, 1, -1 do
                if G.I.CARD[i] == self then
                    table.remove(G.I.CARD, i)
                end
            end
            Moveable.remove(self)
        end
        card.ambient_tilt = 0.035
        local juice = card.juice_up
        card.juice_up = function(self, scale, rotation)
            return juice(self, math.min(scale or 0.05, 0.035), math.min(rotation or 0.03, 0.015))
        end
        -- Retain native ambient/hover shaders at low amplitude. Respect the
        -- user's reduced-motion option instead of forcing it globally.
        card.mouse_damping = 5
        local highlight = card.highlight
        card.highlight = function(self, selected)
            highlight(self, selected)
            if not self.coop_owner then return end
            for _, key in ipairs({ "buy_button", "sell_button", "use_button" }) do
                local action = self.children[key]
                if action then
                    action:remove()
                    self.children[key] = nil
                end
            end
        end
        passive(card)
        return card
    end
    function N.clone_shop(def, map)
        local result = { n = def.n, config = copy(def.config), nodes = {} }
        if map[result.config.object] then
            result.config.object = map[result.config.object]
        end
        -- Keep vanilla's button column/top shelf/bottom voucher-and-pack row.
        if result.config.minw == 8.2 then
            result.config.minw = 12.0
        end
        -- Vanilla extends this background below the screen. It is not content
        -- height: including it in a fitted viewport shrinks the whole shop.
        if result.config.minh == 30 then
            result.config.minh = 0
        end
        for _, child in ipairs(def.nodes or {}) do
            result.nodes[#result.nodes + 1] = N.clone_shop(child, map)
        end
        if result.config.id == "next_round_button" then
            result.config.one_press = false
            local ready_row = { n = G.UIT.R, config = { align = "cm", padding = 0.04 }, nodes = {} }
            for id = 1, 2 do
                ready_row.nodes[#ready_row.nodes + 1] = {
                    n = G.UIT.C,
                    config = { align = "cm", padding = 0.04 },
                    nodes = {
                        textrow("P" .. id, 0.25),
                        {
                            n = G.UIT.R,
                            config = { minw = 0.25, minh = 0.2, coop_ready_player = id },
                            nodes = {},
                        },
                    },
                }
            end
            result.nodes[#result.nodes + 1] = ready_row
        end
        return result
    end
    -- Copy the actual vanilla shop-sign definition, with independently owned
    -- native objects. Keep its typography, frame, animation and proportions.
    function N.shop_sign_definition()
        if not G.SHOP_SIGN or not G.SHOP_SIGN.definition then
            return
        end
        local function clone(node)
            local cfg = copy(node.config)
            if cfg.object then
                if cfg.object.config and cfg.object.config.string then
                    cfg.object = DynaText(copy(cfg.object.config))
                else
                    cfg.object = AnimatedSprite(0, 0, 4.4, 2.2, G.ANIMATION_ATLAS["shop_sign"])
                    cfg.object:define_draw_steps({
                        { shader = "dissolve", shadow_height = 0.05 },
                        { shader = "dissolve" },
                    })
                end
            end
            local result = { n = node.n, config = cfg, nodes = {} }
            for _, child in ipairs(node.nodes or {}) do
                result.nodes[#result.nodes + 1] = clone(child)
            end
            return result
        end
        local def = clone(G.SHOP_SIGN.definition)
        def.n = G.UIT.R
        return def
    end
    function N.make_hud(id)
        local real = G.GAME
        local proxy = copy(real)
        proxy.current_round = copy(real.current_round)
        proxy.coop_player = "P" .. id
        proxy.coop_blind = ""
        proxy.current_round.current_hand = copy(real.current_round.current_hand)
        proxy.round_resets = copy(real.round_resets)
        N.proxies[id] = proxy
        -- Constructors capture this proxy in native T/DynaText ref_table fields.
        -- Restore G.GAME before any frame update or asynchronous event can run.
        G.GAME = proxy
        local ok, def = pcall(create_UIBox_HUD)
        G.GAME = real
        if not ok then
            error(def, 0)
        end
        local function compact(node)
            local cfg = node.config or {}
            cfg.func = nil -- HUD callbacks otherwise reach into the real G.HUD.
            if cfg.minh == 30 then
                cfg.minh = 0
            end
            if cfg.id == "row_blind" then
                local sign = N.shop_sign_definition()
                node.nodes = sign and { sign } or {}
            end
            for _, child in ipairs(node.nodes or {}) do
                compact(child)
            end
        end
        compact(def)
        return box(def)
    end
    function N.build()
        if not N.template or not N.backend then
            return
        end
        N.clear()
        N.scene = G.shop
        N.proxies = {}
        N.areas = { cards = N.new_area(12), voucher = N.new_area(5.3), pack = N.new_area(8.3) }
        local map = {}
        for k, area in pairs(N.areas) do
            map[N.backend[k]] = area
        end
        N.shop = box(N.clone_shop(N.template, map))
        N.boxes[#N.boxes + 1] = N.shop
        N.huds = {}
        for id = 1, 2 do
            N.huds[id] = N.make_hud(id)
            N.boxes[#N.boxes + 1] = N.huds[id]
        end
        N.inventory = {}
        for _, side in ipairs({ "left", "right" }) do
            local areas = { jokers = N.new_area(7.6, "joker"), consumables = N.new_area(3.5, "joker") }
            N.inventory[side] = areas
            local def = {
                n = G.UIT.ROOT,
                config = { align = "cm", colour = G.C.CLEAR, padding = 0.02 },
                nodes = {
                    textrow(nil, 0.35, N.values, side),
                    textrow(nil, 0.35, N.values, side .. "_money", G.C.MONEY),
                    {
                        n = G.UIT.R,
                        config = { align = "cm", padding = 0.1 },
                        nodes = {
                            {
                                n = G.UIT.C,
                                config = { align = "cm" },
                                nodes = { { n = G.UIT.O, config = { object = areas.jokers } } },
                            },
                            {
                                n = G.UIT.C,
                                config = { align = "cm" },
                                nodes = { { n = G.UIT.O, config = { object = areas.consumables } } },
                            },
                        },
                    },
                },
            }
            areas.box = box(def)
            N.boxes[#N.boxes + 1] = areas.box
        end
        N.status = box({
            n = G.UIT.ROOT,
            config = { align = "cm", colour = G.C.CLEAR },
            nodes = { textrow(nil, 0.25, N.values, "status") },
        })
        N.boxes[#N.boxes + 1] = N.status
    end
    function N.sync_hud(id)
        local p = N.proxies[id]
        local d = S.hud and S.hud[id] or {}
        p.coop_player = S.ui_text("P" .. id .. (id == C.state.room.player_id and " / YOU" or " / PARTNER"))
        p.coop_blind = d.blind or ""
        p.dollars = d.money or 0
        p.round = d.round or 0
        p.chips_text = number_format(d.score or 0)
        p.win_ante = d.win_ante or G.GAME.win_ante
        p.round_resets.ante = d.ante or 0
        p.current_round.hands_left = d.hands or 0
        p.current_round.discards_left = d.discards or 0
        local h = p.current_round.current_hand
        h.chip_text = d.handchips or "0"
        h.mult_text = d.handmult or "0"
        h.handname_text = d.handname or ""
        h.chip_total_text = d.handtotal or ""
        h.hand_level = d.handlevel or ""
    end
    function N.collection()
        local result = { jokers = {}, consumables = {} }
        for _, k in ipairs({ "jokers", "consumables" }) do
            for _, card in ipairs((k == "jokers" and G.jokers or G.consumeables).cards) do
                result[k][#result[k] + 1] = card:save()
            end
        end
        return result
    end
    function N.sync_stock()
        local revision = tostring(S.epoch) .. ":" .. tostring(S.rev)
        if revision == N.stock_revision then
            return
        end
        N.stock_revision = revision
        if N.hover then
            N.hover:stop_hover()
            N.hover = nil
        end
        for _, area in pairs(N.areas) do
            S.clear_area(area)
        end
        local counts = { cards = 0, voucher = 0, pack = 0 }
        for _, item in ipairs(S.items or {}) do
            counts[item.group] = counts[item.group] + 1
        end
        for k, area in pairs(N.areas) do
            area.config.card_limit = math.max(1, counts[k])
            area.config.temp_limit = area.config.card_limit
        end
        for slot, item in ipairs(S.items or {}) do
            if not item.sold then
                local card = N.preview(item.save, N.areas[item.group])
                if card then
                    card.coop_slot = slot
                    create_shop_card_ui(card, card.ability.set, N.areas[item.group])
                end
            end
        end
    end
    function N.sync_inventory()
        if N.drag then
            return
        end -- keep the local drag object alive until release
        if N.inventory_revision == N.collection_revision then
            return
        end
        N.inventory_revision = N.collection_revision
        if N.hover then
            N.hover:stop_hover()
            N.hover = nil
        end
        local selected_id = N.selected and N.selected.coop_real_id
        N.selected = nil
        for _, side in ipairs({ "left", "right" }) do
            local id = side == "left" and 1 or 2
            local data = N.collections[id] or { jokers = {}, consumables = {} }
            local areas = N.inventory[side]
            for _, k in ipairs({ "jokers", "consumables" }) do
                S.clear_area(areas[k])
                for _, saved in ipairs(data[k]) do
                    if
                        type(saved) == "table"
                        and type(saved.save_fields) == "table"
                        and type(saved.ability) == "table"
                    then
                        local card = N.preview(saved, areas[k])
                        if card then
                            card.coop_owner = id
                            card.coop_real_id = saved.sort_id
                            card.coop_group = k
                            if id == C.state.room.player_id and selected_id == card.coop_real_id then
                                N.selected = card
                                card:highlight(true)
                            end
                        end
                    end
                end
                local d = S.hud and S.hud[id] or {}
                areas[k].config.card_limit = (k == "jokers" and d.joker_limit or d.consumeable_limit)
                    or math.max(1, #data[k])
                areas[k].config.temp_limit = math.max(#data[k], areas[k].config.card_limit)
                N.values[side .. "_" .. k] = #data[k]
                    .. "/"
                    .. tostring(k == "jokers" and d.joker_limit or d.consumeable_limit or "?")
            end
            N.values[side] =
                S.ui_text("P" .. id .. (id == C.state.room.player_id and " / YOU" or " / PARTNER"))
        end
        if not N.selected then N.confirm_sell = nil end
    end
    function N.select_stock(slot)
        if not S.epoch or not S.rev then
            return
        end
        S.selections = S.selections or {}
        S.selections[C.state.room.player_id] = slot
        -- This UI block is outside the transaction block's local wire scope.
        C.send_message(
            table.concat({ "MARKET_SELECT", tostring(S.epoch), tostring(S.rev), tostring(slot) }, "|")
        )
    end
    function N.sync_selection()
        for _, area in pairs(N.areas or {}) do
            for _, card in ipairs(area.cards) do
                local selected = false
                for _, slot in pairs(S.selections or {}) do
                    if slot == card.coop_slot then
                        selected = true
                    end
                end
                if card.highlighted ~= selected then
                    card:highlight(selected)
                end
            end
        end
    end
    function N.update()
        N.install()
        N.update_cursor()
        if not C.state.room.lobby_launched then
            if N.scene then
                N.clear()
            end
            return
        end
        if not S.visible() then
            if N.scene then
                N.clear()
            end
            return
        end
        if N.scene ~= G.shop then
            N.build()
        end
        if not N.scene then
            return
        end
        if love.timer.getTime() > (N.next_collection or 0) then
            N.next_collection = love.timer.getTime() + 0.08
            local data = N.collection()
            local ok, payload = pcall(S.encode, data)
            if ok and payload ~= N.last_collection then
                N.last_collection = payload
                N.collections[C.state.room.player_id] = data
                N.collection_revision = (N.collection_revision or 0) + 1
                C.send_message("NATIVE_COLLECTION|" .. payload)
            end
        end
        for id = 1, 2 do
            N.sync_hud(id)
            N.values[(id == 1 and "left" or "right") .. "_money"] = "$"
                .. number_format((S.hud and S.hud[id] and S.hud[id].money) or 0)
        end
        N.sync_stock()
        N.sync_inventory()
        N.sync_selection()
        N.values.status = S.ui_text(C.state.room.peer_disconnected and "Partner disconnected" or S.status)
        for _, area in pairs(N.areas) do
            for _, card in ipairs(area.cards) do
                if card.children.buy_and_use_button then
                    card.children.buy_and_use_button:remove()
                    card.children.buy_and_use_button = nil
                end
            end
        end
    end
    -- A viewport fits a native UIBox uniformly. These exact matrices also project
    -- each native UIElement/Card hit rectangle; no separate approximate hit boxes.
    function N.fit(source, target, align)
        local scale = math.min(target.w / math.max(0.001, source.w), target.h / math.max(0.001, source.h))
        return {
            scale = scale,
            x = target.x
                + ((align == "right" or align == "bottomright") and target.w - source.w * scale or (align == "left" or align == "bottomleft") and 0 or (target.w - source.w * scale) / 2)
                - source.x * scale,
            y = target.y
                + ((align == "bottom" or align == "bottomleft" or align == "bottomright") and target.h - source.h * scale or 0)
                - source.y * scale,
        }
    end
    function S.viewport(w, h)
        -- Reflow within 16:10 .. 21:9; beyond that retain the nearest layout.
        local aspect = math.max(16 / 10, math.min(21 / 9, w / math.max(1, h)))
        local width, height = 900 * aspect, 900
        local scale = math.min(w / width, h / height)
        return scale, (w - width * scale) / 2, (h - height * scale) / 2, width, height
    end
    function S.transform(w, h)
        local scale, x, y = S.viewport(w, h)
        return scale, x, y
    end
    function N.project(t, m)
        return { x = m.x + t.x * m.scale, y = m.y + t.y * m.scale, w = t.w * m.scale, h = t.h * m.scale }
    end
    function N.hit(object, m, kind, card)
        local t = object.VT or object.T
        if not t or not object.states or not object.states.visible then
            return
        end
        local r = N.project(t, m)
        r.object = object
        r.kind = kind
        r.card = card
        r.matrix = m
        N.hits[#N.hits + 1] = r
    end
    function N.draw_ready_check(node, matrix)
        local id = node.config and node.config.coop_ready_player
        local transform = node.VT or node.T
        if not id or not transform or C.state.game.shop_ready[id] ~= "NEXT" then
            return
        end
        -- Draw geometry because vanilla fonts do not reliably contain a tick glyph.
        local r = N.project(transform, matrix)
        local lg = love.graphics
        lg.push("all")
        lg.setColor(G.C.GREEN)
        lg.setLineWidth(math.max(1, r.h * 0.14))
        lg.line(r.x + r.w * 0.15, r.y + r.h * 0.5,
            r.x + r.w * 0.4, r.y + r.h * 0.8,
            r.x + r.w * 0.9, r.y + r.h * 0.15)
        lg.pop()
    end

    function N.draw_box(b, target, align, areas)
        local m = N.fit(b.VT, target, align)
        if
            not G.SETTINGS.reduced_motion
            and (b == N.shop or b == (N.huds and N.huds[C.state.room.player_id]))
        then
            m.y = m.y + 0.45 * math.sin(love.timer.getTime() * 1.25)
        end
        local lg = love.graphics
        lg.push()
        lg.translate(m.x, m.y)
        lg.scale(m.scale / (G.TILESIZE * G.TILESCALE))
        -- Native card shaders use cursor_position in their unscaled canvas space.
        -- Remap it for this viewport so hover tilt follows the visible card.
        local cursor = G.CONTROLLER.cursor_position
        local cx, cy
        if cursor then
            cx, cy = cursor.x, cursor.y
            local mx, my = S.pointer(love.mouse.getPosition())
            cursor.x = (mx - m.x) / m.scale * G.TILESIZE * G.TILESCALE
            cursor.y = (my - m.y) / m.scale * G.TILESIZE * G.TILESCALE
        end
        local dragging = N.drag and N.drag.card
        local visible
        if dragging and N.drag.moved then
            visible = dragging.states.visible
            dragging.states.visible = false
        end
        local ok, err = pcall(b.draw, b)
        if visible ~= nil then
            dragging.states.visible = visible
        end
        if cursor then
            cursor.x, cursor.y = cx, cy
        end
        lg.pop()
        if not ok then
            error(err, 0)
        end
        walk(b.UIRoot, function(node)
            N.draw_ready_check(node, m)
            if node.config and node.config.button then
                N.hit(node, m, "button")
                local hit = N.hits[#N.hits]
                if hit and hit.object == node then
                    hit.owner = N.huds and (b == N.huds[1] and 1 or b == N.huds[2] and 2) or nil
                end
            end
        end)
        for _, area in ipairs(areas or {}) do
            for _, card in ipairs(area.cards) do
                N.hit(card, m, "card", card)
                for _, key in ipairs({ "buy_button", "use_button" }) do
                    local child = card.children[key]
                    if child and child.states.visible then
                        walk(child.UIRoot, function(node)
                            if node.config and node.config.button then
                                N.hit(node, m, "button", card)
                            end
                        end)
                    end
                end
            end
        end
        return m
    end
    local function busy()
        return S.tx or S.request_pending or not S.epoch or not S.idle()
    end

    local function contains(rect, x, y)
        return x >= rect.x and x < rect.x + rect.w and y >= rect.y and y < rect.y + rect.h
    end

    local function moved(drag, x, y, tolerance)
        local dx, dy = x - drag.x, y - drag.y
        local limit = tolerance or 14
        return dx * dx + dy * dy > limit * limit
    end


    function N.inventory_action_layout(width, height)
        local w, h, gap = 238, 112, 18
        local x = width - w - 18
        local y = (height - 2 * h - gap) / 2
        return { x = x, y = y, w = w, h = h },
            { x = x, y = y + h + gap, w = w, h = h }
    end

    local function sell_zone(drag, width, height)
        if drag.card.coop_owner ~= C.state.room.player_id or busy() then return end
        local card = S.owned(drag.card.coop_real_id)
        if S.can_sell_owned(card) then
            local _, target = N.inventory_action_layout(width, height)
            return target, card
        end
    end

    local function draw_sell_zone(rect, card, over)
        local lg = love.graphics
        local color = G.C.RED
        lg.push("all")
        lg.setColor(color[1], color[2], color[3], over and 1 or 0.82)
        lg.rectangle("fill", rect.x, rect.y, rect.w, rect.h, 10, 10)
        lg.setColor(1, 1, 1, over and 1 or 0.82)
        lg.setLineWidth(over and 3 or 2)
        lg.rectangle("line", rect.x, rect.y, rect.w, rect.h, 10, 10)
        local font = G.LANG and G.LANG.font and G.LANG.font.FONT or lg.getFont()
        lg.setFont(font)
        local text = S.ui_text(card.ability.consumeable and "Drop to confirm sale" or "Drop to sell")
        local size = math.min(32 / font:getHeight(), (rect.w - 20) / math.max(font:getWidth(text), 1))
        lg.printf(text, rect.x, rect.y + 22, rect.w / size, "center", 0, size, size)
        lg.printf("$" .. tostring(card.sell_cost), rect.x, rect.y + 57, rect.w / size, "center", 0, size, size)
        lg.pop()
    end

    local function select_owned(card)
        if N.selected == card then return end
        if N.selected then N.selected:highlight(false) end
        N.selected, N.confirm_sell = card, nil
        if card then card:highlight(true) end
    end


    function N.draw_inventory_actions(width, height)
        local selected = N.selected
        local card = selected and S.owned(selected.coop_real_id)
        if not card or (N.drag and N.drag.moved) then return end

        local lg = love.graphics
        local font = G.LANG and G.LANG.font and G.LANG.font.FONT or lg.getFont()
        local primary, secondary = N.inventory_action_layout(width, height)
        local unavailable, cost = busy(), "$" .. tostring(card.sell_cost or 0)
        local confirm = N.confirm_sell == card.sort_id

        local function center_text(text, rect, y, size)
            local scale = math.min(size / font:getHeight(), (rect.w - 24) / math.max(1, font:getWidth(text)))
            lg.printf(text, rect.x + 12, y, (rect.w - 24) / scale, "center", 0, scale, scale)
        end

        local function action(rect, label, kind, color, enabled, subtitle)
            local pressed = N.action_press and N.action_press.action == kind and N.action_press.card_id == card.sort_id
            local shade = pressed and 0.8 or 1
            lg.setColor(color[1] * shade, color[2] * shade, color[3] * shade, enabled and 1 or 0.48)
            lg.rectangle("fill", rect.x, rect.y, rect.w, rect.h, 12, 12)
            lg.setColor(1, 1, 1, enabled and 0.27 or 0.10)
            lg.setLineWidth(2)
            lg.rectangle("line", rect.x, rect.y, rect.w, rect.h, 12, 12)
            lg.setColor(1, 1, 1, enabled and 1 or 0.76)
            center_text(S.ui_text(label), rect, rect.y + (subtitle and 23 or 39), 34)
            if subtitle then center_text(subtitle, rect, rect.y + 65, 26) end
            if enabled then
                N.hits[#N.hits + 1] = { kind = "inventory_action", action = kind, card_id = card.sort_id,
                    x = rect.x, y = rect.y, w = rect.w, h = rect.h }
            end
        end

        lg.push("all")
        lg.setFont(font)
        lg.setColor(0.07, 0.11, 0.13, 0.96)
        lg.rectangle("fill", primary.x, primary.y - 38, primary.w, 30, 8, 8)
        lg.setColor(0.91, 0.96, 0.97, 1)
        local name = card.ability.name or ""
        if localize and card.config and card.config.center then
            local center = card.config.center
            name = localize({ type = "name_text", set = center.set, key = center.key }) or name
        end
        center_text(name ~= "" and tostring(name) or S.ui_text("Selected card"), primary, primary.y - 35, 24)
        if confirm then
            action(primary, "CONFIRM SALE", "confirm", G.C.RED, not unavailable and S.can_sell_owned(card), cost)
            action(secondary, "CANCEL", "cancel", G.C.GREY, true)
        else
            if card.ability.consumeable then
                local can_use = S.can_use_owned(card)
                action(primary, can_use and "USE" or "Use unavailable", "use", G.C.GREEN,
                    not unavailable and can_use)
            end
            if S.can_sell_owned(card) then
                action(secondary, "SELL", "sell", G.C.RED, not unavailable, cost)
            end
        end
        lg.pop()
    end

    function N.draw_drag()
        local drag = N.drag
        if not drag or not drag.moved or drag.card.removed then
            return
        end
        local card = drag.card
        local matrix = drag.matrix
        for _, hit in ipairs(N.hits) do
            if hit.kind == "card" and hit.card == card then
                matrix = hit.matrix
                break
            end
        end
        if not matrix then
            return
        end
        local r = N.project(card.VT, matrix)
        local mx, my = S.pointer(love.mouse.getPosition())
        local lg = love.graphics
        lg.push("all")
        lg.translate(mx - r.x - drag.u * r.w, my - r.y - drag.v * r.h)
        lg.translate(matrix.x, matrix.y)
        lg.scale(matrix.scale / (G.TILESIZE * G.TILESCALE))
        local selected = card.highlighted
        card.highlighted = false
        local ok, err = pcall(card.draw, card)
        card.highlighted = selected
        lg.pop()
        if not ok then
            error(err, 0)
        end
    end
    function S.draw()
        if not N.scene then
            return
        end
        local lg = love.graphics
        lg.push("all")
        if not S.in_native_canvas then
            lg.setCanvas()
        end
        lg.origin()
        lg.setShader()
        lg.setScissor()
        if S.in_native_canvas then
            lg.scale(G.CANV_SCALE or 1)
        end
        local w, h = lg.getDimensions()
        local scale, ox, oy, width, height = S.viewport(w, h)
        local cs = S.in_native_canvas and (G.CANV_SCALE or 1) or 1
        lg.setScissor(ox * cs, oy * cs, width * scale * cs, height * scale * cs)
        lg.translate(ox, oy)
        lg.scale(scale)
        N.hits = {}
        local mx, my = S.pointer(love.mouse.getPosition())
        if N.drag then
            N.drag.moved = N.drag.moved or moved(N.drag, mx, my)
        end
        N.draw_box(
            N.huds[C.state.room.player_id],
            { x = 0, y = height - 650, w = 285, h = 648 },
            "bottomleft"
        )
        local action_column = N.inventory_action_layout(width, height)
        local shop_width = action_column.x - 316
        N.draw_box(
            N.shop,
            { x = 300, y = 302, w = shop_width, h = height - 330 },
            "bottom",
            { N.areas.cards, N.areas.voucher, N.areas.pack }
        )
        for _, side in ipairs({ "left", "right" }) do
            local inv = N.inventory[side]
            N.draw_box(
                inv.box,
                { x = side == "left" and 0 or (width + 30) / 2, y = 25, w = (width - 30) / 2, h = 252 },
                side,
                { inv.jokers, inv.consumables }
            )
        end
        N.draw_box(N.status, { x = 300, y = height - 23, w = shop_width, h = 21 })
        if N.drag and N.drag.moved then
            local zone, card = sell_zone(N.drag, width, height)
            if zone then draw_sell_zone(zone, card, contains(zone, mx, my)) end
        end
        N.draw_drag()
        local hovered
        for i = #N.hits, 1, -1 do
            local hit = N.hits[i]
            if not (N.drag and N.drag.moved) and contains(hit, mx, my) then
                hovered = hit
                break
            end
        end
        if N.hover_hit and N.hover_hit.object.states.hover then
            N.hover_hit.object.states.hover.is = false
        end
        N.hover_hit = hovered
        if hovered and hovered.object.states.hover then
            hovered.object.states.hover.is = true
        end
        local hover = hovered and hovered.card
        if hover ~= N.hover then
            if N.hover then
                N.hover:stop_hover()
            end
            N.hover = hover
            if hover then
                hover:hover()
            end
        end
        local popup = N.hover and N.hover.children.h_popup
        if popup then
            local pw = math.min(310, popup.VT.w * 65, (height - 34) * popup.VT.w / popup.VT.h)
            local ph = popup.VT.h * (pw / popup.VT.w)
            local right = N.selected and action_column.x - 12 or width - 4
            N.draw_box(popup, {
                x = math.min(right - pw, mx + 20),
                y = math.max(4, math.min(height - 30 - ph, my + 20)),
                w = pw,
                h = ph,
            })
        end
        N.draw_inventory_actions(width, height)
        N.draw_cursor("SHOP", true)
        lg.pop()
    end
    function S.click(x, y, button)
        if button ~= 1 or not N.scene then
            return
        end
        x, y = S.pointer(x, y)
        N.action_press = nil
        for i = #(N.hits or {}), 1, -1 do
            local hit = N.hits[i]
            if contains(hit, x, y) then
                if hit.kind == "inventory_action" then
                    N.action_press = { action = hit.action, card_id = hit.card_id, x = x, y = y }
                    return
                end
                if hit.kind == "card" then
                    if hit.card.coop_slot then
                        select_owned(nil)
                        local current = S.selections and S.selections[C.state.room.player_id]
                        N.select_stock(current == hit.card.coop_slot and 0 or hit.card.coop_slot)
                        N.sync_selection()
                        return
                    end
                    if hit.card.coop_owner and hit.card.coop_owner ~= C.state.room.player_id then
                        select_owned(nil)
                        return
                    end
                    select_owned(hit.card)
                    if hit.card.coop_owner == C.state.room.player_id and not busy() then
                        N.drag = {
                            card = hit.card,
                            x = x,
                            y = y,
                            u = (x - hit.x) / hit.w,
                            v = (y - hit.y) / hit.h,
                            matrix = hit.matrix,
                        }
                    end
                    return
                end
                local action = hit.object.config.button
                local card = hit.card
                if action == "options" then
                    G.FUNCS.options(hit.object)
                    return
                end
                if action == "run_info" then
                    if hit.owner and hit.owner ~= C.state.room.player_id then
                        G.FUNCS.overlay_menu({
                            definition = create_UIBox_generic_options({
                                contents = { C.opponent_tooltip(hit.owner) },
                            }),
                        })
                    else
                        G.FUNCS.run_info(hit.object)
                    end
                    return
                end
                if busy() then
                    return
                end
                if action == "toggle_shop" then
                    C.toggle_shop_ready()
                elseif action == "reroll_shop" then
                    S.request("REROLL", 0, G.GAME.current_round.reroll_cost)
                elseif card and card.coop_slot then
                    S.request("BUY", card.coop_slot, S.items[card.coop_slot].save.cost)
                end
                return
            end
        end
        if S.epoch then
            N.select_stock(0)
            N.sync_selection()
        end
        select_owned(nil)
    end
    function S.local_hud()
        local d = S.base_hud()
        local hand = G.GAME.current_round.current_hand or {}
        d.handchips = hand.chip_text or "0"
        d.handmult = hand.mult_text or "0"
        d.handname = hand.handname_text or ""
        d.handtotal = hand.chip_total_text or ""
        d.handlevel = hand.hand_level or ""
        d.win_ante = G.GAME.win_ante
        d.blind = G.GAME.blind and (G.GAME.blind.loc_name or G.GAME.blind.name) or d.blind
        return d
    end

    function N.release_drag(x, y, button)
        if button ~= 1 then return end
        local drag, press = N.drag, N.action_press
        N.drag, N.action_press = nil, nil
        if press and S.visible() and not G.OVERLAY_MENU then
            local px, py = S.pointer(x, y)
            local card = N.selected and N.selected.coop_real_id == press.card_id and S.owned(press.card_id)
            if not card or moved(press, px, py, 24) then return end
            for _, hit in ipairs(N.hits or {}) do
                if hit.kind == "inventory_action" and hit.action == press.action
                    and hit.card_id == press.card_id and contains(hit, px, py)
                then
                    if press.action == "cancel" then
                        N.confirm_sell = nil
                    elseif not busy() then
                        if press.action == "sell" then
                            N.confirm_sell = card.sort_id
                        elseif press.action == "confirm" and N.confirm_sell == card.sort_id and S.can_sell_owned(card) then
                            N.confirm_sell = nil
                            S.request("SELL", card.sort_id, 0)
                        elseif press.action == "use" and S.can_use_owned(card) then
                            S.request("USE", card.sort_id, 0)
                        end
                    end
                    return
                end
            end
            return
        end
        if drag and button == 1 and S.visible() and not G.OVERLAY_MENU and not busy() then
            local px, py = S.pointer(x, y)
            if drag.moved or moved(drag, px, py) then
                local _, _, _, width, height = S.viewport(love.graphics.getDimensions())
                local zone, card = sell_zone(drag, width, height)
                if zone and contains(zone, px, py) then
                    if card.ability.consumeable then
                        select_owned(drag.card)
                        N.confirm_sell = card.sort_id
                    else
                        S.request("SELL", drag.card.coop_real_id, 0)
                    end
                    return
                end
                for _, hit in ipairs(N.hits or {}) do
                    local target = hit.card
                    if
                        hit.kind == "card"
                        and target
                        and target.coop_owner == C.state.room.player_id
                        and target.coop_group == drag.card.coop_group
                        and px >= hit.x
                        and px < hit.x + hit.w
                        and py >= hit.y
                        and py < hit.y + hit.h
                    then
                        local area = target.coop_group == "jokers" and G.jokers or G.consumeables
                        local a, b
                        for i, c in ipairs(area.cards) do
                            if c.sort_id == drag.card.coop_real_id then
                                a = i
                            end
                            if c.sort_id == target.coop_real_id then
                                b = i
                            end
                        end
                        if a and b and a ~= b then
                            local card = table.remove(area.cards, a)
                            table.insert(area.cards, b, card)
                            N.last_collection = nil
                            C.state.game.last_meta = nil
                        end
                        break
                    end
                end
            end
        end
    end
end
