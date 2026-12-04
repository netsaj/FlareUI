-- Exercise the whole nameplates module through live claim/release and its sync timer.
local function setup(kind, cursor, interactable)
    local T = dofile("tools/tests/fixtures/nameplate-claims.lua")
    local E, NP = T.env, T.NP
    local state = { kind = kind or "friendlyNpc", cursor = cursor, calls = 0 }
    T.ns.db.profile.nameplates.npcServiceIcons = true
    E.UnitIsPlayer = function(unit) return unit == "player" or state.kind == "friendlyPlayer" end
    E.UnitIsFriend = function() return state.kind ~= "enemyNpc" end
    E.UnitCanAttack = function() return state.kind == "enemyNpc" end
    E.UnitOwnerGUID = function() end
    E.UnitIsInteractable = function() return interactable ~= false end
    E.SetUnitCursorTexture = function(texture, unit, style, lowPriority, gamepad)
        assert(unit == "nameplate1" and style == nil and lowPriority == true and gamepad == true)
        state.calls = state.calls + 1
        if not state.cursor then return false end
        texture:SetTexture(state.cursor)
        texture.GetTextureFilePath = function() return state.cursor end
        return true
    end
    NP.SetPreset(state.kind, "name")
    NP:Refresh()
    local plate = T.plate("nameplate1")
    local native = E.CreateFrame("Frame", nil, plate.UnitFrame)
    native:SetAlpha(0.4)
    native.Icon = native:CreateTexture()
    plate.UnitFrame.SoftTargetFrame = native
    T.claim("nameplate1")
    local parts = assert(T.parts(plate), T.errors[1] or "FlareUI claims the plate")
    assert(#T.errors == 0, T.errors[1])
    return T, state, plate, parts, native
end

-- Flight masters and vendors use the client's own interaction art above the name.
for _, cursor in ipairs({ "Cursor Crosshair_Taxi_64", "Cursor Crosshair_Pickup_64",
    "Cursor Crosshair_UnablePickup_64", "Cursor Crosshair_Trainer_64", "Cursor Crosshair_Repairnpc_64" }) do
    local T, _, _, p, native = setup("friendlyNpc", cursor)
    assert(p.serviceIcon:IsVisible() and p.serviceIcon:GetTexture() == cursor)
    assert(select(2, p.serviceAnchor:GetPoint(1)) == p.name, "the icon sits above the Name Only name")
    assert(p.serviceAnchor:GetHeight() > p.serviceIcon:GetHeight(), "the icon leaves a gap above the name")
    assert(native:GetAlpha() == 0, "the native soft-target icon must not duplicate ours")
    native.Icon:Show()
    assert(native.Icon:GetEffectiveAlpha() == 0, "Blizzard showing its icon still leaves only ours visible")
    T.release("nameplate1")
end

-- A service icon describes the NPC even when the current interaction is unavailable.
do
    local _, _, _, p = setup("friendlyNpc", "Cursor Crosshair_UnableTaxi_64", false)
    assert(p.serviceIcon:IsVisible())
end

-- A changed interaction is painted next frame, without waiting for the safety sync timer.
do
    local T, state, _, p = setup("friendlyNpc")
    state.cursor = "Cursor Crosshair_UnablePickup_64"
    T.alias("softinteract", "nameplate1")
    T.NP:OnEvent("PLAYER_SOFT_INTERACT_CHANGED")
    T.NP.updateQueue.driver:RunScript("OnUpdate", 0)
    assert(p.serviceIcon:IsVisible() and p.serviceIcon:GetTexture() == state.cursor)
end

-- A generic pointing hand is not an NPC service, even when a client marks it interactable.
for _, interactable in ipairs({ false, true }) do
    local _, _, _, p, native = setup("friendlyNpc", "Cursor Crosshair_Point_64", interactable)
    assert(not p.serviceIcon:IsVisible() and native:GetAlpha() == 0)
end

-- Blizzard keeps ownership of quest indicators; a cursor must not add a second marker.
for _, cursor in ipairs({ "Cursor Crosshair_Quest_64", "Cursor Crosshair_QuestRepeatable_64",
    "Cursor Crosshair_CampaignQuest_64", "Cursor Crosshair_CampaignQuestTurnin_64",
    "Cursor Crosshair_Interact_64", "Cursor Crosshair_Speak_64", "Cursor Crosshair_GamepadInteract_64",
    "Cursor Crosshair_PointError_64", "Cursor Crosshair_UnableSpeak_64" }) do
    local _, _, _, p, native = setup("friendlyNpc", cursor)
    assert(not p.serviceIcon:IsVisible() and native:GetAlpha() == 0)
    native.Icon:Show()
    assert(native.Icon:GetEffectiveAlpha() == 0, "the native quest cursor must not duplicate the world's quest marker")
end

-- NPCs without an interaction keep their ordinary plate without a generic interaction cursor.
do
    local _, _, _, p, native = setup("friendlyNpc")
    assert(not p.serviceIcon:IsVisible() and p.serviceAnchor:GetHeight() == 0)
    assert(native:GetAlpha() == 0)
end

-- Combat cursors and player cursors are never displayed as NPC services.
for _, kind in ipairs({ "enemyNpc", "friendlyPlayer" }) do
    local _, state, _, p, native = setup(kind, "not-a-service")
    assert(not p.serviceIcon:IsVisible() and state.calls == 0)
    assert(native:GetAlpha() == 0.4)
end

-- A changed interaction refreshes in the existing sync pass; raid markers keep their own row.
do
    local T, state, _, p, native = setup("friendlyNpc", "Cursor Crosshair_Taxi_64")
    assert(select(2, p.raid:GetPoint(1)) == p.serviceAnchor, "raid markers sit above the service icon")
    state.cursor = nil
    T.NP.Sync()
    assert(not p.serviceIcon:IsVisible() and p.serviceAnchor:GetHeight() == 0)
    assert(native:GetAlpha() == 0 and select(2, p.raid:GetPoint(1)) == p.name)
end

-- Releasing and reusing a game plate removes the previous NPC's icon and restores native alpha.
do
    local T, state, plate, p, native = setup("friendlyNpc", "Cursor Crosshair_Taxi_64")
    T.release("nameplate1")
    assert(not p.serviceAnchor:IsShown() and native:GetAlpha() == 0.4)
    state.cursor = nil
    T.claim("nameplate1")
    assert(not assert(T.parts(plate)).serviceIcon:IsVisible() and native:GetAlpha() == 0)
end

-- The shared switch hides services without changing the NPC's preset or game CVars.
do
    local T, _, plate, _, native = setup("friendlyNpc", "Cursor Crosshair_Taxi_64")
    T.ns.db.profile.nameplates.npcServiceIcons = false
    T.NP:Refresh()
    assert(not assert(T.parts(plate)).serviceIcon:IsVisible())
    assert(native:GetAlpha() == 0.4, "off returns ownership of the interaction hint to Blizzard")
    assert(T.NP.PresetOf("friendlyNpc") == "name")
end

-- Full plates reserve the same-width row above the bar, with room for Names Above Plate.
do
    local T, _, plate = setup("friendlyNpc", "Cursor Crosshair_Taxi_64")
    T.NP.TypeSet("friendlyNpc", "plate", "bar")
    T.NP.TypeSet("friendlyNpc", "nameAbove", "middle:fullname")
    T.NP:Refresh()
    local p = assert(T.parts(plate))
    assert(not p.nameOnly and p.serviceIcon:IsVisible())
    assert(select(2, p.serviceAnchor:GetPoint(1)) == p.box)
    assert(p.serviceAnchor:GetWidth() == p.plateW)
    assert(select(5, p.serviceIcon:GetPoint(1)) == p.nameAboveLift, "the service clears the name above the bar")
end

-- Hidden plates never leave a floating service icon behind.
do
    local T, _, plate = setup("friendlyNpc", "Cursor Crosshair_Taxi_64")
    T.NP.TypeSet("friendlyNpc", "plate", "hidden")
    T.NP:Refresh()
    local p = assert(T.parts(plate))
    assert(not p.serviceAnchor:IsShown() and not p.serviceIcon:IsVisible())
end

-- An unavailable cursor API leaves Blizzard's original icon usable.
do
    local T, _, _, p, native = setup("friendlyNpc", "Cursor Crosshair_Taxi_64")
    T.env.SetUnitCursorTexture = nil
    T.NP.Sync()
    assert(not p.serviceAnchor:IsShown() and native:GetAlpha() == 0.4)
end

-- The friendly NPC preview shows the service placement without querying a live unit.
do
    local T, state = setup("friendlyNpc", "Cursor Crosshair_Taxi_64")
    local sample = T.NP.CreateSample(T.env.UIParent, "friendlyNpc")
    sample.kind = "friendlyNpc"
    local calls = state.calls
    T.NP.DrawSample(sample, {})
    assert(sample.plates[1].serviceIcon:IsVisible() and sample.plates[1].serviceIcon:GetAtlas() == "FlightPath")
    assert(state.calls == calls)
    T.ns.db.profile.nameplates.npcServiceIcons = false
    T.NP:Refresh()
    T.NP.DrawSample(sample, {})
    assert(not sample.plates[1].serviceIcon:IsVisible())
end

print("PASS: NPC service icons, name/bar layouts, native icon ownership and pooled reuse")
