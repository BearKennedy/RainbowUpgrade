local addonName, ns = ...

-- Options panel: Esc > Options > AddOns > RainbowUpgrade (or /rgu config).
-- Plain canvas frame built from stock templates; nothing Blizzard-owned is modified.

local PREFIX = "RainbowUpgradeOptions"
local panel = CreateFrame("Frame", PREFIX .. "Panel")
panel.name = "RainbowUpgrade"
panel:Hide()

local refreshing = false        -- suppress OnValueChanged/OnClick side effects while syncing widgets
local widgets = {}              -- every control with a :Refresh(db) method
local previews = {}

local function DB() return RainbowUpgradeDB end

local function HasTemplate(t)
    if C_XMLUtil and C_XMLUtil.GetTemplateInfo then
        return C_XMLUtil.GetTemplateInfo(t) ~= nil
    end
    return true
end

-- CreateFrame with a template, falling back through alternatives, then to no template
local function MakeFrame(ftype, name, parent, ...)
    for i = 1, select("#", ...) do
        local t = select(i, ...)
        if HasTemplate(t) then
            local ok, f = pcall(CreateFrame, ftype, name, parent, t)
            if ok and f then return f, t end
        end
    end
    return CreateFrame(ftype, name, parent), nil
end

-- Preview -------------------------------------------------------------------

local PREVIEW = {
    { tier = "bronze",  label = "Bronze", icon = "Interface\\Icons\\INV_Sword_04" },
    { tier = "silver",  label = "Silver", icon = "Interface\\Icons\\INV_Chest_Chain_05" },
    { tier = "gold",    label = "Gold",   icon = "Interface\\Icons\\INV_Helmet_03" },
    { tier = "rainbow", label = "Top",    icon = "Interface\\Icons\\INV_Staff_13" },
}

local function ShowPreviews()
    if not (ns.Glow and ns.Glow.Show) or not panel:IsVisible() then return end
    for _, b in ipairs(previews) do pcall(ns.Glow.Show, b, b.tier) end
end

local function HidePreviews()
    if not (ns.Glow and ns.Glow.Hide) then return end
    for _, b in ipairs(previews) do pcall(ns.Glow.Hide, b) end
end

-- Change handlers -----------------------------------------------------------

local function GlowChanged()
    if ns.ApplyGlowStyle then ns.ApplyGlowStyle() end
    ShowPreviews()
    ns.RequestRefresh()
end

local function AreaChanged()
    ns.HideAllGlows()
    ShowPreviews()
    ns.RequestRefresh()
end

-- Widget builders -------------------------------------------------------------

local function Label(text, font, x, y)
    local fs = panel:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

