-- Chudigrad UI kit: GMod spawn menu look (grey frames, blue title bars, striped lists), darkened.
-- Used by the Karma menu, Admin Panel and Game Mode Queue.

HGUI = HGUI or {}

HGUI.FRAME = Color(52, 54, 58, 245)
HGUI.INNER = Color(34, 36, 40)
HGUI.ROW = Color(42, 44, 49)
HGUI.ROW_ALT = Color(38, 40, 44)
HGUI.ROW_HOV = Color(52, 56, 64)
HGUI.BORDER = Color(20, 21, 24)
HGUI.TEXT = Color(220, 222, 226)
HGUI.TEXT_DIM = Color(150, 154, 160)
HGUI.BLUE_TOP = Color(78, 145, 222)
HGUI.BLUE_BOT = Color(50, 110, 190)
HGUI.BTN = Color(56, 59, 66)
HGUI.BTN_HOV = Color(70, 74, 82)
HGUI.RED = Color(200, 60, 60)
HGUI.RED_HOV = Color(225, 80, 80)
HGUI.YELLOW = Color(200, 165, 40)

local gradDown = Material("gui/gradient_down")

function HGUI.Scale(v)
	return math.Round(v * math.Clamp(ScrH() / 1080, 0.75, 2))
end
local S = HGUI.Scale

local function Fonts()
	surface.CreateFont("HGUI_Text", {font = "Tahoma", size = S(15), weight = 500, antialias = true})
	surface.CreateFont("HGUI_Bold", {font = "Tahoma", size = S(15), weight = 800, antialias = true})
	surface.CreateFont("HGUI_Big", {font = "Tahoma", size = S(18), weight = 800, antialias = true})
	surface.CreateFont("HGUI_Title", {font = "Tahoma", size = S(16), weight = 800, antialias = true})
end
Fonts()
hook.Add("OnScreenSizeChanged", "HGUI_Fonts", Fonts)

function HGUI.Click() surface.PlaySound("garrysmod/ui_click.wav") end
function HGUI.Hover() surface.PlaySound("garrysmod/ui_hover.wav") end

function HGUI.BlueBar(x, y, w, h)
	surface.SetDrawColor(HGUI.BLUE_BOT)
	surface.DrawRect(x, y, w, h)
	surface.SetMaterial(gradDown)
	surface.SetDrawColor(HGUI.BLUE_TOP)
	surface.DrawTexturedRect(x, y, w, h)
end

function HGUI.Inset(w, h)
	surface.SetDrawColor(HGUI.BORDER)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(HGUI.INNER)
	surface.DrawRect(1, 1, w - 2, h - 2)
end

