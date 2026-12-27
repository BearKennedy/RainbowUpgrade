-- Offline tests for Weights.lua + Scoring.lua with a mocked WoW API. Run: python tests/run.py <lua51.dll>
local SCORING = os.getenv("RGU_SCORING") or "Scoring.lua"

local player, items, worn, ns
local function wipeTable(t) for k in pairs(t) do t[k] = nil end return t end
wipe = wipeTable

function UnitClass() return player.class, player.class end
function UnitLevel() return player.level end
function UnitStat(_, id) return player.stats and player.stats[id] or 0 end
function UnitGroupRolesAssigned() return player.role or "NONE" end
function GetBuildInfo() return "", "", "", player.toc end
function GetInventoryItemLink(_, slot) return worn[slot] end
function GetItemInfo(link)
    local i = items[link]
    if not i or i.uncached then return nil end
    return link, link, 2, i.ilvl or 50, i.req or 1, "", "", 1, i.loc, 0, 0, i.class or 4, i.sub or 0
end
function GetItemStats(link)
    local t = {}
    for k, v in pairs(items[link].stats) do t[k] = v end
    return t
end
function IsEquippableItem() return true end

local SHORT = { str = "STRENGTH", agi = "AGILITY", int = "INTELLECT", sta = "STAMINA", dps = "DAMAGE_PER_SECOND",
    sp = "SPELL_POWER", fire = "FIRE_DAMAGE_DONE", crit = "CRIT_RATING" }
local nextID = 0
local function item(loc, class, sub, stats, extra)
    nextID = nextID + 1
    local link = "item:" .. nextID .. ":0"
    local s = {}
    for k, v in pairs(stats or {}) do s[k == "armor" and "RESISTANCE0_NAME" or "ITEM_MOD_" .. SHORT[k] .. "_SHORT"] = v end
    items[link] = { loc = loc, class = class, sub = sub, stats = s }
    for k, v in pairs(extra or {}) do items[link][k] = v end
    return link
end
local function twoH(stats, x) return item("INVTYPE_2HWEAPON", 2, 8, stats, x) end
local function oneH(stats, x) return item("INVTYPE_WEAPON", 2, 7, stats, x) end
local function shield(stats, x) return item("INVTYPE_SHIELD", 4, 6, stats, x) end
local function ring(stats, x) return item("INVTYPE_FINGER", 4, 0, stats, x) end

-- points = talent points per tree, listed out of display order on purpose
local function setup(class, level, points, opts)
    player = { class = class, level = level, toc = 16001 }
    for k, v in pairs(opts or {}) do player[k] = v end
    items, worn, ns = {}, {}, {}
    CanDualWield = player.dual ~= nil and function() return player.dual end or nil
    C_ClassTalents, C_Traits = nil, nil
    if points then
        C_ClassTalents = { GetActiveConfigID = function() return 7 end }
        C_Traits = {
            GetConfigInfo = function(id) assert(id == 7); return { treeIDs = { 99 } } end,
            GetGroupDisplayInfoByTreeID = function()
                return { { groupID = 30, orderIndex = 3 }, { groupID = 10, orderIndex = 1 }, { groupID = 20, orderIndex = 2 } }
            end,
            GetTreeNodes = function() return { 1, 2, 3 } end,
            GetNodeInfo = function(_, n) return { ranksPurchased = points[n], groupIDs = { 5, n * 10 } } end,
        }
    end
    for _, f in ipairs({ "Weights.lua", SCORING }) do assert(loadfile(f))("RainbowUpgrade", ns) end
end

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print((ok and "ok    " or "FAIL  ") .. name .. (ok and "" or "\n      " .. tostring(err)))
end
local function eq(got, want, what)
    if got ~= want then error((what or "result") .. ": got " .. tostring(got) .. ", want " .. tostring(want), 2) end
end
local function near(got, want) if math.abs(got - want) > 1e-6 then error("got " .. got .. ", want " .. want, 2) end end
local STR = "ITEM_MOD_STRENGTH_SHORT"

