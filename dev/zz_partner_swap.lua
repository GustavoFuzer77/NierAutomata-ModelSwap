-- Dev test: switch to the AI partner (2B <-> 9S) like the game does (nier.player.swap = Pl0000.changePlayer).
-- Button in Menu > Scripts (no hotkey: avoids key conflicts).
local pending = false

nier.on_update(function()
    if not pending then return end
    pending = false
    local before = nier.get_player_entity()
    local ok = nier.player.swap()
    local after = nier.get_player_entity()
    nier.log("PARTNER swap", tostring(ok), before and string.format("%#x", before.handle) or "nil", "->",
        after and string.format("%#x", after.handle) or "nil")
end)

nier.on_draw_ui(function()
    local partner = nier.player.partner()
    imgui.text(partner and string.format("Partner: %#x", partner.handle) or "No partner")
    if imgui.button("Switch to partner") then pending = true end
end)
