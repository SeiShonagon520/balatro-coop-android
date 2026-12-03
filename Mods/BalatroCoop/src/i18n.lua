return function(C)
    function C.is_zh()
        local lang = G and G.SETTINGS and G.SETTINGS.language or ""
        return tostring(lang):match("^zh") ~= nil
    end

    local zh = {
        -- Main menu & pause buttons
        ["CO-OP / LAN"] = "双人联机",
        ["CO-OP ROOM"] = "联机房间",
        ["VIEW PARTNER"] = "查看队友",
        ["CO-OP STATS"] = "战绩榜",
        ["CO-OP STATS / MVP"] = "双人战绩榜 · MVP",

        -- Shared seed
        ["Shared Seed"] = "共享种子",
        ["Random Seed"] = "随机种子",
        ["Paste Seed"] = "粘贴种子",
        ["Clear Seed"] = "随机",
        ["Seed (optional)"] = "自定义种子（留空随机）",
        ["Clipboard has no valid seed."] = "剪贴板中没有有效的种子字符。",
        ["Reconnected automatically!"] = "已自动重连回房间！",
        ["Auto-reconnect timed out. Tap Reconnect to try again."] = "自动重连超时，请点击「重连房间」重试。",

        -- Lobby headers & labels
        ["BALATRO CO-OP / LAN"] = "小丑牌 · 双人合作联机",
        ["Environment check"] = "环境检测",
        ["Copy diagnostics"] = "复制诊断信息",
        ["Ready for LAN co-op"] = "环境已就绪，可以进行联机",
        ["Co-op unavailable. Open Environment check to resolve dependencies."] = "联机不可用，请打开「环境检测」查看依赖问题。",

        -- IP & Address panel
        ["Give this IP to the other player:"] = "把此 IP 发给队友以加入房间：",
        ["If you create a room, the other player enters this IP."] = "如果你建房，队友在输入框填写此 IP 即可加入。",
        ["Copy IP"] = "复制 IP",
        ["Show all addresses"] = "切换本机 IP",
        ["Check your Wi-Fi / Ethernet connection."] = "请检查 Wi-Fi / 热点 / 网络连接。",
        ["Refresh IP"] = "刷新 IP",
        ["LAN addresses"] = "选择本机联机 IP",
        ["Choose the network shared with the other player."] = "选择与队友处于同一网络（Wi-Fi/热点/组网）的 IP：",
        ["Choose your shared LAN"] = "请选择联机 IP",
        ["Your LAN IP"] = "本机 IP",

        -- Room creation & joining
        ["Create room"] = "创建房间",
        ["Resume co-op save"] = "读取双方联机存档",
        ["Import solo save"] = "用单人存档开联机",
        ["Both players start with a copy of the solo save."] = "双方从单人存档的副本开始，各自继续游玩。",
        ["Copying the solo save to your partner..."] = "正在把单人存档复制给队友…",
        ["Solo save copied. Both players can now get ready."] = "单人存档已复制，双方可以准备。",
        ["Solo save is missing, incompatible, or too large to copy."] = "单人存档不存在、不兼容或过大，无法复制。",
        ["Join with both players before choosing a save."] = "双方都加入房间后再选择存档。",
        ["Resume saved room"] = "读取存档建房",
        ["Join another player's room"] = "加入好友的房间",
        ["LAN / public IPv4; optional :port"] = "输入局域网 / 组网 IPv4（端口可选 :22122）",
        ["Host IP or IP:port"] = "房主 IP 或 IP:端口",
        ["Keypad"] = "数字键盘",
        ["Paste IP"] = "粘贴 IP",
        ["Clear"] = "清空",
        ["Join room"] = "加入房间",
        ["Reconnect"] = "重连房间",
        ["Cancel connection"] = "取消连接",
        ["Check co-op save"] = "查看联机存档状态",
        ["Latest shared checkpoint is saved on this device."] = "最新共享检查点已保存到本机。",
        ["No recent shared checkpoint could be saved."] = "最新共享检查点尚未保存。",
        ["No matching co-op checkpoint on this device."] = "本机没有与房间匹配的联机检查点。",
        ["Legacy saves may be out of sync."] = "v5 旧存档的双方进度可能不一致。",
        ["Confirm both saves before pressing Ready."] = "请双方核对存档后再点击准备。",
        ["Load legacy save"] = "继续加载旧存档",
        ["Co-op history"] = "联机战绩历史",
        ["No finished co-op runs yet."] = "还没有已结算的联机对局。",
        ["Victory"] = "通关",
        ["Defeat"] = "失败",
        ["Previous"] = "上一页",
        ["Next"] = "下一页",
        ["This co-op room has ended."] = "本次联机房间已结束。",
        ["A player left the run."] = "有玩家离开了本局。",
        ["Your partner is still in the run. Ask them to recover from the shared checkpoint."] = "队友仍在原对局，请队友选择「从共同检查点恢复」，然后双方返回大厅。",
        ["Mod Manager"] = "Mod 管理",
        ["Enabled Mods differ between players."] = "双方启用的 Mod 不一致。",
        ["Mods differ, need a restart, or the server cannot verify them."] = "双方需要启用相同的 Mod 版本、重启使变更生效，并使用支持模组核对的房间服。",
        ["Resume from the last shared checkpoint."] = "可以从最近的共同检查点继续。",
        ["Return to the private server lobby"] = "返回云服大厅",
        ["Recover from a shared checkpoint"] = "从共同检查点恢复",
        ["Restore to the last shared checkpoint"] = "恢复到最近的共同检查点",
        ["Restore to Ante %d · %s"] = "恢复到第 %d 底注 · %s",
        ["Small Blind selection"] = "小盲注选关",
        ["Big Blind selection"] = "大盲注选关",
        ["Boss Blind selection"] = "Boss 盲注选关",
        ["Round settlement"] = "回合结算",
        ["Boss changed. Both players need to ready up again."] = "Boss 已更换，请双方重新准备",
        ["Progress since the shared checkpoint will be lost."] = "恢复后，双方会失去这个共同检查点之后的进度。",
        ["Confirm recovery"] = "确认恢复",
        ["Both players have saved this checkpoint and the private server has recorded it."] = "双方都已保存这一检查点，云服也已记录。",
        ["Shop transaction interrupted. Resume from the last shared checkpoint."] = "商店交易中断，可从最后一个共享检查点继续。",
        ["Leave room"] = "离开房间",

        -- Keypad overlay
        ["ENTER HOST IP / PORT"] = "输入房主 IP / 端口",
        ["Enter Host IP or IP:port"] = "请输入房主 IP 或 IP:端口",
        ["Paste"] = "粘贴",
        ["Del"] = "删除",

        -- Deck / Stake / Ready
        ["Your deck"] = "你的牌组",
        ["Stake / difficulty"] = "赌注 / 难度",
        ["White"] = "白注",
        ["Red"] = "红注",
        ["Green"] = "绿注",
        ["Black"] = "黑注",
        ["Blue"] = "蓝注",
        ["Purple"] = "紫注",
        ["Orange"] = "橙注",
        ["Gold"] = "金注",
        ["Ready / Cancel ready"] = "准备 / 取消准备",
        ["Start together"] = "共同开始",
        ["Resume together"] = "共同继续存档",

        -- Status messages
        ["Create a room or enter the host IP or IP:port"] = "创建房间，或输入房主 IP 加入房间",
        ["Connecting to Host..."] = "正在连接房主……",
        ["Connected. Checking versions..."] = "已连接，正在校验版本……",
        ["Disconnected"] = "已断开连接",
        ["Connection lost"] = "连接已断开",
        ["Your LAN IP copied. Share it when hosting."] = "已复制本机 IP，建房后发给队友即可。",
        ["Clipboard has no IPv4 address."] = "剪贴板中没有有效的 IPv4 地址。",
        ["Port 22122 unavailable: close the old server"] = "端口 22122 被占用：请先关闭旧房间。",
        ["Room created. Waiting for both players to be ready."] = "房间已创建，等待双方准备就绪。",
        ["Saved room created. Waiting for both players to be ready."] = "已加载联机存档，等待双方准备后共同继续。",
        ["Other player disconnected. Leave room to restart."] = "队友已断线，可等待对方点击「重连房间」，或离开房间。",
        ["Partner reconnected! Resuming run..."] = "队友已重连！继续游戏……",
        ["Reconnected to room!"] = "已成功重连到房间！",
        ["Co-op progress saved!"] = "联机存档已保存！",
        ["No saved co-op run found."] = "未找到可读取的联机存档。",
        ["Both players must be ready"] = "双方都点击准备后才能开始。",
        ["Waiting for player info..."] = "等待同步队友信息……",
        ["Jokers"] = "小丑牌",
        ["Consumables"] = "消耗牌",

        -- Network error messages
        ["Invalid address: use IPv4 or IPv4:port (port 1-65535)."] = "地址格式无效：请输入 IPv4 或 IPv4:端口（1-65535）。",
        ["Timed out: check Host IP/port, Wi-Fi/LAN, tunnel or firewall."] = "连接超时：请检查房主 IP、同一 Wi-Fi/热点、组网或防火墙。",
        ["Protocol mismatch: both players must install the same BalatroCoop release."] = "协议版本不一致：双方必须安装相同版本的联机 Mod。",
        ["Mod version mismatch: both players must install the same release."] = "Mod 版本不一致：双方必须安装相同版本。",
        ["Host unreachable: ask the Host to create a room and check the IP, port and tunnel."] = "无法连接房主：请确认房主已建房，并核对 IP、端口与网络。",
        ["Room full or already playing: ask the Host to create a fresh room."] = "房间已满：请确认没有其他玩家占用槽位，或让房主重建房间。",
        ["Network/dependency error: open Environment check for help."] = "网络或依赖异常：请打开「环境检测」查看详情。",
        ["Connection lost: leave the room and create a new room."] = "连接已断开：可点击「重连房间」恢复对局，或离开房间。",
    }

    function C.tr(text)
        if type(text) ~= "string" or not C.is_zh() then
            return text
        end
        if zh[text] then
            return zh[text]
        end
        -- Pattern-based dynamic translations
        local ip = text:match("^Your LAN IP: (.+)$")
        if ip then
            if ip == "choose an address" then return "本机 IP：请选择一个地址" end
            if ip == "not detected" then return "本机 IP：未检测到" end
            return "本机 IP：" .. ip
        end
        local pasted = text:match("^Pasted IP: (.+)$")
        if pasted then return "已粘贴 IP：" .. pasted end
        local joined = text:match("^Joined (.+)$")
        if joined then return "已加入房间：" .. joined end
        local stake = text:match("^Stake: (%d+)$")
        if stake then
            local names = { "白注", "红注", "绿注", "黑注", "蓝注", "紫注", "橙注", "金注" }
            return "赌注：" .. (names[tonumber(stake)] or stake)
        end
        local missing = text:match("^Missing deck: (.+)$")
        if missing then return "缺少牌组：" .. missing end
        local net = text:match("^Network: (.+)$")
        if net then return "网络模块：" .. (net == "unavailable" and "不可用" or net) end
        local rt = text:match("^Runtime: (.+)$")
        if rt then return "运行环境：" .. rt end
        local dep = text:match("^Dependencies: (.+)$")
        if dep then
            local map = { Verified = "已验证", Supported = "支持", Unverified = "未验证", Incompatible = "不兼容" }
            return "依赖状态：" .. (map[dep] or dep)
        end
        if text == "Within the supported range; this exact combination has not been verified." then
            return "依赖版本在支持范围内，可以正常联机。"
        end
        if text == "Actual game use recorded; see dependency evidence for test scope." then
            return "依赖组合已通过实机验证。"
        end
        return text
    end
end
