-- Stable Position uses the module's real CVar backup and restoration lifecycle.
local T = dofile("tools/tests/fixtures/nameplate-claims.lua")
local E, NP, db = T.env, T.NP, T.ns.db.profile.nameplates
local original = {
    nameplateStackingTypes = "\2C", nameplateTopInset = "0.08", nameplateBottomInset = "0.1",
    nameplateShowOffscreen = "1", nameplateTargetRadialPosition = "2",
}
local values, writes = {}, 0
for name, value in pairs(original) do values[name] = value end
E.C_CVar.GetCVar = function(name) return values[name] end
E.SetCVar = function(name, value) values[name], writes = tostring(value), writes + 1 end
E.CVarCallbackRegistry = { SetCVarBitfieldMask = function(_, name, mask)
    assert(name == "nameplateStackingTypes" and mask == 0)
    values[name], writes = "\2", writes + 1
end }
db.clampTarget, db.stablePosition = false, false
NP:Refresh()
assert(writes == 0, "off does not force any position setting")

db.stablePosition = true
NP:Refresh()
assert(values.nameplateStackingTypes == "\2", "the native encoder disables stacking")
for _, name in ipairs({ "nameplateTopInset", "nameplateBottomInset", "nameplateShowOffscreen", "nameplateTargetRadialPosition" }) do
    assert(values[name] == "0", name .. " cannot shift plates away from the unit")
end
local backup = NP.ZoomBackups()
for name, value in pairs(original) do assert(backup[name] == value, "the original value is preserved: " .. name) end
NP.PinZoom()
for name, value in pairs(original) do assert(backup[name] == value, "refresh never overwrites a backup: " .. name) end

db.stablePosition = false
NP:Refresh()
for name, value in pairs(original) do
    assert(values[name] == value and backup[name] == nil, "off restores the exact previous value: " .. name)
end

-- The existing target-clamp choice resumes after Stable Position stops overriding it.
db.clampTarget = true
NP:Refresh()
assert(values.nameplateTargetRadialPosition == "1")
db.stablePosition = true
NP:Refresh()
assert(values.nameplateTargetRadialPosition == "0")
db.stablePosition = false
NP:Refresh()
assert(values.nameplateTargetRadialPosition == "1")

-- Combat cannot write the game settings; a later refresh applies the selected mode.
T.ui.combat, db.stablePosition = true, true
local before = writes
NP:Refresh()
assert(writes == before)
T.ui.combat = false
NP:Refresh()
assert(values.nameplateStackingTypes == "\2")
NP.StandDown()
for name, value in pairs(original) do assert(values[name] == value, "standing down restores position: " .. name) end

print("PASS: stable position defaults, native stacking mask, exact restoration and combat deferral")
