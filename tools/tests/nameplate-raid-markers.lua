-- Raid marks use their own lifecycle, independently of NPC service icons.
for _, kind in ipairs({ "enemyNpc", "friendlyNpc", "friendlyPlayer" }) do
    for _, preset in ipairs({ "full", "name" }) do
        for _, services in ipairs({ false, true }) do
            local T = dofile("tools/tests/fixtures/nameplate-claims.lua")
            local E, NP = T.env, T.NP
            local index
            E.UnitIsPlayer = function(unit) return unit == "player" or kind == "friendlyPlayer" end
            E.UnitIsFriend = function() return kind ~= "enemyNpc" end
            E.UnitCanAttack = function() return kind == "enemyNpc" end
            E.UnitOwnerGUID = function() end
            E.GetRaidTargetIndex = function() return index end
            E.SetRaidTargetIconTexture = function(texture, mark) texture.raidIndex = mark end
            E.SetUnitCursorTexture = function(texture)
                texture.GetTextureFilePath = function()
                    return preset == "name" and "Cursor Crosshair_Quest_64" or "Cursor Crosshair_Taxi_64"
                end
                return true
            end
            T.ns.db.profile.nameplates.npcServiceIcons = services
            NP.SetPreset(kind, preset)
            NP:Refresh()
            local plate = T.plate("nameplate1")
            local native = E.CreateFrame("Frame", nil, plate.UnitFrame)
            plate.UnitFrame.SoftTargetFrame = native
            T.claim("nameplate1")
            local p = assert(T.parts(plate), T.errors[1])
            assert(not p.raid:IsShown(), "an unmarked unit has no raid icon")
            for mark = 1, 8 do
                index = mark
                NP:OnEvent("RAID_TARGET_UPDATE")
                NP.updateQueue.driver:RunScript("OnUpdate", 0)
                assert(p.raid:IsVisible() and p.raid.raidIndex == mark,
                    kind .. "/" .. preset .. ": assigned marks must remain visible")
                if p.nameOnly and not p.serviceShown then
                    local point, anchor, relative, x, y = p.raid:GetPoint(1)
                    assert(point == "BOTTOM" and anchor == p.name and relative == "TOP" and x == 0)
                    assert(y >= p.serviceIcon:GetHeight() + NP.C.AURA_SIDE_GAP,
                        "raid marks must sit above the native quest marker row")
                end
            end
            index = nil
            NP:OnEvent("RAID_TARGET_UPDATE")
            NP.updateQueue.driver:RunScript("OnUpdate", 0)
            assert(not p.raid:IsShown(), "removing the mark hides its icon")
            T.release("nameplate1")
            index = 1
            T.claim("nameplate1")
            p = assert(T.parts(plate), T.errors[1])
            assert(p.raid:IsVisible() and p.raid.raidIndex == index,
                "an existing mark is restored when its plate reappears")
            assert(#T.errors == 0, T.errors[1])
        end
    end
end

print("PASS: all raid marks on enemy/friendly nameplates with service icons on and off")
