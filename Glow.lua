local addonName, ns = ...

-- Upgrade glows, drawn over the item icon only. All motion runs in engine AnimationGroups, so it
-- plays at the full frame rate and no Lua runs per frame.
--   bronze  : an ember. Copper rim, a low warmth from beneath.
--   silver  : moonlight. A still, cool rim with one light gliding around it.
--   gold    : warmth. A slow swell of amber and a rare sweep of polished light.
--   rainbow : TOP tier, a gift from above. A shaft of light descends and lands; then it rests
--             under a halo, in soft rays, with a few motes rising.
--             Style "divine" is ivory and pale gold; "class" is lit in your class colour.

local Glow = {}
ns.Glow = Glow

local random, max, min = math.random, math.max, math.min
local GetTime = GetTime

local style = {
    topStyle  = "divine", -- "divine" | "class"
    intensity = 0.9,      -- 0..1 overall alpha
    speed     = 1,        -- 0.25..3 animation speed
    fill      = true,     -- light on the icon itself: rim, moonlight, warmth
    bloom     = true,     -- light around it: outer glow, rays, halo, arrival light
    sparkles  = true,     -- accents: gold's sheen, rising motes
    size      = 6,        -- 0..16 reach of the outer glow
}

---------------------------------------------------------------------------
-- Design. Sizes and offsets are fractions of the icon (1 = icon width), times are seconds.
-- Layer:
--   tex, color, blend ("ADD" unless given), flip (upside down), mirror (left-right)
--   w, h, x, y    size and offset from the icon's centre;  alpha = resting alpha
--   on            the option that switches it: "fill" | "bloom" | "sparkles"
--   grow          follows the "Bloom size" option;  mask = texture it is clipped to
--   turn, tilt    texture anchor points for rotation / scale (default CENTER)
--   loops         groups that repeat (bounce = there and back);  intro = group played once on arrival
--   lead          on arrival the loops start from the beginning (after the intro if there is one)
--   crown         drawn on a frame above neighbouring icons and their glows
--   plain         keeps its colour in the "class" style
--   drift         rising mote: picks a new sideways spot each loop
-- Animation: { kind, from, to, seconds, easing, order, delay }
--   "alpha" from -> to | "spin" degrees | "scale" from -> to | "grow" (vertical scale) | "move" x, y
---------------------------------------------------------------------------
local IVORY, PALE, HALO = { 1.00, 0.97, 0.88 }, { 1.00, 0.87, 0.58 }, { 1.00, 0.78, 0.30 }
local RIM = 128 / 112 -- the rim/mask textures have a margin around the icon

local function Rise(from, to, up, down)
    return { { "alpha", from, to, up, "IN_OUT", 1 }, { "alpha", to, from, down, "IN_OUT", 2 } }
end

local function Mote(x, height, time, peak, color)
    return { tex = "mote", on = "sparkles", color = color, w = 0.42, h = 0.42, x = x, y = -0.30, alpha = 0, drift = true,
        loops = { { { "move", 0, height, time, "OUT", 1 },
            { "alpha", 0, peak, time * 0.3, "OUT", 1 },
            { "alpha", peak, 0, time * 0.5, "IN_OUT", 1, time * 0.5 } } } }
end

local function LandingMote(x, delay)
    return { tex = "mote", on = "sparkles", color = IVORY, w = 0.5, h = 0.5, x = x, y = -0.25, alpha = 0,
        intro = { { "move", x * 0.35, 0.95, 1.1, "OUT", 1, delay }, { "alpha", 0, 1, 0.15, "OUT", 1, delay },
            { "alpha", 1, 0, 0.85, "IN", 1, delay + 0.25 } } }
end

