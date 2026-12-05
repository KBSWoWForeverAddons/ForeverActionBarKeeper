local _, addon = ...
local Actions = {}
addon.Actions = Actions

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
    return managed[slot] == true
end

local function PickupFlyout(id)
    local book = C_SpellBook
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, book.GetNumSpellBookSkillLines() do
        local info = book.GetSpellBookSkillLineInfo(line)
        if info then
            for index = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local kind, actionID = book.GetSpellBookItemType(index, bank)
                if kind == Enum.SpellBookItemType.Flyout and actionID == id then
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
    for index = 1, C_MountJournal.GetNumDisplayedMounts() do
        if C_MountJournal.GetDisplayedMountID(index) == id then
            C_MountJournal.Pickup(index)
            return
        end
    end
end

local function PickupEquipmentSet(name)
    local id = C_EquipmentSet.GetEquipmentSetID(name)
    if id then C_EquipmentSet.PickupEquipmentSet(id) end
end

local function PickupNamedMacro(name)
    local accountCount, characterCount = GetNumMacros()
    local firstCharacterIndex = Constants.MacroConsts.MAX_ACCOUNT_MACROS + 1
    local found
    for index = 1, firstCharacterIndex + characterCount - 1 do
        if (index <= accountCount or index >= firstCharacterIndex) and GetMacroInfo(index) == name then
            if found then return end
            found = index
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

function Actions.Read(slot)
    local kind, id = GetActionInfo(slot)
    if not kind then return false end
    if kind == "macro" then id = GetActionText(slot) end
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

function Actions.Safe()
    return not InCombatLockdown()
        and not GetCursorInfo()
        and not C_ActionBar.HasVehicleActionBar()
        and not C_ActionBar.HasOverrideActionBar()
        and not C_ActionBar.HasTempShapeshiftActionBar()
        and not C_ActionBar.IsPossessBarVisible()
end

local cursorTypes = { summonmount = "mount" }

function Actions.RestoreSlot(slot, wanted)
    if not Actions.Safe() then return false end
    local current = Actions.Read(slot)
    if Actions.Same(current, wanted) then return true end
    -- Keep any occupied slot whose action we cannot re-create.
    if current and not current.id then return false end
    if not wanted then
        PickupAction(slot)
        ClearCursor()
        return not Actions.Read(slot)
    end

    local take = pickup[wanted.kind]
    if not take or not wanted.id then return false end
    local pickedUp = pcall(take, wanted.id)
    if not pickedUp or GetCursorInfo() ~= (cursorTypes[wanted.kind] or wanted.kind) then
        if GetCursorInfo() then ClearCursor() end
        return false
    end

    PlaceAction(slot)
    local placed = Actions.Read(slot)
    if not Actions.Same(placed, wanted) and not Actions.Same(placed, current) then
        -- If the client placed something unexpected, put the old action back.
        if current and GetCursorInfo() then
            PlaceAction(slot)
        elseif not current and placed then
            ClearCursor()
            PickupAction(slot)
        end
    end
    ClearCursor()
    return Actions.Same(placed, wanted)
end
