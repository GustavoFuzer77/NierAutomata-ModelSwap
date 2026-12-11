-- NierAutomata-ModelSwap: outfits for a player wearing another character's look (9S, A2, Bunker YoRHa NPC), and 2B's own.
-- 2B's outfit logic does not know the other model's pieces and leaves every version visible; this script picks one set.
-- PageUp = next outfit of the model worn. Only the body pieces listed per character (and their DLC_ copies) are
-- touched; face / blindfold stay with the game.
local characters = {
    {
        name = "9S",
        marker = "mesh_pl0200", -- mesh only 9S's model has
        pieces = function(plain) return plain == "Pants" or plain == "Body" or plain == "Leg" or plain:sub(1, 5) == "mesh_" end,
        outfits = {
            { name = "normal", show = { "Pants", "Body", "Leg", "mesh_pl0200" } },
            { name = "DLC", dlc = true, show = { "Pants", "Body", "Leg", "mesh_pl0200" } },
            { name = "broken leg", show = { "Body", "mesh_es0200" } },
            { name = "no right arm", show = { "Pants", "Body", "Leg", "mesh_es0206" } },
            { name = "gloved left arm", show = { "Pants", "Body", "Leg", "mesh_es0202" } },
            { name = "es0201", show = { "Pants", "Body", "Leg", "mesh_es0201" } },
            { name = "game (no overrides)" },
        },
    },
    {
        name = "A2",
        marker = "Cloth",
        pieces = function(plain) return plain == "Body" or plain == "Cloth" or plain == "Hair" end,
        outfits = {
            { name = "normal", show = { "Body", "Cloth", "Hair" } },
            { name = "DLC", dlc = true, show = { "Body", "Cloth" }, keep = { "Hair" } },
            { name = "no cloth", show = { "Body", "Hair" } },
            { name = "DLC, no cloth", dlc = true, show = { "Body" }, keep = { "Hair" } },
            { name = "no hair", show = { "Body", "Cloth" } },
            { name = "game (no overrides)" },
        },
    },
    {
        -- 2B's own look (also when playing 2B herself: the overrides are written after the game's own outfit logic).
        -- `free` = pieces left to the game (face expressions, blindfold), except in the full armor, which hides them.
        name = "2B",
        marker = "Feather",
        pieces = function(plain)
            return plain == "Body" or plain == "Skirt" or plain == "Broken" or plain == "Hair" or plain == "Feather"
                or plain == "Eyelash" or plain == "Eyemask" or plain:sub(1, 7) == "facial_" or plain:sub(1, 6) == "Armor_"
        end,
        outfits = {
            { name = "normal", show = { "Body", "Skirt", "Hair", "Feather" }, free = { "Eyelash", "Eyemask", "facial_normal", "facial_serious" } },
            { name = "DLC", dlc = true, show = { "Body", "Skirt" }, keep = { "Hair", "Feather" }, free = { "Eyelash", "Eyemask", "facial_normal", "facial_serious" } },
            { name = "no skirt", show = { "Body", "Hair", "Feather" }, free = { "Eyelash", "Eyemask", "facial_normal", "facial_serious" } },
            { name = "broken", show = { "Body", "Broken", "Hair", "Feather" }, free = { "Eyelash", "Eyemask", "facial_normal", "facial_serious" } },
            { name = "DLC broken", dlc = true, show = { "Body", "Broken" }, keep = { "Hair", "Feather" }, free = { "Eyelash", "Eyemask", "facial_normal", "facial_serious" } },
            { name = "armor", show = { "Armor_Body", "Armor_Head" } },
            { name = "armor, no helmet", show = { "Armor_Body", "Hair", "Feather" }, free = { "Eyelash", "Eyemask", "facial_normal", "facial_serious" } },
            { name = "game (no overrides)" },
        },
    },
}

