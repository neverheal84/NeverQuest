-- NeverQuest Theme (1.31): the look of NeverQuest's windows, taken from its logo. Deep navy glass,
-- gold trim and titles, teal for what's switched on or hovered. Every window builds from the pieces
-- here: panels, title bands, buttons, tabs, switches, sliders, check boxes, inputs, dropdown menus,
-- scroll bars and list rows.
--
-- The art is in Media\UI (drawn by tools\make_theme.py). Most of it is white and tinted here, so the
-- colours live in one table. The quest tracker, XP panel and on-screen bars keep their own look.

local ADDON, ns = ...
local TR = ns.L
local T = {}
ns.Theme = T

local M = "Interface\\AddOns\\NeverQuest\\Media\\UI\\"
T.MEDIA = M

T.C = {
	navy = { 0.043, 0.067, 0.125 },
	head = { 0.078, 0.118, 0.208 },
	side = { 0.030, 0.048, 0.094 },
	inset = { 0.022, 0.036, 0.072 },
	button = { 0.120, 0.170, 0.285 },
	raised = { 0.150, 0.210, 0.340 },
	gold = { 0.93, 0.76, 0.40 },
	goldBright = { 1.00, 0.87, 0.55 },
	goldDim = { 0.58, 0.46, 0.22 },
	teal = { 0.22, 0.85, 0.72 },
	tealDim = { 0.15, 0.56, 0.49 },
	text = { 0.90, 0.92, 0.96 },
	muted = { 0.60, 0.66, 0.77 },
	faint = { 0.42, 0.47, 0.57 },
	slate = { 0.15, 0.19, 0.28 },
	slateEdge = { 0.30, 0.36, 0.50 },
	danger = { 0.95, 0.42, 0.36 },
	dark = { 0.06, 0.07, 0.11 },
}
local C = T.C

local function Tint(tex, c, a)
	if tex and c then tex:SetVertexColor(c[1], c[2], c[3], a or 1) end
end
T.Tint = Tint

local function Sound(kit)
	if PlaySound and SOUNDKIT and SOUNDKIT[kit] then PlaySound(SOUNDKIT[kit]) end
end

---------------------------------------------------------------------------
-- Fonts. Built from the game's own, so every language's letters come out; the titles use Morpheus,
-- the quest frame's font, where its letters cover the language.
---------------------------------------------------------------------------
T.fonts = {}
local FONT_DEFS = {
	{ "title", "NeverQuestThemeTitle", "GameFontNormalLarge", C.goldBright },
	{ "titleBig", "NeverQuestThemeTitleBig", "GameFontNormalLarge", C.goldBright },
	{ "heading", "NeverQuestThemeHeading", "GameFontNormal", C.gold },
	{ "button", "NeverQuestThemeButton", "GameFontNormal", { 1, 0.86, 0.58 } },
	{ "buttonHi", "NeverQuestThemeButtonHi", "GameFontNormal", { 1, 0.95, 0.80 } },
	{ "buttonDark", "NeverQuestThemeButtonDark", "GameFontNormal", C.dark },
	{ "buttonOff", "NeverQuestThemeButtonOff", "GameFontNormal", C.faint },
	{ "body", "NeverQuestThemeBody", "GameFontHighlight", C.text },
	{ "small", "NeverQuestThemeSmall", "GameFontHighlightSmall", C.muted },
	{ "nav", "NeverQuestThemeNav", "GameFontNormal", { 0.80, 0.84, 0.92 } },
	{ "navOn", "NeverQuestThemeNavOn", "GameFontNormal", C.goldBright },
	{ "input", "NeverQuestThemeInput", "GameFontHighlight", C.text },
}
for _, d in ipairs(FONT_DEFS) do
	local o = CreateFont(d[2])
	local src = _G[d[3]]
	if src and o.CopyFontObject then o:CopyFontObject(src) end
	if o.SetTextColor then o:SetTextColor(d[4][1], d[4][2], d[4][3]) end
	if o.SetShadowColor then o:SetShadowColor(0, 0, 0, 0.85) end
	if o.SetShadowOffset then o:SetShadowOffset(1, -1) end
	T.fonts[d[1]] = o
end

