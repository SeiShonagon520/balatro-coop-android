return function(C)
    local S = C.state.market
    local finite = C.protocol.finite

    function S.encode(value, save_transfer)
        local count = 0
        local max_bytes, max_values = 29000, 18000
        if save_transfer then max_bytes, max_values = 524288, 240000 end
        local function pack(v, depth)
            count = count + 1
            assert(depth < 18 and count < max_values, "Co-op data is too large")
            local typ = type(v)
            if typ == "nil" then
                return "z"
            end
            if typ == "boolean" then
                return v and "t" or "f"
            end
            if typ == "number" then
                assert(finite(v), "Invalid shop number")
                local s = string.format("%.17g", v)
                return "n" .. #s .. ":" .. s
            end
            if typ == "string" then
                return "s" .. #v .. ":" .. v
            end
            assert(typ == "table", "Unsupported shop data: " .. typ)
            local parts, n = {}, 0
            for k, x in pairs(v) do
                assert(type(k) == "number" or type(k) == "string", "Invalid shop key")
                n = n + 1
                parts[#parts + 1] = pack(k, depth + 1)
                parts[#parts + 1] = pack(x, depth + 1)
            end
            return "a" .. n .. ":" .. table.concat(parts)
        end
        local raw = pack(value, 0)
        assert(#raw <= max_bytes, "Co-op snapshot exceeds network limit")
        return (
            raw:gsub(".", function(c)
                return string.format("%02x", string.byte(c))
            end)
        )
    end
    function S.decode(hex, save_transfer)
        local max_bytes, max_values = 29000, 18000
        if save_transfer then max_bytes, max_values = 524288, 240000 end
        if type(hex) ~= "string" or #hex > max_bytes * 2 or #hex % 2 ~= 0 or hex:find("[^%da-f]") then
            return nil
        end
        local raw = hex:gsub("..", function(h)
            return string.char(tonumber(h, 16))
        end)
        local pos, count = 1, 0
        local function unpack_value(depth)
            count = count + 1
            assert(depth < 18 and count < max_values)
            local tag = raw:sub(pos, pos)
            pos = pos + 1
            if tag == "z" then
                return nil
            elseif tag == "t" then
                return true
            elseif tag == "f" then
                return false
            end
            local stop = raw:find(":", pos, true)
            assert(stop and stop - pos <= 6)
            local number = raw:sub(pos, stop - 1)
            assert(number:match("^%d+$"))
            local n = tonumber(number)
            pos = stop + 1
            assert(n <= max_bytes)
            if tag == "s" or tag == "n" then
                assert(pos + n - 1 <= #raw)
                local v = raw:sub(pos, pos + n - 1)
                pos = pos + n
                if tag == "n" then
                    v = finite(v)
                    assert(v)
                end
                return v
            end
            assert(tag == "a" and n <= 4096)
            local t = {}
            for _ = 1, n do
                local k = unpack_value(depth + 1)
                assert(type(k) == "string" or type(k) == "number")
                assert(t[k] == nil)
                t[k] = unpack_value(depth + 1)
            end
            return t
        end
        local ok, v = pcall(unpack_value, 0)
        if not ok or pos ~= #raw + 1 then
            return nil
        end
        return v
    end
end
