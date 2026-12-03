return function(C)
    local S = C.state.market
    local finite = C.protocol.finite
    local function now()
        return love.timer.getTime()
    end
    local function wire(...)
        local t = { ... }
        for i = 1, #t do
            t[i] = tostring(t[i])
        end
        C.send_message(table.concat(t, "|"))
    end
    function S.valid_tag_counts(counts)
        if type(counts) ~= "table" then
            return false
        end
        local n = 0
        for key, count in pairs(counts) do
            n = n + 1
            if
                n > 80
                or type(key) ~= "string"
                or not key:match("^[%w_]+$")
                or type(count) ~= "number"
                or count < 0
                or count > 160
                or count % 1 ~= 0
            then
                return false
            end
        end
        return true
    end
    function S.tag_counts()
        local round = tostring(C.state.game.active_round_id or 0)
        G.GAME.coop_shop_tags = G.GAME.coop_shop_tags or {}
        G.GAME.coop_shop_tags[round] = G.GAME.coop_shop_tags[round] or {}
        return G.GAME.coop_shop_tags[round]
    end
    function S.reconcile_tags(force)
        if not S.epoch or not S.remote_tag_counts or not (force or S.active()) then
            return
        end
        if S.epoch:match("^(%d+)%.") ~= tostring(C.state.game.active_round_id or 0) then
            return
        end
        local counts = S.tag_counts()
        local remove = {}
        for key, total in pairs(S.remote_tag_counts) do
            local missing = total - (counts[key] or 0)
            local newly_consumed = missing > 0
            for _, tag in ipairs(G.GAME.tags or {}) do
                if missing > 0 and tag.key == key and not tag.triggered then
                    tag.triggered = true
                    remove[#remove + 1] = tag
                    missing = missing - 1
                    counts[key] = (counts[key] or 0) + 1
                end
            end
            counts[key] = math.max(counts[key] or 0, total)
            if newly_consumed and key == "tag_d_six" then
                G.GAME.shop_d6ed = true
                G.GAME.round_resets.temp_reroll_cost = 0
                calculate_reroll_cost(true)
            elseif newly_consumed and key == "tag_coupon" then
                G.GAME.shop_free = true
            end
        end
        for _, tag in ipairs(remove) do
            tag:remove()
        end
    end
    function S.valid_stock(items)
        if type(items) ~= "table" or #items < 1 or #items > 24 then
            return false
        end
        for _, item in ipairs(items) do
            if
                type(item) ~= "table"
                or type(item.save) ~= "table"
                or type(item.save.save_fields) ~= "table"
                or type(item.save.ability) ~= "table"
                or type(item.save.save_fields.center) ~= "string"
                or not item.save.save_fields.center:match("^[%w_]+$")
                or not finite(item.save.cost)
                or item.save.cost < 0
                or item.save.cost > 1e12
                or (item.group ~= "cards" and item.group ~= "voucher" and item.group ~= "pack")
            then
                return false
            end
        end
        return true
    end
    function S.active()
        return C.state.room.lobby_launched
            and C.state.room.tcp
            and G
            and G.STAGE == G.STAGES.RUN
            and G.STATE == G.STATES.SHOP
            and G.shop
    end
    function S.visible()
        return S.active()
            or (
                C.state.room.lobby_launched
                and C.state.room.tcp
                and S.shop
                and S.shop == G.shop
                and G.STATE == G.STATES.PLAY_TAROT
                and G.TAROT_INTERRUPT == G.STATES.SHOP
            )
    end
    function S.in_pack()
        if not C.state.room.lobby_launched or not S.epoch then
            return false
        end
        if S.opening_pack and not S.active() then
            return true
        end
        for _, name in ipairs({
            "TAROT_PACK",
            "PLANET_PACK",
            "SPECTRAL_PACK",
            "STANDARD_PACK",
            "BUFFOON_PACK",
            "SMODS_BOOSTER_OPENED",
        }) do
            if G.STATES[name] and G.STATE == G.STATES[name] then
                return true
            end
        end
        return G.TAROT_INTERRUPT and G.TAROT_INTERRUPT ~= G.STATES.SHOP and G.pack_cards ~= nil
    end
    function S.effects_idle()
        if G.OVERLAY_MENU or C.state.room.peer_disconnected or (S.tag_pending or 0) > 0 then
            return false
        end
        for _, value in pairs(G.CONTROLLER and G.CONTROLLER.locks or {}) do
            if value then
                return false
            end
        end
        if G.GAME.STOP_USE and G.GAME.STOP_USE > 0 then
            return false
        end
        -- Original effects can append nested events after the buy callback. Wait
        -- for that queue, rather than guessing their duration from wall-clock time.
        for _, event in ipairs(G.E_MANAGER and G.E_MANAGER.queues and G.E_MANAGER.queues.base or {}) do
            if event.blocking and not event.complete then
                return false
            end
        end
        return true
    end
    function S.idle()
        return S.active()
            and S.effects_idle()
            and not G.TAROT_INTERRUPT
            and (not G.play or #G.play.cards == 0)
    end
    function S.passive_observer()
        return S.in_pack()
            or S.opening_pack
            or (C.state.room.lobby_launched and G.STATE == G.STATES.ROUND_EVAL)
    end
    function S.transaction_ready(t)
        if S.idle() then
            return true
        end
        -- A passive client's pack animation/selection locks are unrelated to the
        -- other player's purchase. Never require those locks to become idle.
        if t.buyer ~= C.state.room.player_id and S.passive_observer() then
            return true
        end
        return false
    end

    function S.clear_area(area)
        if not area then
            return
        end
        for i = #area.cards, 1, -1 do
            area.cards[i]:remove()
        end
    end
    function S.card_from_save(data, area)
        local key = data.save_fields.center
        assert(G.P_CENTERS[key], "Missing card: " .. key)
        local clone = S.decode(S.encode(data))
        local card = Card(
            area.T.x,
            area.T.y,
            G.CARD_W,
            G.CARD_H,
            G.P_CARDS[clone.save_fields.card] or G.P_CARDS.empty,
            G.P_CENTERS[key],
            { bypass_discovery_center = true, bypass_discovery_ui = true }
        )
        clone.sort_id = card.sort_id
        clone.added_to_deck = false
        clone.highlighted = false
        clone.playing_card = nil
        clone.params = clone.params or {}
        card:load(clone)
        card.VT.h = card.T.h
        area:emplace(card)
        return card
    end
    function S.catalog()
        local items = {}
        for _, group in ipairs({ "cards", "voucher", "pack" }) do
            local area = group == "cards" and G.shop_jokers
                or group == "voucher" and G.shop_vouchers
                or G.shop_booster
            for _, card in ipairs(area and area.cards or {}) do
                -- Shared tag callbacks can run before emplace(). Vanilla only
                -- discounts couponed cards once they belong to a shop area.
                -- Finalize prices here, before the first snapshot/purchase, using
                -- the same native rules as later transaction repricing.
                card:set_cost()
                items[#items + 1] = { group = group, save = card:save() }
            end
        end
        return items
    end
    function S.expand_stock(initial)
        local area = G.shop_jokers
        local n = math.min(16, 4 + math.max(0, (G.GAME.shop.joker_max or 2) - 2) * 2)
        area.config.card_limit = n
        for _ = #area.cards + 1, n do
            area:emplace(create_card_for_shop(area))
        end
        -- Add the two extra native packs only on shop entry, never on reroll.
        if initial then
            local packs = G.shop_booster
            packs.config.card_limit = 4
            local used = G.GAME.current_round.used_packs or {}
            G.GAME.current_round.used_packs = used
            for i = 3, 4 do
                used[i] = used[i] or get_pack("shop_pack").key
                if used[i] ~= "USED" then
                    local card = Card(
                        packs.T.x + packs.T.w / 2,
                        packs.T.y,
                        G.CARD_W * 1.27,
                        G.CARD_H * 1.27,
                        G.P_CARDS.empty,
                        G.P_CENTERS[used[i]],
                        { bypass_discovery_center = true, bypass_discovery_ui = true }
                    )
                    create_shop_card_ui(card, "Booster", packs)
                    card.ability.booster_pos = i
                    packs:emplace(card)
                end
            end
        end
        if initial and G.GAME.shop_free then
            for _, stock in ipairs({ G.shop_jokers, G.shop_booster }) do
                for _, card in ipairs(stock.cards) do
                    card.ability.couponed = true
                    card:set_cost()
                end
            end
        end
    end
    function S.owned(sort_id)
        for _, area in ipairs({ G.jokers, G.consumeables }) do
            for _, card in ipairs(area.cards) do
                if card.sort_id == sort_id then
                    return card
                end
            end
        end
    end
    function S.can_sell_owned(card)
        return card and not card.ability.eternal and card:can_sell_card()
    end
    function S.can_use_owned(card)
        return card and card.ability.consumeable and card:can_use_consumeable()
    end

    function S.afford(cost)
        return (G.GAME.dollars or 0) - (G.GAME.bankrupt_at or 0) >= cost
    end
    function S.validate(t)
        if not S.idle() and not (t.buyer ~= C.state.room.player_id and S.passive_observer()) then
            return false
        end
        if t.kind == "BUY" then
            local item = S.items and S.items[t.slot]
            if not item or item.sold then
                return false
            end
            local d = item.save
            local center = G.P_CENTERS[d.save_fields.center]
            if not center then
                return false
            end
            if t.buyer == C.state.room.player_id then
                if not S.afford(t.cost) then
                    return false
                end
                if item.group == "cards" then
                    local area = d.ability.consumeable and G.consumeables
                        or d.ability.set == "Joker" and G.jokers
                    if
                        area
                        and #area.cards
                            >= area.config.card_limit + ((d.edition and d.edition.negative) and 1 or 0)
                    then
                        return false
                    end
                end
            end
        elseif t.buyer == C.state.room.player_id then
            if t.kind == "REROLL" then
                return t.cost == G.GAME.current_round.reroll_cost and S.afford(t.cost)
            end
            local card = S.owned(t.slot)
            if not card then
                return false
            end
            if t.kind == "SELL" then
                return S.can_sell_owned(card)
            end
            if t.kind == "USE" then
                return S.can_use_owned(card)
            end
        end
        return true
    end
    function S.execute(t)
        if t.kind == "BUY" then
            local item = S.items[t.slot]
            if
                item.group == "voucher"
                and t.buyer ~= C.state.room.player_id
                and G.STATE == G.STATES.ROUND_EVAL
            then
                S.deferred_vouchers = S.deferred_vouchers or {}
                S.deferred_vouchers[#S.deferred_vouchers + 1] = S.decode(S.encode(item.save))
                t.started = now()
                t.phase = "commit"
                return
            end
            if t.buyer == C.state.room.player_id or item.group == "voucher" then
                if item.group == "voucher" and G.GAME.used_vouchers[item.save.save_fields.center] then
                    -- E.g. a Zodiac deck can start with a voucher already redeemed.
                    -- Do not stack that voucher a second time on this player.
                    if t.buyer == C.state.room.player_id then
                        ease_dollars(-t.cost)
                        inc_career_stat("c_shop_dollars_spent", t.cost)
                    end
                    t.started = now()
                    t.phase = "commit"
                    return
                end
                local area = item.group == "voucher" and G.shop_vouchers
                    or item.group == "pack" and G.shop_booster
                    or G.shop_jokers
                local card = S.card_from_save(item.save, area)
                t.card = card
                card.cost = t.buyer == C.state.room.player_id and t.cost or 0
                if item.group == "pack" then
                    card.ability.booster_pos = nil
                end
                if item.group == "voucher" then
                    card.shop_voucher = true
                end
                if item.group == "cards" then
                    S.native_buy({ config = { ref_table = card } })
                elseif item.group == "voucher" and S.in_pack() then
                    -- Steamodded's direct redeem also changes G.STATE. Keep the
                    -- pack active while applying the partner's voucher effects.
                    local pack_state = G.STATE
                    card:redeem()
                    G.STATE = pack_state
                else
                    S.native_use({ config = { ref_table = card } })
                end
            end
        elseif t.buyer == C.state.room.player_id then
            if t.kind == "REROLL" then
                S.native_reroll({ config = {} })
            elseif t.kind == "SELL" then
                t.card = S.owned(t.slot)
                t.card:sell_card()
            elseif t.kind == "USE" then
                t.card = S.owned(t.slot)
                S.native_use({ config = { ref_table = t.card } })
            end
        end
        t.started = now()
        t.phase = "commit"
    end
    function S.request(kind, slot, cost)
        if
            not S.epoch
            or S.tx
            or S.request_pending
            or not S.idle()
            or (S.deferred_vouchers and #S.deferred_vouchers > 0)
        then
            return
        end
        S.request_pending = now()
        S.status = "Waiting for room confirmation..."
        wire("MARKET_REQUEST", S.epoch, S.rev, kind, slot or 0, cost or 0)
    end
    function S.base_hud()
        local r = G.GAME.current_round
        local rr = G.GAME.round_resets
        return {
            money = G.GAME.dollars or 0,
            ante = rr.ante,
            round = G.GAME.round or 0,
            hands = r.hands_left,
            discards = r.discards_left,
            score = (C.state.game.players[C.state.room.player_id] or {}).total_score or 0,
            target = C.state.game.shared_blind_target or 0,
            blind = G.GAME.blind and G.GAME.blind.name or "",
            stake = G.GAME.stake,
            deck = C.state.room.lobby_launch and C.state.room.lobby_launch.deck or "",
            joker_limit = G.jokers.config.card_limit,
            consumeable_limit = G.consumeables.config.card_limit,
        }
    end
    function S.reprice(items)
        for _, item in ipairs(items) do
            if not item.sold then
                local data = item.save
                local proxy = S.decode(S.encode(data))
                proxy.area = item.group == "cards" and G.shop_jokers
                    or item.group == "pack" and G.shop_booster
                    or G.shop_vouchers
                proxy.config = { center = G.P_CENTERS[data.save_fields.center] }
                setmetatable(proxy, { __index = Card })
                proxy:set_cost()
                data.cost = proxy.cost
                data.sell_cost = proxy.sell_cost
                data.extra_cost = proxy.extra_cost
            end
        end
    end
    function S.update()
        if not C.state.room.lobby_launched or not C.state.room.tcp or not G.GAME then
            return
        end
        if S.owner ~= G.GAME then
            S.owner = G.GAME
            S.remote_tag_counts = nil
            S.tag_pending = 0
            S.deferred_vouchers = {}
            S.opening_pack = nil
            S.shop = nil
            S.epoch = nil
            S.items = nil
            S.tx = nil
            S.applied = {}
            S.hud = {}
            S.selected = nil
            S.last_hud = nil
        end
        if G.STAGE ~= G.STAGES.RUN then
            return
        end
        if now() > (S.next_hud or 0) and G.jokers and G.GAME.current_round then
            S.next_hud = now() + 0.35
            local hud = S.local_hud()
            S.hud = S.hud or {}
            S.hud[C.state.room.player_id] = hud
            local packet = S.encode(hud)
            if packet ~= S.last_hud then
                wire("MARKET_HUD", packet)
                S.last_hud = packet
            end
        end
        if S.active() and S.shop ~= G.shop then
            S.shop = G.shop
            S.expanded = false
            S.selected = nil
            local same_round = S.epoch
                and S.epoch:match("^(%d+)%.") == tostring(C.state.game.active_round_id or 0)
            if not same_round then
                S.epoch = nil
                S.items = nil
                S.open_sent = false
                S.selections = {}
            end
            S.status = "Preparing shared shop..."
            wire("MARKET_ENTER", C.state.game.active_round_id or 0)
        end
        -- First entrant publishes once native stock exists; no fixed wait and no
        -- dependency on P1 pressing the settlement button first.
        if
            S.active()
            and not S.open_sent
            and G.shop_jokers
            and #G.shop_jokers.cards > 0
            and G.shop_booster
            and #G.shop_booster.cards >= 2
            and G.shop_vouchers
        then
            if not S.expanded then
                S.expand_stock(true)
                S.expanded = true
                return
            end
            -- Stock exists before vanilla's queued edition/final-pass callbacks
            -- finish. Never publish that intermediate state as the shared shop.
            if not S.effects_idle() then
                return
            end
            local ok, packet = pcall(function()
                return S.encode(S.catalog())
            end)
            if ok then
                wire("MARKET_OPEN", C.state.game.active_round_id or 0, packet, S.encode(S.tag_counts()))
                S.open_sent = true
            else
                S.status = tostring(packet)
            end
        end
        S.reconcile_tags()
        -- Settlement must not run shop callbacks. Apply queued shared vouchers
        -- once native shop objects exist, before this player can transact/leave.
        if S.active() and S.idle() and not S.tx and S.deferred_vouchers and #S.deferred_vouchers > 0 then
            local saved = table.remove(S.deferred_vouchers, 1)
            if not G.GAME.used_vouchers[saved.save_fields.center] then
                local card = S.card_from_save(saved, G.shop_vouchers)
                card.cost = 0
                card.shop_voucher = true
                S.native_use({ config = { ref_table = card } })
            end
        end
        if S.opening_pack and S.idle() and not (S.tx and S.tx.detached_pack) then
            S.opening_pack = nil
        end
        if S.epoch then
            local ready = S.idle() and not (S.deferred_vouchers and #S.deferred_vouchers > 0) and "1" or "0"
            if ready ~= S.presence or now() > (S.next_presence or 0) then
                wire("MARKET_PRESENCE", S.epoch, ready)
                S.presence = ready
                S.next_presence = now() + 1
            end
        end
        local t = S.tx
        if
            t
            and t.phase == "commit"
            and not t.detached_pack
            and not t.done
            and not t.failed
            and S.transaction_ready(t)
        then
            if
                t.card
                and t.kind == "BUY"
                and S.items[t.slot].group == "cards"
                and t.card.area ~= G.jokers
                and t.card.area ~= G.consumeables
                and t.card.area ~= G.deck
            then
                return
            end
            if t.kind == "SELL" and t.buyer == C.state.room.player_id and not t.card.removed then
                return
            end
            if C.state.room.player_id == (S.authority or 1) then
                if not t.generated then
                    -- The payer's original reroll has already charged and triggered
                    -- their jokers. Only the host supplies the canonical new cards.
                    if t.kind == "REROLL" and t.buyer ~= (S.authority or 1) then
                        S.clear_area(G.shop_jokers)
                        for _ = 1, G.GAME.shop.joker_max do
                            G.shop_jokers:emplace(create_card_for_shop(G.shop_jokers))
                        end
                    end
                    if t.kind == "REROLL" then
                        S.expand_stock()
                    else
                        t.extra_cards = {}
                        local count = 0
                        for _, item in ipairs(S.items) do
                            if item.group == "cards" then
                                count = count + 1
                            end
                        end
                        local limit = math.min(16, 4 + math.max(0, (G.GAME.shop.joker_max or 2) - 2) * 2)
                        for _ = count + 1, limit do
                            local card = create_card_for_shop(G.shop_jokers)
                            G.shop_jokers:emplace(card)
                            t.extra_cards[#t.extra_cards + 1] = card
                        end
                    end
                    t.generated = now()
                    return
                end
                if not S.transaction_ready(t) then
                    return
                end
                local next_items = {}
                if t.kind == "REROLL" then
                    -- Vouchers/packs are not refreshed. Keep prior purchases.
                    for _, item in ipairs(S.catalog()) do
                        if item.group == "cards" then
                            next_items[#next_items + 1] = item
                        end
                    end
                    for _, item in ipairs(S.items) do
                        if item.group ~= "cards" then
                            next_items[#next_items + 1] = item
                        end
                    end
                else
                    next_items = S.decode(S.encode(S.items))
                    for _, card in ipairs(t.extra_cards or {}) do
                        next_items[#next_items + 1] = { group = "cards", save = card:save() }
                    end
                end
                -- Clearance Sale/Liquidation and other cost modifiers must update
                -- the actual displayed shared prices as well as the hidden cards.
                S.reprice(next_items)
                local ok, packet = pcall(S.encode, next_items)
                if not ok then
                    t.failed = true
                    S.status = tostring(packet)
                    wire("MARKET_FAILED", S.epoch, t.id)
                    return
                end
                wire("MARKET_STOCK", S.epoch, t.id, packet, S.encode(S.tag_counts()))
            end
            t.done = true
            C.state.game.last_meta = nil
            wire("MARKET_DONE", S.epoch, t.id)
        end
        if S.request_pending and now() - S.request_pending > 15 then
            S.request_pending = nil
            S.status = "No response; check the connection"
        end
    end
end