-- Morpheus for titles, once the language is known (Russian, Korean and Chinese keep the game's).
function T:ApplyFonts()
	local St = ns.Style
	if St and St.LanguageFonts then St:LanguageFonts() end
	local latin = not (St and St.ownLettersOnly)
	for key, size in pairs({ title = 19, titleBig = 24 }) do
		local o = self.fonts[key]
		local ok = latin and pcall(o.SetFont, o, "Fonts\\MORPHEUS.ttf", size, "")
		if not ok then
			local src = _G["GameFontNormalLarge"]
			if src and o.CopyFontObject then o:CopyFontObject(src) end
			o:SetTextColor(C.goldBright[1], C.goldBright[2], C.goldBright[3])
		end
	end
end

---------------------------------------------------------------------------
-- Sliced textures: a shape drawn once, stretched to any size without stretching its corners.
---------------------------------------------------------------------------
local SliceMT = { __index = {} }
local SM = SliceMT.__index
function SM:SetColor(c, a) for _, p in ipairs(self.pieces) do Tint(p, c, a) end end
function SM:SetShown(v) for _, p in ipairs(self.pieces) do p:SetShown(v) end end
function SM:Show() self:SetShown(true) end
function SM:Hide() self:SetShown(false) end
function SM:SetAlpha(a) for _, p in ipairs(self.pieces) do p:SetAlpha(a) end end

-- Nine pieces: corners of cornerTex texture pixels (of texSize), drawn at draw pixels, outset past
-- the edges of rel (owner by default).
local function Slice9(owner, file, layer, sub, cornerTex, texSize, draw, outset, rel)
	rel, outset = rel or owner, outset or 0
	local a = cornerTex / texSize
	local b = 1 - a
	local pieces = {}
	local function Piece(l, r, t, bt)
		local x = owner:CreateTexture(nil, layer, nil, sub)
		x:SetTexture(M .. file)
		x:SetTexCoord(l, r, t, bt)
		pieces[#pieces + 1] = x
		return x
	end
	local tl, tr, bl, br = Piece(0, a, 0, a), Piece(b, 1, 0, a), Piece(0, a, b, 1), Piece(b, 1, b, 1)
	for _, c in ipairs({ tl, tr, bl, br }) do c:SetSize(draw, draw) end
	tl:SetPoint("TOPLEFT", rel, "TOPLEFT", -outset, outset)
	tr:SetPoint("TOPRIGHT", rel, "TOPRIGHT", outset, outset)
	bl:SetPoint("BOTTOMLEFT", rel, "BOTTOMLEFT", -outset, -outset)
	br:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", outset, -outset)
	local top = Piece(a, b, 0, a)
	top:SetPoint("TOPLEFT", tl, "TOPRIGHT") top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
	local bottom = Piece(a, b, b, 1)
	bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT") bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
	local left = Piece(0, a, a, b)
	left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT") left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
	local right = Piece(b, 1, a, b)
	right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT") right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
	local mid = Piece(a, b, a, b)
	mid:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT") mid:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
	return setmetatable({ pieces = pieces }, SliceMT)
end
T.Slice9 = Slice9

-- Three pieces across: caps of cap texture pixels (of texW) drawn drawCap wide; top/bottom pick
-- the rows of the texture that hold the shape.
local function Slice3(owner, file, layer, sub, texW, cap, drawCap, top, bottom, rel)
	rel, top, bottom = rel or owner, top or 0, bottom or 1
	local a = cap / texW
	local b = 1 - a
	local pieces = {}
	local function Piece(l, r)
		local x = owner:CreateTexture(nil, layer, nil, sub)
		x:SetTexture(M .. file)
		x:SetTexCoord(l, r, top, bottom)
		pieces[#pieces + 1] = x
		return x
	end
	local L, R, Mid = Piece(0, a), Piece(b, 1), Piece(a, b)
	L:SetWidth(drawCap) R:SetWidth(drawCap)
	L:SetPoint("TOPLEFT", rel, "TOPLEFT") L:SetPoint("BOTTOMLEFT", rel, "BOTTOMLEFT")
	R:SetPoint("TOPRIGHT", rel, "TOPRIGHT") R:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT")
	Mid:SetPoint("TOPLEFT", L, "TOPRIGHT") Mid:SetPoint("BOTTOMRIGHT", R, "BOTTOMLEFT")
	return setmetatable({ pieces = pieces }, SliceMT)
end
T.Slice3 = Slice3

-- A button-shaped strip (22 pixels high in the texture).
local BTN_TOP, BTN_BOTTOM = 5 / 32, 27 / 32
local function Strip(owner, file, layer, sub, rel)
	return Slice3(owner, file, layer, sub, 64, 8, 7, BTN_TOP, BTN_BOTTOM, rel)
end
T.Strip = Strip

---------------------------------------------------------------------------
-- Windows
---------------------------------------------------------------------------
-- Navy glass with a soft shadow, a faint map grid, a darker rim and a gold edge.
-- opts.alpha: how solid the glass is; opts.header: height of a lighter title band at the top.
function T:Window(f, opts)
	opts = opts or {}
	if f.SetBackdrop then f:SetBackdrop(nil) end
	local sk = f.nqSkin
	if not sk then
		sk = {}
		f.nqSkin = sk
		sk.shadow = Slice9(f, "Shadow", "BACKGROUND", -8, 24, 64, 24, 15)
		sk.shadow:SetColor({ 0, 0, 0 }, 0.55)
		sk.fill = Slice9(f, "Fill", "BACKGROUND", -7, 16, 64, 12)
		if not opts.plain then
			sk.grid = f:CreateTexture(nil, "BACKGROUND", nil, -6)
			sk.grid:SetTexture(M .. "Grid", "REPEAT", "REPEAT")
			sk.grid:SetHorizTile(true)
			sk.grid:SetVertTile(true)
			sk.grid:SetPoint("TOPLEFT", 5, -5)
			sk.grid:SetPoint("BOTTOMRIGHT", -5, 5)
			Tint(sk.grid, { 0.55, 0.72, 1 }, 0.035)
			sk.vignette = f:CreateTexture(nil, "BACKGROUND", nil, -5)
			sk.vignette:SetTexture(M .. "Vignette")
			sk.vignette:SetPoint("TOPLEFT", 3, -3)
			sk.vignette:SetPoint("BOTTOMRIGHT", -3, 3)
			sk.vignette:SetAlpha(0.4)
		end
		sk.edge = Slice9(f, "Edge", "BORDER", -2, 16, 64, 12)
	end
	sk.fill:SetColor(C.navy, opts.alpha or 0.97)
	sk.edge:SetColor(C.gold, 0.85)
	if opts.header then self:Header(f, opts.header) end
	return sk
end

-- A lighter band across the top of a window, ruled off in gold underneath.
function T:Header(f, height)
	local sk = f.nqSkin or self:Window(f)
	if not sk.head then
		sk.headAnchor = CreateFrame("Frame", nil, f)
		sk.headAnchor:SetPoint("TOPLEFT", 1, -1)
		sk.headAnchor:SetPoint("TOPRIGHT", -1, -1)
		sk.head = Slice9(f, "HeadFill", "BACKGROUND", -4, 16, 64, 11, 0, sk.headAnchor)
		sk.sheen = f:CreateTexture(nil, "BACKGROUND", nil, -3)
		sk.sheen:SetTexture(M .. "Sheen")
		sk.sheen:SetAllPoints(sk.headAnchor)
		Tint(sk.sheen, { 1, 1, 1 }, 0.05)
		sk.rule = f:CreateTexture(nil, "BORDER", nil, 1)
		sk.rule:SetTexture(M .. "Line")
		sk.rule:SetHeight(2)
		sk.rule:SetPoint("BOTTOMLEFT", sk.headAnchor, "BOTTOMLEFT", 8, -1)
		sk.rule:SetPoint("BOTTOMRIGHT", sk.headAnchor, "BOTTOMRIGHT", -8, -1)
		Tint(sk.rule, C.gold, 0.75)
	end
	sk.headAnchor:SetHeight(height)
	sk.head:SetColor(C.head, 0.95)
	return sk
end

-- A recessed area inside a window (a list, a side panel).
function T:Inset(f, alpha)
	if f.nqInset then return f.nqInset end
	local fill = Slice9(f, "Fill", "BACKGROUND", -6, 16, 64, 8)
	fill:SetColor(C.inset, alpha or 0.7)
	local edge = Slice9(f, "Edge", "BORDER", -2, 16, 64, 8)
	edge:SetColor(C.slateEdge, 0.45)
	f.nqInset = { fill = fill, edge = edge }
	return f.nqInset
end

-- A window title in gold.
function T:Title(fs, big)
	if not fs then return end
	fs:SetFontObject(big and self.fonts.titleBig or self.fonts.title)
	fs:SetTextColor(C.goldBright[1], C.goldBright[2], C.goldBright[3])
	return fs
end

-- The round X in a window's corner. Hides its parent unless given something else to do.
function T:CloseButton(parent, x, y, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(24, 24)
	b:SetPoint("TOPRIGHT", x or -8, y or -8)
	b.nqKind = "close"
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture(M .. "Circle")
	hl:SetSize(24, 24)
	hl:SetPoint("CENTER")
	Tint(hl, C.danger, 0.22)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(M .. "Close")
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")
	Tint(icon, C.muted)
	local hi = b:CreateTexture(nil, "HIGHLIGHT", nil, 1)
	hi:SetTexture(M .. "Close")
	hi:SetSize(18, 18)
	hi:SetPoint("CENTER")
	Tint(hi, { 1, 0.86, 0.82 })
	b:SetScript("OnClick", onClick or function(self)
		local p = self:GetParent()
		if p then p:Hide() end
	end)
	b:SetScript("PreClick", function() Sound("IG_MAINMENU_CLOSE") end)
	return b
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local function ButtonColors(b)
	local kind = b.nqStyle
	if kind == "primary" then
		b.nqFill:SetColor(C.gold, 1)
		b.nqEdge:SetColor(C.goldBright, 1)
	elseif kind == "ghost" then
		b.nqFill:SetColor(C.button, 0.35)
		b.nqEdge:SetColor(C.slateEdge, 0.7)
	else
		b.nqFill:SetColor(C.button, 0.95)
		b.nqEdge:SetColor(C.goldDim, 1)
	end
end

-- kind: nil (navy with a gold edge), "primary" (gold, for the main action) or "ghost" (quiet).
function T:Button(parent, text, width, onClick, kind)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width or 90, 22)
	b.nqKind, b.nqStyle = "button", kind or "default"
	b.nqFill = Strip(b, "Btn", "BACKGROUND", 1)
	b.nqEdge = Strip(b, "BtnEdge", "BORDER", 1)
	b.nqSel = Strip(b, "Btn", "BORDER", 0)
	b.nqSel:SetColor(C.gold, 0.18)
	b.nqSel:Hide()
	local hf = Strip(b, "Btn", "HIGHLIGHT", 0)
	hf:SetColor({ 1, 1, 1 }, kind == "primary" and 0.14 or 0.07)
	local he = Strip(b, "BtnEdge", "HIGHLIGHT", 1)
	he:SetColor(kind == "primary" and { 1, 1, 1 } or C.goldBright, 0.95)
	ButtonColors(b)

	local fs = b:CreateFontString(nil, "OVERLAY")
	fs:SetFontObject(kind == "primary" and self.fonts.buttonDark or self.fonts.button)
	fs:SetPoint("LEFT", 6, 0)
	fs:SetPoint("RIGHT", -6, 0)
	fs:SetWordWrap(false)
	b:SetFontString(fs)
	b:SetNormalFontObject(kind == "primary" and self.fonts.buttonDark or self.fonts.button)
	b:SetHighlightFontObject(kind == "primary" and self.fonts.buttonDark or self.fonts.buttonHi)
	b:SetDisabledFontObject(self.fonts.buttonOff)
	b:SetPushedTextOffset(1, -1)
	b:SetText(text or "")
	if onClick then b:SetScript("OnClick", onClick) end
	b:SetScript("PreClick", function() Sound("U_CHAT_SCROLL_BUTTON") end)

	-- Greyed out when disabled; a gold wash while held selected (a chosen view or topic).
	local enable, disable, lock, unlock = b.Enable, b.Disable, b.LockHighlight, b.UnlockHighlight
	function b:Enable() enable(self) self.nqFill:SetAlpha(1) self.nqEdge:SetAlpha(1) end
	function b:Disable() disable(self) self.nqFill:SetAlpha(0.45) self.nqEdge:SetAlpha(0.35) end
	function b:SetEnabled(v) if v then self:Enable() else self:Disable() end end
	function b:LockHighlight() lock(self) self.nqSel:Show() end
	function b:UnlockHighlight() unlock(self) self.nqSel:Hide() end
	return b
end

-- Makes a theme button the window's main action (gold), or back to the usual look.
function T:SetKind(b, kind)
	if not (b and b.nqFill) then return b end
	b.nqStyle = kind or "default"
	ButtonColors(b)
	local main = kind == "primary"
	b:SetNormalFontObject(main and self.fonts.buttonDark or self.fonts.button)
	b:SetHighlightFontObject(main and self.fonts.buttonDark or self.fonts.buttonHi)
	return b
end

-- A dropdown: a button with a chevron, its text to the left.
function T:Chevron(b)
	if b.nqChevron then return b.nqChevron end
	local a = b:CreateTexture(nil, "OVERLAY")
	a:SetTexture(M .. "ChevronDown")
	a:SetSize(14, 14)
	a:SetPoint("RIGHT", -6, 0)
	Tint(a, C.gold)
	b.nqChevron = a
	b.nqKind = "dropdown"
	local fs = b.GetFontString and b:GetFontString()
	if fs then
		fs:ClearAllPoints()
		fs:SetPoint("LEFT", 9, 0)
		fs:SetPoint("RIGHT", -22, 0)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
	end
	return a
end

-- A tab along the top of a window: gold text and a glowing gold underline when chosen.
function T:Tab(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width or 60, 24)
	b.nqKind = "tab"
	b.selFill = Strip(b, "Btn", "BACKGROUND", 1)
	b.selFill:SetColor(C.raised, 0.85)
	b.selFill:Hide()
	b.glow = b:CreateTexture(nil, "BORDER")
	b.glow:SetTexture(M .. "Glow")
	b.glow:SetHeight(14)
	b.glow:SetPoint("BOTTOMLEFT", 2, -6)
	b.glow:SetPoint("BOTTOMRIGHT", -2, -6)
	Tint(b.glow, C.gold, 0.35)
	b.glow:Hide()
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetTexture(M .. "Line")
	b.line:SetHeight(3)
	b.line:SetPoint("BOTTOMLEFT", 2, -1)
	b.line:SetPoint("BOTTOMRIGHT", -2, -1)
	Tint(b.line, C.goldBright, 1)
	b.line:Hide()
	local hl = Strip(b, "Btn", "HIGHLIGHT", 0)
	hl:SetColor({ 1, 1, 1 }, 0.06)
	local fs = b:CreateFontString(nil, "OVERLAY")
	fs:SetPoint("LEFT", 3, 0)
	fs:SetPoint("RIGHT", -3, 0)
	fs:SetWordWrap(false)
	b:SetFontString(fs)
	b:SetNormalFontObject(self.fonts.nav)
	b:SetHighlightFontObject(self.fonts.buttonHi)
	b:SetText(text or "")
	if onClick then b:SetScript("OnClick", onClick) end
	b:SetScript("PreClick", function() Sound("IG_CHARACTER_INFO_TAB") end)
	function b:SetSelected(v)
		self.nqSelected = v and true or false
		self.selFill:SetShown(self.nqSelected)
		self.line:SetShown(self.nqSelected)
		self.glow:SetShown(self.nqSelected)
		self:SetNormalFontObject(self.nqSelected and T.fonts.navOn or T.fonts.nav)
	end
	b.LockHighlight = function(self) self:SetSelected(true) end
	b.UnlockHighlight = function(self) self:SetSelected(false) end
	return b
end

-- A row in a side list (settings sections, help topics): an icon, a name, a gold bar when chosen.
function T:NavItem(parent, text, icon, width, height, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width or 180, height or 30)
	b.nqKind = "nav"
	b.sel = b:CreateTexture(nil, "BACKGROUND")
	b.sel:SetTexture(M .. "RowSel")
	b.sel:SetAllPoints()
	Tint(b.sel, C.gold, 0.9)
	b.sel:Hide()
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture(M .. "RowSel")
	hl:SetAllPoints()
	Tint(hl, C.teal, 0.5)
	if icon then
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetTexture(M .. icon)
		b.icon:SetSize(16, 16)
		b.icon:SetPoint("LEFT", 12, 0)
		Tint(b.icon, C.goldDim)
	end
	b.text = b:CreateFontString(nil, "OVERLAY")
	b.text:SetFontObject(self.fonts.nav)
	b.text:SetPoint("LEFT", icon and 36 or 14, 0)
	b.text:SetPoint("RIGHT", -8, 0)
	b.text:SetJustifyH("LEFT")
	b.text:SetWordWrap(false)
	b.text:SetText(text or "")
	function b:SetText(t) self.text:SetText(t or "") end
	function b:GetText() return self.text:GetText() end
	function b:SetSelected(v)
		self.nqSelected = v and true or false
		self.sel:SetShown(self.nqSelected)
		self.text:SetFontObject(self.nqSelected and T.fonts.navOn or T.fonts.nav)
		if self.icon then Tint(self.icon, self.nqSelected and C.goldBright or C.goldDim) end
	end
	b.LockHighlight = function(self) self:SetSelected(true) end
	b.UnlockHighlight = function(self) self:SetSelected(false) end
	if onClick then b:SetScript("OnClick", onClick) end
	b:SetScript("PreClick", function() Sound("U_CHAT_SCROLL_BUTTON") end)
	return b
end

---------------------------------------------------------------------------
-- Switches, check boxes, sliders, inputs
---------------------------------------------------------------------------
function T.ToggleLook(cb)
	local on = cb:GetChecked() and true or false
	cb.knob:ClearAllPoints()
	if on then
		cb.knob:SetPoint("RIGHT", -2, 0)
		Tint(cb.knob, { 1, 1, 1 })
		cb.track:SetColor(C.tealDim, 0.95)
		cb.edge:SetColor(C.teal, 1)
		cb.glow:Show()
	else
		cb.knob:SetPoint("LEFT", 2, 0)
		Tint(cb.knob, { 0.68, 0.73, 0.83 })
		cb.track:SetColor(C.slate, 0.95)
		cb.edge:SetColor(C.slateEdge, 1)
		cb.glow:Hide()
	end
end

-- An on/off switch. A CheckButton, so GetChecked and SetChecked work as for a check box.
function T:Toggle(parent)
	local cb = CreateFrame("CheckButton", nil, parent)
	cb:SetSize(34, 18)
	cb.nqKind = "toggle"
	cb.track = Slice3(cb, "Pill", "BACKGROUND", 1, 64, 16, 9)
	cb.edge = Slice3(cb, "PillEdge", "BORDER", 1, 64, 16, 9)
	local he = Slice3(cb, "PillEdge", "HIGHLIGHT", 2, 64, 16, 9)
	he:SetColor(C.goldBright, 0.9)
	cb.knob = cb:CreateTexture(nil, "ARTWORK", nil, 1)
	cb.knob:SetTexture(M .. "Circle")
	cb.knob:SetSize(14, 14)
	cb.glow = cb:CreateTexture(nil, "ARTWORK", nil, 0)
	cb.glow:SetTexture(M .. "Glow")
	cb.glow:SetSize(28, 28)
	cb.glow:SetPoint("CENTER", cb.knob, "CENTER")
	Tint(cb.glow, C.teal, 0.45)
	local set, enable, disable = cb.SetChecked, cb.Enable, cb.Disable
	function cb:SetChecked(v) set(self, v) T.ToggleLook(self) end
	function cb:Enable() enable(self) self:SetAlpha(1) end
	function cb:Disable() disable(self) self:SetAlpha(0.45) end
	function cb:SetEnabled(v) if v then self:Enable() else self:Disable() end end
	cb:SetScript("PostClick", function(self) T.ToggleLook(self) end)
	T.ToggleLook(cb)
	return cb
end

-- Restyles a check box (in lists, where a switch would be too big).
function T:Checkbox(cb)
	cb:SetNormalTexture(M .. "Box")
	cb:SetPushedTexture(M .. "Box")
	cb:SetHighlightTexture(M .. "BoxHover", "BLEND")
	cb:SetCheckedTexture(M .. "BoxCheck")
	cb:SetDisabledCheckedTexture(M .. "BoxCheck")
	local d = cb.GetDisabledCheckedTexture and cb:GetDisabledCheckedTexture()
	if d then d:SetDesaturated(true) d:SetAlpha(0.5) end
	cb.nqKind = cb.nqKind or "checkbox"
	return cb
end

-- A slider: a slate track, filled in gold up to a gold knob.
function T:Slider(parent, width)
	local s = CreateFrame("Slider", nil, parent)
	s:SetOrientation("HORIZONTAL")
	s:SetSize(width or 120, 16)
	s:SetHitRectInsets(-4, -4, -6, -6)
	s:EnableMouse(true)
	s.nqKind = "slider"
	local track = s:CreateTexture(nil, "BACKGROUND")
	track:SetTexture(M .. "Pill")
	track:SetHeight(6)
	track:SetPoint("LEFT", 0, 0)
	track:SetPoint("RIGHT", 0, 0)
	Tint(track, C.slate, 1)
	local thumb = s:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture(M .. "Circle")
	thumb:SetSize(14, 14)
	Tint(thumb, C.goldBright)
	s:SetThumbTexture(thumb)
	local fill = s:CreateTexture(nil, "ARTWORK")
	fill:SetTexture(M .. "Pill")
	fill:SetHeight(6)
	fill:SetPoint("LEFT", track, "LEFT")
	fill:SetPoint("RIGHT", thumb, "CENTER")
	Tint(fill, C.gold, 0.9)
	local dot = s:CreateTexture(nil, "OVERLAY", nil, 1)
	dot:SetTexture(M .. "Circle")
	dot:SetSize(5, 5)
	dot:SetPoint("CENTER", thumb, "CENTER")
	Tint(dot, C.navy)
	local glow = s:CreateTexture(nil, "HIGHLIGHT")
	glow:SetTexture(M .. "Glow")
	glow:SetSize(28, 28)
	glow:SetPoint("CENTER", thumb, "CENTER")
	Tint(glow, C.gold, 0.4)
	s.thumb, s.fill = thumb, fill
	s:SetMinMaxValues(0, 1)
	s:SetValueStep(1)
	s:SetObeyStepOnDrag(true)
	return s
end

-- A text box: a dark well, outlined in teal while you type in it.
function T:EditBox(parent, width, height)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetSize(width or 120, height or 22)
	e:SetFontObject(self.fonts.input)
	e:SetTextInsets(8, 8, 0, 0)
	e:SetAutoFocus(false)
	e:EnableMouse(true)
	e.nqKind = "edit"
	local fill = Strip(e, "Btn", "BACKGROUND", 0)
	fill:SetColor(C.inset, 0.95)
	local edge = Strip(e, "BtnEdge", "BORDER", 0)
	edge:SetColor(C.slateEdge, 1)
	local focus = Strip(e, "BtnEdge", "BORDER", 1)
	focus:SetColor(C.teal, 1)
	focus:Hide()
	e.nqFocus = focus
	e:HookScript("OnEditFocusGained", function(self) self.nqFocus:Show() end)
	e:HookScript("OnEditFocusLost", function(self) self.nqFocus:Hide() end)
	e:SetScript("OnEscapePressed", e.ClearFocus)
	e:SetScript("OnEnterPressed", e.ClearFocus)
	return e
end

-- A section heading: a gold diamond, the name, and a gold rule fading away to the right.
function T:Heading(parent, x, y, text, ruleWidth)
	local d = parent:CreateTexture(nil, "ARTWORK")
	d:SetTexture(M .. "Diamond")
	d:SetSize(10, 10)
	d:SetPoint("TOPLEFT", x, y - 2)
	Tint(d, C.gold)
	local fs = parent:CreateFontString(nil, "ARTWORK")
	fs:SetFontObject(self.fonts.heading)
	fs:SetPoint("TOPLEFT", x + 14, y)
	fs:SetText(text or "")
	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetTexture(M .. "LineRight")
	line:SetHeight(2)
	line:SetWidth(ruleWidth or 150)
	line:SetPoint("LEFT", fs, "RIGHT", 8, -1)
	Tint(line, C.gold, 0.6)
	fs.nqDiamond, fs.nqRule = d, line
	return fs
end

---------------------------------------------------------------------------
-- Lists and scrolling
---------------------------------------------------------------------------
-- A row's hover (teal) and selection (gold): a bar down the left and a wash fading right.
function T:Row(row, sel)
	row:SetHighlightTexture(M .. "RowSel", "BLEND")
	local h = row.GetHighlightTexture and row:GetHighlightTexture()
	if h then Tint(h, C.teal, 0.5) end
	if sel then
		sel:SetTexture(M .. "RowSel")
		Tint(sel, C.gold, 0.9)
	end
end

-- A scrolling area with a slim gold scroll bar. Returns the scroll frame and the frame to fill.
function T:Scroll(parent)
	local sf = CreateFrame("ScrollFrame", nil, parent)
	local content = CreateFrame("Frame", nil, sf)
	content:SetSize(10, 10)
	sf:SetScrollChild(content)
	local bar = CreateFrame("Slider", nil, parent)
	bar:SetOrientation("VERTICAL")
	bar:SetWidth(6)
	bar:EnableMouse(true)
	bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 6, 0)
	bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 6, 0)
	local track = bar:CreateTexture(nil, "BACKGROUND")
	track:SetTexture(M .. "PillV")
	track:SetAllPoints()
	Tint(track, C.slate, 0.6)
	local thumb = bar:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture(M .. "PillV")
	thumb:SetSize(6, 40)
	Tint(thumb, C.goldDim, 1)
	bar:SetThumbTexture(thumb)
	bar:SetMinMaxValues(0, 0)
	bar:SetValue(0)
	bar:Hide()
	bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v or 0) end)
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(self, delta)
		local max = self:GetVerticalScrollRange() or 0
		local v = math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - delta * 48))
		self:SetVerticalScroll(v)
		bar:SetValue(v)
	end)
	sf:SetScript("OnScrollRangeChanged", function(self, _, yr)
		yr = yr or self:GetVerticalScrollRange() or 0
		bar:SetMinMaxValues(0, yr)
		bar:SetShown(yr > 1)
		local h = self:GetHeight() or 0
		if h > 0 then thumb:SetHeight(math.max(24, h * h / (h + yr))) end
		if (self:GetVerticalScroll() or 0) > yr then self:SetVerticalScroll(yr) bar:SetValue(yr) end
	end)
	sf.bar, sf.content = bar, content
	function sf:ScrollTo(v)
		local max = self:GetVerticalScrollRange() or 0
		v = math.max(0, math.min(max, v or 0))
		self:SetVerticalScroll(v)
		bar:SetValue(v)
	end
	return sf, content