local TIERS = {
    bronze = {
        fade = { 0, 0.35 }, -- arrival: { delay, seconds } for the idle layers to appear
        layers = {
            { tex = "halo", on = "bloom", color = { 0.86, 0.42, 0.16 }, w = 2, h = 2, alpha = 0.2, grow = true,
              loops = { Rise(0.16, 0.30, 2.1, 3.1) } },
            { tex = "rim", on = "fill", blend = "BLEND", color = { 0.74, 0.43, 0.23 }, w = RIM, h = RIM, alpha = 0.75 },
            { tex = "wash", on = "fill", flip = true, color = { 0.95, 0.38, 0.10 }, w = RIM, h = RIM, alpha = 0.2,
              loops = { Rise(0.14, 0.36, 1.7, 2.6) } },
        },
    },
    silver = {
        fade = { 0, 0.3 },
        layers = {
            { tex = "halo", on = "bloom", color = { 0.62, 0.72, 0.92 }, w = 2, h = 2, alpha = 0.26, grow = true },
            { tex = "rim", on = "fill", blend = "BLEND", color = { 0.56, 0.61, 0.70 }, w = RIM, h = RIM, alpha = 0.68 },
            -- the moonlight eases to a stop at the top left, rests, then goes round again
            { tex = "moon", on = "fill", mask = "rimmask", color = { 0.90, 0.95, 1.00 }, w = 1.72, h = 1.72, alpha = 1, lead = true,
              intro = { { "spin", -360, 0, 0.9, "OUT" } },
              loops = { { { "spin", -360, 0, 5.2, "IN_OUT" } } } },
        },
    },
    gold = {
        fade = { 0, 0.4 },
        layers = {
            { tex = "halo", on = "bloom", color = { 1.00, 0.60, 0.12 }, w = 2, h = 2, alpha = 0.6, grow = true,
              intro = { { "scale", 0.85, 1, 0.45, "OUT" } },
              loops = { Rise(0.48, 0.85, 1.4, 2.6) } },
            { tex = "rim", on = "fill", blend = "BLEND", color = { 1.00, 0.77, 0.28 }, w = RIM, h = RIM, alpha = 1 },
            { tex = "rimmask", on = "fill", color = { 1.00, 0.55, 0.10 }, w = RIM, h = RIM, alpha = 0.3,
              loops = { Rise(0.18, 0.42, 1.6, 2.8) } },
            { tex = "sheen", on = "sparkles", mask = "iconmask", color = { 1.00, 0.90, 0.62 }, w = 1.5, h = 1.5, x = -1.35, alpha = 0.7, lead = true,
              loops = { { { "move", 2.7, 0, 1.0, "IN_OUT", 1, 0.1 }, { "move", 0, 0, 5.5, nil, 2 } } } },
            Mote(0.18, 0.75, 4.2, 0.8, { 1.00, 0.80, 0.40 }),
        },
    },
    rainbow = {
        top = true,
        fade = { 0.38, 1.1 },
        layers = {
            { tex = "halo", on = "bloom", color = PALE, w = 2, h = 2, alpha = 0.3, grow = true, loops = { Rise(0.24, 0.40, 2.7, 3.3) } },
            { tex = "rim", on = "fill", blend = "BLEND", color = PALE, w = RIM, h = RIM, alpha = 0.4 },
            { tex = "crest", on = "fill", color = IVORY, w = RIM, h = RIM, alpha = 0.85, loops = { Rise(0.7, 0.95, 2.9, 3.6) } },
            -- the light never quite leaves: a faint column still falls through the halo
            { tex = "shaft", on = "bloom", color = IVORY, w = 1.0, h = 1.5, y = 0.62, alpha = 0.3, loops = { Rise(0.24, 0.40, 3.1, 4.0) } },
            -- two sets of shafts swaying on different clocks: the light shimmers without spinning
            { tex = "rays", on = "bloom", color = IVORY, w = 2, h = 2, y = -0.24, alpha = 0.3, turn = "TOP", tilt = "TOP",
              intro = { { "scale", 0.7, 1, 0.9, "OUT", 1, 0.28 } },
              loops = { Rise(0.26, 0.42, 3.2, 3.9), { bounce = true, { "spin", 7, 0, 5.3, "IN_OUT" } } } },
            { tex = "rays", on = "bloom", mirror = true, color = PALE, w = 2, h = 2, y = -0.24, alpha = 0.2, turn = "TOP", tilt = "TOP",
              loops = { Rise(0.10, 0.30, 2.6, 3.0), { bounce = true, { "spin", -8, 0, 4.1, "IN_OUT" } } } },
            -- the halo floats over the slot above in a packed bag, so it gets a dark outline, a bright
            -- core and its own frame on top of the neighbours
            { tex = "nimbusshade", on = "bloom", blend = "BLEND", crown = true, plain = true, color = { 0.05, 0.02, 0 }, w = 1.02, h = 0.56, y = 0.70, alpha = 0.4,
              intro = { { "scale", 0.55, 1, 0.95, "OUT", 1, 0.38 } } },
            { tex = "nimbus", on = "bloom", blend = "BLEND", crown = true, color = HALO, w = 1.02, h = 0.56, y = 0.70, alpha = 1,
              intro = { { "scale", 0.55, 1, 0.95, "OUT", 1, 0.38 } } },
            { tex = "nimbus", on = "bloom", crown = true, color = HALO, w = 1.02, h = 0.56, y = 0.70, alpha = 0.8, -- its shine
              intro = { { "scale", 0.55, 1, 0.95, "OUT", 1, 0.38 } },
              loops = { Rise(0.6, 1, 2.4, 3.0) } },
            Mote(-0.24, 0.85, 4.6, 0.9, IVORY),
            Mote(0.26, 0.75, 3.7, 0.8, PALE),
        },
        arrival = {
            { tex = "shaft", on = "bloom", color = IVORY, w = 1.7, h = 2.5, y = 0.70, alpha = 0, tilt = "TOP",
              intro = { { "grow", 0.35, 1, 0.3, "IN", 1 }, { "alpha", 0, 0.95, 0.22, "IN", 1 }, { "alpha", 0.95, 0, 1.0, "OUT", 1, 0.42 } } },
            { tex = "flash", on = "bloom", color = IVORY, w = 2.5, h = 2.5, alpha = 0,
              intro = { { "scale", 0.45, 1, 0.8, "OUT", 1, 0.26 }, { "alpha", 0, 0.95, 0.1, "OUT", 1, 0.26 }, { "alpha", 0.95, 0, 0.9, "OUT", 1, 0.38 } } },
            { tex = "ring", on = "bloom", color = PALE, w = 2.3, h = 2.3, alpha = 0,
              intro = { { "scale", 0.4, 1, 1.0, "OUT", 1, 0.3 }, { "alpha", 0, 0.6, 0.12, "OUT", 1, 0.3 }, { "alpha", 0.6, 0, 0.8, "OUT", 1, 0.42 } } },
            LandingMote(-0.30, 0.36), LandingMote(0.06, 0.46), LandingMote(0.32, 0.40),
        },
    },
}
Glow.TIERS = TIERS

