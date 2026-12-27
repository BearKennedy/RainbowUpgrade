local _, ns = ...

-- Stat weights for WoW: Forever, per class and talent tree, per point returned by GetItemStats
-- (hit/crit/... are ratings there, not %). Scale: physical AP = 1, caster spell power = 1,
-- healer healing = 1, tank Stamina = 1.
-- Derived from (both MIT licensed):
--   pawn-forever, Copyright (c) 2026 turlockmike - https://github.com/turlockmike/pawn-forever
--   wowsims/forever, Copyright (c) 2022 wowsims team - https://github.com/wowsims/forever
-- They come from level 60 raid sims and author judgment. Lines marked "estimate" are our own guesses.

local KEYS = {
    s = "STRENGTH", a = "AGILITY", i = "INTELLECT", p = "SPIRIT", t = "STAMINA",
    ap = "ATTACK_POWER", rap = "RANGED_ATTACK_POWER",
    h = "HIT_RATING", c = "CRIT_RATING", ha = "HASTE_RATING", e = "EXPERTISE_RATING",
    sp = "SPELL_POWER", sd = "SPELL_DAMAGE_DONE", he = "SPELL_HEALING_DONE", m5 = "MANA_REGENERATION",
    d = "DEFENSE_SKILL_RATING", dg = "DODGE_RATING", pa = "PARRY_RATING", br = "BLOCK_RATING", bv = "BLOCK_VALUE",
}

-- ar = armor; mh/oh/r = weapon DPS in the main hand (or 2H) / off hand / ranged slot.
-- school = the tree's damage school. lv = below-60 values where doubling (see below) would be wrong.
-- Order = talent window order. def = tree assumed until talents are spent (estimate).
local TREES = {
    WARRIOR = { def = 1,
        { s=2.2, a=1.76, ap=1, h=2.5, c=2.32, ha=1.29, e=1.57, t=.55, ar=.04, mh=16.7, oh=0, r=.2 },   -- Arms
        { s=2.2, a=1.7, ap=1, h=1.69, c=2.26, ha=1.76, e=2.35, t=.55, ar=.04, mh=12.6, oh=2.7, r=.2 }, -- Fury
        { t=1, s=.55, a=.5, ap=.23, h=.52, c=.37, ha=.23, e=1.8, ar=.07, d=.94, dg=.72, pa=.67, br=.13, bv=.78, mh=1.2, r=.2 }, -- Protection
    },
    PALADIN = { def = 3,
        { he=1, sd=.77, sp=1.77, i=.65, p=.23, m5=.85, c=.62, ha=.38, t=.23, ar=.003, school="HOLY" }, -- Holy
        { t=1, s=.3, a=.4, ap=.15, h=.33, c=.35, ha=.25, e=.49, ar=.2, d=.85, dg=.65, pa=.6, br=.16, bv=.45, sp=.85, sd=.85, i=.2, m5=.2, mh=.5, school="HOLY" }, -- Protection
        { s=2.4, a=1.79, ap=1, h=3.4, c=2.46, ha=2.07, e=5.34, sp=1.46, sd=1.46, i=1.11, t=.6, ar=.04, mh=14.3, school="HOLY", lv={ i=1.68, p=.24, m5=1.68 } }, -- Retribution
    },
    HUNTER = { def = 1, -- melee weapons are stat sticks for BM/MM
        { a=2.94, ap=1, rap=1, h=1.94, c=2.56, ha=2.47, i=2.38, t=.3, ar=.015, r=7.7, mh=.15, lv={ i=.88, p=.12, m5=.29 } },  -- Beast Mastery
        { a=2.94, ap=1, rap=1, h=1.94, c=2.56, ha=2.47, i=2.38, t=.3, ar=.015, r=7.7, mh=.15, lv={ i=2.35, p=.12, m5=.29 } }, -- Marksmanship
        { a=2.94, s=1.12, ap=1, rap=.41, h=3.4, c=3.3, ha=3.35, e=5.4, i=2, t=.3, ar=.015, mh=6.7, oh=3.3, r=.2, lv={ i=.88, p=.12, m5=.29 } }, -- Survival (melee)
    },
    ROGUE = { def = 2, -- r: estimate, ranged slot is a stat stick (same for Warrior)
        { a=2.06, s=1.1, ap=1, h=2.8, c=2.02, ha=1.93, e=2.77, t=.2, ar=.01, mh=8.4, oh=4.2, r=.2 },    -- Assassination
        { a=1.96, s=1.1, ap=1, h=2.42, c=1.7, ha=1.72, e=2.55, t=.2, ar=.01, mh=10.6, oh=2.9, r=.2 },   -- Combat
        { a=1.93, s=1.1, ap=1, h=2.12, c=1.63, ha=1.43, e=2.42, t=.2, ar=.01, mh=10.5, oh=2.3, r=.2 },  -- Subtlety
    },
    PRIEST = { def = 3, -- r: wand DPS, sources disagree, cautious pick (same for Mage/Warlock)
        { he=1, sd=.3, sp=1.3, i=.58, p=.55, m5=2.35, c=.35, ha=.4, t=.08, ar=.004, r=1.2 },            -- Discipline
        { he=1, sd=.3, sp=1.3, i=.55, p=.65, m5=2.2, c=.4, ha=.4, t=.08, ar=.004, r=1.2 },              -- Holy
        { sp=1, sd=1, h=1.2, c=.99, i=.26, p=.2, m5=.01, t=.1, ar=.004, r=1.2, school="SHADOW", lv={ i=.8, p=.4, m5=.6 } }, -- Shadow
    },
    SHAMAN = { def = 2, -- no dual wield on Forever
        { sp=1, sd=1, h=1.18, c=.61, ha=1.23, i=.19, p=.02, m5=.04, t=.1, ar=.005, school="NATURE", lv={ i=.9, p=.2, m5=.7 } }, -- Elemental
        { s=2.2, a=1.54, ap=1, h=3.85, c=2.91, ha=2.52, e=5.02, sp=1.38, sd=1.38, i=2.21, t=.3, ar=.01, mh=14.4, oh=0, lv={ i=3, m5=.2 } }, -- Enhancement
        { he=1, sd=.3, sp=1.3, i=.55, p=.35, m5=2.1, c=.35, ha=.4, t=.1, ar=.005 },                     -- Restoration
    },
    MAGE = { def = 3,
        { sp=1, sd=1, h=1.18, c=.7, ha=.55, i=.5, p=.1, m5=.3, t=.1, ar=.004, r=1.2, school="ARCANE" }, -- Arcane
        { sp=1, sd=1, h=1.18, c=.85, ha=.55, i=.45, p=.1, m5=.3, t=.1, ar=.004, r=1.2, school="FIRE" }, -- Fire
        { sp=1, sd=1, h=1.18, c=.65, ha=.55, i=.45, p=.1, m5=.3, t=.1, ar=.004, r=1.2, school="FROST" },-- Frost
    },
    WARLOCK = { def = 1,
        { sp=1, sd=1, h=.71, c=.61, ha=.5, i=.4, p=.28, m5=.3, t=.18, ar=.004, r=1.2, school="SHADOW" },-- Affliction
        { sp=1, sd=1, h=.75, c=.65, ha=.5, i=.4, p=.15, m5=.3, t=.2, ar=.004, r=1.2, school="SHADOW" }, -- Demonology (hit: estimate)
        { sp=1, sd=1, h=.79, c=.59, ha=.5, i=.4, p=.15, m5=.3, t=.18, ar=.004, r=1.2, school="FIRE" },  -- Destruction
    },
    DRUID = { def = 2,
        { sp=1, sd=1, h=1.15, c=.72, ha=1, i=.23, p=.02, m5=.08, t=.1, ar=.004, school="ARCANE", lv={ i=.8, p=.2, m5=.6 } }, -- Balance
        { a=2.77, s=2.44, ap=1, h=2.35, c=2.17, ha=.85, e=2.25, t=.33, ar=.017, mh=8.9 },               -- Feral (cat)
        { he=1, sd=.3, sp=1.3, i=.55, p=.4, m5=2.2, c=.35, ha=.4, t=.08, ar=.004 },                     -- Restoration
        bear = { t=1, s=.41, a=.34, ap=.19, h=.75, c=.32, ha=.28, e=1.46, ar=.14, d=1.18, dg=.97, mh=2.6 },
    },
}

