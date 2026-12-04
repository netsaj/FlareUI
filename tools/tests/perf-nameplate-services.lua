-- Real nameplates at the client's pool limit: input bursts must not repaint unrelated NPCs.
local T = dofile("tools/tests/fixtures/nameplate-claims.lua")
local E, NP, db = T.env, T.NP, T.ns.db.profile.nameplates
local calls, geometry, alpha = 0, 0, 0
E.UnitCanAttack = function() return false end
E.UnitIsFriend = function() return true end
E.UnitIsPlayer = function(unit) return unit == "player" end
E.UnitOwnerGUID = function() end
E.SetUnitCursorTexture = function(texture)
    calls = calls + 1
    texture:SetTexture("Cursor Crosshair_Taxi_64")
    texture.GetTextureFilePath = function() return "Cursor Crosshair_Taxi_64" end
    return true
end
db.npcServiceIcons = true
NP.SetPreset("friendlyNpc", "name")
for _, kind in ipairs(NP.C.KINDS) do NP.TypeSet(kind, "nameOnlyTarget", false) end
NP:Refresh()
for i = 1, NP.C.POOL do
    local unit = "nameplate" .. i
    local plate = T.plate(unit)
    plate.UnitFrame.SoftTargetFrame = E.CreateFrame("Frame", nil, plate.UnitFrame)
    if i == 1 then T.alias("target", unit) end
    T.claim(unit)
    local p = assert(T.parts(plate), T.errors[1])
    for _, method in ipairs({ "SetShown", "SetHeight" }) do
        local original = p.serviceAnchor[method]
        p.serviceAnchor[method] = function(self, ...)
            geometry = geometry + 1
            return original(self, ...)
        end
    end
    local native = plate.UnitFrame.SoftTargetFrame
    local setAlpha = native.SetAlpha
    native.SetAlpha = function(self, ...)
        alpha = alpha + 1
        return setAlpha(self, ...)
    end
end
assert(#T.errors == 0, T.errors[1])
local function reset() calls, geometry, alpha = 0, 0, 0 end
local function flush() NP.updateQueue.driver:RunScript("OnUpdate", 0) end

reset()
NP.Sync()
local syncGeometry, syncAlpha = geometry, alpha
print("Safety sync: cursor queries=" .. calls .. ", layout writes=" .. geometry .. ", native alpha writes=" .. alpha)
reset()
T.alias("softinteract", "nameplate1")
for _ = 1, 40 do NP:OnEvent("PLAYER_SOFT_INTERACT_CHANGED") end
flush()
print("Interaction burst: cursor queries=" .. calls .. ", layout writes=" .. geometry .. ", native alpha writes=" .. alpha)
assert(syncGeometry == 0 and syncAlpha == 0, "unchanged plates must not invalidate layout or native alpha")
assert(calls == 1, "an input burst refreshes only the affected NPC, once next frame")
assert(geometry == 0 and alpha == 0)

reset()
T.alias("softinteract", "nameplate2")
NP:OnEvent("PLAYER_SOFT_INTERACT_CHANGED")
flush()
assert(calls == 2, "a focus change refreshes the old and new NPC only")
assert(geometry == 0 and alpha == 0)
reset()
T.alias("target", "nameplate3")
NP:OnEvent("PLAYER_TARGET_CHANGED")
flush()
assert(calls == 2, "the target present at claim time is refreshed when it loses focus")
assert(geometry == 0 and alpha == 0)

db.npcServiceIcons = false
NP:Refresh()
reset()
NP.Sync()
NP:OnEvent("PLAYER_SOFT_INTERACT_CHANGED")
NP:OnEvent("PLAYER_TARGET_CHANGED")
flush()
assert(calls == 0 and geometry == 0 and alpha == 0, "off does no recurring service query or widget write")
print("PASS: service updates touch affected NPCs only and skip unchanged layout and alpha")
