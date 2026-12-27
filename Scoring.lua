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
local FOREVER = TOC >= 16000 and TOC < 20000 -- WoW: Forever, uses Weights.lua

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
local function Is2H(link)
    local equipLoc, _, _, classID, subclassID = select(9, GetItemInfo(link))
    return TWO_HAND[equipLoc or ""] and not (classID == 2 and subclassID == 19) -- wands leave the off-hand free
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

-- Forever has no spec API: the spec is the talent tree (a C_Traits group) with the most points.
-- Returns 1-3, or nil if nothing is spent, trees tie or talents can't be read.
local function ReadTalentTree()
    local configID = C_ClassTalents.GetActiveConfigID()
    local treeID = C_Traits.GetConfigInfo(configID).treeIDs[1]
    local groups, points = {}, {}
    for i, g in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(treeID)) do
        groups[i] = { id = g.groupID, order = g.orderIndex or i }
        points[g.groupID] = 0
    end
    table.sort(groups, function(a, b) return a.order < b.order end)
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID)) do
        local node = C_Traits.GetNodeInfo(configID, nodeID)
        if node and node.isVisible ~= false then
            local rank = node.ranksPurchased or 0
            if rank <= 0 then rank = node.activeRank or 0 end
            for _, id in ipairs(node.groupIDs or {}) do
                if points[id] then points[id] = points[id] + rank; break end
            end
        end
    end
    local best, most = nil, 0
    for i, g in ipairs(groups) do
        if points[g.id] > most then best, most = i, points[g.id]
        elseif points[g.id] == most then best = nil end
    end
    return best
end

function ns.GetTalentTree()
    local ok, tree = pcall(ReadTalentTree)
    return ok and tree or nil
end

local weightsCache

function ns.GetStatWeights()
    if weightsCache then return weightsCache end
    if FOREVER then
        local isTank = UnitGroupRolesAssigned and UnitGroupRolesAssigned("player") == "TANK"
        weightsCache = ns.GetForeverWeights(PlayerClass(), ns.GetTalentTree(), UnitLevel("player"), isTank)
        if weightsCache then return weightsCache end
    end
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

-- Weighted stat sum, plus item level where the weights include it (not on Forever: it
-- already pays for the stats, so adding it counts them twice). nil if the item isn't cached yet.
-- slot: where the item would go; weapon DPS is worth less in the off-hand.
function ns.ScoreItem(link, ilvlOverride, slot)
    if not link then return nil end
    local name, _, _, baseIlvl = GetItemInfo(link)
    if not name then return nil end
    local weights = ns.GetStatWeights()
    local score = 0
    if weights.ITEM_LEVEL then
        local ilvl = ilvlOverride or (GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(link)) or baseIlvl or 0
        score = ilvl * weights.ITEM_LEVEL
    end
    for key, value in pairs(GetItemStats and GetItemStats(link) or {}) do
        local wt = weights[key]
        if weights.dps and key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then wt = weights.dps[slot] end
        if wt then score = score + wt * value end
    end
    return score
end

-- Upgrade tiers by % score gain over the equipped item. Tune here.
--   0 < pct < silver -> "bronze", silver..gold -> "silver", gold..rainbow -> "gold", >= rainbow -> "rainbow"
ns.TIER_THRESHOLDS = { silver = 10, gold = 30, rainbow = 60 }

-- Returns "bronze" | "silver" | "gold" | "rainbow", or false if not an upgrade; 2nd return = % gain.
function ns.GetUpgradeTier(newScore, equippedScore)
    if newScore <= equippedScore then return false end
    if equippedScore <= 0 then return "rainbow" end -- nothing meaningful equipped
    local pct = (newScore - equippedScore) * 100 / equippedScore + 1e-9 -- epsilon: 10% must not land at 9.9999
    local t = ns.TIER_THRESHOLDS
    if pct >= t.rainbow then return "rainbow", pct end
    if pct >= t.gold then return "gold", pct end
    if pct >= t.silver then return "silver", pct end
    return "bronze", pct
end

