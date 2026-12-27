-- Offline tests for Glow.lua with mocked frames and animations. Run: python tests/run.py <lua51.dll>
local Mock, Glow
local function setup(missing)
    Mock = assert(loadfile("tests/mock_frames.lua"))()
    for _, m in ipairs(missing or {}) do Mock.missing[m] = true end
    RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
    UnitClass = function() return "Mage", "MAGE" end
    local ns = {}
    assert(loadfile("Glow.lua"))("SomeFolder", ns)
    Glow = ns.Glow
end
local function button(w, h, parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 36, h or 36)
    return b
end
local function run(seconds) for _ = 1, seconds * 60 do Mock.Advance(1 / 60) end end
local function lit(b, name)
    local n = 0
    for _, d in ipairs(Mock.Draw(b)) do if not name or d.file:find("\\" .. name .. ".tga", 1, true) then n = n + 1 end end
    return n
end
local function playing() local n = 0 for _, g in ipairs(Mock.groups) do if g.playing then n = n + 1 end end return n end
local function light(b) local s = 0 for _, d in ipairs(Mock.Draw(b)) do s = s + d.alpha end return s end

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print((ok and "ok    " or "FAIL  ") .. "glow: " .. name .. (ok and "" or "\n      " .. tostring(err)))
end
local function eq(got, want, what)
    if got ~= want then error((what or "result") .. ": got " .. tostring(got) .. ", want " .. tostring(want), 2) end
end
local TIERS = { "bronze", "silver", "gold", "rainbow" }

test("every tier shows, rests and fades out", function()
    for _, tier in ipairs(TIERS) do
        setup()
        local b = button()
        Glow.Show(b, tier); run(3)
        eq(Glow.GetTier(b), tier); assert(lit(b) >= 3, tier .. " is not lit")
        Glow.Hide(b); eq(Glow.GetTier(b), nil)
        run(0.05); assert(lit(b) > 0, tier .. " should fade, not cut")
        run(0.3); eq(lit(b), 0, tier); eq(playing(), 0, tier .. " animations left running")
    end
end)

test("texture files exist and use the real folder name", function()
    setup()
    for _, tier in ipairs(TIERS) do Glow.Show(button(), tier) end
    run(0.5)
    for _, g in ipairs(Mock.groups) do
        for _, t in ipairs({ g.owner, g.owner.mask }) do
            if t.file then
                local name = t.file:match("^Interface\\AddOns\\SomeFolder\\media\\glow\\(%w+%.tga)$")
                assert(name, "bad path " .. t.file)
                local f = assert(io.open("media/glow/" .. name, "rb")); f:close()
                eq(t.snap, false, "pixel snapping")
            end
        end
    end
end)

test("top tier: light arrives once, then it is calm", function()
    setup()
    local b = button()
    Glow.Show(b, "rainbow"); run(0.5)
    assert(lit(b, "ring") == 1 and lit(b, "flash") == 1, "no arrival")
    run(2); eq(lit(b, "ring") + lit(b, "flash"), 0, "arrival leftovers"); eq(lit(b, "shaft"), 1, "only the faint resting shaft")
    eq(lit(b, "nimbus"), 2); eq(lit(b, "rays"), 2)
end)

test("top tier: the halo is drawn above neighbouring icons and their glows", function()
    setup()
    local b, neighbour = button(), button()
    Glow.Show(b, "rainbow"); Glow.Show(neighbour, "gold"); run(3)
    local halo, highest = nil, 0
    for _, g in ipairs(Mock.groups) do
        local tex = g.owner
        if tex.file and tex.file:find("nimbus", 1, true) then halo = tex.parent:GetFrameLevel()
        elseif tex.file then highest = math.max(highest, tex.parent:GetFrameLevel()) end
    end
    assert(halo > highest, "halo at " .. halo .. ", other glows up to " .. highest)
end)

test("refreshes never replay the arrival or restart loops", function()
    setup()
    local b = button()
    Glow.Show(b, "rainbow"); run(3)
    local before = 0
    for _, g in ipairs(Mock.groups) do before = before + (g.plays or 0) end
    for _ = 1, 10 do Glow.Show(b, "rainbow"); run(0.1) end
    local after = 0
    for _, g in ipairs(Mock.groups) do after = after + (g.plays or 0) end
    eq(after, before, "groups played")
    Glow.Hide(b); Glow.Show(b, "rainbow"); eq(lit(b, "nimbus"), 2, "hide + show in one frame"); run(0.5)
    Glow.HideAll(); run(0.25); Glow.Show(b, "rainbow"); run(0.5)
    eq(lit(b, "ring"), 0, "arrival after a quick refresh"); eq(lit(b, "nimbus"), 2)
    Glow.Hide(b); run(2); Glow.Show(b, "rainbow"); run(0.5); eq(lit(b, "ring"), 1, "a later item arrives again")
end)

