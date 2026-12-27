-- A small stand-in for WoW's frame, texture and AnimationGroup behaviour, enough to run Glow.lua
-- outside the game. Used by glow_test.lua and by tools/build_glow_preview.py.
-- Mock.missing[method] = true makes that method absent, like an older client.
local Mock = { now = 0, missing = {}, timers = {}, groups = {}, loading = false }
local sin, cos, pi, max, min = math.sin, math.cos, math.pi, math.max, math.min

local function object(methods)
    return setmetatable({ scripts = {} }, { __index = function(_, k)
        if not Mock.missing[k] then return methods[k] end
    end })
end
local function fire(o, name, ...) if o.scripts[name] then o.scripts[name](o, ...) end end

-- Animations -------------------------------------------------------------------------------
local Anim = {}
function Anim:SetOrder(v) self.order = v end
function Anim:SetDuration(v) self.duration = v end
function Anim:SetStartDelay(v) self.delay = v end
function Anim:SetSmoothing(v)
    assert(v == "IN" or v == "OUT" or v == "IN_OUT" or v == "NONE", "bad smoothing"); self.smoothing = v
end
local function only(kind, fn) return function(self, ...) assert(self.kind == kind, "wrong animation type"); fn(self, ...) end end
Anim.SetFromAlpha = only("Alpha", function(self, v) self.from = v end)
Anim.SetToAlpha = only("Alpha", function(self, v) self.to = v end)
Anim.SetDegrees = only("Rotation", function(self, v) self.degrees = v end)
Anim.SetOffset = only("Translation", function(self, x, y) self.x, self.y = x, y end)
Anim.SetScaleFrom = only("Scale", function(self, x, y) self.fx, self.fy = x, y end)
Anim.SetScaleTo = only("Scale", function(self, x, y) self.tx, self.ty = x, y end)
function Anim:SetOrigin(p) assert(self.kind == "Rotation" or self.kind == "Scale"); self.origin = p end

