-- A stand-in for the game's UI, good enough to draw the addon's windows as SVG
-- without the game: frames, textures and font strings with the real anchoring
-- rules (SetPoint / SetSize / SetAllPoints), layers, show / hide and colour
-- codes in text. Game art is not available here, so the few textures the addon
-- uses (class icons, the skull, the sort arrow) are drawn as simple stand-ins,
-- and text is set in a system font, with its width estimated.
--
--   local wow = dofile("tools/render/wow.lua")   -- defines the game's globals
--   ... load the addon, open a window ...
--   wow.svg(frame, scale)                         -- that frame as an SVG string
-- (A region's own fields all start with "_": the addon keeps fields of its own
-- on its frames, such as .label or .order, and the two must not collide.)
local wow = { all = {} }

-------------------------------------------------------------------------------
-- Text
-------------------------------------------------------------------------------
local FONTS = { -- size, colour
    GameFontNormalSmall = { 10, { 1, 0.82, 0 } }, GameFontNormal = { 12, { 1, 0.82, 0 } },
    GameFontNormalLarge = { 16, { 1, 0.82, 0 } }, GameFontNormalHuge = { 20, { 1, 0.82, 0 } },
    GameFontHighlightSmall = { 10, { 1, 1, 1 } }, GameFontHighlight = { 12, { 1, 1, 1 } },
    GameFontDisableSmall = { 10, { 0.5, 0.5, 0.5 } }, GameFontDisable = { 12, { 0.5, 0.5, 0.5 } },
    GameFontDisableLarge = { 16, { 0.5, 0.5, 0.5 } },
}
local DEFAULT_FONT = { 12, { 1, 1, 1 } }
local NARROW, WIDE = "iljtfrI.,:;'!|()[] -", "mwMW@"

local function charWidth(c, size)
    if NARROW:find(c, 1, true) then return size * 0.30 end
    if WIDE:find(c, 1, true) then return size * 0.86 end
    if c:match("%u") then return size * 0.68 end
    if c:match("%d") then return size * 0.58 end
    return size * 0.54
end