local CLASS_TINT = 0.9      -- "class" style: how far the gold light (glow, rim, halo) goes to the class colour
local CLASS_TINT_CORE = 0.55 -- ... and the ivory light (shaft, rays), which stays brighter
local VARY = 0.15           -- every loop runs up to this much faster or slower, so icons never march in step
local FADE_IN = 0.3         -- reopened bags: a plain fade, no arrival
local FADE_OUT = 0.15
local REBURST_GAP = 1       -- shown again within this many seconds = a refresh, not a new item
local STAGGER = 0.06        -- seconds between arrivals when many icons light up at once
local MAX_ARRIVALS = 3      -- top-tier arrivals at the same time; the rest fade in quietly
local ARRIVAL_TIME = 1.5
local REF_ICON, REF_SIZE = 36, 6
local WIDE_RATIO = 1.3      -- button wider than this * height = "icon + name" button

local PATH = "Interface\\AddOns\\" .. addonName .. "\\media\\glow\\"
local KINDS = { alpha = "Alpha", spin = "Rotation", scale = "Scale", grow = "Scale", move = "Translation" }

-- Call a method only if this client has it
local function Try(obj, method, ...)
    if obj[method] then return obj[method](obj, ...) end
end

-- Blizzard's warlock colour is a pale blue-lavender; as light it needs real purple
local GLOW_CLASS_COLORS = { WARLOCK = { r = 0.60, g = 0.20, b = 1.00 } }

