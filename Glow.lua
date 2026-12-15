local addonName, ns = ...

-- RainbowUpgrade: Glow.lua
-- Icon-only glows (anchored to the item icon, not the whole button). Each glow = tinted fill over the entire icon + a soft rim
-- + an outer bloom past the edges, animated by one shared OnUpdate driver.
--   bronze  : subtle copper breath
--   silver  : silver fill, periodic diagonal glint
--   gold    : gold fill, strong bloom, glint + twinkle sparkles, small pop-in
--   rainbow : TOP tier. Style "class" (player class colour) or "rainbow"
--             (whole icon cycles through hues). Strongest bloom, fast glint,
--             lots of sparkles, big pop-in burst.

local Glow = {}
ns.Glow = Glow

local floor, sin, cos, pi, random = math.floor, math.sin, math.cos, math.pi, math.random
local GetTime = GetTime

---------------------------------------------------------------------------
-- User settings (Glow.SetStyle)
---------------------------------------------------------------------------
local style = {
    topStyle  = "class", -- "class" | "rainbow"
    intensity = 0.9,     -- 0..1 overall alpha
    speed     = 1,       -- 0.25..3 animation speed
    fill      = true,    -- whole-icon fill
    bloom     = true,    -- outer glow
    sparkles  = true,
    size      = 6,       -- 0..16 px bloom reach past a 36px icon (scales with icon size)
}

---------------------------------------------------------------------------
-- Per-tier tuning
--   color       tint (top tier ignores it; uses class/rainbow colour)
--   fill        alpha of the flat tint over the whole icon
--   rim         alpha of the soft square highlight over the icon
--   bloom       alpha of the outer glow;  bloomScale = its size multiplier
--   breathRate  breaths/sec;  breathDepth = how deep (0 = steady)
--   glint       glint alpha (0 = none);  glintPeriod = sec between sweeps
--   sparkles    max simultaneous sparkles;  sparkleGap = max sec between pops
--   burst       pop-in burst strength when the glow appears (0 = none)
---------------------------------------------------------------------------
local TIERS = {
    bronze = {
        color = { 0.85, 0.52, 0.25 },
        fill = 0.16, rim = 0.35, bloom = 0.30, bloomScale = 0.85,
        breathRate = 0.35, breathDepth = 0.45,
        glint = 0, glintPeriod = 0,
        sparkles = 0, sparkleGap = 0,
        burst = 0,
    },
    silver = {
        color = { 0.80, 0.86, 1.00 },
        fill = 0.22, rim = 0.50, bloom = 0.45, bloomScale = 0.95,
        breathRate = 0.45, breathDepth = 0.35,
        glint = 0.75, glintPeriod = 4.0,
        sparkles = 0, sparkleGap = 0,
        burst = 0,
    },
    gold = {
        color = { 1.00, 0.78, 0.18 },
        fill = 0.30, rim = 0.65, bloom = 0.75, bloomScale = 1.10,
        breathRate = 0.60, breathDepth = 0.30,
        glint = 1.00, glintPeriod = 3.0,
        sparkles = 3, sparkleGap = 1.4,
        burst = 0.6,
    },
    rainbow = {
        top = true,
        fill = 0.38, rim = 0.85, bloom = 1.00, bloomScale = 1.30,
        breathRate = 0.80, breathDepth = 0.35,
        glint = 1.00, glintPeriod = 2.2,
        sparkles = 5, sparkleGap = 0.7,
        burst = 1.0,
    },
}
Glow.TIERS = TIERS

