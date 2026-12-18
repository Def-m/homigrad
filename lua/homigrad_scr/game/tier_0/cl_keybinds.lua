-- Chudigrad keybinds
-- Every bind is a client convar (hg_key_<id>) holding a BUTTON_CODE, so it saves automatically.
-- Add new binds with HG_RegisterKeybind and they show up in Settings > Keybinds on their own.

HG_Keybinds = HG_Keybinds or {}
HG_KeybindOrder = HG_KeybindOrder or {}

function HG_RegisterKeybind(id, name, default, desc)
	if not HG_Keybinds[id] then
		HG_KeybindOrder[#HG_KeybindOrder + 1] = id
	end

	HG_Keybinds[id] = {
		id = id,
		name = name,
		desc = desc,
		default = default,
		cvar = CreateClientConVar("hg_key_" .. id, tostring(default), true, false, name)
	}
end

function HG_GetKey(id)
	local bind = HG_Keybinds[id]
	if not bind then return KEY_NONE end

	return bind.cvar:GetInt()
end

function HG_SetKey(id, key)
	if not HG_Keybinds[id] then return end

	RunConsoleCommand("hg_key_" .. id, tostring(key or KEY_NONE))
end

function HG_KeyDown(id)
	local key = HG_GetKey(id)
	if key == KEY_NONE then return false end

	return input.IsButtonDown(key)
end

function HG_KeyName(id)
	local key = HG_GetKey(id)
	if key == KEY_NONE then return "NONE" end

	return string.upper(input.GetKeyName(key) or "?")
end

-- true when the player isn't typing / in a menu
local chatOpen = false
hook.Add("StartChat", "HG_Keybinds_Chat", function() chatOpen = true end)
hook.Add("FinishChat", "HG_Keybinds_Chat", function() chatOpen = false end)

function HG_CanUseKeys()
	return not chatOpen and not gui.IsGameUIVisible() and not IsValid(vgui.GetKeyboardFocus()) and not IsValid(HG_PauseMenu)
end

--------------------------------------------------------------------------------
-- Binds
--------------------------------------------------------------------------------

HG_RegisterKeybind("fake", "Ragdoll / Get up", KEY_G)
HG_RegisterKeybind("leanleft", "Lean left", KEY_Z, "Hold")
HG_RegisterKeybind("leanright", "Lean right", KEY_X, "Hold")
HG_RegisterKeybind("vomit", "Vomit", KEY_B)
HG_RegisterKeybind("suicide", "Suicide", KEY_NONE, "Toggles putting your gun to your head. Unbound by default.")

-- Binds that just run a console command when pressed.
-- Skipped if the same key is already console-bound to that command
-- (e.g. people who did "bind g fake"), otherwise it would fire twice.
local commandBinds = {
	fake = "fake",
	vomit = "vomit",
	suicide = "suicide",
}

local wasDown = {}
hook.Add("Think", "HG_Keybind_Commands", function()
	for id, command in pairs(commandBinds) do
		local key = HG_GetKey(id)

		if key == KEY_NONE then
			wasDown[id] = false
		else
			local down = input.IsButtonDown(key)

			if down and not wasDown[id] and HG_CanUseKeys() then
				local consoleBind = input.LookupKeyBinding(key)

				if not (consoleBind and string.find(consoleBind, command, 1, true)) then
					RunConsoleCommand(command)
				end
			end

			wasDown[id] = down
		end
	end
end)