local classColor
local function ClassColor()
    if not classColor then
        local _, class = UnitClass("player")
        local c = class and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or GLOW_CLASS_COLORS[class] or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
            or (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class)))
        if not c then return IVORY end -- not known yet; don't cache
        classColor = { c.r, c.g, c.b }
    end
    return classColor
end

local function LayerColor(cfg, c, plain)
    if plain or not (cfg.top and style.topStyle == "class") then return c[1], c[2], c[3] end
    local k, t = ClassColor(), c == IVORY and CLASS_TINT_CORE or CLASS_TINT
    return c[1] + (k[1] - c[1]) * t, c[2] + (k[2] - c[2]) * t, c[3] + (k[3] - c[3]) * t
end

local glows, active = {}, {} -- [button] = frame; [frame] = true while it should glow

---------------------------------------------------------------------------
-- Finding and covering the icon
---------------------------------------------------------------------------
-- Quest reward buttons are wide (icon left, name right); we only want the icon.
local ICON_KEYS = { "icon", "Icon", "IconTexture", "iconTexture" }
local function IsRegion(r)
    return type(r) == "table" and type(r.GetWidth) == "function" and type(r.GetObjectType) == "function"
end

local function GetIconRegion(button)
    for _, key in ipairs(ICON_KEYS) do
        if IsRegion(button[key]) then return button[key] end
    end
    local name = button.GetName and button:GetName()
    if name then
        for _, suffix in ipairs({ "IconTexture", "Icon" }) do
            if IsRegion(_G[name .. suffix]) then return _G[name .. suffix] end
        end
    end
end
Glow.GetIconRegion = GetIconRegion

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
    local lvl = button:GetFrameLevel() or 0
    if region and region.GetFrameLevel then lvl = max(lvl, region:GetFrameLevel() or 0) end
    f:SetFrameLevel(lvl + 10)
end

---------------------------------------------------------------------------
-- Building layers (once per icon and tier, the first time they are needed)
---------------------------------------------------------------------------
local function Smooth(tex) -- let it glide between pixels instead of snapping to them
    Try(tex, "SetSnapToPixelGrid", false)
    Try(tex, "SetTexelSnappingBias", 0)
end

local function NewGroup(tex, def, loop)
    local group = tex:CreateAnimationGroup()
    if loop then group:SetLooping(def.bounce and "BOUNCE" or "REPEAT") end
    group.anims, group.length = {}, 0
    local ends = {}
    for i, a in ipairs(def) do
        local anim = group:CreateAnimation(KINDS[a[1]])
        local order, delay = a[6] or 1, a[7] or 0
        anim:SetOrder(order)
        anim:SetDuration(a[4])
        if delay > 0 then anim:SetStartDelay(delay) end
        if a[5] then Try(anim, "SetSmoothing", a[5]) end
        ends[order] = max(ends[order] or 0, delay + a[4])
        group.anims[i] = anim
    end
    for _, t in pairs(ends) do group.length = group.length + t end
    group.def, group.vary = def, loop and 1 + (random() * 2 - 1) * VARY or 1
    return group
end