local FLAT_TEX   = "Interface\\Buttons\\WHITE8X8"
local RIM_TEX    = "Interface\\Buttons\\ButtonHilight-Square"
local BLOOM_TEX  = "Interface\\Buttons\\UI-ActionButton-Border"
local GLINT_TEX  = "Interface\\CastingBar\\UI-CastingBar-Spark"
local STAR_TEX   = "Interface\\Cooldown\\star4"
local BLOOM_SCALE = 1.45        -- border texture's glow sits inside a larger square
local MAX_SPARKS = 6
local GLINT_TIME = 0.7          -- seconds one sweep takes
local GLINT_SLOPE = 0.9         -- texcoord stretch -> band width
local BURST_TIME = 0.55
local HUE_RATE = 0.15           -- rainbow revolutions per second
local REBURST_GAP = 1           -- re-show within this many sec of hide = refresh, no burst
local UPDATE_INTERVAL = 1 / 30  -- ~30fps cap
local REF_ICON = 36             -- style.size is tuned for a 36px icon
local MAX_REACH = 0.25          -- bloom never extends more than 25% of icon width past an edge
local WIDE_RATIO = 1.3          -- button wider than this * height = "icon + name" button

---------------------------------------------------------------------------
-- Colour helpers
---------------------------------------------------------------------------
local function HSVtoRGB(h, s, v)
    h = (h % 1) * 6
    local i = floor(h)
    local f = h - i
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    if i == 0 then return v, t, p
    elseif i == 1 then return q, v, p
    elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v
    elseif i == 4 then return t, p, v
    else return v, p, q end
end

local classR, classG, classB
local function ClassColor()
    if not classR then
        local _, class = UnitClass("player")
        local c
        if class then
            c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class])
                or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
            if not c and C_ClassColor and C_ClassColor.GetClassColor then
                c = C_ClassColor.GetClassColor(class)
            end
        end
        if not c then return 1, 0.5, 1 end      -- not known yet; don't cache
        classR, classG, classB = c.r, c.g, c.b
    end
    return classR, classG, classB
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local glows  = {}   -- [button] = glowFrame
local active = {}   -- [glowFrame] = true
local numActive = 0
local clock = 0     -- animation clock (advances at style.speed)

local function TopColor(t)
    if style.topStyle == "rainbow" then return HSVtoRGB(t * HUE_RATE, 0.85, 1) end
    return ClassColor()
end

local function TierColor(cfg, t)
    if cfg.top then return TopColor(t) end
    local c = cfg.color
    return c[1], c[2], c[3]
end

-- Rotate a texture's image about its centre via texcoords (works everywhere)
local function RotateTex(tex, a)
    local c, s = cos(a) * 0.5, sin(a) * 0.5
    -- corners UL, LL, UR, LR in (-.5..+.5) space, rotated
    tex:SetTexCoord(0.5 - c + s, 0.5 - s - c,
                    0.5 - c - s, 0.5 - s + c,
                    0.5 + c + s, 0.5 + s - c,
                    0.5 + c - s, 0.5 + s + c)
end

-- Diagonal glint band at u+v == pos (u,v in 0..1 across the icon). The spark
-- texture's vertical line is mapped onto the diagonal through texcoords, so it
-- is naturally clipped to the icon square.
local function GlintCoords(tex, pos)
    local k = GLINT_SLOPE                   -- u = 0.5 + (x + y - pos) * k (no per-frame closure)
    local base = 0.5 - pos * k
    tex:SetTexCoord(base, 0.5,              -- UL
                    base + k, 0.0,          -- LL
                    base + k, 1.0,          -- UR
                    base + 2 * k, 0.5)      -- LR
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
-- Find the item icon texture inside a button (quest reward buttons are wide:
-- icon on the left + name frame to the right; we only want the icon).
local ICON_KEYS = { "icon", "Icon", "IconTexture", "iconTexture" }
local function IsRegion(r)
    return type(r) == "table" and type(r.GetWidth) == "function" and type(r.GetObjectType) == "function"
end

local function GetIconRegion(button)
    for i = 1, #ICON_KEYS do
        local r = button[ICON_KEYS[i]]
        if IsRegion(r) then return r end
    end
    local name = button.GetName and button:GetName()
    if name then
        local r = _G[name .. "IconTexture"]
        if IsRegion(r) then return r end
        r = _G[name .. "Icon"]
        if IsRegion(r) then return r end
    end
end
Glow.GetIconRegion = GetIconRegion

