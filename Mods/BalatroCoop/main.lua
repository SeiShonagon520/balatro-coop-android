local mod = SMODS.current_mod
local C = {}
BalatroCoop = C
local modules = {
    "bootstrap",
    "i18n",
    "mod_center",
    "mod_center_ui",
    "coop_save",
    "release_config",
    "runtime",
    "lan",
    "protocol",

    "codec",
    "stats_report",
    "stats",
    "server",
    "restore",
    "network",
    "round_ui",
    "round",
    "client_round",
    "lobby",
    "market",
    "market_server",
    "client_market",
    "shop_ui",
    "cursor",
    "replication",
    "hooks",
}
for _, name in ipairs(modules) do
    local chunk, err = SMODS.load_file("src/" .. name .. ".lua", mod.id)
    assert(chunk, err)
    local initialize = chunk()
    assert(type(initialize) == "function", "Invalid module: " .. name)
    initialize(C)
end