for _, f in ipairs({ "Glow", "Core", "Weights", "Scoring", "Bags", "Quests", "AuctionHouse", "Merchant", "Loot",
    "Baganator", "DialogueUI", "Options" }) do
    test("syntax: " .. f .. ".lua", function() assert(loadfile(f .. ".lua")) end)
end

test("BUG: off-hand item is no upgrade while a 2H is equipped", function()
    setup("WARRIOR", 60, { 31, 20, 0 }, { dual = true })
    worn[16] = twoH({ dps = 5, str = 2 }, { ilvl = 20 })
    eq(ns.IsUpgrade(shield({ sta = 30, str = 20, armor = 2000 }, { ilvl = 90 })), false, "shield")
    eq(ns.IsUpgrade(item("INVTYPE_WEAPONOFFHAND", 2, 7, { dps = 60, str = 20 }, { ilvl = 90 })), false, "off-hand weapon")
    eq(ns.IsUpgrade(item("INVTYPE_HOLDABLE", 4, 0, { sta = 30, str = 20 }, { ilvl = 90 })), false, "held item")
end)

test("1H vs equipped 2H is scored alone in the main hand", function()
    setup("WARRIOR", 60, { 31, 20, 0 }, { dual = true })
    worn[16] = twoH({ dps = 50 })
    eq(ns.IsUpgrade(oneH({ dps = 45 })), false)
    eq(ns.IsUpgrade(oneH({ dps = 60 })), "silver")
end)

test("2H must beat main hand + off hand", function()
    setup("PALADIN", 60, { 0, 0, 31 })
    worn[16], worn[17] = oneH({ dps = 40 }), shield({ str = 50 }) -- 572 + 120
    eq(ns.IsUpgrade(twoH({ dps = 48 })), false)
    eq(ns.IsUpgrade(twoH({ dps = 50 })), "bronze")
end)

test("2H with an empty main hand still has to beat the off hand", function()
    setup("PALADIN", 60, { 0, 0, 31 })
    worn[17] = shield({ str = 50 })
    eq(ns.IsUpgrade(twoH({ dps = 1 })), false)
    worn[17] = nil; ns.ClearScoreCache()
    eq(ns.IsUpgrade(twoH({ dps = 1 })), "rainbow", "both hands empty")
end)

test("dual wield: picks the hand with the bigger gain, using slot weights", function()
    setup("ROGUE", 60, { 0, 31, 0 }, { dual = true })
    worn[16], worn[17] = oneH({ dps = 40 }), oneH({ dps = 30 })
    local tier, pct = ns.GetUpgradeInfo(oneH({ dps = 50 })) -- MH +106, OH +58
    eq(tier, "silver"); near(pct, 25)
    tier, pct = ns.GetUpgradeInfo(oneH({ dps = 35 })) -- only better in the off-hand
    eq(tier, "silver"); near(pct, 100 / 6)
    eq(ns.IsUpgrade(oneH({ dps = 29 })), false)
end)

test("dual wield: empty off-hand, and level fallback without CanDualWield", function()
    setup("ROGUE", 9)
    worn[16] = oneH({ dps = 10 })
    eq(ns.IsUpgrade(oneH({ dps = 5 })), false, "level 9")
    eq(ns.IsUpgrade(item("INVTYPE_WEAPONOFFHAND", 2, 7, { dps = 5 })), false, "off-hand weapon at 9")
    player.level = 10; ns.ClearScoreCache()
    eq(ns.IsUpgrade(oneH({ dps = 5 })), "rainbow", "level 10")
    setup("SHAMAN", 60, { 0, 31, 0 })
    worn[16] = item("INVTYPE_WEAPON", 2, 4, { dps = 40 })
    eq(ns.IsUpgrade(item("INVTYPE_WEAPON", 2, 4, { dps = 30 })), false, "shaman")
end)

test("empty slot is top tier", function()
    setup("MAGE", 60)
    eq(ns.IsUpgrade(ring({ int = 1 })), "rainbow")
end)

