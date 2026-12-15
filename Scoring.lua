local _, ns = ...

-- API shims (Retail C_Item first, legacy globals as fallback)
local C_Item = C_Item or {}
local GetItemInfo = C_Item.GetItemInfo or GetItemInfo
local GetItemStats = C_Item.GetItemStats or GetItemStats
local IsEquippableItem = C_Item.IsEquippableItem or IsEquippableItem
local GetDetailedItemLevelInfo = C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo

local TOC = select(4, GetBuildInfo()) or 0
local RANGED_IN_MAINHAND = TOC >= 50000 -- MoP+ moved ranged weapons to slot 16
local EARLY_ARMOR = TOC < 50000         -- pre-MoP: mail/plate learned at 40

local SLOT_MH, SLOT_OH, SLOT_RANGED = 16, 17, 18

local EQUIPLOC_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { SLOT_MH, SLOT_OH }, INVTYPE_WEAPONMAINHAND = { SLOT_MH },
    INVTYPE_2HWEAPON = { SLOT_MH },
    INVTYPE_WEAPONOFFHAND = { SLOT_OH }, INVTYPE_SHIELD = { SLOT_OH }, INVTYPE_HOLDABLE = { SLOT_OH },
    INVTYPE_RANGED = { RANGED_IN_MAINHAND and SLOT_MH or SLOT_RANGED },
    INVTYPE_RANGEDRIGHT = { RANGED_IN_MAINHAND and SLOT_MH or SLOT_RANGED },
    INVTYPE_THROWN = { SLOT_RANGED }, INVTYPE_RELIC = { SLOT_RANGED },
}

-- True only for weapons/armor/jewelry (never crafting mats, consumables, etc.)
local GetItemInfoInstant = C_Item.GetItemInfoInstant or GetItemInfoInstant
function ns.IsGear(link)
    local equipLoc
    if GetItemInfoInstant then
        equipLoc = select(4, GetItemInfoInstant(link))
    else
        equipLoc = select(9, GetItemInfo(link))
    end
    return EQUIPLOC_SLOTS[equipLoc] ~= nil
end

local TWO_HAND = { INVTYPE_2HWEAPON = true }
if RANGED_IN_MAINHAND then
    TWO_HAND.INVTYPE_RANGED = true
    TWO_HAND.INVTYPE_RANGEDRIGHT = true
end

-- Armor subclassIDs: 1 cloth, 2 leather, 3 mail, 4 plate
local BEST_ARMOR = {
    WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4,
    HUNTER = 3, SHAMAN = 3, EVOKER = 3,
    ROGUE = 2, DRUID = 2, MONK = 2, DEMONHUNTER = 2,
    MAGE = 1, PRIEST = 1, WARLOCK = 1,
}

-- Weapon subclassIDs per class (union of Retail and Classic proficiencies)
local function set(...) local t = {} for i = 1, select("#", ...) do t[select(i, ...)] = true end return t end
local WEAPONS = {
    WARRIOR     = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18),
    PALADIN     = set(0, 1, 4, 5, 6, 7, 8),
    DEATHKNIGHT = set(0, 1, 4, 5, 6, 7, 8),
    HUNTER      = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18),
    ROGUE       = set(0, 2, 3, 4, 7, 13, 15, 16, 18),
    SHAMAN      = set(0, 1, 4, 5, 10, 13, 15),
    EVOKER      = set(0, 1, 4, 5, 7, 8, 10, 13, 15),
    DRUID       = set(4, 5, 6, 10, 13, 15),
    MONK        = set(0, 4, 6, 7, 10, 13),
    DEMONHUNTER = set(0, 7, 9, 13, 15),
    MAGE        = set(7, 10, 15, 19),
    PRIEST      = set(4, 10, 15, 19),
    WARLOCK     = set(7, 10, 15, 19),
}
-- Armor subclasses 6..10: shield, libram, idol, totem, sigil
local ARMOR_SPECIAL = {
    [6] = set("WARRIOR", "PALADIN", "SHAMAN"),
    [7] = set("PALADIN"), [8] = set("DRUID"), [9] = set("SHAMAN"), [10] = set("DEATHKNIGHT"),
}

local PRIMARY_KEYS = {
    [1] = "ITEM_MOD_STRENGTH_SHORT",
    [2] = "ITEM_MOD_AGILITY_SHORT",
    [4] = "ITEM_MOD_INTELLECT_SHORT",
}
local CLASS_PRIMARIES = {
    WARRIOR = { 1 }, DEATHKNIGHT = { 1 }, PALADIN = { 1, 4 },
    HUNTER = { 2 }, ROGUE = { 2 }, DEMONHUNTER = { 2 },
    SHAMAN = { 2, 4 }, MONK = { 2, 4 }, DRUID = { 2, 4 },
    MAGE = { 4 }, PRIEST = { 4 }, WARLOCK = { 4 }, EVOKER = { 4 },
}

