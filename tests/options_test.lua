-- Clicks through the options panel with stub widgets.
local buttons, shown, replayed, played = {}, {}, {}, {}
local function widget(name)
    local w = { scripts = {} }
    if name then buttons[name] = w end
    function w:SetScript(k, fn) self.scripts[k] = fn end
    function w:SetText(t) self.text = t end
    function w:GetWidth() return 26 end
    function w:IsVisible() return true end
    function w:CreateFontString() return widget() end
    function w:CreateTexture() return widget() end
    return setmetatable(w, { __index = function(_, k) if k:match("^[A-Z]%l+%u") or k == "Hide" or k == "Show" then return function() end end end })
end
CreateFrame = function(_, name) return widget(name) end
GameTooltip, Settings, C_XMLUtil = widget(), nil, nil

RainbowUpgradeDB = { glow = { topStyle = "divine" }, sounds = {} }
local style
local ns = { defaults = { glow = {} }, RequestRefresh = function() end, HideAllGlows = function() end,
    ApplyGlowStyle = function() style = RainbowUpgradeDB.glow.topStyle end,
    SOUNDS = {}, PlayTierSound = function(t) played[#played + 1] = t end,
    Glow = { Show = function(b, t) shown[b] = t end, Hide = function() end, Replay = function(b) replayed[#replayed + 1] = b.tier end } }
for _, t in ipairs({ "bronze", "silver", "gold", "rainbow" }) do ns.SOUNDS[t] = { { id = 1, name = "A" }, { id = 2, name = "B" } } end
ns.GetTierSound = function(t)
    for i, s in ipairs(ns.SOUNDS[t]) do if s.id == RainbowUpgradeDB.sounds[t] then return s, i end end
    return ns.SOUNDS[t][1], 1
end
assert(loadfile("Options.lua"))("RainbowUpgrade", ns)

local function click(name, mouse) local b = buttons["RainbowUpgradeOptions" .. name]; b.scripts.OnClick(b, mouse or "LeftButton"); return b end
assert(click("TopStyle").text == "Class colour" and style == "class", "first click: class colour")
assert(replayed[1] == "rainbow", "the Top preview replays")
assert(click("TopStyle").text == "Divine" and style == "divine", "second click: divine")
assert(click("Sound3").text == "B" and RainbowUpgradeDB.sounds.gold == 2 and played[1] == "gold", "next sound")
assert(click("Sound3", "RightButton").text == "A", "previous sound")
click("SoundTest4"); assert(played[#played] == "rainbow", "test button")
click("Preview2"); assert(played[#played] == "silver" and replayed[#replayed] == "silver", "preview click")
print("ok    options: style button, sound choices, test buttons and previews")