test("BUG: lighter armor counts too; heavier than the class can wear does not", function()
    setup("WARRIOR", 4)
    local function boots(sub, armor, x) return item("INVTYPE_FEET", 4, sub, { armor = armor }, x) end
    eq(ns.IsUpgrade(boots(1, 10)), "rainbow", "cloth, empty slot")
    eq(ns.IsUpgrade(boots(2, 20)), "rainbow", "leather, empty slot")
    eq(ns.IsUpgrade(boots(4, 90)), false, "plate before 40")
    worn[8] = boots(3, 50); ns.ClearScoreCache()
    eq(ns.IsUpgrade(boots(2, 20)), false, "leather worse than worn mail")
    setup("MAGE", 4)
    eq(ns.IsUpgrade(boots(2, 20)), false, "leather on a mage")
    setup("WARRIOR", 80, nil, { toc = 110005, dual = false })
    eq(ns.IsUpgrade(boots(2, 20)), false, "Retail keeps to the class armor type")
end)

test("weapon DPS vs stats: level 40 Arms example", function()
    setup("WARRIOR", 40, { 31, 0, 0 })
    local a, b = twoH({ dps = 30 }), twoH({ dps = 26, str = 15, sta = 10 })
    near(ns.ScoreItem(a, nil, 16), 420); near(ns.ScoreItem(b, nil, 16), 413.5)
    worn[16] = b
    eq(ns.IsUpgrade(a), "bronze")
    worn[16] = a; ns.ClearScoreCache()
    eq(ns.IsUpgrade(b), false)
end)

test("item level does not count on Forever", function()
    setup("WARRIOR", 60)
    worn[11], worn[12] = ring({ str = 10 }, { ilvl = 20 }), ring({ str = 10 }, { ilvl = 20 })
    eq(ns.IsUpgrade(ring({ str = 9 }, { ilvl = 90 })), false)
end)

test("spec: most talent points wins; fallback when unspent, tied or unreadable", function()
    local function strength() return ns.GetStatWeights()[STR] end
    setup("PALADIN", 60, { 31, 20, 0 }); eq(ns.GetTalentTree(), 1); eq(strength(), nil)
    setup("PALADIN", 60, { 0, 40, 11 }); eq(ns.GetTalentTree(), 2); eq(strength(), .3)
    setup("PALADIN", 60, { 0, 0, 0 }); eq(ns.GetTalentTree(), nil); eq(strength(), 2.4)
    setup("PALADIN", 60, { 20, 20, 0 }); eq(ns.GetTalentTree(), nil); eq(strength(), 2.4)
    setup("PALADIN", 60); eq(ns.GetTalentTree(), nil); eq(strength(), 2.4)
end)

test("feral uses bear weights only with the tank role", function()
    setup("DRUID", 60, { 0, 31, 0 }); eq(ns.GetStatWeights()[STR], 2.44)
    setup("DRUID", 60, { 0, 31, 0 }, { role = "TANK" }); eq(ns.GetStatWeights()[STR], .41)
end)

test("Strength items count for Enhancement and Cat, not for casters", function()
    for _, class in ipairs({ "SHAMAN", "DRUID" }) do
        setup(class, 60, { 0, 31, 0 })
        worn[11], worn[12] = ring({ str = 5 }), ring({ str = 5 })
        eq(ns.IsUpgrade(ring({ str = 10 })), "rainbow", class)
    end
    setup("MAGE", 60)
    eq(ns.IsUpgrade(ring({ str = 10 })), false, "mage")
end)

test("below-60 rules", function()
    setup("HUNTER", 30, { 10, 0, 0 })
    local w = ns.GetStatWeights()
    eq(w.dps[18], 14); eq(w.dps[16], .15); near(w.ITEM_MOD_STAMINA_SHORT, .9); eq(w.ITEM_MOD_INTELLECT_SHORT, .88)
end)

test("school damage counts for the matching tree only", function()
    local r
    setup("MAGE", 60, { 0, 31, 0 }); r = ring({ fire = 10 }); near(ns.ScoreItem(r, nil, 11), 9)
    setup("MAGE", 60, { 0, 0, 31 }); r = ring({ fire = 10 }); near(ns.ScoreItem(r, nil, 11), 0)
end)