local function PlayerClass()
    return select(2, UnitClass("player"))
end

-- Returns primary stat id (1/2/4) and role ("TANK"/"HEALER"/"DAMAGER"/nil)
local function GetPrimaryAndRole()
    local class = PlayerClass()
    local primary, role
    if GetSpecialization and GetSpecializationInfo then
        local spec = GetSpecialization()
        if spec then
            local _, _, _, _, r, p = GetSpecializationInfo(spec)
            role = r
            if PRIMARY_KEYS[p] then primary = p end
        end
    end
    if not primary then
        local options = CLASS_PRIMARIES[class] or { 1 }
        primary = options[1]
        if #options > 1 and UnitStat then
            -- Hybrid without spec API: use whichever candidate stat is highest
            local best = -1
            for _, id in ipairs(options) do
                local v = UnitStat("player", id) or 0
                if v > best then best, primary = v, id end
            end
        end
    end
    return primary, role
end

local weightsCache

function ns.GetStatWeights()
    if weightsCache then return weightsCache end
    local primary, role = GetPrimaryAndRole()
    local caster = primary == 4
    local tank = role == "TANK"

    local w = {
        ITEM_LEVEL = 1.0,
        [PRIMARY_KEYS[primary]] = 1.0,
        ITEM_MOD_STAMINA_SHORT = tank and 0.8 or 0.3,
        ITEM_MOD_CRIT_RATING_SHORT = 0.4,
        ITEM_MOD_HASTE_RATING_SHORT = 0.4,
        ITEM_MOD_MASTERY_RATING_SHORT = 0.4,
        ITEM_MOD_VERSATILITY = 0.4,
        ITEM_MOD_HIT_RATING_SHORT = 0.5,
        RESISTANCE0_NAME = tank and 0.05 or 0.01,
    }
    if caster then
        w.ITEM_MOD_SPELL_POWER_SHORT = 0.85
        w.ITEM_MOD_SPIRIT_SHORT = 0.2
        w.ITEM_MOD_POWER_REGEN0_SHORT = 0.5
        w.ITEM_MOD_MANA_REGENERATION_SHORT = 0.5
        w.ITEM_MOD_CRIT_SPELL_RATING_SHORT = 0.4
        w.ITEM_MOD_HIT_SPELL_RATING_SHORT = 0.5
    else
        w.ITEM_MOD_ATTACK_POWER_SHORT = 0.5
        w.ITEM_MOD_RANGED_ATTACK_POWER_SHORT = (primary == 2) and 0.4 or 0
        w.ITEM_MOD_EXPERTISE_RATING_SHORT = 0.4
        w.ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = 0.3
        w.ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 3.0
    end
    if tank then
        w.ITEM_MOD_DODGE_RATING_SHORT = 0.5
        w.ITEM_MOD_PARRY_RATING_SHORT = 0.5
        w.ITEM_MOD_BLOCK_RATING_SHORT = 0.4
        w.ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 0.6
    end
    weightsCache = w
    return w
end

-- Weighted stat sum + item level. nil if the item isn't cached yet.
function ns.ScoreItem(link, ilvlOverride)
    if not link then return nil end
    local name, _, _, baseIlvl = GetItemInfo(link)
    if not name then return nil end
    local weights = ns.GetStatWeights()
    local ilvl = ilvlOverride or (GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(link)) or baseIlvl or 0
    local score = ilvl * weights.ITEM_LEVEL
    local stats = GetItemStats and GetItemStats(link)
    if stats then
        for key, value in pairs(stats) do
            local wt = weights[key]
            if wt then score = score + wt * value end
        end
    end
    return score
end

-- Upgrade tiers by % score gain over the equipped item. Tune here.
--   0 < pct < silver -> "bronze", silver..gold -> "silver", gold..rainbow -> "gold", >= rainbow -> "rainbow"
ns.TIER_THRESHOLDS = { silver = 10, gold = 30, rainbow = 60 }

-- Returns "bronze" | "silver" | "gold" | "rainbow", or false if not an upgrade; 2nd return = % gain.
function ns.GetUpgradeTier(newScore, equippedScore)
    if equippedScore <= 0 then return "rainbow" end -- nothing meaningful equipped
    local pct = (newScore - equippedScore) * 100 / equippedScore + 1e-9 -- epsilon: 10% must not land at 9.9999
    local t = ns.TIER_THRESHOLDS
    if pct <= 0 then return false end
    if pct >= t.rainbow then return "rainbow", pct end
    if pct >= t.gold then return "gold", pct end
    if pct >= t.silver then return "silver", pct end
    return "bronze", pct
