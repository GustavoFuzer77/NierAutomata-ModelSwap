-- Dev test: what is attached to the player (A2 behavior + another look). No keys: on load it logs the meshes, then
-- hides what HIDE lists (a2wig = A2's hair entity, PlFaceMask = face shell). Edit HIDE + Reload scripts to compare;
-- a reload drops the previous mesh overrides.
local HIDE = { a2wig = true, PlFaceMask = true }

local function find(name)
    for _, e in ipairs(nier.get_entities()) do
        if e:get_name() == name then return e end
    end
end

local function dump(tag, e)
    if not e then nier.log("ATTACH", tag, "none") return end
    local t = {}
    for _, m in ipairs(e:get_meshes()) do t[#t + 1] = m.name .. (m.visible and "" or "(off)") end
    nier.log("ATTACH", tag, string.format("%#x", e.handle), table.concat(t, " "))
end

dump("player", nier.get_player_entity())
for _, name in ipairs({ "a2wig", "PlFaceMask" }) do
    local e = find(name)
    dump(name, e)
    if e and HIDE[name] then
        for _, m in ipairs(e:get_meshes()) do e:set_mesh_visible(m.name, false) end
        nier.log("ATTACH hidden:", name)
    end
end
