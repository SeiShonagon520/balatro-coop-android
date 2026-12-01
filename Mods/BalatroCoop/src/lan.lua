return function(C)
    local L = {}
    C.lan = L
    local ffi, api

    function L.read_windows()
        if not love.system or love.system.getOS() ~= "Windows" then
            error("LAN interface detection requires Windows")
        end
        if not api then
            ffi = require("ffi")
            if not pcall(ffi.typeof, "BCOOP_ADAPTER_INFO") then
                ffi.cdef[[
                    typedef struct BCOOP_IP_ADDR_STRING {
                        struct BCOOP_IP_ADDR_STRING *Next;
                        char IpAddress[16];
                        char IpMask[16];
                        uint32_t Context;
                    } BCOOP_IP_ADDR_STRING;
                    typedef struct BCOOP_ADAPTER_INFO {
                        struct BCOOP_ADAPTER_INFO *Next;
                        uint32_t ComboIndex;
                        char AdapterName[260];
                        char Description[132];
                        uint32_t AddressLength;
                        uint8_t Address[8];
                        uint32_t Index;
                        uint32_t Type;
                        uint32_t DhcpEnabled;
                        BCOOP_IP_ADDR_STRING *CurrentIpAddress;
                        BCOOP_IP_ADDR_STRING IpAddressList;
                        BCOOP_IP_ADDR_STRING GatewayList;
                    } BCOOP_ADAPTER_INFO;
                    typedef struct {
                        uint32_t dest, mask, policy, next_hop, interface_index;
                        uint32_t type, protocol, age, next_hop_as;
                        uint32_t metric, metric2, metric3, metric4, metric5;
                    } BCOOP_ROUTE;
                    typedef struct {
                        uint32_t count;
                        BCOOP_ROUTE rows[1];
                    } BCOOP_ROUTE_TABLE;
                    uint32_t __stdcall GetAdaptersInfo(void *, uint32_t *);
                    uint32_t __stdcall GetIpForwardTable(void *, uint32_t *, int);
                ]]
            end
            api = ffi.load("iphlpapi")
        end
        local function read_buffer(call)
            local size = ffi.new("uint32_t[1]")
            local result = call(nil, size)
            for _ = 1, 3 do
                if result ~= 111 and result ~= 122 then break end
                local capacity = tonumber(size[0])
                assert(capacity > 0 and capacity <= 4 * 1024 * 1024, "Invalid adapter/route buffer size")
                local bytes = ffi.new("uint8_t[?]", capacity)
                result = call(bytes, size)
                if result == 0 then return bytes, capacity end
            end
            error("Windows IP Helper error " .. tostring(result))
        end
        -- Read only the stable struct prefix; storage size comes from Windows,
        -- so platform-specific lease-time fields need not be redeclared.
        local adapter_bytes = read_buffer(function(buffer, size) return api.GetAdaptersInfo(buffer, size) end)
        local adapters = {}
        local adapter = ffi.cast("BCOOP_ADAPTER_INFO *", adapter_bytes)
        while adapter ~= nil and #adapters < 256 do
            local data = {
                index = tonumber(adapter.Index),
                kind = tonumber(adapter.Type),
                name = ffi.string(adapter.AdapterName),
                description = ffi.string(adapter.Description),
                addresses = {},
            }
            local address = ffi.cast("BCOOP_IP_ADDR_STRING *",
                ffi.cast("uint8_t *", adapter) + ffi.offsetof("BCOOP_ADAPTER_INFO", "IpAddressList"))
            while address ~= nil and #data.addresses < 256 do
                data.addresses[#data.addresses + 1] = ffi.string(address.IpAddress)
                address = address.Next
            end
            adapters[#adapters + 1] = data
            adapter = adapter.Next
        end
        local routes = {}
        local ok, route_bytes, capacity = pcall(read_buffer, function(buffer, size)
            return api.GetIpForwardTable(buffer, size, 0)
        end)
        if ok then
            local route_table = ffi.cast("BCOOP_ROUTE_TABLE *", route_bytes)
            local count = tonumber(route_table.count)
            assert(count <= math.floor((capacity - ffi.offsetof("BCOOP_ROUTE_TABLE", "rows")) / ffi.sizeof("BCOOP_ROUTE")))
            for i = 0, count - 1 do
                local route = route_table.rows[i]
                if route.dest == 0 and route.mask == 0 and route.type ~= 2 and route.metric < 4294967295 then
                    -- On supported Windows versions metric includes the interface cost.
                    routes[#routes + 1] = {index = tonumber(route.interface_index), metric = tonumber(route.metric)}
                end
            end
        end
        return adapters, routes
    end

    function L.select(adapters, routes)
        local metrics = {}
        for _, route in ipairs(routes or {}) do
            metrics[route.index] = math.min(metrics[route.index] or math.huge, route.metric)
        end
        local result = {entries = {}}
        local seen, best, preferred = {}, math.huge, {}
        for _, adapter in ipairs(adapters) do
            local description = ((adapter.name or "") .. " " .. (adapter.description or "")):lower()
            local virtual = false
            for _, marker in ipairs({"virtualbox", "vmware", "hyper-v", "vethernet", "host-only",
                "virtual ethernet", "virtual adapter", "tap-windows", "wireguard", "wintun", "tailscale", "zerotier", "loopback"}) do
                if description:find(marker, 1, true) then virtual = true end
            end
            if not virtual and (adapter.kind == 6 or adapter.kind == 71) then
                for _, ip in ipairs(adapter.addresses or {}) do
                    if C.runtime.valid_ip(ip) and not ip:match("^127%.") and not ip:match("^169%.254%.") and not seen[ip] then
                        seen[ip] = true
                        local entry = {ip = ip, index = adapter.index, label = adapter.kind == 71 and "Wi-Fi" or "Ethernet"}
                        result.entries[#result.entries + 1] = entry
                        local metric = metrics[adapter.index]
                        if metric and metric < best then best, preferred = metric, {} end
                        if metric and metric == best then preferred[#preferred + 1] = ip end
                    end
                end
            end
        end
        table.sort(result.entries, function(a, b) return a.ip < b.ip end)
        if #preferred == 1 then
            result.primary = preferred[1]
        elseif #result.entries == 1 then
            result.primary = result.entries[1].ip
        end
        return result
    end

    function L.read_android()
        if not C.socket or not C.socket.udp then
            error("LuaSocket UDP unavailable for LAN IP detection")
        end
        local adapters, routes, seen = {}, {}, {}
        local probes = {
            "192.168.1.1",
            "192.168.0.1",
            "192.168.43.2",
            "192.168.137.2",
            "10.0.0.1",
            "172.16.0.1",
            "100.64.0.1",
            "192.0.2.1",
        }
        for idx, probe in ipairs(probes) do
            local udp = C.socket.udp()
            if udp then
                local ok, res = pcall(udp.setpeername, udp, probe, 80)
                if ok and res then
                    local ip = udp:getsockname()
                    if C.runtime.valid_ip(ip) and not ip:match("^127%.") and not ip:match("^169%.254%.") and not seen[ip] then
                        seen[ip] = true
                        local is_lan = ip:match("^192%.168%.") or ip:match("^10%.") or ip:match("^172%.1[6-9]%.") or ip:match("^172%.2%d%.") or ip:match("^172%.3[01]%.")
                        adapters[#adapters + 1] = {
                            index = idx,
                            kind = 71,
                            name = "wlan0",
                            description = is_lan and "Android Wi-Fi" or "Android Network",
                            addresses = { ip },
                        }
                        routes[#routes + 1] = { index = idx, metric = is_lan and 1 or 2 }
                    end
                end
                pcall(udp.close, udp)
            end
        end
        return adapters, routes
    end

    function L.refresh(force)
        local now = love.timer.getTime()
        local previous = C.state.ui.lan
        if previous and not force and now - previous.checked_at < 2 then return previous end
        local is_win = love and love.system and love.system.getOS and love.system.getOS() == "Windows"
        local reader = is_win and L.read_windows or L.read_android
        local ok, adapters, routes = pcall(reader)
        local result = ok and L.select(adapters, routes) or {entries = {}, error = tostring(adapters)}
        result.checked_at = now
        result.selected = result.primary
        if not result.primary and previous and previous.manual then
            for _, entry in ipairs(result.entries) do
                if entry.ip == previous.selected then
                    result.selected, result.manual = entry.ip, true
                end
            end
        end
        C.state.ui.lan = result
        C.state.room.host_address = result.selected
        return result
    end
end
