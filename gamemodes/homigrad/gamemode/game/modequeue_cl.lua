-- Admin Panel (F6) + Game Mode Queue, ported from Chudmorse / Z-City's cl_modeselect_menu.lua

hg = hg or {}

local MQ = {modes = {}, queue = {}, force = "", current = "", next = ""}
local queueManagerInstance
local isMenuOpen

------------------------------------------------------------------
-- Palette: GMod spawn menu look, darkened (same values as HGUI in cl_hgui.lua)
------------------------------------------------------------------
local COL_BG        = Color(52, 54, 58, 245)
local COL_LINE      = Color(20, 21, 24)
local COL_LINE_HI   = Color(78, 145, 222)
local COL_ROW       = Color(42, 44, 49)
local COL_ROW_ALT   = Color(38, 40, 44)
local COL_ROW_HOV   = Color(52, 56, 64)
local COL_RED       = Color(220, 70, 70)
local COL_TEXT      = Color(220, 222, 226)
local COL_TEXT_DIM  = Color(150, 154, 160)
local COL_BLUE      = Color(78, 145, 222)


local function MenuUnit(num)
	return math.floor(num * math.min(ScrW(), ScrH()) / 1000)
end

local MENU_FONT = "Tahoma"
local function CreateF6Fonts()
	surface.CreateFont("HG_QM_Big",      {font = MENU_FONT, size = math.max(16, MenuUnit(20)), weight = 800, antialias = true})
	surface.CreateFont("HG_QM_Item",     {font = MENU_FONT, size = math.max(13, MenuUnit(15)), weight = 500, antialias = true})
	surface.CreateFont("HG_QM_Small",    {font = MENU_FONT, size = math.max(11, MenuUnit(13)), weight = 800, antialias = true})
	surface.CreateFont("HG_QM_Btn",      {font = MENU_FONT, size = math.max(12, MenuUnit(14)), weight = 500, antialias = true})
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
-- Drawing helpers (thin wrappers around HGUI, see lua/homigrad_scr/game/tier_0/cl_hgui.lua)
------------------------------------------------------------------
local function OutlinedText(text, font, x, y, col, ax, ay)
	draw.SimpleText(text, font, x, y, col, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_CENTER)
end

local function RemButton(parent, text, style)
	local map = {red = "danger", white = "primary"}
	return HGUI.Button(parent, text, map[style], "HG_QM_Btn")
end

local function CreateToggle(parent, getState, onClick)
	local t = HGUI.Toggle(parent, getState, onClick)
	t:SetSize(MenuUnit(22), MenuUnit(22))
	return t
end

local function StyleScroll(scroll)
	HGUI.StyleScroll(scroll)
end

local function CreateCategoryBar(parent, text)
	return HGUI.Header(parent, text)
end

local function MapSub()
	local mapname = game.GetMap()
	local prefix = string.find(mapname, "_")
	if prefix then mapname = string.sub(mapname, prefix + 1) end
	return string.NiceName(mapname) .. " | " .. player.GetCount() .. " players"
end

local function RequestQueue(open)
	net.Start("hg_mq_request")
		net.WriteBool(open == true)
	net.SendToServer()
end