end

-- Restyles the scroll bar of the game's scroll frame template: a slim gold bar, no arrows.
function T:SkinScroll(sf)
	local bar = sf and sf.ScrollBar
	if type(bar) ~= "table" then return end
	for _, k in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
		local b = bar[k]
		if type(b) == "table" then b:SetAlpha(0) b:EnableMouse(false) end
	end
	for _, k in ipairs({ "Background", "Track", "Top", "Bottom", "Middle" }) do
		local r = bar[k]
		if type(r) == "table" and r.SetAlpha then r:SetAlpha(0) end
	end
	local thumb = bar.ThumbTexture
	if type(thumb) ~= "table" then thumb = bar.GetThumbTexture and bar:GetThumbTexture() end
	if type(thumb) == "table" then
		thumb:SetTexture(M .. "PillV")
		thumb:SetTexCoord(0, 1, 0, 1)
		thumb:SetWidth(6)
		Tint(thumb, C.goldDim, 1)
	end
	if not bar.nqTrack then
		bar.nqTrack = bar:CreateTexture(nil, "BACKGROUND")
		bar.nqTrack:SetTexture(M .. "PillV")
		bar.nqTrack:SetWidth(6)
		bar.nqTrack:SetPoint("TOP", 0, 0)
		bar.nqTrack:SetPoint("BOTTOM", 0, 0)
		Tint(bar.nqTrack, C.slate, 0.6)
	end
