-- DialogueUI.lua against a stand-in for DialogueUI's mixin, button pool and evaluator API.
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print((ok and "ok    " or "FAIL  ") .. name .. (ok and "" or "\n      " .. tostring(err)))
end
local function eq(got, want, what)
    if got ~= want then error((what or "result") .. ": got " .. tostring(got) .. ", want " .. tostring(want), 2) end
end

function hooksecurefunc(t, name, fn)
    local old = t[name]
    t[name] = function(...) old(...); fn(...) end
end

local ns, tiers, glow, enabled, refresh, login, eval
local function load(opts)
    opts = opts or {}
    tiers, glow, enabled, eval = {}, {}, { quests = true, tooltip = true }, nil
    ns = {
        IsEnabled = function(area) return enabled[area] end,
        IsUpgrade = function(link) return tiers[link] end,
        TierFor = function(link) if not link then return false end return tiers[link] end,
        SetGlow = function(b, tier, region) glow[b] = tier and { tier, region } or nil end,
        UpgradeLine = function(link) return tiers[link] and "line " .. tiers[link] end,
        RegisterRefresher = function(fn) refresh = fn end,
    }
    function GetQuestItemLink(kind, index) return kind .. index end
    function CreateFrame()
        return { RegisterEvent = function() end, SetScript = function(_, _, fn) login = fn end }
    end
    PawnIsItemAnUpgrade = opts.pawn
    DUIDialogItemButtonMixin, DUIQuestFrame, DialogueUIAPI = nil, nil, nil
    if not opts.missing then
        DUIDialogItemButtonMixin = {
            SetItem = function(self, kind, index) self.objectType, self.type, self.index = "item", kind, index end,
            OnRelease = function() end,
        }
        DialogueUIAPI = { AddItemEvaluator = function(name, fn, tip) eval = { name = name, fn = fn, tip = tip }; return true end }
    end
    assert(loadfile("DialogueUI.lua"))("RainbowUpgrade", ns)
    login()
end
local function button() -- the pool creates these after we load
    local b = { Icon = {} }
    for k, v in pairs(DUIDialogItemButtonMixin) do b[k] = v end
    return b
end

test("reward and choice items glow on their icon; required items never do", function()
    load()
    tiers.choice1, tiers.reward1, tiers.required1 = "gold", "bronze", "gold"
    local a, b, c = button(), button(), button()
    a:SetItem("choice", 1); b:SetItem("reward", 1); c:SetItem("required", 1)
    eq(glow[a][1], "gold"); eq(glow[a][2], a.Icon); eq(glow[b][1], "bronze"); eq(glow[c], nil)
end)

test("a recycled button loses its glow", function()
    load()
    tiers.choice1, tiers.choice2 = "gold", false
    local b = button()
    b:SetItem("choice", 1); b:OnRelease()
    eq(glow[b], nil, "released")
    b:SetItem("choice", 1); b:SetItem("choice", 2)
    eq(glow[b], nil, "not an upgrade")
end)

test("refresh picks up late item data and the quests toggle", function()
    load()
    local b = button()
    b:SetItem("choice", 1)
    eq(glow[b], nil, "not cached")
    DUIQuestFrame = { IsShown = function() return true end }
    refresh() -- pool not built yet
    DUIQuestFrame.itemButtonPool = { ProcessActiveObjects = function(_, fn) fn(b) end }
    tiers.choice1 = "silver"; refresh()
    eq(glow[b][1], "silver")
    enabled.quests = false; refresh()
    eq(glow[b], nil, "disabled")
end)

test("evaluator reports data readiness and writes the tooltip line", function()
    load()
    tiers.x, tiers.y = "rainbow", false
    local function check(link, up, ready) local u, r = eval.fn(link); eq(u, up, "upgrade"); eq(r, ready, "ready") end
    check("x", true, true); check("y", false, true); check("uncached", false, false); check(nil, false, false)
    local text
    local tip = { AddLine = function(_, s) text = s end }
    eq(eval.tip(tip, "x"), true); eq(text, "line rainbow"); eq(eval.tip(tip, "y"), false)
end)

test("Pawn keeps the evaluator slot; no DialogueUI is fine", function()
    load({ pawn = function() end })
    eq(eval, nil)
    load({ missing = true })
    refresh()
    eq(ns.DialogueUIStatus(), "DialogueUI: not loaded")
end)

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(failed .. " test(s) failed", 0) end