------------------------------------------------------------------
-- Queue manager
------------------------------------------------------------------
local function CreateAvailableRow(parent, mode, manager, index)
	local row = vgui.Create("DPanel", parent)
	row:SetTall(MenuUnit(38))
	row:Dock(TOP)
	row:DockMargin(0, 0, MenuUnit(6), 0)
	row:SetTooltip(mode.key)
	row.Paint = function(self, w, h)
		local forced = (MQ.force == mode.key)
		HGUI.PaintRow(self, w, h, index or 1)
		if forced then
			surface.SetDrawColor(COL_BLUE)
			surface.DrawRect(0, 0, math.max(2, MenuUnit(3)), h)
		end
		OutlinedText(GetModeName(mode.key), "HG_QM_Item", MenuUnit(12), h / 2, forced and COL_BLUE or COL_TEXT)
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
	local tm = math.floor((MenuUnit(38) - MenuUnit(22)) / 2)
	toggle:DockMargin(MenuUnit(8), tm, MenuUnit(12), tm)
	toggle:SetTooltip("Force this mode every round")

	local addBtn = RemButton(row, "+ Queue")
	addBtn:SetWide(MenuUnit(84))
	addBtn:Dock(RIGHT)
	addBtn:DockMargin(MenuUnit(6), MenuUnit(7), 0, MenuUnit(7))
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

	local ROW_H, ROW_GAP = MenuUnit(34), 0
	local STRIDE = ROW_H + ROW_GAP
	local frame, content = HGUI.Frame("Game Mode Queue", math.Clamp(ScrW() * 0.62, 900, 1280), math.Clamp(ScrH() * 0.72, 560, 780), function()
		return ForceActive() and ("Forced: " .. GetModeName(MQ.force)) or "Drag to reorder | top row plays next"
	end)
	frame:SetKeyboardInputEnabled(true) -- for the search box
	queueManagerInstance = frame

	local body = vgui.Create("DPanel", content)
	body:Dock(FILL)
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
		draw.RoundedBox(3, 0, 0, w, h, self:HasFocus() and COL_BLUE or COL_LINE)
		draw.RoundedBox(3, 1, 1, w - 2, h - 2, COL_ROW_ALT)
		self:DrawTextEntryText(COL_TEXT, COL_BLUE, COL_TEXT)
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
		HGUI.Inset(w, h)
		if #self.rows == 0 then
			draw.SimpleText("Queue is empty, modes are picked randomly.", "HG_QM_Item", MenuUnit(8), MenuUnit(10), COL_TEXT_DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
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

			HGUI.PaintRow(self, w, h, idx, dragging and Color(64, 70, 82) or nil)

			if isNext then
				surface.SetDrawColor(forced and COL_RED or COL_BLUE)
				surface.DrawRect(0, 0, math.max(2, MenuUnit(3)), h)
			end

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
			local lcol = forced and COL_RED or (isNext and COL_BLUE or COL_TEXT_DIM)
			draw.SimpleText(label, "HG_QM_Small", MenuUnit(32), h / 2, lcol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			OutlinedText(GetModeName(modeKey), "HG_QM_Item", MenuUnit(88), h / 2, forced and COL_RED or COL_TEXT)

			if dragging then
				surface.SetDrawColor(COL_BLUE)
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

		local n = 0
		for _, mode in ipairs(MQ.modes) do
			if filter ~= "" and not string.find(GetModeName(mode.key):lower(), filter, 1, true) then continue end
			n = n + 1
			CreateAvailableRow(dscroll, mode, self, n)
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

	local S = HGUI.Scale
	local btnH, gap = S(36), S(6)

	local frame, body = HGUI.Frame("Admin Panel", S(360), 200, MapSub)
	isMenuOpen = frame

	HGUI.Header(body, "Round")

	local buttons = {}
	local function AddButton(text, style, onClick)
		local btn = HGUI.Button(body, text, style, "HGUI_Bold")
		btn:Dock(TOP)
		btn:DockMargin(0, 0, 0, gap)
		btn:SetTall(btnH)
		btn.DoClick = function()
			HGUI.Click()
			onClick()
		end
		buttons[#buttons + 1] = btn
		return btn
	end

	AddButton("Game Mode Queue", nil, function()
		RequestQueue(true)
	end)

	AddButton("End Round", "danger", function()
		net.Start("hg_admin_endround")
		net.SendToServer()
		frame:Close()
	end)

	-- title bar + subtitle + header + buttons + padding
	frame:SetTall(S(30) + S(8) + S(26) + S(24) + #buttons * (btnH + gap) + S(8) + S(6))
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