-- Bunker YoRHa NPC (0x12000): 4 variants of hair / upper / lower body, 2 hands, 2 skirts, 8 decorations; the game
-- picks one combination per NPC. Styles below = the same index for every part.
local npc_parts = { "Hair_", "UpperBody_", "LowerBody_", "Hand_", "Deco_", "Skirt_" }
local function npc_style(n, hand, skirt)
    local t = { string.format("Hair_%03d", n), string.format("UpperBody_%03d", n), string.format("LowerBody_%03d", n),
        string.format("Hand_%03d", hand) }
    if skirt then t[#t + 1] = string.format("Skirt_%03d", skirt) end
    return t
end
characters[#characters + 1] = {
    name = "YoRHa NPC",
    marker = "UpperBody_000",
    pieces = function(plain)
        for _, prefix in ipairs(npc_parts) do
            if plain:sub(1, #prefix) == prefix then return true end
        end
        return false
    end,
    outfits = {
        { name = "style 0", show = npc_style(0, 0) },
        { name = "style 1", show = npc_style(1, 1) },
        { name = "style 2", show = npc_style(2, 0) },
        { name = "style 3", show = npc_style(3, 1) },
        { name = "style 0 + skirt 0", show = npc_style(0, 0, 0) },
        { name = "style 1 + skirt 1", show = npc_style(1, 1, 1) },
        { name = "style 2 + skirt 0", show = npc_style(2, 0, 0) },
        { name = "style 3 + skirt 1", show = npc_style(3, 1, 1) },
        { name = "game (no overrides)" },
    },
}

-- Devola / Popola (0x11040 / 0x11050, seen live sitting in the Resistance camp): one model, two outfits (standing /
-- sitting) and two faces. Their "Hair" and "Body" meshes share A2's names, which A2's outfit logic
-- hides (Body <-> DLC_Body by costume): always shown here.
characters[#characters + 1] = {
    name = "Devola/Popola",
    marker = "Clothing_Sit",
    pieces = function(plain) return plain == "Hair" or plain == "Body" or plain:sub(1, 9) == "Clothing_" or plain:sub(1, 7) == "facial_" end,
    outfits = {
        { name = "usual", show = { "Body", "Hair", "Clothing_Usual", "facial_normal" } },
        { name = "sitting clothes", show = { "Body", "Hair", "Clothing_Sit", "facial_normal" } },
        { name = "usual, serious face", show = { "Body", "Hair", "Clothing_Usual", "facial_serious" } },
        { name = "game (no overrides)" },
    },
}

local idx = {} -- outfit index per character
for _, c in ipairs(characters) do idx[c.name] = 1 end
local dirty = true
local applied = nil -- "handle/character"
local next_check = 0
local dumped = {}
local current = nil

nier.on_input(function(msg, wparam)
    if msg == 0x100 and wparam == 0x21 and current then -- PageUp
        idx[current.name] = idx[current.name] % #current.outfits + 1
        dirty = true
    end
end)

-- "DLC_Pants" -> "Pants", true ; "mesh_es0200" -> "mesh_es0200", false
local function split(name)
    local plain = name:match("^DLC_(.+)$")
    return plain or name, plain ~= nil
end

local function apply(p, c, meshes)
    local o = c.outfits[idx[c.name]]
    if not o.show then
        p:clear_mesh_visible()
        return
    end
    local show, keep, free = {}, {}, {}
    for _, n in ipairs(o.show) do show[n] = true end
    for _, n in ipairs(o.keep or {}) do keep[n] = true end -- shown as the non-DLC mesh even in a DLC outfit
    for _, n in ipairs(o.free or {}) do free[n] = true end -- left to the game
    for _, m in ipairs(meshes) do
        local plain, is_dlc = split(m.name)
        if free[plain] then
            p:clear_mesh_visible(m.name)
        elseif c.pieces(plain) then
            local on = (show[plain] == true and is_dlc == (o.dlc == true)) or (keep[plain] == true and not is_dlc)
            p:set_mesh_visible(m.name, on)
        end
    end
end

-- Pieces A2's character attaches to the player as separate entities, whatever look it wears (seen live, A2 save with
-- the Commander look): "a2wig" (model 0x10101, mesh Hair = A2's hair) and "PlFaceMask" (meshes _2BA2_Body / _9S_Body,
-- a face shell shaped for 2B / A2 / 9S that hides another face). The game respawns PlFaceMask (new handle), so this is
-- re-applied every check. look: "2B", "A2", "9S" or "other", from the player's meshes.
local hidden = {} -- handle -> true (attachments we hid)
local function find_entity(name)
    for _, e in ipairs(nier.get_entities()) do
        if e:get_name() == name then return e end
    end
end
local function set_attachment(name, hide)
    local e = find_entity(name)
    if not e then return end
    if hide then
        for _, m in ipairs(e:get_meshes()) do
            if m.visible then e:set_mesh_visible(m.name, false) end
        end
        hidden[e.handle] = true
    elseif hidden[e.handle] then
        e:clear_mesh_visible()
        hidden[e.handle] = nil
    end
end
local function fix_attachments(names)
    local look = names["mesh_pl0200"] and "9S" or names["Cloth"] and "A2" or names["Feather"] and "2B" or "other"
    set_attachment("a2wig", look ~= "A2")
    set_attachment("PlFaceMask", look == "other")
end

nier.on_frame(function()
    if nier.time() < next_check then return end
    next_check = nier.time() + 0.5
    local p = nier.get_player_entity()
    if not p then return end
    local meshes = p:get_meshes()
    local names = {}
    for _, m in ipairs(meshes) do names[m.name] = true end
    fix_attachments(names)
    current = nil
    for _, c in ipairs(characters) do
        if names[c.marker] then current = c break end
    end
    if not current then
        applied = nil
        return
    end
    if not dumped[current.name] then
        dumped[current.name] = true
        local list = {}
        for _, m in ipairs(meshes) do list[#list + 1] = m.name end
        nier.log("OUTFIT", current.name, "meshes:", table.concat(list, " "))
    end
    local key = tostring(p.handle) .. "/" .. current.name
    if dirty or applied ~= key then
        apply(p, current, meshes)
        applied = key
        dirty = false
        nier.log("OUTFIT", current.name, "->", current.outfits[idx[current.name]].name)
    end
end)
nier.log("OUTFIT loaded: PageUp = next outfit (2B, 9S, A2, NPC looks)")