-- Anchor the glow over the icon (explicit region > found icon > button,
-- squared to the left side if the button is a wide "icon + name" button).
local function Anchor(f, button, region)
    region = IsRegion(region) and region or GetIconRegion(button)
    f:ClearAllPoints()
    if region then
        f:SetPoint("TOPLEFT", region, "TOPLEFT")
        f:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
    else
        local w, h = button:GetWidth() or 0, button:GetHeight() or 0
        if h > 0 and w > h * WIDE_RATIO then
            f:SetPoint("TOPLEFT", button, "TOPLEFT")
            f:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT")
            f:SetWidth(h)
        else
            f:SetAllPoints(button)
        end
    end
    -- stay above the icon (and above the region's frame, if it is a frame)
    local lvl = button:GetFrameLevel() or 0
    if region and region.GetFrameLevel then
        lvl = math.max(lvl, region:GetFrameLevel() or 0)
    end
    f:SetFrameLevel(lvl + 10)
end

local function Layout(f)
    local w, h = f:GetWidth(), f:GetHeight()
    if not w or w <= 0 then
        -- icon not laid out yet: size the bloom from a fallback so it is visible now;
        -- OnSizeChanged / the driver re-measures once the icon has a real size
        f.measured = false
        w, h = f.w or REF_ICON, f.h or REF_ICON
    else
        f.measured = true
        f.w, f.h = w, (h and h > 0) and h or w
    end
    -- visible glow = icon + reach on each side (reach scales with icon, capped)
    local reach = style.size * w / REF_ICON
    local visible = (w + 2 * reach) * f.cfg.bloomScale
    local maxV = w * (1 + 2 * MAX_REACH)
    if visible > maxV then visible = maxV elseif visible < w then visible = w end
    local b = visible * BLOOM_SCALE
    f.bloom:SetSize(b, b)
end

local function ApplyToggles(f)
    f.fill:SetShown(style.fill)
    f.rim:SetShown(style.fill)
    f.bloom:SetShown(style.bloom)
    if not style.sparkles then
        for i = 1, #f.sparks do f.sparks[i].tex:Hide() end
    end
end

local function SeedSparks(f, t)
    local gap = f.cfg.sparkleGap
    for i = 1, #f.sparks do
        f.sparks[i].t0 = t + random() * (gap > 0 and gap or 1)
        f.sparks[i].dur = 0
        f.sparks[i].tex:Hide()
    end
end

---------------------------------------------------------------------------
-- Paint one glow at animation time t
---------------------------------------------------------------------------
local function Paint(f, t)
    local cfg = f.cfg
    local A = style.intensity
    local r, g, b = TierColor(cfg, t)
    local w = f.w or REF_ICON
    local h = f.h or w

    local breath = 1 - cfg.breathDepth * (0.5 - 0.5 * sin(t * cfg.breathRate * 2 * pi))

    -- glint sweep
    local boost = 0
    if cfg.glint > 0 then
        local gt = (t + f.seed * cfg.glintPeriod) % cfg.glintPeriod
        if gt < GLINT_TIME then
            local p = gt / GLINT_TIME
            boost = sin(p * pi)
            GlintCoords(f.glint, -0.25 + 2.5 * p)
            f.glint:SetVertexColor(0.6 + 0.4 * r, 0.6 + 0.4 * g, 0.6 + 0.4 * b, A * cfg.glint)
            f.glint:Show()
        else
            f.glint:Hide()
        end
    else
        f.glint:Hide()
    end

    if style.fill then
        local lift = 1 + 0.5 * boost
        f.fill:SetVertexColor(r, g, b, A * cfg.fill * breath * lift)
        f.rim:SetVertexColor(r, g, b, A * cfg.rim * breath * lift)
    end
    if style.bloom then
        f.bloom:SetVertexColor(r, g, b, A * cfg.bloom * breath)
    end

    -- twinkle sparkles
    local n = style.sparkles and cfg.sparkles or 0
    for i = 1, MAX_SPARKS do
        local s = f.sparks[i]
        if not s then break end
        local tex = s.tex
        if i > n then
            tex:Hide()
        elseif t < s.t0 then
            tex:Hide()
        else
            local life = s.dur > 0 and (t - s.t0) / s.dur or 1
            if life >= 1 then   -- respawn later at a new random spot
                s.t0 = t + random() * cfg.sparkleGap
                s.dur = 0.45 + random() * 0.45
                local m = (w < h and w or h)
                s.max = m * (0.25 + random() * 0.2)
                s.rot = random() * pi
                local half = (s.max + 1) / 2   -- keep the whole star inside the icon
                tex:ClearAllPoints()
                tex:SetPoint("CENTER", f, "TOPLEFT", half + random() * (w - 2 * half), -(half + random() * (h - 2 * half)))
                tex:Hide()
            else
                local k = sin(life * pi)
                local sz = s.max * k + 1
                tex:SetSize(sz, sz)
                RotateTex(tex, s.rot + life * 2)
                tex:SetVertexColor(0.5 + 0.5 * r, 0.5 + 0.5 * g, 0.5 + 0.5 * b, A * k)
                tex:Show()
            end
        end
    end

    -- pop-in burst
    if f.burstT then
        local p = (t - f.burstT) / BURST_TIME
        if p >= 1 or p < 0 or cfg.burst <= 0 then
            f.burstT = nil
            f.ring:Hide()
            f.flash:Hide()
        else
            local fade = (1 - p) * (1 - p)
            local rs = w * BLOOM_SCALE * (1 + 2 * MAX_REACH * p)   -- ring stays within bloom reach
            f.ring:SetSize(rs, rs)
            f.ring:SetVertexColor(r, g, b, A * cfg.burst * fade)
            f.ring:Show()
            local fs = w * (0.6 + 0.5 * p)
            f.flash:SetSize(fs, fs)
            RotateTex(f.flash, p * 1.5)
            f.flash:SetVertexColor(0.7 + 0.3 * r, 0.7 + 0.3 * g, 0.7 + 0.3 * b, A * cfg.burst * fade)
            f.flash:Show()
        end
    end
end

---------------------------------------------------------------------------
-- Shared driver (one OnUpdate; stops when nothing visible)
---------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:Hide()
local elapsedAcc = 0
local StopDriver

local function DriverOnUpdate(_, elapsed)
    elapsedAcc = elapsedAcc + elapsed
    if elapsedAcc < UPDATE_INTERVAL then return end
    clock = clock + elapsedAcc * style.speed
    elapsedAcc = 0
    local any = false
    for f in pairs(active) do
        if f:IsVisible() then
            if not f.measured then Layout(f) end
            Paint(f, clock); any = true
        end
    end
    if not any then StopDriver() end   -- bags closed; OnShow restarts
end

local function StartDriver()
    if not driver:IsShown() then
        elapsedAcc = 0
        driver:SetScript("OnUpdate", DriverOnUpdate)
        driver:Show()
    end
end

function StopDriver()
    driver:SetScript("OnUpdate", nil)
    driver:Hide()
end

---------------------------------------------------------------------------
-- Creation
---------------------------------------------------------------------------
local function NewTex(f, path, sub, wrap)
    local tex = f:CreateTexture(nil, "OVERLAY", nil, sub)
    if wrap then
        tex:SetTexture(path, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    else
        tex:SetTexture(path)
    end
    tex:SetBlendMode("ADD")
    return tex
end

local function Create(button)
    local f = CreateFrame("Frame", nil, button)
    f:EnableMouse(false)
    f:Hide()
    f.cfg = TIERS.rainbow
    f.seed = random()

    f.bloom = NewTex(f, BLOOM_TEX, 1)
    f.bloom:SetPoint("CENTER")

    f.fill = NewTex(f, FLAT_TEX, 2)
    f.fill:SetAllPoints(f)

    f.rim = NewTex(f, RIM_TEX, 3)
    f.rim:SetAllPoints(f)

    f.glint = NewTex(f, GLINT_TEX, 4, true)
    f.glint:SetAllPoints(f)
    f.glint:Hide()

    f.sparks = {}
    for i = 1, MAX_SPARKS do
        local tex = NewTex(f, STAR_TEX, 5, true)
        tex:SetPoint("CENTER")
        tex:Hide()
        f.sparks[i] = { tex = tex, t0 = 0, dur = 0, max = 0, rot = 0 }
    end

    f.ring = NewTex(f, BLOOM_TEX, 6)
    f.ring:SetPoint("CENTER")
    f.ring:Hide()
    f.flash = NewTex(f, STAR_TEX, 7, true)
    f.flash:SetPoint("CENTER")
    f.flash:Hide()

    f:SetScript("OnSizeChanged", Layout)
    f:SetScript("OnShow", function(self)   -- bag reopened: pop again
        if active[self] then
            if self.cfg.burst > 0 then self.burstT = clock end
            StartDriver()
        end
    end)
    glows[button] = f
    return f
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
-- tier: "bronze" | "silver" | "gold" | "rainbow" (nil/unknown -> "rainbow")
-- region (optional): exact icon texture/frame to cover; otherwise auto-detected
function Glow.Show(button, tier, region)
    if not button then return end
    local f = glows[button] or Create(button)
    tier = TIERS[tier] and tier or "rainbow"
    local cfg = TIERS[tier]
    local fresh = not active[f] and not (f.prevTier == tier and f.hiddenAt
        and GetTime() - f.hiddenAt < REBURST_GAP)
    local changed = f.tier ~= tier
    f.tier, f.cfg = tier, cfg
    Anchor(f, button, region)   -- re-resolve every Show: buttons get recycled
    Layout(f)
    ApplyToggles(f)
    if fresh or changed then
        SeedSparks(f, clock)
        if cfg.burst > 0 then f.burstT = clock end
    end
    -- Show before marking active so OnShow doesn't re-burst (burst decided above)
    f:Show()
    if not active[f] then
        active[f] = true
        numActive = numActive + 1
    end
    Paint(f, clock)
    StartDriver()
end

function Glow.Hide(button)
    local f = button and glows[button]
    if not f then return end
    f:Hide()
    if active[f] then
        active[f] = nil
        f.prevTier, f.hiddenAt = f.tier, GetTime()
        numActive = numActive - 1
        if numActive <= 0 then
            numActive = 0
            StopDriver()
        end
    end
end

function Glow.HideAll()
    local now = GetTime()
    for _, f in pairs(glows) do
        if active[f] then f.prevTier, f.hiddenAt = f.tier, now end
        f:Hide()
    end
    wipe(active)
    numActive = 0
    StopDriver()
end

function Glow.GetTier(button)
    local f = button and glows[button]
    return f and active[f] and f.tier or nil
end

local function Clamp(v, lo, hi) return v < lo and lo or (v > hi and hi or v) end

-- opts: any of topStyle, intensity, speed, fill, bloom, sparkles, size
function Glow.SetStyle(opts)
    if type(opts) ~= "table" then return end
    for k, v in pairs(opts) do
        if style[k] ~= nil and type(v) == type(style[k]) then style[k] = v end
    end
    if style.topStyle ~= "rainbow" then style.topStyle = "class" end
    style.intensity = Clamp(style.intensity, 0, 1)
    style.speed     = Clamp(style.speed, 0.25, 3)
    style.size      = Clamp(style.size, 0, 16)
    for _, f in pairs(glows) do
        Layout(f)
        ApplyToggles(f)
        if active[f] then Paint(f, clock) end
    end
end

function Glow.GetStyle()
    local copy = {}
    for k, v in pairs(style) do copy[k] = v end
    return copy
end

-- r, g, b of the current top-tier style (class colour or current rainbow hue)
function Glow.GetTopColor()
    return TopColor(clock)
end

Glow.HSVtoRGB = HSVtoRGB