-- "|cffRRGGBBtext|r" -> { { text =, _color = "#rrggbb" or nil }, ... }
local function runs(text)
    local out, color, i = {}, nil, 1
    text = tostring(text or "")
    while i <= #text do
        local a = text:find("|", i, true)
        if not a then out[#out + 1] = { _text = text:sub(i), _color = color } break end
        if a > i then out[#out + 1] = { _text = text:sub(i, a - 1), _color = color } end
        local hex = text:match("^|c%x%x(%x%x%x%x%x%x)", a)
        if hex then
            color, i = "#" .. hex, a + 10
        elseif text:sub(a, a + 1) == "|r" then
            color, i = nil, a + 2
        else
            out[#out + 1] = { _text = "|", _color = color }
            i = a + 1
        end
    end
    return out
end

local function plain(text)
    local s = {}
    for _, r in ipairs(runs(text)) do s[#s + 1] = r._text end
    return table.concat(s)
end

local function textWidth(text, size)
    local w = 0
    for c in plain(text):gmatch(".") do w = w + charWidth(c, size) end
    return w
end

local function esc(s) return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end

-------------------------------------------------------------------------------
-- Regions
-------------------------------------------------------------------------------
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local Region = {}
local function fallback(_, k)
    if Region[k] then return Region[k] end
    -- anything else the game has: accepted, and does nothing
    if type(k) == "string" and k:match("^%u") then return function() end end
end

local function new(kind, parent)
    local r = setmetatable({ _kind = kind, _parent = parent, _points = {}, _shown = true, _alpha = 1, _scripts = {},
        _children = {}, _textures = {}, _strings = {} }, { __index = fallback })
    wow.all[#wow.all + 1] = r
    return r
end

function Region:SetSize(w, h) self._w, self._h = w, h end
function Region:SetWidth(w) self._w = w end
function Region:SetHeight(h) self._h = h end
function Region:ClearAllPoints() self._points = {} end
function Region:SetAllPoints(to) self._points = { { "TOPLEFT", to or self._parent, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", to or self._parent, "BOTTOMRIGHT", 0, 0 } } end
function Region:SetPoint(point, a, b, c, d)
    local to, rel, x, y = self._parent, point, 0, 0
    if type(a) == "number" then
        x, y = a, b or 0
    elseif a ~= nil then
        to = type(a) == "string" and _G[a] or a
        if type(b) == "string" then rel, x, y = b, c or 0, d or 0 else x, y = b or 0, c or 0 end
    end
    for i, p in ipairs(self._points) do
        if p[1] == point then table.remove(self._points, i) break end
    end
    self._points[#self._points + 1] = { point, to, rel, x, y }
end
function Region:GetPoint(i) local p = self._points[i or 1]; if p then return p[1], p[2], p[3], p[4], p[5] end end
function Region:Show() self._shown = true end
function Region:Hide() self._shown = false end
function Region:SetShown(on) self._shown = on and true or false end
function Region:IsShown() return self._shown end
function Region:IsVisible()
    local r = self
    while r do
        if not r._shown then return false end
        r = r._parent
    end
    return true
end
function Region:SetAlpha(a) self._alpha = a end
function Region:SetScript(k, f) self._scripts[k] = f end
function Region:GetScript(k) return self._scripts[k] end
function Region:HookScript(k, f)
    local old = self._scripts[k]
    self._scripts[k] = old and function(...) old(...); f(...) end or f
end
function Region:GetFrameLevel() return 1 end
function Region:GetParent() return self._parent end
function Region:SetAttribute(k, v) self._attrs = self._attrs or {}; self._attrs[k] = v end
function Region:GetAttribute(k) return self._attrs and self._attrs[k] end

function Region:CreateTexture(_, layer)
    local t = new("Texture", self)
    t._layer = LAYERS[layer or "ARTWORK"] or 3
    self._textures[#self._textures + 1] = t
    return t
end
function Region:CreateFontString(_, _, font)
    local f = new("FontString", self)
    f._font, f._justify = FONTS[font] or DEFAULT_FONT, "CENTER"
    self._strings[#self._strings + 1] = f
    return f
end

-- textures
function Region:SetColorTexture(r, g, b, a) self._color, self._art = { r, g, b, a or 1 }, nil end
function Region:SetTexture(path) self._art, self._color = path, nil end
function Region:SetTexCoord(a, b, c, d) self._coords = { a, b, c, d } end
function Region:SetVertexColor(r, g, b, a) self._tint = { r, g, b, a or 1 } end

-- font strings and edit boxes
function Region:SetText(t)
    self._text = t == nil and "" or tostring(t)
    if self._kind == "EditBox" and self._scripts.OnTextChanged then self._scripts.OnTextChanged(self, false) end
end
function Region:GetText() return self._text or "" end
function Region:SetTextColor(r, g, b, a) self._textColor = { r, g, b, a or 1 } end
function Region:SetJustifyH(j) self._justify = j end
function Region:SetFrameStrata(st) self._strata = st end
function Region:SetWordWrap(on) self._wrap = on and true or false end
function Region:SetFontObject(font) self._font = FONTS[font] or DEFAULT_FONT end
function Region:SetTextInsets(l) self._inset = l end
-- (while checking for overflow, as wide as the game draws it: what sizes itself to its text then does so as in the game)
local WIDER = os.getenv("OVERFLOW") and math.max(1.12, tonumber(os.getenv("OVERFLOW")) or 1.12) or 1
function Region:GetStringWidth() return textWidth(self._text or "", (self._font or DEFAULT_FONT)[1]) * WIDER end
function Region:GetStringHeight()
    local _, n = (self._text or ""):gsub("\n", "")
    return (n + 1) * (self._font or DEFAULT_FONT)[1] * 1.25
end
function Region:HasFocus() return false end

-------------------------------------------------------------------------------
-- Layout: where a region is, from its points (x right, y up, like the game)
-------------------------------------------------------------------------------
local H = { LEFT = 0, CENTER = 0.5, RIGHT = 1, TOP = 0.5, BOTTOM = 0.5, TOPLEFT = 0, BOTTOMLEFT = 0, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local V = { TOP = 1, CENTER = 0.5, BOTTOM = 0, LEFT = 0.5, RIGHT = 0.5, TOPLEFT = 1, TOPRIGHT = 1, BOTTOMLEFT = 0, BOTTOMRIGHT = 0 }
-- which edges a point pins down
local PINS_H = { LEFT = "l", TOPLEFT = "l", BOTTOMLEFT = "l", RIGHT = "r", TOPRIGHT = "r", BOTTOMRIGHT = "r", TOP = "c", BOTTOM = "c", CENTER = "c" }
local PINS_V = { TOP = "t", TOPLEFT = "t", TOPRIGHT = "t", BOTTOM = "b", BOTTOMLEFT = "b", BOTTOMRIGHT = "b", LEFT = "c", RIGHT = "c", CENTER = "c" }

local rects -- cache for one drawing

local function lines(r) -- a font string's text, split at line breaks
    local out = {}
    for line in ((r._text or "") .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
    return out
end

local function natural(r) -- the size of a region nobody gave a size
    if r._kind == "FontString" then
        local size, w = r._font[1], 0
        local ls = lines(r)
        for _, l in ipairs(ls) do w = math.max(w, textWidth(l, size)) end
        return w, math.max(1, #ls) * size * 1.25
    end
    return 0, 0
end

local function rect(r)
    if rects[r] then return rects[r] end
    local out = { l = 0, b = 0, r = 0, t = 0 }
    rects[r] = out -- (also stops a region anchored to itself)
    local nw, nh = natural(r)
    local w = (r._w and r._w > 0) and r._w or nil
    local h = (r._h and r._h > 0) and r._h or nil
    local px, py = {}, {}
    for _, p in ipairs(r._points) do
        local to = p[2] and rect(p[2]) or { l = 0, b = 0, r = 0, t = 0 }
        local ax = to.l + (to.r - to.l) * (H[p[3]] or 0) + p[4]
        local ay = to.b + (to.t - to.b) * (V[p[3]] or 0) + p[5]
        -- two points can pin the same line (LEFT and RIGHT both say where the
        -- middle is): the first one set decides, as in the game
        local kh, kv = PINS_H[p[1]] or "l", PINS_V[p[1]] or "t"
        if px[kh] == nil then px[kh] = ax end
        if py[kv] == nil then py[kv] = ay end
    end
    if px.l and px.r then out.l, out.r = px.l, px.r
    else
        w = w or nw
        if px.l then out.l = px.l elseif px.r then out.l = px.r - w elseif px.c then out.l = px.c - w / 2 end
        out.r = out.l + w
    end
    if py.t and py.b then out.t, out.b = py.t, py.b
    else
        h = h or nh
        if py.t then out.b = py.t - h elseif py.b then out.b = py.b elseif py.c then out.b = py.c - h / 2 end
        out.t = out.b + h
    end
    return out
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local function rgba(c, alpha)
    return ("rgb(%d,%d,%d)"):format(c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5), (c[4] or 1) * (alpha or 1)
end

local CLASS_LETTER = {}
local function classOf(coords) -- which class icon these texture coordinates cut out
    for class, tc in pairs(_G.CLASS_ICON_TCOORDS or {}) do
        if coords and tc[1] == coords[1] and tc[3] == coords[3] then return class end
    end
end

local function drawTexture(out, t, X, Y, alpha)
    local q = rect(t)
    local x, y, w, h = X(q.l), Y(q.t), q.r - q.l, q.t - q.b
    if w <= 0 or h <= 0 then return end
    if t._color then
        local fill, a = rgba(t._color, alpha * t._alpha)
        out[#out + 1] = ('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" fill-opacity="%.3f"/>'):format(x, y, w, h, fill, a)
    elseif t._art and t._art:find("CLASSES", 1, true) then
        local class = classOf(t._coords)
        local c = class and _G.RAID_CLASS_COLORS[class] or { r = 0.5, g = 0.5, b = 0.5 }
        out[#out + 1] = ('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="3" fill="rgb(%d,%d,%d)" fill-opacity="%.2f"/>'):format(x, y, w, h, c.r * 255, c.g * 255, c.b * 255, alpha * t._alpha)
        out[#out + 1] = ('<text x="%.1f" y="%.1f" font-size="%.1f" font-weight="700" text-anchor="middle" fill="#111">%s</text>'):format(x + w / 2, y + h * 0.76, h * 0.72, class and class:sub(1, 1) or "?")
    elseif t._art and t._art:find("RaidTargetingIcon", 1, true) then
        -- the skull raid marker
        local cx, cy, r = x + w / 2, y + h / 2, math.min(w, h) / 2
        out[#out + 1] = ('<g opacity="%.2f"><circle cx="%.1f" cy="%.1f" r="%.1f" fill="#f2f2f2"/><rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="1.5" fill="#f2f2f2"/>'):format(alpha * t._alpha, cx, cy - r * 0.15, r * 0.82, cx - r * 0.45, cy + r * 0.3, r * 0.9, r * 0.62)
        out[#out + 1] = ('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#16161a"/><circle cx="%.1f" cy="%.1f" r="%.1f" fill="#16161a"/></g>'):format(cx - r * 0.33, cy - r * 0.15, r * 0.22, cx + r * 0.33, cy - r * 0.15, r * 0.22)
    elseif t._art and t._art:find("ReadyCheck", 1, true) then
        -- the ready check marks: a green tick, a red cross, a yellow question mark
        local cx, cy, r = x + w / 2, y + h / 2, math.min(w, h) / 2
        local op = alpha * t._alpha
        if t._art:find("Waiting", 1, true) then
            out[#out + 1] = ('<text x="%.1f" y="%.1f" font-size="%.1f" font-weight="700" text-anchor="middle" fill="#ffd11a" opacity="%.2f">?</text>'):format(cx, cy + r * 0.6, r * 1.8, op)
        elseif t._art:find("NotReady", 1, true) then
            out[#out + 1] = ('<path d="M%.1f %.1f L%.1f %.1f M%.1f %.1f L%.1f %.1f" stroke="#e23b3b" stroke-width="%.1f" stroke-linecap="round" opacity="%.2f"/>'):format(
                cx - r * 0.6, cy - r * 0.6, cx + r * 0.6, cy + r * 0.6, cx + r * 0.6, cy - r * 0.6, cx - r * 0.6, cy + r * 0.6, r * 0.38, op)
        else
            out[#out + 1] = ('<path d="M%.1f %.1f L%.1f %.1f L%.1f %.1f" fill="none" stroke="#5fd35f" stroke-width="%.1f" stroke-linecap="round" stroke-linejoin="round" opacity="%.2f"/>'):format(
                cx - r * 0.65, cy, cx - r * 0.15, cy + r * 0.55, cx + r * 0.7, cy - r * 0.6, r * 0.38, op)
        end
    elseif t._art and t._art:find("Arrow", 1, true) then
        local up = t._coords and t._coords[3] and t._coords[3] > (t._coords[4] or 0) -- flipped: pointing up
        local cx, cy, s = x + w / 2, y + h / 2, w * 0.24
        out[#out + 1] = ('<path d="M%.1f %.1f L%.1f %.1f L%.1f %.1f Z" fill="#ffffff" fill-opacity="%.2f"/>'):format(
            cx - s, cy + (up and s or -s) * 0.6, cx + s, cy + (up and s or -s) * 0.6, cx, cy - (up and s or -s) * 0.7, alpha)
    end
end

local function drawString(out, f, X, Y, alpha)
    local text = f._text
    if not text or text == "" then return end
    local q = rect(f)
    local size, base = f._font[1], f._font[2]
    local color = f._textColor or base
    local fill, a = rgba(color, alpha * f._alpha)
    local ls = lines(f)
    local room = (f._w and f._w > 0) and f._w or ((#f._points >= 2 and q.r - q.l > 0) and (q.r - q.l) or nil)
    local lh = size * 1.25
    local top = Y(q.t) + ((q.t - q.b) - #ls * lh) / 2
    for n, line in ipairs(ls) do
        -- no room for it all: cut, as the game does
        local parts, used, cut = runs(line), 0, false
        local keep = {}
        for _, p in ipairs(parts) do
            local s = ""
            for c in p._text:gmatch(".") do
                local cw = charWidth(c, size)
                if room and used + cw > room - size * 0.9 and textWidth(line, size) > room then cut = true break end
                s, used = s .. c, used + cw
            end
            keep[#keep + 1] = { _text = s, _color = p._color }
            if cut then break end
        end
        if cut then keep[#keep + 1] = { _text = "...", _color = keep[#keep] and keep[#keep]._color } end
        local x, anchor = X(q.l), "start"
        if f._justify == "CENTER" then x, anchor = X((q.l + q.r) / 2), "middle"
        elseif f._justify == "RIGHT" then x, anchor = X(q.r), "end" end
        local spans = {}
        for _, p in ipairs(keep) do
            spans[#spans + 1] = p._color and ('<tspan fill="%s">%s</tspan>'):format(p._color, esc(p._text)) or esc(p._text)
        end
        out[#out + 1] = ('<text x="%.1f" y="%.1f" font-size="%d" text-anchor="%s" fill="%s" fill-opacity="%.2f" xml:space="preserve">%s</text>'):format(
            x, top + (n - 1) * lh + size * 0.98, size, anchor, fill, a, table.concat(spans))
    end
end

-- a frame on a higher strata than its window (a list that drops down): drawn
-- after the rest, over it, as the game does
local ABOVE = { FULLSCREEN = true, FULLSCREEN_DIALOG = true, TOOLTIP = true }
local later
local function drawFrame(out, f, X, Y, alpha, now)
    if not f._shown then return end
    if ABOVE[f._strata or ""] and not now and later then later[#later + 1] = { f, alpha } return end
    alpha = alpha * f._alpha
    table.sort(f._textures, function(a, b)
        if a._layer ~= b._layer then return a._layer < b._layer end
        return a._order < b._order
    end)
    for _, t in ipairs(f._textures) do
        if t._shown then drawTexture(out, t, X, Y, alpha) end
    end
    if f._kind == "EditBox" and f._text and f._text ~= "" then -- what is typed in the box
        local q = rect(f)
        out[#out + 1] = ('<text x="%.1f" y="%.1f" font-size="10" fill="#ffffff" fill-opacity="%.2f">%s</text>'):format(X(q.l) + (f._inset or 0), Y((q.t + q.b) / 2) + 3.5, alpha, esc(f._text))
    end
    for _, s in ipairs(f._strings) do
        if s._shown then drawString(out, s, X, Y, alpha) end
    end
    for _, c in ipairs(f._children) do drawFrame(out, c, X, Y, alpha) end
end

-- The frame and everything in it, as an SVG document. scale: pixels per game unit.
-- pad: room around it, on a dark backdrop (for a popup, which is see-through
-- and would otherwise sit on whatever the page behind the picture is).
function wow.svg(frame, scale, pad)
    rects = {}
    scale, pad = scale or 1, pad or 0
    for i, r in ipairs(wow.all) do r._order = i end
    local q = rect(frame)
    local w, h = q.r - q.l + 2 * pad, q.t - q.b + 2 * pad
    local function X(x) return x - q.l + pad end
    local function Y(y) return q.t - y + pad end
    local out = { ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %.1f %.1f" font-family="\'Helvetica Neue\', Helvetica, Arial, \'DejaVu Sans\', sans-serif">'):format(w * scale, h * scale, w, h) }
    if pad > 0 then out[#out + 1] = ('<rect width="%.1f" height="%.1f" fill="#23272e"/>'):format(w, h) end
    later = {}
    drawFrame(out, frame, X, Y, 1, true)
    local up = later
    later = nil
    local RANK = { FULLSCREEN = 1, FULLSCREEN_DIALOG = 2, TOOLTIP = 3 }
    for i, l in ipairs(up) do l.i = i end
    table.sort(up, function(a, b)
        local ra, rb = RANK[a[1]._strata], RANK[b[1]._strata]
        if ra ~= rb then return ra < rb end
        return a.i < b.i
    end)
    for _, l in ipairs(up) do drawFrame(out, l[1], X, Y, l[2], true) end
    out[#out + 1] = "</svg>"
    return table.concat(out, "\n")
end

-- Text that does not fit, as the game would draw it: its font (Friz Quadrata) runs
-- wider than the one these pictures use, by about GAME. Lists each text that
-- runs out of the button or frame it is in, or that the game cuts short ("..."),
-- as { what, text }. After wow.svg of the same frame.
-- (OVERFLOW=1, or anything not above 1, just turns the check on: the usual 1.12)
local GAME = math.max(1.12, tonumber(os.getenv("OVERFLOW") or "") or 1.12)
function wow.overflows(frame)
    local out = {}
    local function sized(p)
        while p and not ((p._w and p._w > 0) or #p._points >= 2) do p = p._parent end
        return p
    end
    local function ancestor(a, r) -- a is r's parent, or its parent's, ...
        local p = r._parent
        while p do if p == a then return true end; p = p._parent end
        return false
    end
    -- the region this text has to fit in: the nearest one with a size. Text pinned
    -- (maybe through a button or two) to a region outside its parent, such as a
    -- footer line in a tab pinned to the window's foot, fits in that region instead.
    local function boxOf(r)
        local at = r
        local function within(x, p) -- x is p, or inside it
            while x do if x == p then return true end; x = x._parent end
            return false
        end
        for _ = 1, 8 do
            local to = at._points[1] and at._points[1][2]
            if not to or to == r._parent then break end
            if ancestor(to, r) or not within(to, r._parent) then return sized(to) end
            at = to
        end
        return sized(r._parent)
    end
    local function visit(f)
        if not f._shown then return end
        for _, s in ipairs(f._strings) do
            local text = s._shown and s._text and plain(s._text) or ""
            if text ~= "" then
                local q = rect(s)
                local size, tw = s._font[1], 0
                for _, l in ipairs(lines(s)) do tw = math.max(tw, textWidth(l, size) * GAME) end
                local fixed = (s._w and s._w > 0) or #s._points >= 2
                local room = q.r - q.l
                if fixed then
                    -- (a text that may wrap goes onto more lines instead)
                    if s._wrap == false and tw > room + 1 then out[#out + 1] = { "cut short", text } end
                else
                    local extra = tw - room
                    local l, r = q.l, q.r
                    local pins = s._points[1] and (PINS_H[s._points[1][1]] or "l") or "c"
                    if pins == "c" then l, r = l - extra / 2, r + extra / 2
                    elseif pins == "r" then l = l - extra
                    else r = r + extra end
                    local box = boxOf(s)
                    local b = box and rect(box)
                    if b and (l < b.l - 1 or r > b.r + 1) then
                        out[#out + 1] = { ("runs out (%d over)"):format(math.max(b.l - l, r - b.r)), text }
                    end
                end
                local box = boxOf(s)
                local b = box and rect(box)
                if b and (q.b < b.b - 2 or q.t > b.t + 2) then
                    out[#out + 1] = { ("runs out the top or bottom (%d over)"):format(math.max(b.b - q.b, q.t - b.t)), text }
                end
            end
        end
        for _, c in ipairs(f._children) do visit(c) end
    end
    visit(frame)
    return out
end

-- a visible button or tab by the text on it, or by the start of that text
function wow.find(text)
    for _, r in ipairs(wow.all) do
        local l = r.label
        if r._kind == "Button" and l and l._text and r:IsVisible() and (plain(l._text) == text or plain(l._text):sub(1, #text + 2) == text .. "  ") then return r end
    end
end

function wow.click(text)
    local b = assert(wow.find(text), "no visible button says " .. text)
    b._scripts.OnClick(b, "LeftButton")
end

-------------------------------------------------------------------------------
-- The game's globals
-------------------------------------------------------------------------------
function CreateFrame(kind, name, parent)
    local f = new(kind or "Frame", parent)
    if parent then parent._children[#parent._children + 1] = f end
    if name then _G[name] = f end
    return f
end

UIParent = new("Frame")
UIParent._w, UIParent._h = 1600, 900
GameTooltip = new("Frame")
GameTooltip._shown = false
UISpecialFrames, SlashCmdList = {}, {}

RAID_CLASS_COLORS, CLASS_ICON_TCOORDS, LOCALIZED_CLASS_NAMES_MALE = {}, {}, {}
for i, c in ipairs({
    { "WARRIOR", 0.78, 0.61, 0.43 }, { "MAGE", 0.25, 0.78, 0.92 }, { "ROGUE", 1.00, 0.96, 0.41 },
    { "DRUID", 1.00, 0.49, 0.04 }, { "HUNTER", 0.67, 0.83, 0.45 }, { "SHAMAN", 0.00, 0.44, 0.87 },
    { "PRIEST", 1.00, 1.00, 1.00 }, { "WARLOCK", 0.53, 0.53, 0.93 }, { "PALADIN", 0.96, 0.55, 0.73 },
}) do
    RAID_CLASS_COLORS[c[1]] = { r = c[2], g = c[3], b = c[4] }
    CLASS_ICON_TCOORDS[c[1]] = { (i - 1) / 16, i / 16, i / 32, (i + 1) / 32 }
    LOCALIZED_CLASS_NAMES_MALE[c[1]] = c[1]:sub(1, 1) .. c[1]:sub(2):lower()
    CLASS_LETTER[c[1]] = c[1]:sub(1, 1)
end

C_Timer = { After = function() end, NewTicker = function() end }
function IsShiftKeyDown() return false end
function InCombatLockdown() return false end
function SecureHandlerWrapScript() end
function PlaySound() end
function print() end
date = os.date

return wow
