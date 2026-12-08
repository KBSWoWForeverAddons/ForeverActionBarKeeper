local _, addon = ...
local Actions = {}
addon.Actions = Actions

local function IsSecret(value)
    return issecretvalue and issecretvalue(value) or false
end
Actions.IsSecret = IsSecret

function Actions.InCombat()
    local locked = InCombatLockdown()
    return IsSecret(locked) or not not locked
end

local slots = {}
local managed = {}
for slot = 1, 180 do
    -- Ordinary bars, including the underlying form pages. Skip temporary pages.
    if slot <= 120 or slot >= 145 then
        slots[#slots + 1] = slot
        managed[slot] = true
    end
end
Actions.slots = slots

function Actions.IsManagedSlot(slot)
    return not IsSecret(slot) and managed[slot] == true
end

local function PickupFlyout(id)
    local book = C_SpellBook
    local bank = Enum.SpellBookSpellBank.Player
    local lines = book.GetNumSpellBookSkillLines()
    if IsSecret(lines) then return end
    for line = 1, lines do
        local info = book.GetSpellBookSkillLineInfo(line)
        if not IsSecret(info) and info then
            local offset, count = info.itemIndexOffset, info.numSpellBookItems
            if IsSecret(offset) or IsSecret(count) then return end
            for index = offset + 1, offset + count do
                local kind, actionID = book.GetSpellBookItemType(index, bank)
                if not IsSecret(kind) and not IsSecret(actionID)
                    and kind == Enum.SpellBookItemType.Flyout and actionID == id then
                    book.PickupSpellBookItem(index, bank)
                    return
                end
            end
        end
    end
end

local function PickupMount(id)
    if id == 0xFFFFFFF then
        C_MountJournal.Pickup(0)
        return
    end
    local count = C_MountJournal.GetNumDisplayedMounts()
    if IsSecret(count) then return end
    for index = 1, count do
        local mountID = C_MountJournal.GetDisplayedMountID(index)
        if not IsSecret(mountID) and mountID == id then
            C_MountJournal.Pickup(index)
            return
        end
    end
end

local function PickupEquipmentSet(name)
    local id = C_EquipmentSet.GetEquipmentSetID(name)
    if not IsSecret(id) and id then C_EquipmentSet.PickupEquipmentSet(id) end
end

local function PickupNamedMacro(name)
    local accountCount, characterCount = GetNumMacros()
    if IsSecret(accountCount) or IsSecret(characterCount) then return end
    local firstCharacterIndex = Constants.MacroConsts.MAX_ACCOUNT_MACROS + 1
    local found
    for index = 1, firstCharacterIndex + characterCount - 1 do
        if index <= accountCount or index >= firstCharacterIndex then
            local macroName = GetMacroInfo(index)
            if IsSecret(macroName) then return end
            if macroName == name then
                if found then return end
                found = index
            end
        end
    end
    if found then PickupMacro(found) end
end

local pickup = {
    spell = C_Spell.PickupSpell,
    item = C_Item.PickupItem,
    macro = PickupNamedMacro,
    flyout = PickupFlyout,
    summonmount = PickupMount,
    equipmentset = PickupEquipmentSet,
}
local ActionText = C_ActionBar.GetActionText or GetActionText

function Actions.Read(slot)
    local kind, id = GetActionInfo(slot)
    -- nil means unreadable. Only false represents a confirmed empty slot.
    if IsSecret(kind) or IsSecret(id) then return nil end
    if not kind then return false end
    if kind == "macro" then id = ActionText(slot) end
    if IsSecret(id) then return nil end
    if pickup[kind] and (type(id) == "number" or type(id) == "string" and id ~= "") then
        return { kind = kind, id = id }
    end
    -- A filled but unsupported slot must never be mistaken for an empty one.
    return { kind = kind }
end

function Actions.Same(left, right)
    if left == right then return true end
    return left and right and left.kind == right.kind and left.id == right.id
end

local function IsSet(value)
    return IsSecret(value) or not not value
end

local function BarBlocker()
    if Actions.InCombat() then return "Combat is active." end
    if IsSet(C_ActionBar.HasVehicleActionBar())
        or IsSet(C_ActionBar.HasOverrideActionBar())
        or IsSet(C_ActionBar.HasTempShapeshiftActionBar())
        or IsSet(C_ActionBar.IsPossessBarVisible()) then
        return "Waiting for normal action bars."
    end
end

function Actions.CanTrackEdits()
    -- Slot changes during a normal cursor drag still need to be recorded.
    return not BarBlocker()
end

function Actions.Blocker()
    local blocker = BarBlocker()
    if blocker then return blocker end
    if IsSet(GetCursorInfo()) then return "Waiting for an empty cursor." end
end

function Actions.Safe()
    return not Actions.Blocker()
end

local cursorTypes = { summonmount = "mount" }

function Actions.RestoreSlot(slot, wanted)
    if not Actions.Safe() then return false end
    local current = Actions.Read(slot)
    if current == nil then return false end
    if Actions.Same(current, wanted) then return true end
    -- Keep any occupied slot whose action we cannot re-create.
    if current and not current.id then return false end
    if not wanted then
        if pcall(PickupAction, slot) and not BarBlocker() and not IsSecret(GetCursorInfo()) then
            pcall(ClearCursor)
            return Actions.Read(slot) == false
        end
        return false
    end

    local take = pickup[wanted.kind]
    if not take or not wanted.id then return false end
    local pickedUp = pcall(take, wanted.id)
    if BarBlocker() then return false end
    local cursor = GetCursorInfo()
    if IsSecret(cursor) then return false end
    if not pickedUp or cursor ~= (cursorTypes[wanted.kind] or wanted.kind) then
        if cursor then pcall(ClearCursor) end
        return false
    end

    local placedAction = pcall(PlaceAction, slot)
    if BarBlocker() then return false end
    local placed = Actions.Read(slot)
    cursor = GetCursorInfo()
    if IsSecret(cursor) then return false end
    if placedAction and not Actions.Same(placed, wanted) and not Actions.Same(placed, current) then
        -- If the client placed something unexpected, put the old action back.
        if current and cursor then
            pcall(PlaceAction, slot)
        elseif not current and placed then
            if pcall(ClearCursor) and Actions.Safe() then pcall(PickupAction, slot) end
        end
    end
    if not BarBlocker() and not IsSecret(GetCursorInfo()) then pcall(ClearCursor) end
    return placedAction and Actions.Same(placed, wanted)
end