-- Frame with a blue title bar and close button. Returns frame, body.
-- subFunc (optional) returns a grey line of text shown under the title bar.
function HGUI.Frame(title, w, h, subFunc)
	local frame = vgui.Create("DFrame")
	frame:SetSize(w, h)
	frame:Center()
	frame:SetTitle("")
	frame:ShowCloseButton(false)
	frame:SetDraggable(true)
	frame:DockPadding(S(6), S(30), S(6), S(6))
	frame:MakePopup()
	frame:SetKeyboardInputEnabled(false)

	frame.Paint = function(s, pw, ph)
		draw.RoundedBox(4, 0, 0, pw, ph, HGUI.BORDER)
		draw.RoundedBox(4, 1, 1, pw - 2, ph - 2, HGUI.FRAME)
		HGUI.BlueBar(1, 1, pw - 2, S(24))
		draw.SimpleText(title, "HGUI_Title", S(8), 1 + S(12), color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	local close = vgui.Create("DButton", frame)
	close:SetText("")
	close:SetSize(S(30), S(18))
	close.PerformLayout = function(s) s:SetPos(frame:GetWide() - s:GetWide() - S(4), 1 + S(3)) end
	close.OnCursorEntered = HGUI.Hover
	close.DoClick = function() HGUI.Click() frame:Close() end
	close.Paint = function(s, pw, ph)
		draw.RoundedBox(3, 0, 0, pw, ph, s:IsHovered() and HGUI.RED_HOV or HGUI.RED)
		draw.SimpleText("×", "HGUI_Big", pw / 2, ph / 2 - 1, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return true
	end
	frame.OnSizeChanged = function() close:InvalidateLayout() end

	local body = vgui.Create("DPanel", frame)
	body:Dock(FILL)
	body:DockPadding(S(8), S(8), S(8), S(8))
	body.Paint = function(s, pw, ph) HGUI.Inset(pw, ph) end

	if subFunc then
		local sub = vgui.Create("DPanel", body)
		sub:Dock(TOP)
		sub:SetTall(S(20))
		sub:DockMargin(0, 0, 0, S(6))
		sub.Paint = function(s, pw, ph)
			draw.SimpleText(subFunc() or "", "HGUI_Text", 0, ph / 2, HGUI.TEXT_DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	return frame, body
end

-- Blue category header, like "Constraints" in the tool list
function HGUI.Header(parent, text)
	local bar = vgui.Create("DPanel", parent)
	bar:Dock(TOP)
	bar:SetTall(S(20))
	bar:DockMargin(0, 0, 0, S(4))
	bar.Paint = function(s, pw, ph)
		HGUI.BlueBar(0, 0, pw, ph)
		draw.SimpleText(text, "HGUI_Bold", S(6), ph / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	return bar
end

-- Grey rounded button. style: nil, "danger" (red) or "primary" (blue)
function HGUI.Button(parent, text, style, font)
	local btn = vgui.Create("DButton", parent)
	btn:SetText("")
	btn.Label = text
	btn.OnCursorEntered = HGUI.Hover
	btn.Paint = function(s, pw, ph)
		local hov = s:IsHovered() and s:IsEnabled()
		local bg = hov and HGUI.BTN_HOV or HGUI.BTN
		if style == "danger" then bg = hov and HGUI.RED_HOV or HGUI.RED end
		if style == "primary" then bg = hov and HGUI.BLUE_TOP or HGUI.BLUE_BOT end

		draw.RoundedBox(3, 0, 0, pw, ph, HGUI.BORDER)
		draw.RoundedBox(3, 1, 1, pw - 2, ph - 2, bg)
		draw.SimpleText(s.Label, font or "HGUI_Text", pw / 2, ph / 2, (style and color_white) or HGUI.TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return true
	end
	return btn
end

-- Row background for striped lists (index = row number)
function HGUI.PaintRow(panel, w, h, index, highlight)
	local hov = panel:IsHovered() or panel:IsChildHovered()
	local col = highlight or (hov and HGUI.ROW_HOV) or (index % 2 == 0 and HGUI.ROW_ALT or HGUI.ROW)
	surface.SetDrawColor(col)
	surface.DrawRect(0, 0, w, h)
end

function HGUI.StyleScroll(scroll)
	local bar = scroll:GetVBar()
	bar:SetWide(S(8))
	bar:SetHideButtons(true)
	bar.Paint = function(s, w, h)
		surface.SetDrawColor(HGUI.BORDER)
		surface.DrawRect(0, 0, w, h)
	end
	bar.btnGrip.Paint = function(s, w, h)
		draw.RoundedBox(3, 1, 0, w - 2, h, s:IsHovered() and HGUI.BTN_HOV or HGUI.BTN)
	end
end

-- Checkbox-style toggle
function HGUI.Toggle(parent, getState, onClick)
	local t = vgui.Create("DButton", parent)
	t:SetText("")
	t:SetSize(S(18), S(18))
	t.OnCursorEntered = HGUI.Hover
	t.DoClick = function() HGUI.Click() onClick() end
	t.Paint = function(s, w, h)
		draw.RoundedBox(3, 0, 0, w, h, HGUI.BORDER)
		draw.RoundedBox(3, 1, 1, w - 2, h - 2, s:IsHovered() and HGUI.BTN_HOV or HGUI.BTN)
		if getState() then
			draw.RoundedBox(2, S(4), S(4), w - S(8), h - S(8), HGUI.BLUE_TOP)
		end
		return true
	end
	return t
end