local cbCount = 0
-- get(db) -> bool, set(db, bool)
local function CheckBox(text, x, y, get, set, onChange)
    cbCount = cbCount + 1
    local name = PREFIX .. "Check" .. cbCount
    local cb = MakeFrame("CheckButton", name, panel, "InterfaceOptionsCheckButtonTemplate", "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x, y)
    if cb:GetWidth() == 0 then cb:SetSize(26, 26) end
    local fs = cb.Text or cb.text or _G[name .. "Text"]
    if not fs then
        fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    end
    fs:SetText(text)
    cb:SetScript("OnClick", function(self)
        if refreshing or not DB() then return end
        set(DB(), self:GetChecked() and true or false)
        onChange()
    end)
    function cb:Refresh(db) self:SetChecked(get(db) and true or false) end
    widgets[#widgets + 1] = cb
    return cb
end

local slCount = 0
local function Slider(text, x, y, minV, maxV, step, key, fmt)
    slCount = slCount + 1
    local name = PREFIX .. "Slider" .. slCount
    local s, tmpl = MakeFrame("Slider", name, panel, "OptionsSliderTemplate")
    if not tmpl then
        -- Minimal hand-built slider
        s:SetOrientation("HORIZONTAL")
        s:SetHeight(17)
        s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        local bg = s:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(0, 0, 0, 0.5)
        bg:SetPoint("LEFT"); bg:SetPoint("RIGHT"); bg:SetHeight(6)
        s:EnableMouse(true)
    end
    s:SetPoint("TOPLEFT", x, y)
    s:SetWidth(220)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end

    local title = _G[name .. "Text"] or s.Text
    if not title then
        title = s:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        title:SetPoint("BOTTOM", s, "TOP", 0, 2)
    end
    local low, high = _G[name .. "Low"] or s.Low, _G[name .. "High"] or s.High
    if low then low:SetText(fmt:format(minV)) end
    if high then high:SetText(fmt:format(maxV)) end

    local function SetTitle(v) title:SetText(("%s: " .. fmt):format(text, v)) end

    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor((v - minV) / step + 0.5) * step + minV   -- snap (old clients ignore ObeyStepOnDrag)
        SetTitle(v)
        if refreshing or not DB() then return end
        if DB().glow[key] ~= v then
            DB().glow[key] = v
            GlowChanged()
        end
    end)
    function s:Refresh(db)
        local v = tonumber(db.glow[key]) or ns.defaults.glow[key]
        self:SetValue(v)
        SetTitle(v)
    end
    widgets[#widgets + 1] = s
    return s
end

local function Button(name, text, width, x, y, onClick)
    local b = MakeFrame("Button", PREFIX .. name, panel, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Layout ----------------------------------------------------------------------

local function Build()
    local title = Label("|cffff80ffRainbow|r|cff80ffffUpgrade|r", "GameFontNormalLarge", 16, -16)
    Label("Customise how gear upgrades glow. Changes apply instantly.", "GameFontHighlightSmall", 16, -40)

    -- Left column: enable + areas
    local L = 16
    CheckBox("Enable RainbowUpgrade", L, -64,
        function(db) return db.enabled end, function(db, v) db.enabled = v end, AreaChanged)
    local areas = { { "bags", "Bags (incl. Baganator)" }, { "quests", "Quest rewards" }, { "auction", "Auction House" }, { "merchant", "Merchants" },
                    { "loot", "Loot window & rolls" }, { "tooltip", "Tooltip upgrade line" } }
    for i, a in ipairs(areas) do
        local key = a[1]
        CheckBox(a[2], L + 20, -64 - i * 26,
            function(db) return db[key] ~= false end, function(db, v) db[key] = v end, AreaChanged)
    end

    Label("Glow effects", "GameFontNormal", L, -252)
    local effects = { { "fill", "Icon fill" }, { "bloom", "Outer bloom" }, { "sparkles", "Sparkles" } }
    for i, e in ipairs(effects) do
        local key = e[1]
        CheckBox(e[2], L, -246 - i * 26,
            function(db) return db.glow[key] end, function(db, v) db.glow[key] = v end, GlowChanged)
    end

    -- Right column: top style + sliders
    local R = 320
    Label("Top tier style", "GameFontNormal", R, -64)
    local styleBtn = Button("TopStyle", "", 180, R, -82, nil)
    local function StyleText(v) return v == "class" and "Class colour" or "Divine" end
    styleBtn:SetScript("OnClick", function(self)
        local db = DB(); if not db then return end
        db.glow.topStyle = (db.glow.topStyle == "class") and "divine" or "class"
        self:SetText(StyleText(db.glow.topStyle))
        GlowChanged()
        ns.Glow.Replay(previews[#previews]) -- show the new look on the Top icon
    end)
    function styleBtn:Refresh(db) self:SetText(StyleText(db.glow.topStyle)) end
    widgets[#widgets + 1] = styleBtn

    Slider("Intensity", R, -136, 0.1, 1, 0.05, "intensity", "%.2f")
    Slider("Animation speed", R, -186, 0.25, 3, 0.25, "speed", "%.2f")
    Slider("Bloom size", R, -236, 0, 16, 1, "size", "%d")

    CheckBox("Sound when an upgrade drops", R, -284,
        function(db) return db.sound ~= false end, function(db, v) db.sound = v end, function() end)
    for i, p in ipairs(PREVIEW) do
        local y = -290 - i * 26
        Label(p.label, "GameFontHighlight", R + 10, y - 5)
        local pick = Button("Sound" .. i, "", 150, R + 60, y, function(self, mouse)
            local db = DB(); if not db then return end
            local list, _, at = ns.SOUNDS[p.tier], ns.GetTierSound(p.tier)
            at = (at - 1 + (mouse == "RightButton" and -1 or 1)) % #list + 1
            db.sounds[p.tier] = list[at].id
            self:Refresh()
            ns.PlayTierSound(p.tier)
        end)
        pick:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        pick:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Left click: next sound")
            GameTooltip:AddLine("Right click: previous sound")
            GameTooltip:Show()
        end)
        pick:SetScript("OnLeave", function() GameTooltip:Hide() end)
        function pick:Refresh() self:SetText((ns.GetTierSound(p.tier)).name) end
        widgets[#widgets + 1] = pick
        Button("SoundTest" .. i, "Test", 50, R + 214, y, function() ns.PlayTierSound(p.tier) end)
    end

    -- Preview row
    Label("Preview (click to replay)", "GameFontNormal", L, -362)
    for i, p in ipairs(PREVIEW) do
        local name = PREFIX .. "Preview" .. i
        local b = MakeFrame("Button", name, panel, "ItemButtonTemplate")
        b:SetSize(37, 37)
        b:SetPoint("TOPLEFT", L + 10 + (i - 1) * 80, -388)
        local icon = b.icon or b.Icon or _G[name .. "IconTexture"]
        if not icon then
            icon = b:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints()
        end
        icon:SetTexture(p.icon)
        icon:Show()
        b.tier = p.tier
        local lbl = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        lbl:SetPoint("TOP", b, "BOTTOM", 0, -4)
        lbl:SetText(p.label)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(p.label .. " upgrade")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            ns.PlayTierSound(self.tier)
            ns.Glow.Replay(self)
        end)
        previews[#previews + 1] = b
    end

    Button("Reset", "Reset to defaults", 160, L, -472, function() panel.ResetDefaults() end)
    return title
end

function panel.Refresh()
    local db = DB(); if not db then return end
    if ns.MergeDefaults then ns.MergeDefaults(db, ns.defaults) end
    refreshing = true
    for _, w in ipairs(widgets) do pcall(w.Refresh, w, db) end
    refreshing = false
end

function panel.ResetDefaults()
    local db = DB(); if not db then return end
    for k, v in pairs(ns.defaults) do
        if type(v) ~= "table" then db[k] = v end
    end
    db.glow, db.sounds = {}, {}
    ns.MergeDefaults(db, ns.defaults)
    panel.Refresh()
    ns.HideAllGlows()
    GlowChanged()
end

Build()

panel:SetScript("OnShow", function()
    panel.Refresh()
    ShowPreviews()
end)
panel:SetScript("OnHide", HidePreviews)

-- Settings framework callbacks (no-ops: every change is applied live)
panel.OnCommit  = function() end
panel.OnRefresh = function() panel.Refresh() end
panel.OnDefault = function() panel.ResetDefaults() end
-- Legacy InterfaceOptions callbacks
panel.okay, panel.cancel = panel.OnCommit, panel.OnCommit
panel.default, panel.refresh = panel.OnDefault, panel.OnRefresh

-- Registration ----------------------------------------------------------------

local category
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
end

function ns.OpenOptions()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("options can't be opened in combat.")
        return
    end
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category.ID or (category.GetID and category:GetID()))
    elseif InterfaceOptionsFrame_OpenToCategory then
        -- Called twice: the first call can land on the wrong page in old clients
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end