test("closing a bag stops everything; reopening fades in without an arrival", function()
    setup()
    local bag = CreateFrame("Frame"); local b = button(36, 36, bag)
    Glow.Show(b, "rainbow"); run(3)
    bag:Hide(); eq(playing(), 0, "running while hidden")
    run(5); bag:Show(); run(0.5)
    eq(lit(b, "ring"), 0); eq(lit(b, "nimbus"), 2)
    bag:Hide(); Glow.Hide(b); bag:Show(); eq(lit(b), 0, "hidden while the bag was closed")
    bag:Hide(); Glow.Show(b, "gold"); eq(playing(), 0); bag:Show(); run(1); assert(lit(b) >= 3)
    Glow.Hide(b); bag:Hide(); bag:Show(); run(0.1); eq(lit(b), 0, "bag closed during the fade-out")
end)

test("tier change swaps the look on a recycled button", function()
    setup()
    local b = button()
    Glow.Show(b, "rainbow"); run(1); Glow.Show(b, "silver"); run(1)
    eq(Glow.GetTier(b), "silver"); eq(lit(b, "moon"), 1)
    eq(lit(b, "nimbus") + lit(b, "rays") + lit(b, "ring"), 0, "top tier leftovers")
    Glow.Show(b, "nonsense"); eq(Glow.GetTier(b), "rainbow")
end)

test("arrivals are staggered and only a few top ones run together", function()
    setup()
    local list = {}
    for i = 1, 8 do list[i] = button(); Glow.Show(list[i], "rainbow") end
    assert(lit(list[1]) >= 0 and lit(list[3], "shaft") == 0)
    run(0.65)
    local rings = 0
    for _, b in ipairs(list) do rings = rings + lit(b, "ring") end
    eq(rings, 3)
    run(1.5)
    for i, b in ipairs(list) do eq(lit(b, "nimbus"), 2, "icon " .. i) end
end)

test("options: switches, size, intensity and class colour", function()
    setup()
    local b = button()
    Glow.Show(b, "gold"); run(3)
    local full = light(b)
    Glow.SetStyle({ intensity = 0.4 }); assert(light(b) < full * 0.6, "intensity")
    Glow.SetStyle({ fill = false, sparkles = false }); run(1); eq(lit(b), 1, "bloom only"); eq(lit(b, "halo"), 1)
    Glow.SetStyle({ size = 0 }); eq(lit(b), 0, "size 0")
    Glow.SetStyle({ size = 99, speed = 99, topStyle = "rainbow", fill = true, sparkles = true, bloom = true })
    local s = Glow.GetStyle(); eq(s.size, 16); eq(s.speed, 3); eq(s.topStyle, "divine")
    run(1); assert(lit(b, "rim") == 1 and lit(b, "halo") == 1, "layers come back")
    local r = Glow.GetTopColor(); eq(r, 1)
    Glow.SetStyle({ topStyle = "class" }); r = Glow.GetTopColor(); assert(r < 0.65 and r > 0.5, "clearly mage blue")
end)

test("sizes: not laid out yet, then measured; wide quest buttons light only the icon", function()
    setup()
    local b = button(0, 0)
    Glow.Show(b, "silver"); run(1); assert(lit(b) >= 2)
    b:SetSize(72, 72)
    for _, d in ipairs(Mock.Draw(b)) do if d.file:find("rim.tga", 1, true) then assert(math.abs(d.w - 72 * 128 / 112) < 0.01) end end
    local q = button(147, 41)
    Glow.Show(q, "silver"); run(1)
    for _, d in ipairs(Mock.Draw(q)) do assert(d.x < -50 and d.w < 90, "spills onto the name") end
    local r = button(147, 41); r.icon = CreateFrame("Frame"); r.icon:SetSize(39, 39)
    eq(Glow.GetIconRegion(r), r.icon); Glow.Show(r, "gold"); run(1)
end)

test("older clients: missing animation extras never error", function()
    for _, missing in ipairs({ { "SetSmoothing", "SetToFinalAlpha", "SetAnimationSpeedMultiplier", "SetScaleFrom", "SetScaleTo" },
        { "CreateMaskTexture", "AddMaskTexture", "SetSnapToPixelGrid", "SetTexelSnappingBias" } }) do
        setup(missing)
        if #missing == 5 then C_Timer = nil end
        for _, tier in ipairs(TIERS) do
            local b = button(); Glow.Show(b, tier); run(3); assert(lit(b) >= 2, tier); Glow.Hide(b); run(0.5); eq(lit(b), 0)
        end
    end
end)

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then error("tests failed", 0) end
