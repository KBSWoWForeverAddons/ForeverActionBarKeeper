-- Run from the repository root with Lua 5.1.
local events, messages, timers = {}, {}, {}
local bars, cursor, active = {}, nil, 1
local combat, vehicle, writes = false, false, 0
local unavailable, macros = {}, { [1] = "Heal", [121] = "Travel" }
local handler

local function Fire(event, ...)
    if events[event] then handler(nil, event, ...) end
end

local function Set(slot, action)
    bars[slot] = action
    Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

local function Spell(id)
    return { kind = "spell", id = id }
end

local function Tick()
    local batch = timers
    timers = {}
    for _, timer in ipairs(batch) do
        if not timer.cancelled then timer.callback() end
    end
end

local function Command(command)
    SlashCmdList.FOREVERACTIONBARKEEPER(command)
end

local function CheckSlot(slot, id)
    assert((bars[slot] and bars[slot].id) == id, ("unexpected action in slot %d"):format(slot))
end

local function Write()
    assert(not combat and not vehicle, "bar mutation during combat or a vehicle override")
    writes = writes + 1
end

local function Pickup(kind, id)
    Write()
    if not unavailable[id] then cursor = { kind = kind, id = id } end
    Fire("CURSOR_CHANGED")
end

local function False() return false end
InCombatLockdown = function() return combat end
GetCursorInfo = function() return cursor and cursor.kind end
GetActionInfo = function(slot)
    assert(slot <= 120 or slot >= 145, "read temporary bar")
    local action = bars[slot]
    if action then return action.kind, action.id end
end
GetActionText = function(slot) return bars[slot] and macros[bars[slot].id] end
GetNumMacros = function() return 1, 1 end
GetMacroInfo = function(index) return macros[index] end
PickupMacro = function(index) Pickup("macro", index) end
PickupAction = function(slot)
    Write()
    cursor = bars[slot]
    Set(slot, nil)
    Fire("CURSOR_CHANGED")
end
PlaceAction = function(slot)
    Write()
    local previous = bars[slot]
    Set(slot, assert(cursor))
    cursor = previous
    Fire("CURSOR_CHANGED")
end
ClearCursor = function()
    Write()
    cursor = nil
    Fire("CURSOR_CHANGED")
end
CreateFrame = function()
    return {
        SetScript = function(_, _, script) handler = script end,
        RegisterEvent = function(_, event) events[event] = true end,
    }
end
C_Timer = { NewTimer = function(_, callback)
    local timer = { callback = callback, Cancel = function(self) self.cancelled = true end }
    timers[#timers + 1] = timer
    return timer
end }
C_ActionBar = {
    HasVehicleActionBar = function() return vehicle end,
    HasOverrideActionBar = False,
    HasTempShapeshiftActionBar = False,
    IsPossessBarVisible = False,
}
C_EventUtils = { IsEventValid = function(event) return event ~= "UPDATE_POSSESS_BAR" end }
C_SpecializationInfo = { GetActiveSpecGroup = function() return active end }
C_Spell = { PickupSpell = function(id) Pickup("spell", id) end }
C_Item = { PickupItem = function(id) Pickup("item", id) end }
Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120 } }
SlashCmdList = {}
local originalPrint = print
print = function(message) messages[#messages + 1] = message end

local function Login()
    local addon = {}
    assert(loadfile("Actions.lua"))("ForeverActionBarKeeper", addon)
    assert(loadfile("Keeper.lua"))("ForeverActionBarKeeper", addon)
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_ENTERING_WORLD")
    Tick()
end

bars[1], bars[73], bars[85], bars[97], bars[145] = Spell(11), Spell(13), Spell(14), Spell(15), Spell(16)
bars[4] = { kind = "macro", id = 121 }
Login()
assert(writes == 0, "first visit should only learn")
assert(not events.UPDATE_POSSESS_BAR, "skip optional events that the client does not expose")
local layouts = ForeverActionBarKeeperDB.layouts

-- A cursor drag records the final action or intentional blank. Page and form
-- refreshes leave the caster and bonus pages in the same dual-spec group.
cursor = bars[1]
Set(1, nil)
Tick()
assert(layouts[1][1].id == 11)
Set(2, cursor)
cursor = nil
Fire("CURSOR_CHANGED")
Fire("UPDATE_SHAPESHIFT_FORM")
Fire("ACTIONBAR_SLOT_CHANGED", 0)
Fire("ACTIONBAR_SLOT_CHANGED", -1)
Tick()
assert(layouts[1][1] == false and layouts[1][2].id == 11)
assert(layouts[1][73].id == 13 and layouts[1][85].id == 14 and layouts[1][97].id == 15)

-- Some native swaps send slot notifications before updating the active group.
Set(2, Spell(22))
active = 2
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Set(73, Spell(23))
Set(85, Spell(24))
Set(97, Spell(25))
Set(4, nil)
Tick()
assert(layouts[1][2].id == 11 and layouts[2][2].id == 22)

-- If Blizzard leaves the wrong group's bars in place, recover the original
-- physical slots, including hidden Druid and extra action bars.
active = 1
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Set(1, Spell(21))
Set(145, Spell(26))
Tick()
CheckSlot(1, nil)
CheckSlot(2, 11)
CheckSlot(4, 121)
CheckSlot(73, 13)
CheckSlot(85, 14)
CheckSlot(97, 15)
CheckSlot(145, 16)

-- Combat, vehicle and a held cursor all defer an automatic restore.
local before = writes
combat = true
active = 2
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Tick()
combat, vehicle = false, true
Fire("PLAYER_REGEN_ENABLED")
Tick()
vehicle, cursor = false, Spell(99)
Fire("UPDATE_VEHICLE_ACTIONBAR")
Tick()
assert(writes == before and cursor.id == 99)
cursor = nil
Fire("CURSOR_CHANGED")
Tick()
CheckSlot(2, 22)
CheckSlot(4, nil)
CheckSlot(73, 23)

-- Unsupported actions and unavailable spells leave the current slot alone.
-- An unchanged notification after a partial restore cannot erase the backup.
unavailable[11] = true
bars[7] = { kind = "unsupported", id = 70 }
active = 1
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Tick()
CheckSlot(2, 22)
CheckSlot(7, 70)
Fire("ACTIONBAR_SLOT_CHANGED", 2)
Set(3, Spell(31))
Tick()
assert(layouts[1][2].id == 11 and layouts[1][3].id == 31)
unavailable[11] = nil
Command("restore")
Tick()
CheckSlot(2, 11)

-- Never apply a queued restore for the group the player just left.
active = 2
Fire("ACTIVE_TALENT_GROUP_CHANGED")
active = 1
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Set(2, Spell(88))
Tick()
CheckSlot(2, 11)

-- A reload uses the saved layout for the current character and group.
bars[2] = Spell(99)
Login()
CheckSlot(2, 11)
CheckSlot(3, 31)

before = writes
Command("restore")
Tick()
assert(writes == before, "already correct bars should not be rewritten")

Set(2, Spell(44))
Fire("PLAYER_LOGOUT")
assert(layouts[1][2].id == 44, "logout must flush a pending user edit")
originalPrint("Forever Action Bar Keeper regression tests passed")
