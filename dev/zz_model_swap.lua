-- Dev test (not shipped): model swap through spawn overrides (nier.set_model_override).
-- PageDown = next preset. It applies at the NEXT spawn of that character: after choosing, load the save or fast travel.
-- The framework loads the chosen model first; "loaded = true" in the log means it is ready.
-- extra = other models the visual needs loaded (3rd argument of nier.set_model_override).
local presets = {
    { name = "none" },
    { name = "2B -> A2 look (framework adds 0x1010D itself)", from = 0x10000, to = 0x10100 },
    { name = "2B -> 9S look (framework adds 0x1020D itself)", from = 0x10000, to = 0x10200 },
    { name = "2B -> Bunker YoRHa NPC look (0x12000)", from = 0x10000, to = 0x12000 },
    { name = "2B -> Commander look (0x11020)", from = 0x10000, to = 0x11020 },
    { name = "2B -> Anemone look (0x11030)", from = 0x10000, to = 0x11030 },
}
local i = 1
local pending = false
local check_at = nil
local apply_costume = nil
nier.on_input(function(msg, wparam)
    if msg == 0x100 and wparam == 0x22 then pending = true end
end)
nier.on_update(function()
    if apply_costume then
        nier.log("MODELSWAP set_costume", apply_costume, "->", nier.player.set_costume(apply_costume))
        apply_costume = nil
    end
end)
nier.on_frame(function()
    local p = presets[i]
    if check_at and nier.time() >= check_at then
        check_at = nil
        if p.to then
            local s = { "MODELSWAP", p.name, "loaded =", tostring(nier.is_model_loaded(p.to)) }
            for _, id in ipairs(p.extra or {}) do s[#s + 1] = string.format("%x=%s", id, tostring(nier.is_model_loaded(id))) end
            nier.log(table.concat(s, " "))
        end
    end
    if not pending then return end
    pending = false
    i = i % #presets + 1
    p = presets[i]
    nier.clear_model_overrides()
    if p.from then
        nier.set_model_override(p.from, p.to, p.extra)
        if p.costume then apply_costume = p.costume end
        check_at = nier.time() + 3
    end
    nier.log("MODELSWAP preset:", p.name, "(load the save or fast travel to apply)")
end)
nier.log("MODELSWAP test loaded: PageDown = next preset")