test("zero scores: worthless vs worthless is no upgrade", function()
    setup("WARRIOR", 60)
    worn[11], worn[12] = ring(), ring()
    eq(ns.IsUpgrade(ring()), false)
    eq(ns.IsUpgrade(ring({ str = 1 })), "rainbow")
    eq(ns.GetUpgradeTier(0, 0), false); eq(ns.GetUpgradeTier(-1, 0), false)
end)

test("rings: weaker slot, and one already worn is no upgrade", function()
    setup("WARRIOR", 60)
    worn[11], worn[12] = ring({ str = 20 }), ring({ str = 10 })
    eq(ns.IsUpgrade(ring({ str = 12 })), "silver")
    eq(ns.IsUpgrade(worn[11]), false, "equipped ring")
end)

test("uncached items return nil so callers retry", function()
    setup("PALADIN", 60, { 0, 0, 31 })
    worn[16] = oneH({ dps = 40 }, { uncached = true })
    eq(ns.IsUpgrade(shield({ str = 5 })), nil); eq(ns.IsUpgrade(twoH({ dps = 50 })), nil)
end)

test("other clients keep the generic weights with item level", function()
    setup("WARRIOR", 60, nil, { toc = 11505, dual = false })
    local w = ns.GetStatWeights()
    eq(w.ITEM_LEVEL, 1); eq(w.ITEM_MOD_DAMAGE_PER_SECOND_SHORT, 3); eq(w.dps, nil)
    near(ns.ScoreItem(twoH({ dps = 10, str = 5 }, { ilvl = 50 }), nil, 16), 85)
end)

test("drop sound: one sound for the best tier, only for upgrades, waits for item data", function()
    local onEvent, refresh, played, now = nil, {}, {}, 0
    local loot = {}
    local function run() for _, fn in ipairs(refresh) do fn() end end
    setup("WARRIOR", 60)
    CreateFrame = function() return { RegisterEvent = function() end, SetScript = function(_, _, fn) onEvent = fn end } end
    GetTime = function() return now end
    GetNumLootItems = function() return #loot end
    GetLootSlotLink = function(i) return loot[i] end
    GetLootRollItemLink = function(id) return id end
    PlaySound = function(id) played[#played + 1] = id; return true end
    ns.enabled = true
    ns.IsEnabled = function(area) return area ~= "sound" or ns.enabled end
    ns.TierFor = function(link) return ns.IsUpgrade(link) end
    ns.RegisterRefresher = function(fn) refresh[#refresh + 1] = fn end
    ns.RequestRefresh, ns.SetGlow = function() end, function() end
    assert(loadfile("Loot.lua"))("RainbowUpgrade", ns)

    worn[11], worn[12] = ring({ str = 100 }), ring({ str = 100 })
    loot = { ring({ str = 105 }), ring({ str = 140 }), ring({ str = 50 }) }
    onEvent(nil, "LOOT_READY"); onEvent(nil, "LOOT_OPENED"); loot = {}; run(); run()
    eq(table.concat(played, ","), "51402", "best of several, once")

    onEvent(nil, "LOOT_CLOSED"); played = {}
    loot = { ring({ str = 50 }) }
    onEvent(nil, "LOOT_OPENED"); run()
    eq(#played, 0, "not an upgrade")

    local late = ring({ str = 115 }, { uncached = true })
    onEvent(nil, "START_LOOT_ROLL", late); run(); eq(#played, 0, "no data yet")
    items[late].uncached = nil; run(); eq(played[1], 10590, "roll, once data arrives")

    for tier, list in pairs(ns.SOUNDS) do
        for _, s in ipairs(list) do
            RainbowUpgradeDB, played = { sounds = { [tier] = s.id } }, {}
            ns.PlayTierSound(tier); eq(played[1] or 0, s.id, tier .. " " .. s.name)
        end
    end
    RainbowUpgradeDB = { sounds = { gold = 99999 } }
    eq(ns.GetTierSound("gold").id, 51402, "unknown saved sound falls back to the default")
    RainbowUpgradeDB = nil

    played, ns.enabled = {}, false
    onEvent(nil, "START_LOOT_ROLL", late); run(); eq(#played, 0, "sound off")
end)

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then error("tests failed", 0) end