end

-- A gold glow that fades on a control, to show where something is (settings search).
function T:Flash(target, parent, width, height)
	local fl = self.flash
	if not fl then
		fl = CreateFrame("Frame", nil, parent)
		fl.tex = fl:CreateTexture(nil, "BACKGROUND")
		fl.tex:SetTexture(M .. "RowSel")
		fl.tex:SetAllPoints()
		Tint(fl.tex, C.gold, 1)
		self.flash = fl
	end
	fl:SetParent(parent)
	fl:SetFrameLevel(math.max(0, (parent:GetFrameLevel() or 1) - 0))
	fl:ClearAllPoints()
	fl:SetPoint("TOPLEFT", target, "TOPLEFT", -6, 5)
	fl:SetSize(width or 300, height or 30)
	fl.t = 0
	fl:SetAlpha(1)
	fl:Show()
	fl:SetScript("OnUpdate", function(self, elapsed)
		self.t = self.t + (elapsed or 0)
		local a = 1 - self.t / 1.8
		if a <= 0 then
			self:Hide()
			self:SetScript("OnUpdate", nil)
		else
			self:SetAlpha(a)
		end
	end)
	return fl
end

---------------------------------------------------------------------------
-- Dropdown menus: a navy list under the button, the current choice marked in teal.
---------------------------------------------------------------------------
local MENU_ROWS, MENU_ROW_H = 14, 22

