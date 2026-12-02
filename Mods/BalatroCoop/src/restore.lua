return function(C)
    local S = C.state.market
    local P = C.protocol
    local room = C.state.room
    local max_transfer = 1048576
    local chunk_size = 20000

    local function valid_token(value, pattern, limit)
        return type(value) == "string" and #value <= limit and value:match(pattern)
    end

    local function clean_restore(data)
        data.native, data.legacy = nil, nil
        local result = C.restore_metadata(data)
        for _, key in ipairs({ "total", "target", "round", "rev" }) do
            result[key] = math.max(0, P.finite(result[key]) or 0)
        end
        for _, key in ipairs({ "round", "rev" }) do
            result[key] = math.floor(math.min(result[key], 999999999))
        end
        for _, key in ipairs({ "scores", "hands", "attempts" }) do
            local values = type(result[key]) == "table" and result[key] or {}
            result[key] = { P.finite(values[1]), P.finite(values[2]) }
        end
        for _, key in ipairs({ "blind_key", "checkpoint_phase" }) do
            if not valid_token(result[key], "^[%w_:.-]+$", 80) then result[key] = nil end
        end
        local stats = type(result.stats) == "table" and result.stats or {}
        result.stats = {}
        for _, prefix in ipairs({ "p1_", "p2_" }) do
            for _, field in ipairs({ "total", "hands", "best", "mvps" }) do
                result.stats[prefix .. field] = math.max(0, P.finite(stats[prefix .. field]) or 0)
            end
            local hand = stats[prefix .. "best_hand"]
            if type(hand) == "string" then
                result.stats[prefix .. "best_hand"] = hand:gsub("[|\r\n]", "/"):sub(1, 80)
            end
        end
        if result.mode ~= "CHECKPOINT" then result.run_id, result.checkpoint = nil, nil end
        if result.mode == "LEGACY" then
            result.legacy = true
            result.ante, result.native_state, result.blind_on_deck = data.ante, data.native_state, data.blind_on_deck
        end
        return result
    end

    function C.select_restore(payload, first, second)
        local candidates = S.decode(payload)
        if type(candidates) ~= "table" or #candidates < 1 or #candidates > 3 then return end
        for _, data in ipairs(candidates) do
            local mode = type(data) == "table" and data.mode
            local decks = mode and data.decks
            if (mode == "CHECKPOINT" or mode == "LEGACY" or mode == "SOLO")
                and type(decks) == "table"
                and valid_token(decks[1], "^b_[%w_]+$", 64) and valid_token(decks[2], "^b_[%w_]+$", 64)
                and valid_token(data.seed, "^%w+$", 32)
                and type(data.stake) == "number" and data.stake % 1 == 0 and data.stake >= 1 and data.stake <= 8
            then
                if mode == "CHECKPOINT" then
                    if valid_token(data.run_id, "^[%w-]+$", 80) and valid_token(data.checkpoint, "^[%w-]+$", 80) then
                        local key = "," .. data.run_id .. ":" .. data.checkpoint .. ","
                        if first:find(key, 1, true) and second:find(key, 1, true) then return clean_restore(data) end
                    end
                elseif mode == "SOLO" and decks[1] == decks[2] then
                    return clean_restore(data)
                elseif mode == "LEGACY" and type(data.ante) == "number" and type(data.native_state) == "number"
                    and valid_token(data.blind_on_deck, "^%w*$", 16) and not data.lost
                then
                    return clean_restore(data)
                end
            end
        end
    end

    function C.send_restore_offer(solo)
        if room.player_id ~= 1 or room.restore_offer or room.solo_upload then return end
        local candidates
        if solo then
            local ok, data = pcall(C.solo_save)
            candidates = ok and data and { data } or {}
        else
            candidates = C.resume_candidates()
        end
        if #candidates == 0 then
            C.connection_error(solo and "SOLO_SAVE_UNAVAILABLE" or "CHECKPOINT_MISMATCH")
            return
        end
        local metadata = {}
        for _, candidate in ipairs(candidates) do
            metadata[#metadata + 1] = C.restore_metadata(candidate)
        end
        if solo then
            local data = candidates[1]
            local ok, payload = pcall(S.encode, data.native, true)
            if not ok then
                C.connection_error("SOLO_SAVE_UNAVAILABLE")
                return
            end
            room.solo_data = data
            room.solo_upload = { payload = payload, offset = 1 }
        end
        C.send_message("LOBBY_LOAD|" .. S.encode(metadata))
    end

    function C.update_solo_transfer()
        local upload = room.solo_upload
        if not upload or not room.tcp or not room.restore_offer or room.restore_offer[2] ~= "SOLO"
            or #(room.outgoing or "") >= chunk_size
        then
            return
        end
        local chunk = upload.payload:sub(upload.offset, upload.offset + chunk_size - 1)
        if #chunk == 0 then
            C.send_message("SOLO_SAVE_END")
            room.solo_upload = nil
            return
        end
        C.send_message("SOLO_SAVE_CHUNK|" .. chunk)
        upload.offset = upload.offset + #chunk
    end

    function C.clear_solo_transfer()
        room.solo_upload = nil
        room.solo_download = nil
        room.solo_data = nil
        room.solo_confirmed = nil
    end

    P.register("client", { "SOLO_SAVE_CHUNK", "SOLO_SAVE_END", "SOLO_SAVE_READY" }, function(message)
        if not room.restore_offer or room.restore_offer[2] ~= "SOLO" then return end
        if message == "SOLO_SAVE_READY" then
            room.solo_confirmed = true
            room.lobby.status = C.tr("Solo save copied. Both players can now get ready.")
            C.state.ui.refresh_lobby = true
            return
        end
        if room.player_id ~= 2 then return end
        local chunk = message:match("^SOLO_SAVE_CHUNK|([%da-f]+)$")
        local download = room.solo_download or { length = 0, parts = {} }
        if chunk and #chunk <= chunk_size and download.length + #chunk <= max_transfer then
            room.solo_download = download
            download.length = download.length + #chunk
            download.parts[#download.parts + 1] = chunk
        elseif message == "SOLO_SAVE_END" and download.length > 0 then
            room.solo_download = nil
            local native = S.decode(table.concat(download.parts), true)
            local ok, data = pcall(C.describe_solo_save, native)
            room.solo_data = ok and data or nil
            if C.can_resume_room(room.restore_offer) then
                C.send_message("SOLO_SAVE_READY")
            else
                C.send_message("SOLO_SAVE_FAILED")
                C.connection_error("SOLO_SAVE_UNAVAILABLE")
            end
        end
    end)
end