-- Is a gain of pct % worth a glow? pct is nil when the slot is empty or holds nothing of value.
function ns.IsWorthShowing(pct)
    -- Every upgrade glows, however small. To hide tiny gains: return pct == nil or pct >= 2
    return true
end

-- Item carries a primary stat but not ours (e.g. INT weapon for a rogue)
local function HasWrongPrimary(link)
    local stats = GetItemStats and GetItemStats(link)
    if not stats then return false end
    local weights = FOREVER and ns.GetStatWeights() -- Forever specs can use several primaries
    local primary = not weights and GetPrimaryAndRole()
    local ours, other = false, false
    for id, key in pairs(PRIMARY_KEYS) do
        if stats[key] then
            if id == primary or (weights and weights[key]) then ours = true else other = true end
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
            -- Early clients: lighter armor is fine (often all a low level gets); its armor value is scored.
            -- Later ones reward wearing only the class's own type.
            if EARLY_ARMOR then return subclassID <= best end
            return subclassID == best
        end
    end
    return true
end

local DUAL_WIELD_LEVEL = { ROGUE = 10, WARRIOR = 20, HUNTER = 20 }
local function HasDualWield()
    if CanDualWield then return CanDualWield() end
    return UnitLevel("player") >= (DUAL_WIELD_LEVEL[PlayerClass()] or math.huge)
end

local function ItemID(link) return link and link:match("item:(%d+)") end

-- Compares what equipping the item adds with everything it takes off.
-- Returns tier, pct like GetUpgradeTier; nil if item data is missing.
local function Compare(link, equipLoc, ilvlOverride)
    local slots = EQUIPLOC_SLOTS[equipLoc]
    local mhLink = GetInventoryItemLink("player", SLOT_MH)
    if mhLink and not GetItemInfo(mhLink) then return nil end
    local mhIs2H = mhLink and Is2H(mhLink)

    if slots[1] == SLOT_OH then
        -- Would take off the two-hander and leave the main hand empty: never an upgrade by itself
        if mhIs2H then return false end
        if equipLoc == "INVTYPE_WEAPONOFFHAND" and not HasDualWield() then return false end
    elseif Is2H(link) then
        local ohLink = not mhIs2H and GetInventoryItemLink("player", SLOT_OH)
        if not mhLink and not ohLink then return "rainbow" end
        local mh = mhLink and ns.ScoreItem(mhLink, nil, SLOT_MH) or 0
        local oh = ohLink and ns.ScoreItem(ohLink, nil, SLOT_OH) or 0
        if ohLink and not GetItemInfo(ohLink) then return nil end
        return ns.GetUpgradeTier(ns.ScoreItem(link, ilvlOverride, SLOT_MH), mh + oh)
    elseif equipLoc == "INVTYPE_WEAPON" and (mhIs2H or not HasDualWield()) then
        slots = { SLOT_MH }
    end

    -- Rings, trinkets, dual wield: use the slot where the item gains the most
    local bestGain, bestNew, bestOld
    local isJewelry = equipLoc == "INVTYPE_FINGER" or equipLoc == "INVTYPE_TRINKET"
    local empty = false
    for _, slot in ipairs(slots) do
        local equipped = GetInventoryItemLink("player", slot)
        if not equipped then
            empty = true
        elseif isJewelry and ItemID(equipped) == ItemID(link) then
            return false -- already wearing it
        else
            local new, old = ns.ScoreItem(link, ilvlOverride, slot), ns.ScoreItem(equipped, nil, slot)
            if not new or not old then return nil end
            if not bestGain or new - old > bestGain then bestGain, bestNew, bestOld = new - old, new, old end
        end
    end
    if empty then return "rainbow" end
    return ns.GetUpgradeTier(bestNew, bestOld)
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
        result, pct = Compare(link, equipLoc, ilvlOverride)
        if result == nil then return nil end
        if result and not ns.IsWorthShowing(pct) then result, pct = false, nil end
    end
    cache[key], pctCache[key] = result, pct
    return result, pct
end

function ns.IsUpgrade(link, ilvlOverride)
    return (ns.GetUpgradeInfo(link, ilvlOverride))
end
