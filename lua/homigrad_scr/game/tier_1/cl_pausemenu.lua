-- Chudigrad pause menu (Z-City style)
-- Replaces the default ESC menu. "Main Menu" still opens the normal GMod menu.

local CONFIG = {
	title = "Chudigrad",
	logo = "chudigrad/logo.png", -- inside materials/. Replaces the title text. Leave empty to draw the title as text.
	accent = Color(60, 135, 235),
	blur = true,
	tipTime = 8, -- seconds per tip
	songName = "Monochrome LCD",
	discord = "https://discord.gg/GqBvFKHEYA",
	github = "https://github.com/Def-m/homigrad",
	tips = {
		"como say disae im didi sus",
		function() return "Press " .. HG_KeyName("fake") .. " to ragdoll. Change it in Settings." end,
		function() return "Hold " .. HG_KeyName("leanleft") .. " / " .. HG_KeyName("leanright") .. " to lean around corners." end,
		function() return "Feeling sick? " .. HG_KeyName("vomit") .. " lets it all out." end,
		"Music too loud? Type hg_menu_music_volume 0-1 in console.",
		"Click this box a few times. Go on.",
	}
}

local white = Color(235, 235, 235)
local grey = Color(150, 150, 150)
local panelBg = Color(18, 18, 18, 230)
local rowBg = Color(255, 255, 255, 6)

local gradient = Material("gui/gradient")
local logoMat = CONFIG.logo ~= "" and Material(CONFIG.logo, "smooth mips") or nil
if logoMat and logoMat:IsError() then logoMat = nil end

local function MakeFonts()
	local h = ScrH()

	surface.CreateFont("HGPM_Title", {font = "Georgia", size = math.Round(h * 0.075), weight = 500, antialias = true})
	surface.CreateFont("HGPM_Button", {font = "Roboto", size = math.Round(h * 0.052), weight = 700, antialias = true})
	surface.CreateFont("HGPM_Header", {font = "Segoe UI Light", size = math.Round(h * 0.045), weight = 300, italic = true, antialias = true})
	surface.CreateFont("HGPM_Section", {font = "Segoe UI", size = math.Round(h * 0.024), weight = 600, antialias = true})
	surface.CreateFont("HGPM_Text", {font = "Segoe UI", size = math.Round(h * 0.022), weight = 400, antialias = true})
	surface.CreateFont("HGPM_Small", {font = "Segoe UI", size = math.Round(h * 0.017), weight = 400, antialias = true})
	surface.CreateFont("HGPM_Derma", {font = "Tahoma", size = math.Round(h * 0.0145), weight = 500, antialias = true})
	surface.CreateFont("HGPM_DermaBold", {font = "Tahoma", size = math.Round(h * 0.0145), weight = 800, antialias = true})
	surface.CreateFont("HGPM_Hint", {font = "Arial", size = math.Round(h * 0.022), weight = 500, antialias = true})
	surface.CreateFont("HGPM_Tip", {font = "Georgia", size = math.Round(h * 0.024), italic = true, antialias = true})
end
MakeFonts()
hook.Add("OnScreenSizeChanged", "HGPM_Fonts", MakeFonts)

local function LerpColor(t, a, b)
	return Color(Lerp(t, a.r, b.r), Lerp(t, a.g, b.g), Lerp(t, a.b, b.b), Lerp(t, a.a or 255, b.a or 255))
end

local function Click() surface.PlaySound("garrysmod/ui_click.wav") end
local function Hover() surface.PlaySound("garrysmod/ui_hover.wav") end

