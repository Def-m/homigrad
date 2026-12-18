-- Admin Panel (F6) + Game Mode Queue, ported from Chudmorse / Z-City's cl_modeselect_menu.lua

hg = hg or {}

local MQ = {modes = {}, queue = {}, force = "", current = "", next = ""}
local queueManagerInstance
local isMenuOpen

------------------------------------------------------------------
-- Palette (same values as Z-City's F6 menu)
------------------------------------------------------------------
local COL_BG        = Color(10, 10, 19, 235)
local COL_GRAD_R    = Color(18, 18, 18, 65)
local COL_GRAD_D    = Color(100, 100, 100, 35)
local COL_LINE      = Color(255, 255, 255, 25)
local COL_LINE_HI   = Color(255, 255, 255, 70)
local COL_ROW       = Color(0, 0, 0, 120)
local COL_ROW_HOV   = Color(255, 255, 255, 10)
local COL_RED       = Color(192, 0, 0, 255)
local COL_RED_DIM   = Color(192, 0, 0, 90)
local COL_TEXT      = Color(225, 225, 225, 255)
local COL_TEXT_DIM  = Color(105, 105, 105, 255)
local COL_OUTLINE   = Color(0, 0, 0, 235)

local gradient_l = surface.GetTextureID("vgui/gradient-l")
local gradient_r = surface.GetTextureID("vgui/gradient-r")
local gradient_d = surface.GetTextureID("vgui/gradient-d")

local function MenuUnit(num)
	return math.floor(num * math.min(ScrW(), ScrH()) / 1000)
end

local MENU_FONT = "Verily Serif Mono"
local function CreateF6Fonts()
	surface.CreateFont("HG_QM_Title",    {font = MENU_FONT, size = math.max(22, MenuUnit(34)), weight = 800, antialias = true})
	surface.CreateFont("HG_QM_Big",      {font = MENU_FONT, size = math.max(20, MenuUnit(30)), weight = 200, antialias = true})
	surface.CreateFont("HG_QM_Category", {font = MENU_FONT, size = math.max(14, MenuUnit(16)), weight = 200, antialias = true})
	surface.CreateFont("HG_QM_Item",     {font = MENU_FONT, size = math.max(15, MenuUnit(19)), weight = 200, antialias = true})
	surface.CreateFont("HG_QM_Small",    {font = MENU_FONT, size = math.max(12, MenuUnit(14)), weight = 200, antialias = true})
	surface.CreateFont("HG_QM_Btn",      {font = MENU_FONT, size = math.max(13, MenuUnit(16)), weight = 200, antialias = true})
end
CreateF6Fonts()
hook.Add("OnScreenSizeChanged", "HG_F6Menu_Fonts", CreateF6Fonts)

local function UISound(path, fallback)
	return file.Exists("sound/" .. path, "GAME") and path or fallback
end
local SND_CLICK   = UISound("ui/rem_select.wav", "ui/buttonclick.wav")
local SND_RELEASE = UISound("ui/rem_select.wav", "ui/buttonclickrelease.wav")
local SND_HOVER   = UISound("ui/rem_hover.wav", "ui/buttonrollover.wav")
local SND_TYPE    = UISound("shitty/tap-resonant.wav", nil)

local lastTypeSound = 0
local function PlayTypeSound()
	if not SND_TYPE or RealTime() - lastTypeSound < 0.03 then return end
	lastTypeSound = RealTime()
	local ply = LocalPlayer()
	if IsValid(ply) then ply:EmitSound(SND_TYPE, 55, 102, 0.25) end
end

local function FT(speed) return math.Clamp(FrameTime() * speed * 60, 0, 1) end

local function GetModeName(key)
	for _, mode in ipairs(MQ.modes) do
		if mode.key == key then return language.GetPhrase(mode.name) end
	end
	return key
end

local function ForceActive()
	return MQ.force ~= nil and MQ.force ~= ""
end

------------------------------------------------------------------
-- Drawing helpers
------------------------------------------------------------------
local function DrawFrameBG(self, w, h)
	draw.RoundedBox(0, 0, 0, w, h, COL_BG)
	surface.SetDrawColor(COL_GRAD_R)
	surface.SetTexture(gradient_r)
	surface.DrawTexturedRect(0, 0, w, h)
	surface.SetDrawColor(COL_BG)
	surface.SetTexture(gradient_l)
	surface.DrawTexturedRect(0, 0, w * 0.6, h)
	surface.SetDrawColor(COL_GRAD_D)
	surface.SetTexture(gradient_d)
	surface.DrawTexturedRect(0, 0, w, h)
	surface.SetDrawColor(COL_LINE)
	surface.DrawOutlinedRect(0, 0, w, h, 1)
end

local function OutlinedText(text, font, x, y, col, ax, ay)
	draw.SimpleTextOutlined(text, font, x, y, col, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_CENTER, 1, COL_OUTLINE)
end

local function DrawTitle(text, sub, x, y)
	surface.SetFont("HG_QM_Title")
	local _, th = surface.GetTextSize(text)
	OutlinedText(text, "HG_QM_Title", x, y, COL_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	if sub then
		draw.SimpleText(sub, "HG_QM_Small", x + 2, y + th, COL_TEXT_DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
end

-- Typewriter reveal: unrevealed characters show as '#'
local function Typewrite(btn, text, speed)
	btn.TypeStart = btn.TypeStart or RealTime()
	local shown = math.min(#text, math.floor((RealTime() - btn.TypeStart) * (speed or 30)))
	if shown > (btn.TypeShown or 0) then
		btn.TypeShown = shown
		if btn.TypeSound then PlayTypeSound() end
	end
	if shown >= #text then return text end
	return text:sub(1, shown) .. string.rep("#", #text - shown)
end

-- Hover = flashing white/black text with inverse outline, growing underline, nudge right
local function PaintRemText(btn, w, h, text, font, baseCol, align)
	local hovered = btn:IsHovered() and btn:IsEnabled()
	btn.HoverLerp = Lerp(FT(0.2), btn.HoverLerp or 0, hovered and 1 or 0)
	local col, outline = baseCol, COL_OUTLINE
	if hovered then
		local v = (0.5 + 0.5 * math.sin(CurTime() * 10)) * 255
		col = Color(v, v, v, 255)
		outline = Color(255 - v, 255 - v, 255 - v, 255)
	end
	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)
	local x
	if align == TEXT_ALIGN_CENTER then
		x = w / 2 - tw / 2
	else
		x = MenuUnit(6) + btn.HoverLerp * MenuUnit(6)
	end
	draw.SimpleTextOutlined(text, font, x, h / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 1, outline)
	if btn.HoverLerp > 0.01 then
		surface.SetDrawColor(btn.UnderlineCol or color_white)
		surface.DrawRect(x, h / 2 + th / 2, tw * btn.HoverLerp, math.max(1, MenuUnit(1)))
	end
end

local function RemButton(parent, text, style)
	local btn = vgui.Create("DButton", parent)
	btn:SetText("")
	btn.Label = text
	btn.OnCursorEntered = function() surface.PlaySound(SND_HOVER) end
	local border = style == "red" and COL_RED_DIM or (style == "white" and COL_LINE_HI or COL_LINE)
	local textCol = style == "red" and COL_RED or COL_TEXT
	btn.UnderlineCol = style == "red" and COL_RED or color_white
	btn.Paint = function(self, w, h)
		surface.SetDrawColor(COL_ROW)
		surface.DrawRect(0, 0, w, h)
		if self:IsHovered() then
			surface.SetDrawColor(COL_ROW_HOV)
			surface.DrawRect(0, 0, w, h)
		end
		surface.SetDrawColor(self:IsHovered() and (style == "red" and COL_RED or COL_LINE_HI) or border)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		PaintRemText(self, w, h, Typewrite(self, self.Label, 40), "HG_QM_Btn", textCol, TEXT_ALIGN_CENTER)
		return true
	end
	return btn
end

local function CreateToggle(parent, getState, onClick)
	local toggle = vgui.Create("DButton", parent)
	toggle:SetText("")
	toggle:SetSize(MenuUnit(46), MenuUnit(22))
	local anim = getState() and 1 or 0
	toggle.Paint = function(self, w, h)
		anim = Lerp(FT(0.18), anim, getState() and 1 or 0)
		surface.SetDrawColor(COL_ROW)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(self:IsHovered() and COL_LINE_HI or COL_LINE)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		local pad = math.max(3, MenuUnit(4))
		local ks = h - pad * 2
		local kx = Lerp(anim, pad, w - ks - pad)
		local g = Lerp(anim, 90, 0)
		surface.SetDrawColor(Lerp(anim, 90, COL_RED.r), g, g, 255)
		surface.DrawRect(kx, pad, ks, ks)
		return true
	end
	toggle.OnCursorEntered = function() surface.PlaySound(SND_HOVER) end
	toggle.DoClick = function()
		surface.PlaySound(SND_CLICK)
		onClick()
	end
	return toggle
end

local function StyleScroll(scroll)
	local bar = scroll:GetVBar()
	bar:SetWide(math.max(4, MenuUnit(4)))
	bar:SetHideButtons(true)
	bar.Paint = function(self, w, h)
		surface.SetDrawColor(0, 0, 0, 90)
		surface.DrawRect(0, 0, w, h)
	end
	bar.btnGrip.Paint = function(self, w, h)
		surface.SetDrawColor(self:IsHovered() and COL_LINE_HI or COL_LINE)
		surface.DrawRect(0, 0, w, h)
	end
end

local function CreateCategoryBar(parent, text)
	local bar = vgui.Create("DPanel", parent)
	bar:Dock(TOP)
	bar:SetTall(MenuUnit(28))
	bar:DockMargin(0, 0, 0, MenuUnit(8))
	bar.Paint = function(self, w, h)
		draw.SimpleText(string.upper(text), "HG_QM_Category", 2, h / 2 - 1, COL_TEXT_DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetDrawColor(COL_LINE)
		surface.DrawRect(0, h - 1, w, 1)
		surface.SetDrawColor(COL_RED)
		surface.DrawRect(0, h - 1, MenuUnit(24), 1)
	end
	return bar
end

local function AddCloseButton(parent, frame)
	local btn = vgui.Create("DButton", parent)
	btn:SetSize(MenuUnit(34), MenuUnit(34))
	btn:Dock(RIGHT)
	btn:DockMargin(0, MenuUnit(6), MenuUnit(4), MenuUnit(12))
	btn:SetText("")
	btn.Paint = function(self, w, h)
		local col = self:IsHovered() and COL_RED or COL_TEXT
		local m = math.floor(w * 0.3)
		surface.SetDrawColor(COL_OUTLINE)
		for i = -2, 2 do
			surface.DrawLine(m, m + i, w - m, h - m + i)
			surface.DrawLine(w - m, m + i, m, h - m + i)
		end
		surface.SetDrawColor(col)
		for i = -1, 1 do
			surface.DrawLine(m, m + i, w - m, h - m + i)
			surface.DrawLine(w - m, m + i, m, h - m + i)
		end
		return true
	end
	btn.OnCursorEntered = function() surface.PlaySound(SND_HOVER) end
	btn.DoClick = function()
		surface.PlaySound(SND_RELEASE)
		frame:Close()
	end
	return btn
end

local function CreateHeader(parent, frame, title, subFunc)
	local header = vgui.Create("DPanel", parent)
	header:Dock(TOP)
	header:SetTall(MenuUnit(64))
	header:DockMargin(0, 0, 0, MenuUnit(10))
	header.Paint = function(self, w, h)
		DrawTitle(title, subFunc and subFunc() or nil, MenuUnit(14), MenuUnit(4))
		surface.SetDrawColor(COL_LINE)
		surface.DrawRect(MenuUnit(14), h - 1, w - MenuUnit(28), 1)
	end
	AddCloseButton(header, frame)
	return header
end

local function MapSub()
	local mapname = game.GetMap()
	local prefix = string.find(mapname, "_")
	if prefix then mapname = string.sub(mapname, prefix + 1) end
	return string.NiceName(mapname) .. " | " .. player.GetCount() .. " players"
end

local function MakeContent(frame, pad)
	pad = pad or MenuUnit(10)
	local content = vgui.Create("DPanel", frame)
	content.Paint = nil
	frame.PerformLayout = function(_, w, h)
		content:SetPos(pad, pad)
		content:SetSize(w - pad * 2, h - pad * 2)
	end
	return content
end

local function NewFrame(w, h)
	local frame = vgui.Create("DFrame")
	frame:SetSize(w, h)
	frame:Center()
	frame:SetTitle("")
	frame:SetDraggable(true)
	frame:ShowCloseButton(false)
	frame:MakePopup()
	frame.Paint = DrawFrameBG
	return frame
end

local function RequestQueue(open)
	net.Start("hg_mq_request")
		net.WriteBool(open == true)
	net.SendToServer()
end

------------------------------------------------------------------
-- Queue manager
------------------------------------------------------------------
local function CreateAvailableRow(parent, mode, manager)
	local row = vgui.Create("DPanel", parent)
	row:SetTall(MenuUnit(46))
	row:Dock(TOP)
	row:DockMargin(0, 0, MenuUnit(6), MenuUnit(6))
	row:SetTooltip(mode.key)
	row.Paint = function(self, w, h)
		local forced = (MQ.force == mode.key)
		surface.SetDrawColor(COL_ROW)
		surface.DrawRect(0, 0, w, h)
		if self:IsHovered() or self:IsChildHovered() then
			surface.SetDrawColor(COL_ROW_HOV)
			surface.DrawRect(0, 0, w, h)
		end
		surface.SetDrawColor(forced and COL_RED or COL_LINE)
		surface.DrawRect(0, 0, math.max(2, MenuUnit(3)), h)
		local ds = math.max(6, MenuUnit(7))
		surface.SetDrawColor(COL_TEXT)
		surface.DrawRect(MenuUnit(14), h / 2 - ds / 2, ds, ds)
		OutlinedText(GetModeName(mode.key), "HG_QM_Item", MenuUnit(30), h / 2, forced and COL_RED or COL_TEXT)
	end

	local toggle = CreateToggle(row,
		function() return MQ.force == mode.key end,
		function()
			local target = (MQ.force == mode.key) and "" or mode.key
			net.Start("hg_mq_force")
				net.WriteString(target)
			net.SendToServer()
			MQ.force = target
			manager:QueueUpdate()
		end)
	toggle:Dock(RIGHT)
	local tm = math.floor((MenuUnit(46) - MenuUnit(22)) / 2)
	toggle:DockMargin(MenuUnit(8), tm, MenuUnit(12), tm)
	toggle:SetTooltip("Force this mode every round")

	local addBtn = RemButton(row, "+ Queue")
	addBtn:SetWide(MenuUnit(84))
	addBtn:Dock(RIGHT)
	addBtn:DockMargin(MenuUnit(6), MenuUnit(9), 0, MenuUnit(9))
	addBtn.DoClick = function()
		if #MQ.queue >= 64 then return end
		table.insert(MQ.queue, mode.key)
		surface.PlaySound(SND_CLICK)
		manager:QueueUpdate()
	end

	return row
end

-- The list the queue panel shows: a forced mode sits locked on top
local function DisplayList()
	local list = {}
	if ForceActive() then list[1] = MQ.force end
	for _, key in ipairs(MQ.queue) do list[#list + 1] = key end
	return list
end

local function OpenQueueManager()
	if IsValid(queueManagerInstance) then queueManagerInstance:Close() end

	local ROW_H, ROW_GAP = MenuUnit(40), MenuUnit(6)
	local STRIDE = ROW_H + ROW_GAP
	local frame = NewFrame(math.Clamp(ScrW() * 0.62, 900, 1280), math.Clamp(ScrH() * 0.72, 560, 780))
	queueManagerInstance = frame
	local content = MakeContent(frame)
	CreateHeader(content, frame, "Game Mode Queue", function()
		return ForceActive() and ("Forced: " .. GetModeName(MQ.force)) or "Drag to reorder | top row plays next"
	end)

	local body = vgui.Create("DPanel", content)
	body:Dock(FILL)
	body:DockMargin(MenuUnit(14), 0, MenuUnit(14), MenuUnit(4))
	body.Paint = nil

	local leftPanel = vgui.Create("DPanel", body)
	leftPanel:Dock(LEFT)
	leftPanel:SetWide(frame:GetWide() * 0.55)
	leftPanel:DockMargin(0, 0, MenuUnit(10), 0)
	leftPanel.Paint = nil
	CreateCategoryBar(leftPanel, "Available Game Modes")

	local searchBar = vgui.Create("DTextEntry", leftPanel)
	searchBar:Dock(TOP)
	searchBar:DockMargin(0, 0, MenuUnit(6), MenuUnit(8))
	searchBar:SetTall(MenuUnit(32))
	searchBar:SetFont("HG_QM_Item")
	searchBar.Paint = function(self, w, h)
		surface.SetDrawColor(COL_ROW)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(self:HasFocus() and COL_LINE_HI or COL_LINE)
		surface.DrawRect(0, h - 1, w, 1)
		self:DrawTextEntryText(COL_TEXT, COL_RED, COL_TEXT)
		if self:GetText() == "" then
			draw.SimpleText("Search game modes...", "HG_QM_Item", MenuUnit(6), h / 2, COL_TEXT_DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	local dscroll = vgui.Create("DScrollPanel", leftPanel)
	dscroll:Dock(FILL)
	StyleScroll(dscroll)

	local queuePanel = vgui.Create("DPanel", body)
	queuePanel:Dock(FILL)
	queuePanel:DockMargin(MenuUnit(10), 0, 0, 0)
	queuePanel.Paint = nil
	CreateCategoryBar(queuePanel, "Round Queue")

	local btnBar = vgui.Create("DPanel", queuePanel)
	btnBar:Dock(BOTTOM)
	btnBar:SetTall(MenuUnit(36))
	btnBar:DockMargin(0, MenuUnit(8), 0, 0)
	btnBar.Paint = nil

	local applyBtn = RemButton(btnBar, "Apply Queue", "white")
	applyBtn.DoClick = function()
		net.Start("hg_mq_apply")
			net.WriteUInt(#MQ.queue, 8)
			for _, key in ipairs(MQ.queue) do net.WriteString(key) end
		net.SendToServer()
		chat.AddText(COL_RED, "[F6] ", COL_TEXT, "Game mode queue has been set!")
		surface.PlaySound(SND_CLICK)
	end

	local clearBtn = RemButton(btnBar, "Clear Queue", "red")
	clearBtn.DoClick = function()
		MQ.queue = {}
		frame:QueueUpdate()
		surface.PlaySound(SND_CLICK)
		chat.AddText(COL_RED, "[F6] ", COL_TEXT_DIM, "Queue cleared (press Apply to save)")
	end

	btnBar.PerformLayout = function(self, w, h)
		local gap = MenuUnit(8)
		local half = (w - gap) / 2
		applyBtn:SetPos(0, 0)
		applyBtn:SetSize(half, h)
		clearBtn:SetPos(half + gap, 0)
		clearBtn:SetSize(half, h)
	end

	local queueList = vgui.Create("DPanel", queuePanel)
	queueList:Dock(FILL)
	queueList.rows = {}
	queueList.scroll = 0
	queueList.scrollTarget = 0
	queueList.Paint = function(self, w, h)
		if #self.rows == 0 then
			draw.SimpleText("Queue is empty, modes are picked randomly.", "HG_QM_Item", 4, MenuUnit(10), COL_TEXT_DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
	end
	queueList.PaintOver = function(self, w, h)
		local contentH = #self.rows * STRIDE
		if contentH > h + 2 then
			local barH = math.max(24, h * (h / contentH))
			local maxScroll = contentH - h
			local barY = maxScroll > 0 and (self.scroll / maxScroll) * (h - barH) or 0
			local bw = math.max(2, MenuUnit(3))
			surface.SetDrawColor(0, 0, 0, 90)
			surface.DrawRect(w - bw, 0, bw, h)
			surface.SetDrawColor(COL_LINE_HI)
			surface.DrawRect(w - bw, barY, bw, barH)
		end
	end
	queueList.OnMouseWheeled = function(self, delta)
		self.scrollTarget = self.scrollTarget - delta * STRIDE * 0.9
		return true
	end

	-- rows[] mirrors DisplayList(); with a forced mode, rows[1] is the locked forced row
	-- and rows[i] maps to MQ.queue[i - 1]
	local function QueueOffset() return ForceActive() and 1 or 0 end

	queueList.Think = function(self)
		local h = self:GetTall()
		local w = self:GetWide()
		local contentH = #self.rows * STRIDE
		local maxScroll = math.max(0, contentH - h)

		if self.dragging and IsValid(self.dragging) then
			local _, my = self:LocalCursorPos()
			local desiredY = math.Clamp(my - self.grabDY, -ROW_H * 0.5, h - ROW_H * 0.5)
			self.dragging.animY = desiredY
			self.dragging:SetPos(0, desiredY)
			self.dragging:MoveToFront()

			local off = QueueOffset()
			local newIndex = math.Clamp(math.Round((desiredY + self.scroll) / STRIDE) + 1, 1 + off, #self.rows)
			if newIndex ~= self.dragIndex then
				local rowObj = table.remove(self.rows, self.dragIndex)
				table.insert(self.rows, newIndex, rowObj)
				local key = table.remove(MQ.queue, self.dragIndex - off)
				table.insert(MQ.queue, newIndex - off, key)
				self.dragIndex = newIndex
				surface.PlaySound(SND_HOVER)
			end

			if my < 26 then self.scrollTarget = self.scrollTarget - 8 end
			if my > h - 26 then self.scrollTarget = self.scrollTarget + 8 end
		end

		self.scrollTarget = math.Clamp(self.scrollTarget, 0, maxScroll)
		self.scroll = Lerp(FrameTime() * 12, self.scroll, self.scrollTarget)
		if math.abs(self.scroll - self.scrollTarget) < 0.4 then self.scroll = self.scrollTarget end

		for i, row in ipairs(self.rows) do
			if not IsValid(row) then continue end
			row.queueIndex = i
			if row:GetWide() ~= w then row:SetSize(w, ROW_H) end

			local wantCursor = row:IsLocked() and "arrow" or "sizeall"
			if row.curCursor ~= wantCursor then
				row:SetCursor(wantCursor)
				row.curCursor = wantCursor
			end

			if row ~= self.dragging then
				local targetY = (i - 1) * STRIDE - self.scroll
				row.animY = Lerp(FrameTime() * 16, row.animY or targetY, targetY)
				if math.abs(row.animY - targetY) < 0.4 then row.animY = targetY end
				row:SetPos(0, row.animY)
			end
		end
	end

	local function MakeQueueRow(modeKey)
		local row = vgui.Create("DPanel", queueList)
		row:SetTall(ROW_H)
		row:SetCursor("sizeall")
		row.animY = 0

		row.Paint = function(self, w, h)
			local idx = self.queueIndex or 1
			local isNext = (idx == 1)
			local forced = isNext and ForceActive()
			local dragging = (queueList.dragging == self)

			surface.SetDrawColor(COL_ROW)
			surface.DrawRect(0, 0, w, h)
			if dragging or self:IsHovered() or self:IsChildHovered() then
				surface.SetDrawColor(dragging and Color(255, 255, 255, 22) or COL_ROW_HOV)
				surface.DrawRect(0, 0, w, h)
			end

			surface.SetDrawColor(forced and COL_RED or (isNext and COL_TEXT or COL_LINE))
			surface.DrawRect(0, 0, math.max(2, MenuUnit(3)), h)

			local gx0 = MenuUnit(12)
			if forced then
				surface.SetDrawColor(COL_RED)
				surface.DrawRect(gx0, h / 2 - 1, 12, 9)
				surface.DrawOutlinedRect(gx0 + 2, h / 2 - 7, 8, 8, 2)
			else
				local g = dragging and 225 or 105
				surface.SetDrawColor(g, g, g)
				for gy = 0, 2 do
					for gx = 0, 1 do
						surface.DrawRect(gx0 + 1 + gx * 5, h / 2 - 7 + gy * 6, 3, 3)
					end
				end
			end

			local label = isNext and (forced and "FORCE" or "NEXT") or ("#" .. idx)
			local lcol = forced and COL_RED or (isNext and COL_TEXT or COL_TEXT_DIM)
			draw.SimpleText(label, "HG_QM_Small", MenuUnit(32), h / 2, lcol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			OutlinedText(GetModeName(modeKey), "HG_QM_Item", MenuUnit(88), h / 2, forced and COL_RED or COL_TEXT)

			if dragging then
				surface.SetDrawColor(COL_LINE_HI)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
			end
		end

		row.IsLocked = function(self)
			return ForceActive() and (self.queueIndex or 1) == 1
		end

		row.OnMousePressed = function(self, code)
			if code ~= MOUSE_LEFT then return end
			if self:IsLocked() then
				surface.PlaySound(SND_RELEASE)
				return
			end
			queueList.dragging = self
			queueList.dragIndex = self.queueIndex
			local _, my = queueList:LocalCursorPos()
			queueList.grabDY = my - self.animY
			self:MouseCapture(true)
			surface.PlaySound(SND_CLICK)
		end

		row.OnMouseReleased = function(self, code)
			if queueList.dragging == self then
				queueList.dragging = nil
				queueList.dragIndex = nil
				self:MouseCapture(false)
				surface.PlaySound(SND_RELEASE)
			end
		end

		local removeBtn = vgui.Create("DButton", row)
		removeBtn:SetWide(MenuUnit(30))
		removeBtn:Dock(RIGHT)
		removeBtn:DockMargin(4, MenuUnit(6), MenuUnit(8), MenuUnit(6))
		removeBtn:SetText("")
		removeBtn:SetCursor("hand")
		removeBtn:SetTooltip("Remove from queue")
		removeBtn.OnCursorEntered = function() surface.PlaySound(SND_HOVER) end
		removeBtn.Paint = function(self, w, h)
			OutlinedText("x", "HG_QM_Item", w / 2, h / 2 - 1, self:IsHovered() and COL_RED or COL_TEXT_DIM, TEXT_ALIGN_CENTER)
			return true
		end
		removeBtn.Think = function(self)
			self:SetVisible(not row:IsLocked())
		end
		removeBtn.DoClick = function()
			if row:IsLocked() then return end
			surface.PlaySound(SND_RELEASE)
			table.remove(MQ.queue, (row.queueIndex or 1) - QueueOffset())
			frame:QueueUpdate()
		end

		return row
	end

	function frame:RebuildModes()
		dscroll:Clear()
		local filter = (IsValid(searchBar) and searchBar:GetValue() or ""):lower()

		for _, mode in ipairs(MQ.modes) do
			if filter ~= "" and not string.find(GetModeName(mode.key):lower(), filter, 1, true) then continue end
			CreateAvailableRow(dscroll, mode, self)
		end
	end

	function frame:QueueUpdate()
		for _, r in ipairs(queueList.rows) do
			if IsValid(r) then r:Remove() end
		end
		queueList.rows = {}
		queueList.dragging = nil
		queueList.dragIndex = nil

		local w = queueList:GetWide()
		for idx, modeKey in ipairs(DisplayList()) do
			local row = MakeQueueRow(modeKey)
			row.queueIndex = idx
			row.animY = (idx - 1) * STRIDE - queueList.scroll
			row:SetSize(w, ROW_H)
			row:SetPos(0, row.animY)
			queueList.rows[idx] = row
		end

		local maxScroll = math.max(0, #queueList.rows * STRIDE - queueList:GetTall())
		queueList.scrollTarget = math.Clamp(queueList.scrollTarget, 0, maxScroll)
	end

	searchBar.OnChange = function()
		frame:RebuildModes()
	end

	frame:RebuildModes()
	frame:QueueUpdate()

	frame.OnClose = function()
		queueManagerInstance = nil
	end
end

------------------------------------------------------------------
-- Net
------------------------------------------------------------------
net.Receive("hg_mq_open", function()
	local open = net.ReadBool()

	MQ.modes = {}
	for i = 1, net.ReadUInt(8) do
		MQ.modes[#MQ.modes + 1] = {key = net.ReadString(), name = net.ReadString()}
	end

	MQ.queue = {}
	for i = 1, net.ReadUInt(8) do
		MQ.queue[#MQ.queue + 1] = net.ReadString()
	end

	MQ.force = net.ReadString()
	MQ.current = net.ReadString()
	MQ.next = net.ReadString()

	if IsValid(queueManagerInstance) then
		queueManagerInstance:RebuildModes()
		queueManagerInstance:QueueUpdate()
	elseif open then
		OpenQueueManager()
	end
end)

net.Receive("hg_mq_changed", function()
	local playerName = net.ReadString()
	chat.AddText(COL_RED, "[F6] ", COL_TEXT, playerName, COL_TEXT_DIM, " has modified the game mode queue")

	if IsValid(queueManagerInstance) then RequestQueue() end
end)

------------------------------------------------------------------
-- Admin panel
------------------------------------------------------------------
function HG_OpenAdminPanel()
	if not LocalPlayer():IsAdmin() then return end
	if IsValid(isMenuOpen) then return end

	local frame = NewFrame(MenuUnit(460), 200)
	isMenuOpen = frame
	local content = MakeContent(frame)
	CreateHeader(content, frame, "Admin Panel", MapSub)

	local list = vgui.Create("DPanel", content)
	list:Dock(FILL)
	list:DockMargin(MenuUnit(8), 0, MenuUnit(8), 0)
	list.Paint = nil

	local buttons = {}
	local function BigButton(text, danger)
		local btn = vgui.Create("DButton", list)
		btn:Dock(TOP)
		btn:DockMargin(0, 0, 0, MenuUnit(2))
		btn:SetTall(MenuUnit(44))
		btn:SetText("")
		btn.TypeSound = true
		btn.TypeStart = RealTime() + #buttons * 0.08
		btn.UnderlineCol = danger and COL_RED or color_white
		btn.OnCursorEntered = function() surface.PlaySound(SND_HOVER) end
		btn.Paint = function(self, w, h)
			local shown = RealTime() >= self.TypeStart and Typewrite(self, text, 25) or string.rep("#", #text)
			PaintRemText(self, w, h, shown, "HG_QM_Big", danger and COL_RED or COL_TEXT)
			return true
		end
		buttons[#buttons + 1] = btn
		return btn
	end

	local manageBtn = BigButton("Game Mode Queue")
	manageBtn.DoClick = function()
		surface.PlaySound(SND_CLICK)
		RequestQueue(true)
	end

	local endBtn = BigButton("End Round", true)
	endBtn.DoClick = function()
		surface.PlaySound(SND_CLICK)
		net.Start("hg_admin_endround")
		net.SendToServer()
		frame:Close()
	end

	frame:SetTall(MenuUnit(20) + MenuUnit(74) + #buttons * (MenuUnit(44) + MenuUnit(2)) + MenuUnit(12))
	frame:Center()

	frame.OnClose = function()
		isMenuOpen = nil
	end
end

net.Receive("hg_admin_open", HG_OpenAdminPanel)

concommand.Add("hg_adminpanel", HG_OpenAdminPanel)
concommand.Add("hg_modequeue", function()
	if LocalPlayer():IsAdmin() then RequestQueue(true) end
end)

hook.Add("PlayerButtonDown", "HG_OpenAdminMenuF6", function(ply, key)
	if key ~= KEY_F6 or not IsFirstTimePredicted() then return end
	if ply ~= LocalPlayer() or not ply:IsAdmin() then return end
	if gui.IsGameUIVisible() or vgui.GetKeyboardFocus() then return end

	HG_OpenAdminPanel()
end)