end

-- Item carries a primary stat but not ours (e.g. INT weapon for a rogue)
local function HasWrongPrimary(link)
    local stats = GetItemStats and GetItemStats(link)
    if not stats then return false end
    local primary = GetPrimaryAndRole()
    local ours, other = false, false
    for id, key in pairs(PRIMARY_KEYS) do
        if stats[key] then
            if id == primary then ours = true else other = true end
        end
    end
    return other and not ours
end

local function CanUse(equipLoc, reqLevel, classID, subclassID)
    if reqLevel and reqLevel > UnitLevel("player") then return false end
    local class = PlayerClass()
    if classID == 2 then -- weapon
        if subclassID == 14 then return true end
        local allowed = WEAPONS[class]
        return not allowed or allowed[subclassID] == true
    elseif classID == 4 then -- armor
        if ARMOR_SPECIAL[subclassID] then return ARMOR_SPECIAL[subclassID][class] == true end
        if subclassID and subclassID >= 1 and subclassID <= 4 and equipLoc ~= "INVTYPE_CLOAK" then
            local best = BEST_ARMOR[class]
            if not best then return true end
            if EARLY_ARMOR and UnitLevel("player") < 40 then
                if best == 4 then best = 3
                elseif best == 3 and class ~= "EVOKER" then best = 2 end
            end
            return subclassID == best
        end
    end
    return true
end

local function EquipLocOf(link)
    return link and select(9, GetItemInfo(link))
end

-- Score the candidate must beat; false if a target slot is empty; nil if data missing.
local function ScoreToBeat(equipLoc)
    local slots = EQUIPLOC_SLOTS[equipLoc]
    local mhLink = GetInventoryItemLink("player", SLOT_MH)
    local mhIs2H = mhLink and TWO_HAND[EquipLocOf(mhLink) or ""]

    if TWO_HAND[equipLoc] then
        if not mhLink then return false end
        local s = ns.ScoreItem(mhLink); if not s then return nil end
        local ohLink = not mhIs2H and GetInventoryItemLink("player", SLOT_OH)
        if ohLink then
            local o = ns.ScoreItem(ohLink); if not o then return nil end
            s = s + o
        end
        return s
    end

    if equipLoc == "INVTYPE_WEAPON" and not (CanDualWield and CanDualWield()) then
        slots = { SLOT_MH }
    end

    -- Anything that would occupy the off-hand while a 2H is equipped: compare to the 2H
    if mhIs2H and slots[#slots] == SLOT_OH then
        return ns.ScoreItem(mhLink)
    end

    local weakest
    for _, slot in ipairs(slots) do
        local link = GetInventoryItemLink("player", slot)
        if not link then return false end
        local s = ns.ScoreItem(link)
        if not s then return nil end
        if not weakest or s < weakest then weakest = s end
    end
    return weakest
end

local cache, pctCache = {}, {}

function ns.ClearScoreCache()
    wipe(cache)
    wipe(pctCache)
    weightsCache = nil
end

-- Tier string ("bronze".."rainbow"), false, or nil if item data isn't cached yet
-- (retry on GET_ITEM_INFO_RECEIVED).
-- ilvlOverride is optional (used by the Retail AH, whose results lack a full link).
-- Same as IsUpgrade plus the % gain over the equipped item (nil for an empty slot).
function ns.GetUpgradeInfo(link, ilvlOverride)
    if not link then return false end
    local key = ilvlOverride and (link .. "#" .. ilvlOverride) or link
    if cache[key] ~= nil then return cache[key], pctCache[key] end

    local name, _, _, _, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID = GetItemInfo(link)
    if not name then return nil end

    local result, pct
    if not EQUIPLOC_SLOTS[equipLoc] or (IsEquippableItem and not IsEquippableItem(link)) then
        result = false
    elseif not CanUse(equipLoc, reqLevel, classID, subclassID) or HasWrongPrimary(link) then
        result = false
    else
        local beat = ScoreToBeat(equipLoc)
        if beat == nil then return nil end
        if beat == false then
            result = "rainbow" -- empty slot
        else
            local score = ns.ScoreItem(link, ilvlOverride)
            if not score then return nil end
            result, pct = ns.GetUpgradeTier(score, beat)
        end
    end
    cache[key], pctCache[key] = result, pct
    return result, pct
end

function ns.IsUpgrade(link, ilvlOverride)
    return (ns.GetUpgradeInfo(link, ilvlOverride))
end