-- Small flat button used inside panels
local function FlatButton(parent, text, onClick)
	local btn = vgui.Create("DButton", parent)
	btn:SetText("")
	btn.anim = 0
	btn.label = text
	btn.DoClick = function(s) Click() onClick(s) end
	btn.Paint = function(s, w, h)
		s.anim = Lerp(RealFrameTime() * 12, s.anim, s:IsHovered() and 1 or 0)
		draw.RoundedBox(2, 0, 0, w, h, LerpColor(s.anim, Color(40, 40, 40), CONFIG.accent))
		draw.SimpleText(s.label, "HGPM_Text", w / 2, h / 2, white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return true
	end

	return btn
end

local function Header(parent, text)
	local lbl = vgui.Create("DPanel", parent)
	lbl:Dock(TOP)
	lbl:SetTall(ScrH() * 0.07)
	lbl.Paint = function(s, w, h)
		draw.SimpleText(text, "HGPM_Header", 0, h / 2, white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetDrawColor(CONFIG.accent)
		surface.DrawRect(0, h - 2, w * 0.15, 2)
		surface.SetDrawColor(255, 255, 255, 15)
		surface.DrawRect(w * 0.15, h - 1, w * 0.85, 1)
	end

	return lbl
end

--------------------------------------------------------------------------------
-- Pages
--------------------------------------------------------------------------------

local Pages = {}

-- GMod spawn menu look (tabs, category list, blue title bars), darkened
local GM_FRAME = Color(52, 54, 58)
local GM_INNER = Color(34, 36, 40)
local GM_ROW = Color(42, 44, 49)
local GM_ROW_ALT = Color(38, 40, 44)
local GM_BORDER = Color(20, 21, 24)
local GM_TEXT = Color(220, 222, 226)
local GM_TEXT_DIM = Color(150, 154, 160)
local GM_BLUE_TOP = Color(78, 145, 222)
local GM_BLUE_BOT = Color(50, 110, 190)

local gradDown = Material("gui/gradient_down")
local wrenchIcon = Material("icon16/wrench.png")

local function GMBlueBar(x, y, w, h)
	surface.SetDrawColor(GM_BLUE_BOT)
	surface.DrawRect(x, y, w, h)
	surface.SetMaterial(gradDown)
	surface.SetDrawColor(GM_BLUE_TOP)
	surface.DrawTexturedRect(x, y, w, h)
end

local function GMButton(parent, text, onClick)
	local btn = vgui.Create("DButton", parent)
	btn:SetText("")
	btn.DoClick = function(s) Click() onClick(s) end
	btn.Paint = function(s, w, h)
		local hov = s:IsHovered()
		draw.RoundedBox(3, 0, 0, w, h, GM_BORDER)
		draw.RoundedBox(3, 1, 1, w - 2, h - 2, hov and Color(70, 74, 82) or Color(56, 59, 66))
		draw.SimpleText(text, "HGPM_Derma", w / 2, h / 2, GM_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return true
	end
	return btn
end

-- categories on the left; each item builds its own page on the right
local SettingsCategories = {
	{name = "Controls", items = {
		{name = "Keybinds", desc = "Change your Chudigrad keybinds.", build = function(body, scale)
			local binders = {}
			local rowH = math.Round(24 * scale)

			local footer = vgui.Create("DPanel", body)
			footer:Dock(BOTTOM)
			footer:SetTall(rowH + 8)
			footer:DockMargin(0, 6, 0, 0)
			footer.Paint = function(s, w, h)
				draw.SimpleText("Left-click to rebind · Right-click to clear · ESC to cancel", "HGPM_Derma", 0, h / 2, GM_TEXT_DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end

			local resetAll = GMButton(footer, "Reset all", function()
				for id, binder in pairs(binders) do binder:SetValue(HG_Keybinds[id].default) end
			end)
			resetAll:Dock(RIGHT)
			resetAll:DockMargin(0, 4, 0, 4)
			resetAll:SetWide(math.Round(90 * scale))

			local list = vgui.Create("DScrollPanel", body)
			list:Dock(FILL)
			list.Paint = function(s, w, h)
				surface.SetDrawColor(GM_BORDER)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
			end

			for i, id in ipairs(HG_KeybindOrder) do
				local bind = HG_Keybinds[id]

				local row = list:Add("DPanel")
				row:Dock(TOP)
				row:SetTall(rowH + 8)
				row.Paint = function(s, w, h)
					local hov = s:IsHovered() or s:IsChildHovered()
					surface.SetDrawColor(hov and Color(52, 56, 64) or (i % 2 == 0 and GM_ROW_ALT or GM_ROW))
					surface.DrawRect(1, 0, w - 2, h)
					draw.SimpleText(bind.name, "HGPM_Derma", 8, h / 2, GM_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end

				local reset = GMButton(row, "Reset", function() end)
				reset:Dock(RIGHT)
				reset:DockMargin(4, 4, 6, 4)
				reset:SetWide(math.Round(50 * scale))
				reset:SetTooltip("Reset to " .. string.upper(input.GetKeyName(bind.default) or "NONE"))

				local binder = vgui.Create("DBinder", row)
				binder:Dock(RIGHT)
				binder:DockMargin(0, 4, 0, 4)
				binder:SetWide(math.Round(110 * scale))
				binder:SetFont("HGPM_DermaBold")
				binder:SetValue(HG_GetKey(id))
				binder.OnChange = function(s, key) HG_SetKey(id, key) end
				binder.UpdateColours = function(s) return s:SetTextStyleColor(s.Trapping and Color(255, 210, 90) or GM_TEXT) end
				binder.Paint = function(s, w, h)
					draw.RoundedBox(3, 0, 0, w, h, s.Trapping and Color(255, 210, 90) or GM_BORDER)
					draw.RoundedBox(3, 1, 1, w - 2, h - 2, s:IsHovered() and Color(64, 68, 76) or Color(48, 51, 57))
				end

				reset.DoClick = function() Click() binder:SetValue(bind.default) end
				binders[id] = binder
			end
		end},
	}},

	{name = "UI", items = {
		{name = "Field of View", desc = "How wide your view is. Higher shows more around you. Changes apply right away.", build = function(body, scale)
			local cv = GetConVar("hg_fov")
			local minFOV, maxFOV, defFOV = 70, 120, 120

			local row = vgui.Create("DPanel", body)
			row:Dock(TOP)
			row:SetTall(math.Round(32 * scale))
			row.Paint = function(s, w, h)
				surface.SetDrawColor(GM_BORDER)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				surface.SetDrawColor((s:IsHovered() or s:IsChildHovered()) and Color(52, 56, 64) or GM_ROW)
				surface.DrawRect(1, 1, w - 2, h - 2)
			end

			local reset = GMButton(row, "Reset", function() end)
			reset:Dock(RIGHT)
			reset:DockMargin(4, 5, 6, 5)
			reset:SetWide(math.Round(50 * scale))
			reset:SetTooltip("Reset to " .. defFOV)

			local slider = vgui.Create("DNumSlider", row)
			slider:Dock(FILL)
			slider:DockMargin(8, 0, 4, 0)
			slider:SetText("FOV")
			slider:SetMin(minFOV)
			slider:SetMax(maxFOV)
			slider:SetDecimals(0)
			slider:SetValue(cv and cv:GetInt() or defFOV)
			slider.Label:SetFont("HGPM_Derma")
			slider.Label:SetTextColor(GM_TEXT)
			slider.TextArea:SetFont("HGPM_DermaBold")
			slider.TextArea:SetTextColor(GM_TEXT)
			slider.TextArea:SetWide(math.Round(36 * scale))
			slider.Slider.Knob:SetSize(math.Round(10 * scale), math.Round(18 * scale))
			slider.Slider.Knob.Paint = function(s, w, h)
				draw.RoundedBox(2, 0, 0, w, h, s:IsHovered() and Color(255, 210, 90) or Color(200, 165, 40))
			end
			slider.Slider.Paint = function(s, w, h)
				local frac = (slider:GetValue() - minFOV) / (maxFOV - minFOV)
				draw.RoundedBox(2, 0, h / 2 - 2, w, 4, GM_BORDER)
				draw.RoundedBox(2, 0, h / 2 - 2, w * frac, 4, Color(200, 165, 40))
			end
			slider.OnValueChanged = function(s, val)
				val = math.Clamp(math.Round(val), minFOV, maxFOV)
				if cv and cv:GetInt() ~= val then RunConsoleCommand("hg_fov", tostring(val)) end
			end

			reset.DoClick = function() Click() slider:SetValue(defFOV) end

			local hint = vgui.Create("DLabel", body)
			hint:Dock(TOP)
			hint:DockMargin(0, 6, 0, 0)
			hint:SetFont("HGPM_Derma")
			hint:SetTextColor(GM_TEXT_DIM)
			hint:SetText(minFOV .. " to " .. maxFOV .. ". Same as typing hg_fov in the console.")
			hint:SizeToContentsY()
		end},
	}},
}

function Pages.Settings(page)
	local scale = ScrH() / 1080
	page.plain = true
	page:DockPadding(0, 0, 0, 0)

	-- tab strip
	local tabs = vgui.Create("DPanel", page)
	tabs:Dock(TOP)
	tabs:SetTall(math.Round(24 * scale))
	tabs.Paint = function(s, w, h)
		surface.SetFont("HGPM_Derma")
		local tw = surface.GetTextSize("Settings")
		local tabW = tw + math.Round(34 * scale)

		draw.RoundedBoxEx(4, 0, 0, tabW, h, GM_FRAME, true, true, false, false)
		surface.SetMaterial(wrenchIcon)
		surface.SetDrawColor(255, 255, 255)
		local is = math.Round(16 * scale)
		surface.DrawTexturedRect(6, h / 2 - is / 2, is, is)
		draw.SimpleText("Settings", "HGPM_Derma", 10 + is, h / 2, GM_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	-- frame
	local frame = vgui.Create("DPanel", page)
	frame:Dock(FILL)
	frame:DockPadding(6, 6, 6, 6)
	frame.Paint = function(s, w, h)
		draw.RoundedBoxEx(4, 0, 0, w, h, GM_FRAME, false, true, true, true)
	end

	-- left category list
	local left = vgui.Create("DScrollPanel", frame)
	left:Dock(LEFT)
	left:SetWide(math.Round(page:GetWide() * 0.24))
	left:DockMargin(0, 0, 6, 0)
	left.Paint = function(s, w, h)
		draw.RoundedBox(0, 0, 0, w, h, GM_BORDER)
		draw.RoundedBox(0, 1, 1, w - 2, h - 2, GM_INNER)
	end

	-- right side
	local right = vgui.Create("DPanel", frame)
	right:Dock(FILL)
	right.Paint = function(s, w, h)
		draw.RoundedBox(0, 0, 0, w, h, GM_BORDER)
		draw.RoundedBox(0, 1, 1, w - 2, h - 2, GM_INNER)
	end

	local itemButtons = {}

	local function Open(item)
		right:Clear()
		for btn, it in pairs(itemButtons) do btn.selected = (it == item) end

		local title = vgui.Create("DPanel", right)
		title:Dock(TOP)
		title:DockMargin(1, 1, 1, 0)
		title:SetTall(math.Round(20 * scale))
		title.Paint = function(s, w, h)
			GMBlueBar(0, 0, w, h)
			draw.SimpleText(item.name, "HGPM_DermaBold", 6, h / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local body = vgui.Create("DPanel", right)
		body:Dock(FILL)
		body:DockPadding(10, 8, 10, 10)
		body.Paint = function() end

		if item.desc then
			local d = vgui.Create("DLabel", body)
			d:Dock(TOP)
			d:DockMargin(0, 0, 0, 8)
			d:SetFont("HGPM_Derma")
			d:SetTextColor(GM_TEXT)
			d:SetText(item.desc)
			d:SizeToContentsY()
		end

		item.build(body, scale)
	end

	local first
	for _, cat in ipairs(SettingsCategories) do
		local head = left:Add("DPanel")
		head:Dock(TOP)
		head:DockMargin(1, 1, 1, 0)
		head:SetTall(math.Round(18 * scale))
		head.Paint = function(s, w, h)
			GMBlueBar(0, 0, w, h)
			draw.SimpleText(cat.name, "HGPM_DermaBold", 5, h / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		for i, item in ipairs(cat.items) do
			first = first or item

			local btn = left:Add("DButton")
			btn:Dock(TOP)
			btn:DockMargin(1, 0, 1, 0)
			btn:SetTall(math.Round(18 * scale))
			btn:SetText("")
			btn.DoClick = function() Click() Open(item) end
			btn.Paint = function(s, w, h)
				local bg = s.selected and Color(200, 165, 40) or (s:IsHovered() and Color(52, 56, 64) or (i % 2 == 0 and GM_ROW_ALT or GM_ROW))
				surface.SetDrawColor(bg)
				surface.DrawRect(0, 0, w, h)
				draw.SimpleText(item.name, "HGPM_Derma", 5, h / 2, s.selected and color_black or GM_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				return true
			end
			itemButtons[btn] = item
		end
	end

	if first then Open(first) end
end

function Pages.Appearance(page, menu)
	page.plain = true
	page:DockPadding(0, 0, 0, 0)

	-- Z-City appearance editor (lua/homigrad_scr/game/tier_1/zappearance), unless turned off with hg_zappearance 0
	if hg and hg.CreateApperanceMenu and hg.Appearance and hg.Appearance.Enabled and hg.Appearance.Enabled() then
		hg.CreateApperanceMenu(page, function() menu:ShowPage(nil) end)
		return
	end

	if not (EasyAppearance and EasyAppearance.BuildPanel) then return end
	EasyAppearance.BuildPanel(page, function() menu:ShowPage(nil) end)
end

--------------------------------------------------------------------------------
-- Music
--------------------------------------------------------------------------------

local MUSIC_PATH = "sound/chudigrad/menu_music.mp3"
local musicVolume = CreateClientConVar("hg_menu_music_volume", "0.5", true, false, "Pause menu music volume (0-1)", 0, 1)

local music -- IGModAudioChannel, kept between openings so the song resumes where it left off
local musicLoading = false
local musicFade = 0
local musicWanted = false

local function MusicPlay()
	musicWanted = true

	if IsValid(music) then
		if music:GetState() ~= GMOD_CHANNEL_PLAYING then music:Play() end
		return
	end

	if musicLoading then return end
	musicLoading = true

	sound.PlayFile(MUSIC_PATH, "noblock noplay", function(channel)
		musicLoading = false
		if not IsValid(channel) then return end

		music = channel
		music:EnableLooping(true)
		music:SetVolume(0)
		if musicWanted and IsValid(HG_PauseMenu) then music:Play() end
	end)
end

local function MusicStop()
	musicWanted = false
end

-- DrawOverlay keeps running even while the game is paused (Think doesn't), and the music
-- only plays while the menu actually exists, so spamming ESC can't leave it playing.
hook.Add("DrawOverlay", "HGPM_Music", function()
	if not IsValid(music) then return end

	local wanted = musicWanted and IsValid(HG_PauseMenu) and not gui.IsGameUIVisible()
	if not wanted then musicWanted = false end

	musicFade = math.Approach(musicFade, wanted and 1 or 0, RealFrameTime() * (wanted and 1.5 or 5))
	music:SetVolume(musicFade * musicVolume:GetFloat())

	if not wanted and (musicFade <= 0 or gui.IsGameUIVisible()) and music:GetState() == GMOD_CHANNEL_PLAYING then
		musicFade = 0
		music:SetVolume(0)
		music:Pause()
	end
end)

--------------------------------------------------------------------------------
-- Tip box (bottom-right). Click it and it shakes harder each time,
-- click enough and it turns into didicamel, then a new tip slides in.
--------------------------------------------------------------------------------

local TIP_HITS = 3 -- clicks to summon didicamel

local CAMEL_TIME = 2.5 -- seconds didicamel stays
local CAMEL_SOUND = "chudigrad/didicamel.mp3"
local camelMat = Material("chudigrad/didicamel.png", "smooth")
local hintIcon = Material("vgui/notices/hint")

local function GetTipText(i)
	local tip = CONFIG.tips[i]
	if isfunction(tip) then tip = tip() end
	return tostring(tip or "")
end

local function RandomTip(not_i)
	if #CONFIG.tips <= 1 then return 1 end

	local i
	repeat i = math.random(#CONFIG.tips) until i ~= not_i
	return i
end

-- didicamel is drawn in PostRenderVGUI so he sits on top of every panel
local camels = {}

local function DrawCamels(list)
	local dt = RealFrameTime()

	for i = #list, 1, -1 do
		local c = list[i]
		c.life = c.life + dt

		if c.life >= CAMEL_TIME then
			table.remove(list, i)
		elseif not camelMat:IsError() then
			local alpha = 255 * math.min(c.life / 0.08, 1, (CAMEL_TIME - c.life) / 0.3)
			surface.SetMaterial(camelMat)
			surface.SetDrawColor(255, 255, 255, alpha)
			surface.DrawTexturedRect(c.x, c.y, c.size, c.size)
		end
	end
end

hook.Add("PostRenderVGUI", "HGPM_Didicamel", function()
	if #camels > 0 then DrawCamels(camels) end
end)

local function CreateTipBox(menu)
	local box = vgui.Create("DButton", menu)
	box:SetText("")
	box:SetCursor("hand")

	box.tip = RandomTip()
	box.tipText = GetTipText(box.tip)
	box.tipStart = RealTime()
	box.tipNext = RealTime() + CONFIG.tipTime
	box.hits = 0
	box.shake = 0
	box.hover = 0
	box.slide = 1 -- 1 = off screen, 0 = in place
	box.hiddenUntil = 0


	function box:NewTip(instant)
		self.tip = RandomTip(self.tip)
		self.tipText = GetTipText(self.tip)
		self.tipStart = RealTime()
		self.tipNext = RealTime() + CONFIG.tipTime
		self.hits = 0
		if not instant then self.slide = 1 end
	end

	function box:Didicamel()
		local mx, my = self:LocalToScreen(0, 0)
		local bw, bh = self:GetWide(), self:GetTall()
		local size = bh * 3.5

		-- stands where the box was, feet on the box's bottom edge
		table.insert(camels, {
			x = mx + bw - size, y = my + bh - size,
			size = size,
			life = 0,
		})

		surface.PlaySound(CAMEL_SOUND)

		self.hiddenUntil = RealTime() + CAMEL_TIME
		self:NewTip()
	end

	box.DoClick = function(s)
		if RealTime() < s.hiddenUntil then return end

		local lx, ly = s:CursorPos()
		s.hits = s.hits + 1
		s.shake = 1

		if s.hits >= TIP_HITS then
			s:Didicamel()
		else
			surface.PlaySound("physics/metal/metal_box_impact_hard" .. math.random(1, 3) .. ".wav")
		end
	end

	box.Think = function(s)
		local now = RealTime()

		-- auto-advance (paused while hit or hovered)
		if s.hits == 0 and not s:IsHovered() and now > s.tipNext then
			s:NewTip()
		elseif s.hits > 0 or s:IsHovered() then
			s.tipNext = math.max(s.tipNext, now + 0.01)
		end

		local hidden = now < s.hiddenUntil
		local ft = RealFrameTime()
		s.slide = hidden and 1 or 0 -- no slide, it just pops in
		s.hover = Lerp(ft * 10, s.hover, s:IsHovered() and 1 or 0)
		s.shake = math.Approach(s.shake, 0, ft * 4)

		-- size to the tip text
		surface.SetFont("HGPM_Hint")
		local tw, th = surface.GetTextSize(s.tipText)
		local pad = math.Round(th * 0.7)
		local icon = math.Round(th * 1.15)

		local bw = tw + icon + pad * 3
		local bh = th + pad * 2
		if s:GetWide() ~= math.Round(bw) or s:GetTall() ~= math.Round(bh) then
			if s.hits == 0 then s:SetSize(bw, bh) end
		end

		-- hit shake + a constant tremble that grows with every hit
		local amount = s.shake * (1 + s.hits) + (s.hits / TIP_HITS) * 0.5
		local shakeX = amount > 0 and math.Rand(-1, 1) * amount * 6 or 0
		local shakeY = amount > 0 and math.Rand(-1, 1) * amount * 4 or 0

		s:SetPos(
			ScrW() - s:GetWide() - ScrW() * 0.015 + s.slide * (s:GetWide() + ScrW() * 0.03) + shakeX,
			ScrH() - s:GetTall() - ScrH() * 0.02 - s.hover * 3 + shakeY
		)

		s:SetMouseInputEnabled(not hidden)
	end

	-- looks like GMod's hint notifications
	box.Paint = function(s, w, h)
		surface.SetFont("HGPM_Hint")
		local _, th = surface.GetTextSize("A")
		local pad = math.Round(th * 0.7)
		local icon = math.Round(th * 1.15)

		draw.RoundedBox(4, 0, 0, w, h, Color(0, 0, 0, 150 + 30 * s.hover))

		surface.SetMaterial(hintIcon)
		surface.SetDrawColor(255, 255, 255)
		surface.DrawTexturedRect(pad, h / 2 - icon / 2, icon, icon)

		draw.SimpleText(s.tipText, "HGPM_Hint", pad * 2 + icon, h / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		-- heats up with each hit
		if s.hits > 0 then
			local heat = s.hits / TIP_HITS
			draw.RoundedBox(4, 0, 0, w, h, Color(255, 120, 30, 40 * heat + 25 * heat * math.abs(math.sin(RealTime() * 18))))
		end

		return true
	end


	return box
end

--------------------------------------------------------------------------------
-- Bottom-left: GitHub and Discord icons stacked above the CD and song name
--------------------------------------------------------------------------------

local cdMat = Material("chudigrad/cd.png", "smooth")
local githubMat = Material("chudigrad/github.png", "smooth")
local discordMat = Material("chudigrad/discord.png", "smooth")

local function CreateNowPlaying(menu)
	local w, h = ScrW(), ScrH()
	local size = math.Round(h * 0.06)

	local panel = vgui.Create("EditablePanel", menu)
	panel:SetSize(w * 0.26, size)
	panel:SetPos(w * 0.022, h - size - h * 0.03)

	-- CD + song name
	panel.Paint = function(s, pw, ph)
		local y = 0

		if not cdMat:IsError() then
			surface.SetMaterial(cdMat)
			surface.SetDrawColor(255, 255, 255)
			surface.DrawTexturedRect(0, y, size, size)
		end

		draw.SimpleText(CONFIG.songName, "HGPM_Text", size + size * 0.3, y + size / 2, white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	-- icon links, stacked upwards from the CD
	local gap = math.Round(size * 0.2)
	local y = panel:GetY()

	for _, info in ipairs({
		{mat = discordMat, url = CONFIG.discord, tip = "Discord"},
		{mat = githubMat, url = CONFIG.github, tip = "GitHub"},
	}) do
		if info.url and info.url ~= "" then
			y = y - gap - size

			local icon = vgui.Create("DButton", menu)
			icon:SetText("")
			icon:SetSize(size, size)
			icon:SetPos(w * 0.022, y)
			icon:SetTooltip(info.tip)
			icon.hover = 0
			icon.OnCursorEntered = Hover
			icon.DoClick = function()
				Click()
				gui.OpenURL(info.url)
			end
			icon.Paint = function(s, pw, ph)
				s.hover = Lerp(RealFrameTime() * 12, s.hover, s:IsHovered() and 1 or 0)
				if info.mat:IsError() then return true end

				local v = 200 + 55 * s.hover
				surface.SetMaterial(info.mat)
				surface.SetDrawColor(v, v, v)
				surface.DrawTexturedRect(0, 0, pw, ph)
				return true
			end
		end
	end

	return panel
end

--------------------------------------------------------------------------------
-- Menu
--------------------------------------------------------------------------------

local lastClose = 0
local allowDefault = false

local function CloseMenu()
	local menu = HG_PauseMenu
	if not IsValid(menu) then return end

	HG_PauseMenu = nil
	lastClose = RealTime()
	MusicStop()

	menu:SetMouseInputEnabled(false)
	menu:SetKeyboardInputEnabled(false)
	menu:AlphaTo(0, 0.12, 0, function() if IsValid(menu) then menu:Remove() end end)
end

local function OpenMenu()
	if IsValid(HG_PauseMenu) then return end

	local w, h = ScrW(), ScrH()

	local menu = vgui.Create("EditablePanel")
	HG_PauseMenu = menu
	MusicPlay()
	menu:SetSize(w, h)
	menu:SetAlpha(0)
	menu:AlphaTo(255, 0.15)
	menu:MakePopup()
	menu.start = SysTime()

	menu.Paint = function(s, pw, ph)
		if CONFIG.blur then Derma_DrawBackgroundBlur(s, s.start) end

		surface.SetDrawColor(22, 22, 22, 210)
		surface.DrawRect(0, 0, pw, ph)

		surface.SetMaterial(gradient)
		surface.SetDrawColor(0, 0, 0, 180)
		surface.DrawTexturedRect(0, 0, pw * 0.45, ph)

		-- title (logo image, or text if there's no logo)
		local tx, ty = pw * 0.028, ph * 0.11

		if logoMat then
			local lh = ph * 0.085
			local lw = lh * (logoMat:Width() / logoMat:Height())
			surface.SetMaterial(logoMat)
			surface.SetDrawColor(255, 255, 255)
			surface.DrawTexturedRect(tx, ty - lh / 2, lw, lh)
		else
			draw.SimpleText(CONFIG.title, "HGPM_Title", tx, ty, white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	CreateTipBox(menu)
	CreateNowPlaying(menu)

	-- right side content
	local content = vgui.Create("EditablePanel", menu)
	content:SetPos(w * 0.37, h * 0.12)
	content:SetSize(w * 0.6, h * 0.7)
	content:DockPadding(w * 0.02, h * 0.015, w * 0.02, h * 0.02)
	content:SetVisible(false)
	content.Paint = function(s, pw, ph)
		if s.plain then return end -- page draws its own frame
		draw.RoundedBox(0, 0, 0, pw, ph, panelBg)
		surface.SetDrawColor(CONFIG.accent)
		surface.DrawRect(0, 0, pw, 2)
	end

	-- left buttons
	local list = vgui.Create("EditablePanel", menu)
	menu.buttonList = list
	list:SetPos(w * 0.022, h * 0.18)
	list:SetSize(w * 0.34, h * 0.5)

	local buttons = {}

	function menu:ShowPage(name)
		for _, b in ipairs(buttons) do b.selected = (name ~= nil and b.page == name) end

		content:Clear()

		if not name or content.page == name then
			content.page = nil
			content:SetVisible(false)
			for _, b in ipairs(buttons) do b.selected = false end
			return
		end

		content.page = name
		content.plain = false
		content:DockPadding(w * 0.02, h * 0.015, w * 0.02, h * 0.02)
		content:SetVisible(true)
		content:SetAlpha(0)
		content:AlphaTo(255, 0.12)
		Pages[name](content, menu)
	end

	local function AddButton(text, page, onClick)
		local btn = vgui.Create("DButton", list)
		btn:SetText("")
		btn:Dock(TOP)
		btn:SetTall(h * 0.075)
		btn.anim = 0
		btn.page = page
		btn.OnCursorEntered = Hover
		btn.DoClick = function(s)
			Click()
			if page then menu:ShowPage(page) else onClick() end
		end
		btn.Paint = function(s, pw, ph)
			local lit = s:IsHovered() or s.selected
			draw.SimpleText(text, "HGPM_Button", 10, ph / 2, lit and CONFIG.accent or white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			return true
		end

		buttons[#buttons + 1] = btn
	end

	AddButton("Return to " .. CONFIG.title, nil, CloseMenu)
	AddButton("Appearance", "Appearance")
	AddButton("Settings", "Settings")
	AddButton("Main Menu", nil, function()
		CloseMenu()
		allowDefault = true
		gui.ActivateGameUI()
		timer.Simple(0.2, function() allowDefault = false end)
	end)
	AddButton("Leave", nil, function() RunConsoleCommand("disconnect") end)
end

hook.Add("OnPauseMenuShow", "HG_PauseMenu", function()
	if allowDefault then allowDefault = false return end


	-- ESC while rebinding a key just cancels the rebind
	if input.IsKeyTrapping() then return false end

	if IsValid(HG_PauseMenu) then
		CloseMenu()
		return false
	end

	if RealTime() - lastClose < 0.1 then return false end

	OpenMenu()
	return false
end)

-- open the pause menu straight on one of its side panels (used by hg_appearance_menu)
function HG_OpenPauseMenuPage(name)
	OpenMenu()
	if IsValid(HG_PauseMenu) and HG_PauseMenu.ShowPage then
		HG_PauseMenu:ShowPage(nil)
		HG_PauseMenu:ShowPage(name)
	end
end

concommand.Add("hg_pausemenu", function()
	if IsValid(HG_PauseMenu) then CloseMenu() else OpenMenu() end
end)
