-- Dev test (not shipped): real-time visual swap, experiment 1.
-- Pick a look first with PageDown (zz_model_swap.lua), then:
--   F5 = spawn a 2B (behavior 0x10000) clone named 'partner' 2 m beside the player (the override gives it the look)
--   F6 = hand control to the clone (Pl0000.setPlayerFromNPC)
--   F7 = remove the old character (Behavior.terminate)
local VK_F5, VK_F6, VK_F7 = 0x74, 0x75, 0x76
local pending = nil
local clone, old = nil, nil
-- Handles survive a script reload (saved in nierframework/rtswap.cfg).
local saved = { clone = 0, old = 0 }
nier.config.load("rtswap", saved)
if saved.clone ~= 0 then clone = nier.get_entity(saved.clone) end
if saved.old ~= 0 then old = nier.get_entity(saved.old) end
local function save()
    nier.config.save("rtswap", { clone = clone and clone.handle or 0, old = old and old.handle or 0 })
end

nier.on_input(function(msg, wparam)
    if msg ~= 0x100 then return end
    if wparam == VK_F5 then pending = "spawn"
    elseif wparam == VK_F6 then pending = "control"
    elseif wparam == VK_F7 then pending = "remove" end
end)

local function describe(tag)
    local p = nier.get_player()
    local pe = nier.get_player_entity()
    local partner = nier.player.partner()
    nier.log("RTSWAP", tag, "player", pe and string.format("%#x", pe.handle) or "nil",
        "model", p and p.model_id and string.format("%#x", p.model_id) or "?",
        "partner", partner and string.format("%#x", partner.handle) or "nil",
        "clone", clone and string.format("%#x", clone.handle) or "nil",
        "old", old and string.format("%#x", old.handle) or "nil")
end

nier.on_update(function()
    if not pending then return end
    local step = pending
    pending = nil
    local ok, err = pcall(function()
        if step == "spawn" then
            local pe = nier.get_player_entity()
            if not pe then nier.log("RTSWAP no player") return end
            local x, y, z = pe:get_position()
            if not x then nier.log("RTSWAP no position") return end
            old = pe
            clone = nier.spawn("partner", 0x10000, x + 2.0, y, z)
            save()
            describe("after spawn")
        elseif step == "control" then
            if not clone then nier.log("RTSWAP no clone (F5 first)") return end
            -- Experiment 2: changePlayer ignores `this` (it always swaps with the player's buddy, Pl0000+0x1647C);
            -- setPlayerFromNPC makes `this` the player (+0x4F0DA0 -> +0x7C23E0 with its own handle).
            local r = clone:call("Pl0000.setPlayerFromNPC")
            describe("after setPlayerFromNPC (" .. tostring(r) .. ")")
        elseif step == "remove" then
            -- Experiment 3: Behavior.terminate on the old one (now the buddy) made the game respawn it (the
            -- "Buddy/A2" entry). Pl0000.destroyBuddy (+0x486390), called on the player, removes its buddy AND the
            -- Buddy/9S, 2B, A2, Auto entries.
            local pe = nier.get_player_entity()
            if not pe then nier.log("RTSWAP no player") return end
            local r = pe:call("Pl0000.destroyBuddy")
            describe("after destroyBuddy (" .. tostring(r) .. ")")
        end
    end)
    if not ok then nier.log("RTSWAP", step, "error:", err) end
end)
nier.log("RTSWAP loaded: F5 spawn clone, F6 setPlayerFromNPC, F7 terminate old")
describe("restored")
