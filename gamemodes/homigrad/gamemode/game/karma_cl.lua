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

local function harmText(amount)
	if amount >= 25 then return "killed you"
	elseif amount >= 15 then return "basically killed you"
	elseif amount >= 6 then return "seriously injured you"
	elseif amount >= 3 then return "mildly injured you"
	end
	return "damaged you a bit"
end

local forgiveMenu
local OpenForgiveMenu

OpenForgiveMenu = function(list)
	if IsValid(forgiveMenu) then forgiveMenu:Remove() end

	local rowH = Unit(38)
	local count = #list
	local w = math.min(Unit(560), ScrW() - 40)
	local h = math.Clamp(Unit(70) + math.max(count, 2) * (rowH + Unit(5)) + Unit(16), Unit(200), Unit(460))

	local frame = vgui.Create("DFrame")
	forgiveMenu = frame
	frame:SetTitle("")
	frame:SetSize(w, h)
	frame:Center()
	frame:ShowCloseButton(false)
	frame:MakePopup()
	frame:SetKeyboardInputEnabled(false)

	frame.Paint = function(self, pw, ph)
		draw.RoundedBox(0, 0, 0, pw, ph, COL_BG)
		surface.SetDrawColor(COL_LINE)
		surface.DrawOutlinedRect(0, 0, pw, ph, 1)
		draw.SimpleTextOutlined("Karma", "HG_Karma_Title", Unit(14), Unit(8), COL_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
		surface.SetDrawColor(COL_LINE)
		surface.DrawRect(Unit(14), Unit(48), pw - Unit(28), 1)
		surface.SetDrawColor(COL_RED)
		surface.DrawRect(Unit(14), Unit(48), Unit(24), 1)
	end

	local close = vgui.Create("DButton", frame)
	close:SetSize(Unit(30), Unit(30))
	close:SetPos(w - Unit(40), Unit(10))
	close:SetText("")
	close.Paint = function(self, pw, ph)
		draw.SimpleText("X", "HG_Karma_Item", pw / 2, ph / 2, self:IsHovered() and COL_RED or COL_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return true
	end
	close.DoClick = function() frame:Remove() end

	local scroll = vgui.Create("DScrollPanel", frame)
	scroll:Dock(FILL)
	scroll:DockMargin(Unit(8), Unit(32), Unit(8), Unit(8))

	if count == 0 then
		local empty = vgui.Create("DLabel", scroll)
		empty:Dock(TOP)
		empty:SetTall(Unit(60))
		empty:SetText("Nobody hurt you unfairly this round.")
		empty:SetFont("HG_Karma_Item")
		empty:SetTextColor(COL_TEXT_DIM)
		empty:SetContentAlignment(5)
		return
	end

	for _, v in ipairs(list) do
		local ply, amount = v[1], v[2]
		if not IsValid(ply) then continue end

		local but = scroll:Add("DButton")
		but:Dock(TOP)
		but:DockMargin(0, 0, 0, Unit(5))
		but:SetTall(rowH)
		but:SetText("")
		but.Paint = function(self, pw, ph)
			surface.SetDrawColor(COL_ROW)
			surface.DrawRect(0, 0, pw, ph)
			if self:IsHovered() then
				surface.SetDrawColor(COL_ROW_HOV)
				surface.DrawRect(0, 0, pw, ph)
			end
			surface.SetDrawColor(self:IsHovered() and COL_LINE_HI or COL_LINE)
			surface.DrawRect(0, 0, math.max(2, Unit(3)), ph)

			local name = IsValid(ply) and ply:Name() or "?"
			draw.SimpleText(name .. " " .. harmText(amount) .. ".", "HG_Karma_Item", Unit(12), ph / 2, COL_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText("Forgive (+" .. math.Round(amount, 1) .. " karma)", "HG_Karma_Item", pw - Unit(10), ph / 2, self:IsHovered() and COL_TEXT or COL_TEXT_DIM, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			return true
		end
		but.DoClick = function()
			surface.PlaySound("ui/buttonclick.wav")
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

-- Admin: print everyone's live karma to console
concommand.Add("hg_getkarma", function()
	if not LocalPlayer():IsAdmin() then return end
	net.Start("hg_karma_get")
	net.SendToServer()
end)

net.Receive("hg_karma_get", function()
	local text = "\nPlayers karma:\n"
	for i = 1, net.ReadUInt(8) do
		text = text .. "\t" .. net.ReadString() .. "'s karma is " .. math.Round(net.ReadFloat(), 2) .. "\n"
	end
	MsgC(color_white, text)
	chat.AddText(COL_RED, "[Karma] ", COL_TEXT, "Printed everyone's karma to console.")
end)
