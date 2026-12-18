-- Admin Panel + Game Mode Queue UI (ZCity-style)

surface.CreateFont("HGMQ_Title", {font = "Courier New", size = 38, weight = 800, antialias = true})
surface.CreateFont("HGMQ_Row", {font = "Courier New", size = 20, weight = 700, antialias = true})
surface.CreateFont("HGMQ_Header", {font = "Courier New", size = 17, weight = 500, antialias = true})
surface.CreateFont("HGMQ_Small", {font = "Courier New", size = 14, weight = 700, antialias = true})

local colBG = Color(18, 26, 38, 235)
local colRow = Color(30, 38, 50, 225)
local colRowHover = Color(42, 52, 66, 235)
local colLine = Color(255, 255, 255, 40)
local colText = Color(235, 235, 235)
local colDim = Color(160, 165, 175)
local colRed = Color(220, 40, 40)
local colGreen = Color(70, 190, 110)

local MQ = {modes = {}, queue = {}, titles = {}, current = "", next = ""}

local function Title(name)
	return language.GetPhrase(MQ.titles[name] or name)
end

local function OutlinedButton(parent, text, color)
	local b = vgui.Create("DButton", parent)
	b:SetText("")
	b.label = text
	b.col = color or colText

	function b:Paint(w, h)
		surface.SetDrawColor(0, 0, 0, self:IsHovered() and 140 or 90)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(self.col.r, self.col.g, self.col.b, self:IsHovered() and 255 or 170)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText(self.label, "HGMQ_Header", w / 2, h / 2, self.col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return b
end

local function SendQueue(queue)
	net.Start("hg_mq_apply")
		net.WriteUInt(#queue, 8)
		for _, name in ipairs(queue) do net.WriteString(name) end
	net.SendToServer()
end

local function DrawHandle(x, y)
	surface.SetDrawColor(150, 155, 165, 200)
	for r = 0, 2 do
		for c = 0, 1 do
			surface.DrawRect(x + c * 5, y + r * 5, 2, 2)
		end
	end
end

function HG_OpenModeQueue()
	if IsValid(HG_ModeQueueFrame) then HG_ModeQueueFrame:Remove() end

	local W, H = math.min(1200, ScrW() * 0.92), math.min(790, ScrH() * 0.92)
	local queue = table.Copy(MQ.queue)

	local frame = vgui.Create("DFrame")
	HG_ModeQueueFrame = frame
	frame:SetSize(W, H)
	frame:Center()
	frame:SetTitle("")
	frame:ShowCloseButton(false)
	frame:SetDraggable(false)
	frame:MakePopup()

	function frame:Paint(w, h)
		surface.SetDrawColor(colBG)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(colLine)
		surface.DrawOutlinedRect(0, 0, w, h)

		draw.SimpleText("Game Mode Queue", "HGMQ_Title", 26, 22, colText)
		draw.SimpleText("Drag to reorder | top row plays next", "HGMQ_Small", 28, 60, colDim)
		draw.SimpleText("Now: " .. Title(MQ.current) .. "   Next: " .. Title(MQ.next), "HGMQ_Small", w - 80, 60, colDim, TEXT_ALIGN_RIGHT)

		surface.SetDrawColor(colLine)
		surface.DrawRect(26, 87, w - 52, 1)
	end

	local close = vgui.Create("DButton", frame)
	close:SetText("")
	close:SetSize(36, 36)
	close:SetPos(W - 56, 22)
	function close:Paint(w, h)
		draw.SimpleText("X", "HGMQ_Title", w / 2, h / 2, self:IsHovered() and colRed or colText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	function close:DoClick() frame:Remove() end

	local leftW = math.floor((W - 52) * 0.56)
	local rightX = 26 + leftW + 22
	local rightW = W - rightX - 26

	-- Section headers
	local function Header(x, w, text)
		local p = vgui.Create("Panel", frame)
		p:SetPos(x, 100)
		p:SetSize(w, 28)
		function p:Paint(pw, ph)
			draw.SimpleText(text, "HGMQ_Header", 2, 2, colDim)
			surface.SetDrawColor(colLine)
			surface.DrawRect(0, ph - 1, pw, 1)
		end
	end

	Header(26, leftW, "AVAILABLE GAME MODES")
	Header(rightX, rightW, "ROUND QUEUE")

	-- Queue list (right)
	local qScroll = vgui.Create("DScrollPanel", frame)
	qScroll:SetPos(rightX, 136)
	qScroll:SetSize(rightW, H - 136 - 70)
	qScroll:GetVBar():SetWide(4)

	local rowH, rowGap = 44, 5
	local drag

	local RebuildQueue

	local function IndexFromCursor()
		local _, y = qScroll:GetCanvas():ScreenToLocal(gui.MouseX(), gui.MouseY())
		return math.Clamp(math.floor((y + rowH / 2) / (rowH + rowGap)) + 1, 1, #queue + 1)
	end

	function RebuildQueue()
		qScroll:Clear()

		for i, name in ipairs(queue) do
			local row = qScroll:Add("DPanel")
			row:Dock(TOP)
			row:DockMargin(0, 0, 0, rowGap)
			row:SetTall(rowH)
			row:SetCursor("sizeall")

			function row:Paint(w, h)
				local dragging = drag and drag.index == i and drag.moved
				surface.SetDrawColor(dragging and colRowHover or (self:IsHovered() and colRowHover or colRow))
				surface.DrawRect(0, 0, w, h)

				if i == 1 then
					surface.SetDrawColor(colText)
					surface.DrawRect(0, 0, 3, h)
				end

				DrawHandle(12, h / 2 - 6)
				draw.SimpleText(i == 1 and "NEXT" or ("#" .. i), "HGMQ_Small", 34, h / 2, i == 1 and colText or colDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(Title(name), "HGMQ_Row", 95, h / 2, colText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end

			function row:OnMousePressed(code)
				if code ~= MOUSE_LEFT then return end
				drag = {index = i, y = gui.MouseY(), moved = false}
				self:MouseCapture(true)
			end

			function row:Think()
				if drag and drag.index == i and math.abs(gui.MouseY() - drag.y) > 4 then drag.moved = true end
			end

			function row:OnMouseReleased(code)
				self:MouseCapture(false)
				if not drag or drag.index ~= i then drag = nil return end

				if drag.moved then
					local to = IndexFromCursor()
					local item = table.remove(queue, i)
					if to > i then to = to - 1 end
					table.insert(queue, math.Clamp(to, 1, #queue + 1), item)
				end

				drag = nil
				RebuildQueue()
			end

			local x = vgui.Create("DButton", row)
			x:SetText("")
			x:Dock(RIGHT)
			x:SetWide(44)
			function x:Paint(w, h)
				draw.SimpleText("x", "HGMQ_Row", w / 2, h / 2 - 2, self:IsHovered() and colRed or colDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
			function x:DoClick()
				table.remove(queue, i)
				RebuildQueue()
			end
		end
	end

	-- Insertion line while dragging
	function qScroll:PaintOver(w, h)
		if not drag or not drag.moved then return end

		local to = IndexFromCursor()
		local _, oy = self:GetCanvas():GetPos()
		local y = (to - 1) * (rowH + rowGap) - 3 + oy

		surface.SetDrawColor(colText)
		surface.DrawRect(0, y, w, 2)
	end

	RebuildQueue()

	-- Apply / Clear
	local apply = OutlinedButton(frame, "Apply Queue", colText)
	apply:SetPos(rightX, H - 56)
	apply:SetSize(rightW / 2 - 5, 38)
	function apply:DoClick()
		SendQueue(queue)
		surface.PlaySound("buttons/button14.wav")
	end

	local clear = OutlinedButton(frame, "Clear Queue", colRed)
	clear:SetPos(rightX + rightW / 2 + 5, H - 56)
	clear:SetSize(rightW / 2 - 5, 38)
	function clear:DoClick()
		queue = {}
		RebuildQueue()
		SendQueue(queue)
		surface.PlaySound("buttons/button15.wav")
	end

	-- Available modes (left)
	local search = vgui.Create("DTextEntry", frame)
	search:SetPos(26, 136)
	search:SetSize(leftW, 34)
	search:SetFont("HGMQ_Row")
	search:SetPlaceholderText("Search game modes...")
	search:SetUpdateOnType(true)
	search:SetPaintBackground(false)
	search.Paint = function(self, w, h)
		surface.SetDrawColor(0, 0, 0, 120)
		surface.DrawRect(0, 0, w, h)
		self:DrawTextEntryText(colText, colGreen, colText)

		if self:GetValue() == "" then
			draw.SimpleText(self:GetPlaceholderText(), "HGMQ_Row", 6, h / 2, colDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	local mScroll = vgui.Create("DScrollPanel", frame)
	mScroll:SetPos(26, 178)
	mScroll:SetSize(leftW, H - 178 - 20)
	mScroll:GetVBar():SetWide(4)

	local modeRows = {}

	for _, mode in ipairs(MQ.modes) do
		local row = mScroll:Add("DPanel")
		row:Dock(TOP)
		row:DockMargin(0, 0, 0, 5)
		row:SetTall(50)
		row.search = string.lower(mode.name .. " " .. Title(mode.name))
		modeRows[#modeRows + 1] = row

		function row:Paint(w, h)
			surface.SetDrawColor(self:IsHovered() and colRowHover or colRow)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(80, 90, 105, 255)
			surface.DrawRect(0, 0, 3, h)
			surface.SetDrawColor(colText)
			surface.DrawRect(15, h / 2 - 3, 6, 6)
			draw.SimpleText(Title(mode.name), "HGMQ_Row", 32, h / 2, colText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local toggle = vgui.Create("DButton", row)
		toggle:SetText("")
		toggle:SetSize(48, 22)
		toggle:SetTooltip("Include in random rotation")
		function toggle:Paint(w, h)
			surface.SetDrawColor(0, 0, 0, 160)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(100, 105, 115, 200)
			surface.DrawOutlinedRect(0, 0, w, h)

			local on = mode.rot
			surface.SetDrawColor(on and colGreen or Color(110, 110, 115))
			surface.DrawRect(on and (w - 18) or 4, 4, 14, h - 8)
		end
		function toggle:DoClick()
			mode.rot = not mode.rot

			net.Start("hg_mq_rotation")
				net.WriteString(mode.name)
				net.WriteBool(mode.rot)
			net.SendToServer()
		end

		local add = OutlinedButton(row, "+ Queue", colText)
		add:SetSize(90, 30)
		function add:DoClick()
			if #queue >= 64 then return end
			queue[#queue + 1] = mode.name
			RebuildQueue()
			surface.PlaySound("buttons/lightswitch2.wav")
		end

		function row:PerformLayout(w, h)
			toggle:SetPos(w - 48 - 12, h / 2 - 11)
			add:SetPos(w - 48 - 12 - 10 - 90, h / 2 - 15)
		end
	end

	function search:OnValueChange(value)
		value = string.lower(value)

		for _, row in ipairs(modeRows) do
			row:SetVisible(value == "" or string.find(row.search, value, 1, true) ~= nil)
		end

		mScroll:InvalidateLayout()
		mScroll:GetCanvas():InvalidateLayout()
	end
end

net.Receive("hg_mq_open", function()
	MQ.modes, MQ.titles, MQ.queue = {}, {}, {}

	for i = 1, net.ReadUInt(8) do
		local name, title, rot = net.ReadString(), net.ReadString(), net.ReadBool()
		MQ.modes[#MQ.modes + 1] = {name = name, rot = rot}
		MQ.titles[name] = title
	end

	for i = 1, net.ReadUInt(8) do
		MQ.queue[#MQ.queue + 1] = net.ReadString()
	end

	MQ.current = net.ReadString()
	MQ.next = net.ReadString()

	HG_OpenModeQueue()
end)

local function RequestQueue()
	net.Start("hg_mq_request")
	net.SendToServer()
end

-------------------------------------------------------------------------------
-- Admin Panel
-------------------------------------------------------------------------------

function HG_OpenAdminPanel()
	if not LocalPlayer():IsAdmin() then return end
	if IsValid(HG_AdminPanel) then HG_AdminPanel:Remove() end

	local frame = vgui.Create("DFrame")
	HG_AdminPanel = frame
	frame:SetSize(340, 230)
	frame:Center()
	frame:SetTitle("")
	frame:ShowCloseButton(false)
	frame:MakePopup()

	function frame:Paint(w, h)
		surface.SetDrawColor(colBG)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(colLine)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("Admin Panel", "HGMQ_Title", 20, 14, colText)
		surface.DrawRect(20, 58, w - 40, 1)
	end

	local close = vgui.Create("DButton", frame)
	close:SetText("")
	close:SetSize(30, 30)
	close:SetPos(300, 16)
	function close:Paint(w, h)
		draw.SimpleText("X", "HGMQ_Row", w / 2, h / 2, self:IsHovered() and colRed or colText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	function close:DoClick() frame:Remove() end

	local q = OutlinedButton(frame, "Game Mode Queue", colText)
	q:SetPos(20, 76)
	q:SetSize(300, 50)
	function q:DoClick()
		frame:Remove()
		RequestQueue()
	end

	local e = OutlinedButton(frame, "End Round", colRed)
	e:SetPos(20, 140)
	e:SetSize(300, 50)
	function e:DoClick()
		Derma_Query("End the current round?", "End Round", "Yes", function()
			net.Start("hg_admin_endround")
			net.SendToServer()
		end, "No")
	end
end

net.Receive("hg_admin_open", HG_OpenAdminPanel)

concommand.Add("hg_adminpanel", HG_OpenAdminPanel)
concommand.Add("hg_modequeue", function()
	if LocalPlayer():IsAdmin() then RequestQueue() end
end)