local function BuildMenu()
	local m = CreateFrame("Frame", "NeverQuestThemeMenu", UIParent)
	m:SetFrameStrata("FULLSCREEN_DIALOG")
	m:SetClampedToScreen(true)
	m:EnableMouse(true)
	m:Hide()
	T:Window(m, { alpha = 0.98, plain = true })
	m.title = m:CreateFontString(nil, "OVERLAY")
	m.title:SetFontObject(T.fonts.small)
	m.title:SetPoint("TOPLEFT", 12, -8)
	m.title:SetPoint("RIGHT", -12, 0)
	m.title:SetJustifyH("LEFT")
	m.title:SetWordWrap(false)
	m.measure = m:CreateFontString(nil, "OVERLAY")
	m.measure:SetFontObject(T.fonts.body)
	m.measure:Hide()
	m.rows, m.offset = {}, 0
	for i = 1, MENU_ROWS do
		local row = CreateFrame("Button", nil, m)
		row:SetHeight(MENU_ROW_H)
		row:SetHighlightTexture(M .. "RowSel", "BLEND")
		local h = row.GetHighlightTexture and row:GetHighlightTexture()
		if h then Tint(h, C.teal, 0.55) end
		row.dot = row:CreateTexture(nil, "ARTWORK")
		row.dot:SetTexture(M .. "Circle")
		row.dot:SetSize(7, 7)
		row.dot:SetPoint("LEFT", 11, 0)
		Tint(row.dot, C.teal)
		row.text = row:CreateFontString(nil, "OVERLAY")
		row.text:SetFontObject(T.fonts.body)
		row.text:SetPoint("LEFT", 26, 0)
		row.text:SetPoint("RIGHT", -10, 0)
		row.text:SetJustifyH("LEFT")
		row.text:SetWordWrap(false)
		row:SetScript("OnClick", function(self) m:Pick(self.value) end)
		m.rows[i] = row
	end
	m.catcher = CreateFrame("Button", nil, UIParent)
	m.catcher:SetAllPoints(UIParent)
	m.catcher:SetFrameStrata("FULLSCREEN")
	m.catcher:EnableMouse(true)
	m.catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	m.catcher:SetScript("OnClick", function() m:Hide() end)
	m.catcher:Hide()
	m:SetScript("OnHide", function(self) self.catcher:Hide() end)
	m:EnableMouseWheel(true)
	m:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, #(self.values or {}) - MENU_ROWS)
		self.offset = math.max(0, math.min(max, self.offset - delta))
		self:Render()
	end)
	if UISpecialFrames then table.insert(UISpecialFrames, "NeverQuestThemeMenu") end

	function m:Label(v) return TR[v[2]] or tostring(v[2]) end

	function m:Render()
		local cur = self.get and self.get()
		local top = self.titleShown and 26 or 6
		for i, row in ipairs(self.rows) do
			local v = self.values[i + self.offset]
			if v and i <= MENU_ROWS then
				row.value = v[1]
				row.text:SetText(self:Label(v))
				local on = (v[1] == cur)
				row.dot:SetShown(on)
				row.text:SetTextColor(on and C.goldBright[1] or C.text[1], on and C.goldBright[2] or C.text[2], on and C.goldBright[3] or C.text[3])
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", 4, -top - (i - 1) * MENU_ROW_H)
				row:SetPoint("RIGHT", -4, 0)
				row:Show()
			else
				row.value = nil
				row:Hide()
			end
		end
	end

	function m:Pick(value)
		local set = self.set
		self:Hide()
		Sound("U_CHAT_SCROLL_BUTTON")
		if set and value ~= nil then set(value) end
	end

	function m:Open(owner, title, values, get, set)
		self.values, self.get, self.set, self.offset, self.owner = values or {}, get, set, 0, owner
		self.titleShown = title and title ~= ""
		self.title:SetText(self.titleShown and title or "")
		self.title:SetShown(self.titleShown and true or false)
		local w = 0
		if self.titleShown then
			self.measure:SetFontObject(T.fonts.small)
			self.measure:SetText(title)
			w = (self.measure:GetStringWidth() or 0) + 24
		end
		self.measure:SetFontObject(T.fonts.body)
		local cur, curIndex = get and get(), 1
		for i, v in ipairs(self.values) do
			self.measure:SetText(self:Label(v))
			w = math.max(w, (self.measure:GetStringWidth() or 0) + 44)
			if v[1] == cur then curIndex = i end
		end
		-- start with the current choice in view
		if curIndex > MENU_ROWS then self.offset = math.min(#self.values - MENU_ROWS, curIndex - math.floor(MENU_ROWS / 2)) end
		local ow = owner and owner.GetWidth and owner:GetWidth() or 0
		w = math.min(380, math.max(w, ow or 0, 120))
		local n = math.min(MENU_ROWS, #self.values)
		self:SetSize(w, (self.titleShown and 26 or 6) + n * MENU_ROW_H + 8)
		self:ClearAllPoints()
		local bottom = owner and owner.GetBottom and owner:GetBottom()
		local scale = owner and owner.GetEffectiveScale and owner:GetEffectiveScale() or 1
		local uiScale = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
		if owner and bottom and (bottom * scale / uiScale) < self:GetHeight() + 20 then
			self:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 3)
		elseif owner then
			self:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -3)
		else
			self:SetPoint("CENTER")
		end
		self:Render()
		self.catcher:Show()
		self:Show()
		if self.Raise then self:Raise() end
		Sound("U_CHAT_SCROLL_BUTTON")
	end
	return m
end

-- Opens the menu of { value, label } choices under owner; picking one calls set(value).
function T:Menu(owner, title, values, get, set)
	self.menu = self.menu or BuildMenu()
	self.menu:Open(owner, title, values, get, set)
	return true
end

ns:OnInit(function() T:ApplyFonts() end)