local function NewLayer(parent, def, sub)
    local tex = parent:CreateTexture(nil, "OVERLAY", nil, sub)
    tex:SetTexture(PATH .. def.tex .. ".tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "TRILINEAR")
    tex:SetBlendMode(def.blend or "ADD")
    tex:SetTexCoord(def.mirror and 1 or 0, def.mirror and 0 or 1, def.flip and 1 or 0, def.flip and 0 or 1)
    Smooth(tex)
    local layer = { tex = tex, def = def, x = def.x or 0, loops = {} }
    if def.mask and parent.CreateMaskTexture and tex.AddMaskTexture then
        layer.mask = parent:CreateMaskTexture()
        layer.mask:SetTexture(PATH .. def.mask .. ".tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "TRILINEAR")
        layer.mask:SetPoint("CENTER", parent, "CENTER")
        Smooth(layer.mask)
        tex:AddMaskTexture(layer.mask)
    elseif def.mask then
        layer.unusable = true -- unclipped it would spill over the neighbours
    end
    for i, g in ipairs(def.loops or {}) do layer.loops[i] = NewGroup(tex, g, true) end
    if def.intro then
        layer.intro = NewGroup(tex, def.intro)
        if def.lead then
            layer.intro:SetScript("OnFinished", function()
                for _, g in ipairs(layer.loops) do g:Play() end
            end)
        end
    end
    if def.drift and layer.loops[1] then
        layer.loops[1]:SetScript("OnLoop", function() -- invisible at this moment
            layer.x = (random() - 0.5) * 0.72
            layer.Place()
        end)
    end
    return layer
end

-- One tier's look on one icon: the idle layers, and the one-time arrival layers above them
local function NewSet(f, cfg)
    local set = { cfg = cfg, layers = {} }
    for i, name in ipairs({ "idle", "arrive" }) do
        local defs = name == "idle" and cfg.layers or cfg.arrival
        if defs then
            local box = CreateFrame("Frame", nil, f)
            box:SetAllPoints(f)
            box:EnableMouse(false)
            box:SetFrameLevel(f:GetFrameLevel() + i)
            set[name] = box
            for n, def in ipairs(defs) do
                if def.crown and not set.crown then
                    set.crown = CreateFrame("Frame", nil, box) -- child of the idle box: fades with it
                    set.crown:SetAllPoints(f)
                    set.crown:EnableMouse(false)
                    set.crown:SetFrameLevel(f:GetFrameLevel() + 5)
                end
                local layer = NewLayer(def.crown and set.crown or box, def, min(n - 9, 7)) -- sublevels run from -8 to 7
                layer.arriving = i == 2
                set.layers[#set.layers + 1] = layer
            end
        end
    end
    local fade = set.idle:CreateAnimationGroup()
    fade:SetScript("OnFinished", function()
        set.idle:SetAlpha(1)
        if set.arrive then set.arrive:Hide() end
    end)
    fade.anim = fade:CreateAnimation("Alpha")
    fade.anim:SetFromAlpha(0)
    fade.anim:SetToAlpha(1)
    Try(fade.anim, "SetSmoothing", "IN_OUT")
    Try(fade, "SetToFinalAlpha", true)
    set.fade = fade
    return set
end

---------------------------------------------------------------------------
-- Applying size, colour and options to a tier's layers
---------------------------------------------------------------------------
local function Configure(f, set)
    local w, h = f:GetWidth() or 0, f:GetHeight() or 0
    if w <= 0 then w = REF_ICON end -- not laid out yet; OnSizeChanged measures again
    if h <= 0 then h = w end
    -- "Bloom size": a little wider, and gone completely at 0
    local reach = style.size / REF_SIZE
    local wider, stronger = 1 + 0.14 * (min(reach, 2.6) - 1), min(reach, 1)

    for _, layer in ipairs(set.layers) do
        local def, tex = layer.def, layer.tex
        local grow, gain = def.grow and wider or 1, def.grow and stronger or 1
        tex:SetSize(def.w * w * grow, def.h * h * grow)
        layer.Place = function()
            tex:ClearAllPoints()
            tex:SetPoint("CENTER", f, "CENTER", layer.x * w, (def.y or 0) * h)
        end
        layer.Place()
        if layer.mask then layer.mask:SetSize(RIM * w, RIM * h) end
        tex:SetVertexColor(LayerColor(set.cfg, def.color, def.plain))
        tex:SetAlpha(def.alpha * gain)
        tex:SetShown(style[def.on] and not layer.unusable)

        local function Tune(group)
            Try(group, "SetAnimationSpeedMultiplier", style.speed * group.vary)
            for i, a in ipairs(group.def) do
                local anim, kind = group.anims[i], a[1]
                if kind == "alpha" then
                    anim:SetFromAlpha(a[2] * gain)
                    anim:SetToAlpha(a[3] * gain)
                elseif kind == "spin" then
                    anim:SetDegrees(a[2])
                    anim:SetOrigin(def.turn or "CENTER", 0, 0)
                elseif kind == "move" then
                    anim:SetOffset(a[2] * w, a[3] * h)
                else
                    Try(anim, "SetScaleFrom", kind == "grow" and 1 or a[2], a[2])
                    Try(anim, "SetScaleTo", kind == "grow" and 1 or a[3], a[3])
                    anim:SetOrigin(def.tilt or "CENTER", 0, 0)
                end
            end
        end
        for _, g in ipairs(layer.loops) do Tune(g) end
        if layer.intro then Tune(layer.intro) end
    end
    Try(set.fade, "SetAnimationSpeedMultiplier", style.speed)
end

---------------------------------------------------------------------------
-- Playing
---------------------------------------------------------------------------
local function StopSet(set)
    set.fade:Stop()
    for _, layer in ipairs(set.layers) do
        if layer.intro then layer.intro:Stop() end
        for _, g in ipairs(layer.loops) do g:Stop() end
    end
end

local function PlaySet(set, arrive)
    StopSet(set)
    for _, layer in ipairs(set.layers) do
        if arrive and layer.intro then layer.intro:Play() end
        local lead = arrive and layer.def.lead
        if not (lead and layer.intro) then
            for _, g in ipairs(layer.loops) do
                g:Play(false, lead and 0 or random() * g.length) -- start anywhere in the cycle
            end
        end
    end
    if set.arrive then set.arrive:SetShown(arrive) end
    local delay, time = 0, FADE_IN
    if arrive then delay, time = set.cfg.fade[1], set.cfg.fade[2] end
    set.idle:SetAlpha(0)
    set.fade.anim:SetStartDelay(delay)
    set.fade.anim:SetDuration(time)
    set.fade:Play()
end

local nextStart, arrivals = 0, {} -- when the next arrival may start; end times of running top arrivals

local function Start(f)
    local set, arrive = f.set, f.fresh
    f.fresh = false
    f.ticket = (f.ticket or 0) + 1
    if not arrive then return PlaySet(set, false) end

    local now, ticket = GetTime(), f.ticket
    local delay = max(0, nextStart - now)
    if set.cfg.arrival then
        for i = #arrivals, 1, -1 do
            if arrivals[i] <= now then table.remove(arrivals, i) end
        end
        if #arrivals >= MAX_ARRIVALS then return PlaySet(set, false) end
        arrivals[#arrivals + 1] = now + delay + ARRIVAL_TIME / style.speed
    end
    nextStart = now + delay + STAGGER
    if delay <= 0 or not (C_Timer and C_Timer.After) then return PlaySet(set, true) end
    StopSet(set)
    set.idle:SetAlpha(0)
    if set.arrive then set.arrive:Hide() end
    C_Timer.After(delay, function()
        if f.ticket == ticket and active[f] and f:IsVisible() then PlaySet(set, true) end
    end)
end

local function UseSet(f, tier)
    if f.set then
        StopSet(f.set)
        f.set.idle:Hide()
        if f.set.arrive then f.set.arrive:Hide() end
    end
    f.sets[tier] = f.sets[tier] or NewSet(f, TIERS[tier])
    f.set = f.sets[tier]
    f.set.idle:Show()
    Configure(f, f.set)
end

local function Create(button)
    local f = CreateFrame("Frame", nil, button)
    f:EnableMouse(false)
    f:Hide()
    f.sets = {}

    f.out = f:CreateAnimationGroup()
    f.out.anim = f.out:CreateAnimation("Alpha")
    f.out.anim:SetToAlpha(0)
    f.out.anim:SetDuration(FADE_OUT)
    Try(f.out.anim, "SetSmoothing", "OUT")
    Try(f.out, "SetToFinalAlpha", true)
    f.out:SetScript("OnFinished", function() f:Hide() end)

    f:SetScript("OnSizeChanged", function() if f.set then Configure(f, f.set) end end)
    f:SetScript("OnShow", function() if active[f] then Start(f) end end) -- also when a bag is reopened
    f:SetScript("OnHide", function()
        f.ticket = (f.ticket or 0) + 1
        f.out:Stop()
        if f.set then StopSet(f.set) end
        if not active[f] then f:Hide() end -- bag closed during the fade-out
    end)
    glows[button] = f
    return f
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
-- tier: "bronze" | "silver" | "gold" | "rainbow" (nil/unknown -> "rainbow")
-- region (optional): exact icon texture/frame to cover; otherwise auto-detected
-- Safe to call on every refresh: a glow that is already up is only re-anchored.
function Glow.Show(button, tier, region)
    if not button then return end
    local f = glows[button] or Create(button)
    tier = TIERS[tier] and tier or "rainbow"
    local changed = f.tier ~= tier
    local refresh = active[f] or (f.hiddenAt and GetTime() - f.hiddenAt < REBURST_GAP)
    f.tier = tier
    f.out:Stop() -- interrupts a fade-out
    f:SetAlpha(style.intensity)
    Anchor(f, button, region) -- every time: buttons get recycled
    if changed then UseSet(f, tier) end
    if changed or not refresh then f.fresh = true end
    active[f] = true
    if not f:IsShown() then
        f:Show() -- OnShow starts it, now or when the bag opens
    elseif f.fresh and f:IsVisible() then
        Start(f)
    end
end

local function Dismiss(f)
    if active[f] then f.hiddenAt = GetTime() end
    active[f] = nil
    if f:IsVisible() then
        f.out.anim:SetFromAlpha(style.intensity)
        f.out:Play()
    else
        f:Hide()
    end
end

function Glow.Hide(button)
    local f = button and glows[button]
    if f and active[f] then Dismiss(f) end
end

function Glow.HideAll()
    for _, f in pairs(glows) do
        if active[f] then Dismiss(f) end
    end
end

-- Play the arrival again (options preview)
function Glow.Replay(button)
    local f = button and glows[button]
    if f and active[f] and f:IsVisible() then
        f.fresh = true
        Start(f)
    end
end

function Glow.GetTier(button)
    local f = button and glows[button]
    return f and active[f] and f.tier or nil
end

local function Clamp(v, lo, hi) return max(lo, min(hi, v)) end

-- opts: any of topStyle, intensity, speed, fill, bloom, sparkles, size
function Glow.SetStyle(opts)
    if type(opts) ~= "table" then return end
    local before = { style.fill, style.bloom, style.sparkles }
    for k, v in pairs(opts) do
        if style[k] ~= nil and type(v) == type(style[k]) then style[k] = v end
    end
    if style.topStyle ~= "class" then style.topStyle = "divine" end
    style.intensity = Clamp(style.intensity, 0, 1)
    style.speed     = Clamp(style.speed, 0.25, 3)
    style.size      = Clamp(style.size, 0, 16)
    local toggled = before[1] ~= style.fill or before[2] ~= style.bloom or before[3] ~= style.sparkles
    for _, f in pairs(glows) do
        for _, set in pairs(f.sets) do Configure(f, set) end
        if active[f] then
            f:SetAlpha(style.intensity)
            if toggled and f:IsVisible() then Start(f) end -- layers that were off need their loops
        end
    end
end

function Glow.GetStyle()
    local copy = {}
    for k, v in pairs(style) do copy[k] = v end
    return copy
end

Glow.ClassColor = ClassColor -- { r, g, b }, shared with the tooltip line

-- r, g, b of the top tier in the current style
function Glow.GetTopColor()
    return LayerColor(TIERS.rainbow, IVORY)
end