local Group = {}
function Group:CreateAnimation(kind)
    local a = object(Anim)
    a.kind, a.order, a.delay, a.duration = kind, 1, 0, 0
    self.list[#self.list + 1] = a
    return a
end
function Group:SetLooping(v) assert(v == "NONE" or v == "REPEAT" or v == "BOUNCE"); self.looping = v end
function Group:SetToFinalAlpha(v) self.final = v end
function Group:SetAnimationSpeedMultiplier(v) assert(v > 0); self.speed = v end
function Group:SetScript(k, fn) self.scripts[k] = fn end
function Group:IsPlaying() return self.playing end
function Group:Play(_, offset)
    self.plays = (self.plays or 0) + 1
    self.playing, self.t, self.back = true, offset or 0, false
end
function Group:Stop() self.playing = false end
function Group:Length()
    local ends, total = {}, 0
    for _, a in ipairs(self.list) do ends[a.order] = max(ends[a.order] or 0, a.delay + a.duration) end
    for _, e in pairs(ends) do total = total + e end
    return total, ends
end

local function ease(k, how)
    if how == "IN" then return 1 - cos(k * pi / 2) elseif how == "OUT" then return sin(k * pi / 2)
    elseif how == "IN_OUT" then return (1 - cos(k * pi)) / 2 end
    return k
end

local function newGroup(owner)
    local g = object(Group)
    g.owner, g.list, g.speed, g.t = owner, {}, 1, 0
    Mock.groups[#Mock.groups + 1] = g
    owner.groups[#owner.groups + 1] = g
    return g
end

-- Current effect of everything playing on a region
local function effects(region)
    local e = { alpha = region.alpha, x = 0, y = 0, rot = 0, sx = 1, sy = 1 }
    for _, g in ipairs(region.groups) do
        if g.playing then
            local total, ends = g:Length()
            local t = g.back and total - g.t or g.t
            local start, orders = {}, {}
            for o in pairs(ends) do orders[#orders + 1] = o end
            table.sort(orders)
            local acc = 0
            for _, o in ipairs(orders) do start[o] = acc; acc = acc + ends[o] end
            for _, a in ipairs(g.list) do
                local local_t = t - start[a.order] - a.delay
                if local_t >= 0 then
                    local k = ease(a.duration > 0 and min(1, local_t / a.duration) or 1, a.smoothing)
                    if a.kind == "Alpha" then e.alpha = a.from + (a.to - a.from) * k
                    elseif a.kind == "Rotation" then e.rot, e.origin = e.rot + a.degrees * k, a.origin
                    elseif a.kind == "Translation" then e.x, e.y = e.x + a.x * k, e.y + a.y * k
                    elseif a.kind == "Scale" and a.fx then
                        e.sx, e.sy, e.pivot = e.sx * (a.fx + (a.tx - a.fx) * k), e.sy * (a.fy + (a.ty - a.fy) * k), a.origin
                    end
                end
            end
        end
    end
    return e
end

-- Regions ----------------------------------------------------------------------------------
local Region = {}
function Region:GetObjectType() return self.type end
function Region:SetSize(w, h) self:SetWidth(w); self:SetHeight(h) end
function Region:SetWidth(w) self.w = w; Mock.Resized(self) end
function Region:SetHeight(h) self.h = h; Mock.Resized(self) end
function Region:ClearAllPoints() self.points = {} end
function Region:SetPoint(p, rel, relp, x, y) self.points[#self.points + 1] = { p, rel, relp, x or 0, y or 0 }; Mock.Resized(self) end
function Region:SetAllPoints(rel) self.points = { { "ALL", rel } }; Mock.Resized(self) end
function Region:GetWidth() local _, _, w = Mock.Rect(self); return w end
function Region:GetHeight() local _, _, _, h = Mock.Rect(self); return h end
function Region:SetAlpha(v) assert(v >= 0 and v <= 1); self.alpha = v end
function Region:GetAlpha() return self.alpha end
function Region:IsShown() return self.shown end
function Region:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Region:SetShown(v) if v then self:Show() else self:Hide() end end
function Region:CreateAnimationGroup() return newGroup(self) end

local function visibility(self, shown)
    if self.shown == shown then return end
    local was = {}
    local function walk(o, fn) fn(o); for _, c in ipairs(o.children or {}) do walk(c, fn) end end
    walk(self, function(o) was[o] = o:IsVisible() end)
    self.shown = shown
    walk(self, function(o)
        local is = o:IsVisible()
        if is ~= was[o] then
            if not is then for _, g in ipairs(o.groups) do g.playing = false end end -- hidden = nothing plays
            fire(o, is and "OnShow" or "OnHide")
        end
    end)
end
function Region:Show() visibility(self, true) end
function Region:Hide() visibility(self, false) end

local FILTER = { LINEAR = true, TRILINEAR = true, NEAREST = true }
local Texture = setmetatable({}, { __index = Region })
function Texture:SetTexture(path, _, _, filter)
    assert(not filter or FILTER[filter]); self.file = path
    return true
end
function Texture:SetBlendMode(v) assert(v == "ADD" or v == "BLEND"); self.blend = v end
function Texture:SetTexCoord(l, r, t, b) self.mirror, self.flip = l > r, t > b end
function Texture:SetVertexColor(r, g, b, a) self.color = { r, g, b }; self.alpha = a or 1 end
function Texture:SetSnapToPixelGrid(v) self.snap = v end
function Texture:SetTexelSnappingBias(v) self.bias = v end
function Texture:AddMaskTexture(m) self.mask = m end

local Frame = setmetatable({}, { __index = Region })
function Frame:EnableMouse() end
function Frame:GetName() return self.name end
function Frame:SetFrameLevel(v) self.level = v end
function Frame:GetFrameLevel() return self.level or 0 end
function Frame:SetScript(k, fn) self.scripts[k] = fn end

local function region(methods, kind, parent)
    local o = object(methods)
    o.type, o.parent, o.points, o.groups, o.shown, o.alpha = kind, parent, {}, {}, true, 1
    if parent then parent.children[#parent.children + 1] = o end
    return o
end
function Frame:CreateTexture(_, _, _, sub)
    assert(not sub or (sub >= -8 and sub <= 7), "sublevel out of range")
    local t = region(Texture, "Texture", self)
    t.sub = sub or 0
    return t
end
function Frame:CreateMaskTexture() local t = region(Texture, "MaskTexture", self); t.isMask = true; return t end

function CreateFrame(_, name, parent)
    local f = region(Frame, "Frame", parent)
    f.name, f.children = name, {}
    return f
end
function GetTime() return Mock.now end
C_Timer = { After = function(s, fn) Mock.timers[#Mock.timers + 1] = { Mock.now + s, fn } end }

-- Layout: returns the centre (y up) and size
function Mock.Rect(o)
    local p = o.points[1]
    if p and p[1] == "ALL" then return Mock.Rect(p[2]) end
    if p and p[1] == "TOPLEFT" and o.points[2] then
        local x, y, w, h = Mock.Rect(p[2])
        if o.points[2][1] == "BOTTOMLEFT" then return x - w / 2 + (o.w or 0) / 2, y, o.w or 0, h end
        return x, y, w, h
    end
    if p and p[2] then
        local x, y = Mock.Rect(p[2])
        return x + p[4], y + p[5], o.w or 0, o.h or 0
    end
    return o.cx or 0, o.cy or 0, o.w or 0, o.h or 0
end
function Mock.Resized(o)
    if o.type ~= "Frame" then return end
    local _, _, w, h = Mock.Rect(o)
    if w ~= o.lastW or h ~= o.lastH then
        o.lastW, o.lastH = w, h
        fire(o, "OnSizeChanged", w, h)
        for _, c in ipairs(o.children) do Mock.Resized(c) end
    end
end

function Mock.Advance(dt)
    Mock.now = Mock.now + dt
    for i = #Mock.timers, 1, -1 do
        local t = Mock.timers[i]
        if Mock.now >= t[1] then table.remove(Mock.timers, i); t[2]() end
    end
    for i = 1, #Mock.groups do
        local g = Mock.groups[i]
        if g.playing and g.owner:IsVisible() then
            local total = g:Length()
            g.t = g.t + dt * g.speed
            if g.t >= total then
                if g.looping == "REPEAT" or g.looping == "BOUNCE" then
                    g.t = g.t % total
                    if g.looping == "BOUNCE" then g.back = not g.back end
                    fire(g, "OnLoop")
                else
                    g.playing = false
                    if g.final then
                        for _, a in ipairs(g.list) do if a.kind == "Alpha" then g.owner.alpha = a.to end end
                    end
                    fire(g, "OnFinished")
                end
            end
        end
    end
end

-- Everything visible under a frame, in draw order
function Mock.Draw(root)
    local out = {}
    local function pivot(name, h) return name == "TOP" and h / 2 or 0 end
    local function walk(f, alpha)
        if not f.shown then return end
        alpha = alpha * effects(f).alpha
        local tex = {}
        for _, c in ipairs(f.children) do if c.type == "Texture" and c.shown then tex[#tex + 1] = c end end
        table.sort(tex, function(a, b) return a.sub < b.sub end)
        for _, t in ipairs(tex) do
            local e = effects(t)
            local a = alpha * e.alpha
            if a > 0.004 then
                local x, y, w, h = Mock.Rect(t)
                local oy = pivot(e.pivot, h)            -- scale about the pivot
                local cy = y + oy - oy * e.sy
                w, h = w * e.sx, h * e.sy
                local top = pivot(e.origin, h)          -- then rotate about the origin
                local r = e.rot * pi / 180
                local px, py = x, cy + top
                x, y = px + sin(r) * top, py - cos(r) * top
                local d = { file = t.file, x = x + e.x, y = y + e.y, w = w, h = h, rot = e.rot, alpha = a,
                    color = t.color, blend = t.blend, mirror = t.mirror, flip = t.flip }
                if t.mask then
                    local mx, my, mw, mh = Mock.Rect(t.mask)
                    d.mask = { file = t.mask.file, x = mx, y = my, w = mw, h = mh }
                end
                out[#out + 1] = d
            end
        end
        for _, c in ipairs(f.children) do if c.type == "Frame" then walk(c, alpha) end end
    end
    walk(root, 1)
    return out
end

return Mock
