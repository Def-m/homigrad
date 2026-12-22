-- Karma client: forgiveness menu (dead players press F) and admin readout

local COL_BG       = Color(10, 10, 19, 235)
local COL_LINE     = Color(255, 255, 255, 25)
local COL_LINE_HI  = Color(255, 255, 255, 70)
local COL_ROW      = Color(0, 0, 0, 120)
local COL_ROW_HOV  = Color(255, 255, 255, 10)
local COL_RED      = Color(192, 0, 0, 255)
local COL_TEXT     = Color(225, 225, 225, 255)
local COL_TEXT_DIM = Color(105, 105, 105, 255)

local function Unit(v)
	return math.Round(v * math.Clamp(math.min(ScrW(), ScrH()) / 1080, 0.65, 1))
end

surface.CreateFont("HG_Karma_Title", {font = "Verily Serif Mono", size = math.max(20, Unit(30)), weight = 800, antialias = true})
surface.CreateFont("HG_Karma_Item", {font = "Verily Serif Mono", size = math.max(14, Unit(17)), weight = 200, antialias = true})

-- amount is karma lost (an innocent kill costs 100, 200 for police)
local function harmText(amount)
	if amount >= 95 then return "killed you"
	elseif amount >= 60 then return "basically killed you"
	elseif amount >= 30 then return "seriously injured you"
	elseif amount >= 15 then return "mildly injured you"
	end
	return "damaged you a bit"
end

local forgiveMenu
local OpenForgiveMenu

OpenForgiveMenu = function(list)
	if IsValid(forgiveMenu) then forgiveMenu:Remove() end

	local S = HGUI.Scale
	local rowH = S(34)
	local count = #list
	local w = math.min(S(560), ScrW() - 40)
	local h = math.Clamp(S(80) + math.max(count, 1) * rowH + S(20), S(160), S(480))

	local frame, body = HGUI.Frame("GUILT", w, h)
	forgiveMenu = frame

	HGUI.Header(body, count == 0 and "This round" or "People who hurt you")

	if count == 0 then
		local empty = vgui.Create("DLabel", body)
		empty:Dock(FILL)
		empty:SetText("Nobody hurt you unfairly this round.")
		empty:SetFont("HGUI_Text")
		empty:SetTextColor(HGUI.TEXT_DIM)
		empty:SetContentAlignment(5)
		return
	end

	local scroll = vgui.Create("DScrollPanel", body)
	scroll:Dock(FILL)
	HGUI.StyleScroll(scroll)

	local i = 0
	for _, v in ipairs(list) do
		local ply, amount = v[1], v[2]
		if not IsValid(ply) then continue end
		i = i + 1
		local index = i

		local row = scroll:Add("DPanel")
		row:Dock(TOP)
		row:SetTall(rowH)
		row.Paint = function(self, pw, ph)
			HGUI.PaintRow(self, pw, ph, index)
			local name = IsValid(ply) and ply:Name() or "?"
			draw.SimpleText(name .. " " .. harmText(amount) .. ".", "HGUI_Text", S(8), ph / 2, HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local btn = HGUI.Button(row, "Forgive (+" .. math.Round(amount) .. " karma)", "primary")
		btn:Dock(RIGHT)
		btn:DockMargin(0, S(5), S(6), S(5))
		btn:SetWide(S(170))
		btn.DoClick = function()
			HGUI.Click()
			net.Start("hg_karma_forgive")
				net.WriteEntity(ply)
			net.SendToServer()
		end
	end
end

net.Receive("hg_karma_forgive_menu", function()
	local list = {}
	for i = 1, net.ReadUInt(8) do
		list[#list + 1] = {net.ReadEntity(), net.ReadFloat()}
	end

	-- Refresh only if open or just requested
	OpenForgiveMenu(list)
end)

concommand.Add("hg_karma_menu", function()
	net.Start("hg_karma_forgive_menu")
	net.SendToServer()
end)

-- "Press F to open forgiveness menu." for a few seconds after you die
local showUntil = 0
local pressed

hook.Add("Player Death", "hg_karma_prompt", function(ply)
	if ply == LocalPlayer() then showUntil = CurTime() + 6 end
end)

gameevent.Listen("entity_killed")
hook.Add("entity_killed", "hg_karma_prompt", function(data)
	local ent = Entity(data.entindex_killed or -1)
	if ent == LocalPlayer() then showUntil = CurTime() + 6 end
end)

hook.Add("HUDPaint", "hg_karma_prompt", function()
	local lply = LocalPlayer()
	if not IsValid(lply) or lply:Alive() then return end

	if showUntil > CurTime() then
		draw.SimpleTextOutlined("Press F to open forgiveness menu.", "HomigradFontBig", ScrW() / 2, ScrH() / 25 * 24, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
	end

	if input.IsKeyDown(KEY_F) and not gui.IsGameUIVisible() and not IsValid(vgui.GetKeyboardFocus()) and not IsValid(forgiveMenu) then
		if not pressed then
			pressed = true
			showUntil = 0
			RunConsoleCommand("hg_karma_menu")
		end
	else
		pressed = nil
	end
end)

-- Admin: print everyone's live karma and guilt to console
concommand.Add("hg_getkarma", function()
	if not LocalPlayer():IsAdmin() then return end
	net.Start("hg_karma_get")
	net.SendToServer()
end)

net.Receive("hg_karma_get", function()
	local text = "\nPlayers karma / guilt:\n"
	for i = 1, net.ReadUInt(8) do
		local name, karma, guilt = net.ReadString(), net.ReadFloat(), net.ReadFloat()
		text = text .. "\t" .. name .. "\tkarma " .. math.Round(karma) .. "/1000\tguilt " .. math.Round(guilt) .. "%\n"
	end
	MsgC(color_white, text)
	chat.AddText(COL_RED, "[Karma] ", COL_TEXT, "Printed everyone's karma and guilt to console.")
end)