local LEVELING = { t = 3, i = 2, p = 2, m5 = 2, ar = 2 } -- pawn-forever's below-60 multipliers (tanks too)
local SCHOOL_FACTOR = 0.9 -- estimate: "+Fire damage" vs all-school spell damage, matching tree only

-- { [GetItemStats key] = weight, dps = { [slotID] = weight } }, or nil for an unknown class.
-- tree: 1-3, or nil if no talents are spent / they can't be read.
function ns.GetForeverWeights(class, tree, level, isTank)
    local trees = TREES[class]
    if not trees then return nil end
    tree = trees[tree] and tree or trees.def
    local row = class == "DRUID" and tree == 2 and isTank and trees.bear or trees[tree]
    local low = level < 60
    local function get(k)
        return low and (row.lv and row.lv[k] or row[k] and row[k] * (LEVELING[k] or 1)) or row[k]
    end

    local w = { RESISTANCE0_NAME = get("ar") }
    for k, name in pairs(KEYS) do w["ITEM_MOD_" .. name .. "_SHORT"] = get(k) end
    if row.school then w["ITEM_MOD_" .. row.school .. "_DAMAGE_DONE_SHORT"] = row.sd * SCHOOL_FACTOR end

    local mh, oh, r = row.mh or 0, row.oh or 0, row.r or 0
    if low then -- plain 14 AP = 1 DPS while leveling; values under 5 are stat sticks or tanks
        if mh >= 5 then mh = 14 end
        if oh > 0 then oh = 7 end
        if r >= 5 then r = 14 end
    end
    w.dps = { [16] = mh, [17] = oh, [18] = r }
    return w
end
