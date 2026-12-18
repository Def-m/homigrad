-- ULX: admins can set anyone's physgun color.
--   ulx physguncolor <players> <r> <g> <b>     (0-255, saved per player)
--   ulx resetphysguncolor <players>            (back to their own color)
-- In the ULX menu it's under "Homigrad".

hg = hg or {}

if SERVER then
	local function ParseColor(str)
		local r, g, b = string.match(str or "", "^(%d+) (%d+) (%d+)$")
		if not r then return end
		return Vector(tonumber(r) / 255, tonumber(g) / 255, tonumber(b) / 255)
	end

	function hg.ApplyPhysgunColor(ply)
		if not IsValid(ply) then return end
		local col = ParseColor(ply:GetPData("hg_physcolor", ""))
		if col then ply:SetWeaponColor(col) end
	end

	function hg.SetPhysgunColor(ply, r, g, b)
		if not IsValid(ply) then return end
		if r then
			ply:SetPData("hg_physcolor", string.format("%d %d %d", r, g, b))
			hg.ApplyPhysgunColor(ply)
		else
			ply:RemovePData("hg_physcolor")
			ply:SetWeaponColor(Vector(ply:GetInfo("cl_weaponcolor")))
		end
	end

	-- the weapon color gets reset from cl_weaponcolor on spawn / model change, so put it back
	hook.Add("PlayerSpawn", "hg_physguncolor", function(ply)
		if PLYSPAWN_OVERRIDE then return end -- getting up from a ragdoll
		timer.Simple(0.5, function() hg.ApplyPhysgunColor(ply) end)
	end)

	hook.Add("PlayerSwitchWeapon", "hg_physguncolor", function(ply, old, new)
		if IsValid(new) and new:GetClass() == "weapon_physgun" then hg.ApplyPhysgunColor(ply) end
	end)
end

local function RegisterULX()
	if hg.PhysgunColorULX then return end
	if not ulx or not ULib or not ulx.command or not ULib.cmds then return end
	hg.PhysgunColorULX = true

	function ulx.physguncolor(calling_ply, target_plys, r, g, b)
		for _, ply in ipairs(target_plys) do
			hg.SetPhysgunColor(ply, r, g, b)
		end
		ulx.fancyLogAdmin(calling_ply, "#A set the physgun color of #T to #s", target_plys, string.format("%d %d %d", r, g, b))
	end

	local cmd = ulx.command("Homigrad", "ulx physguncolor", ulx.physguncolor, "!physguncolor")
	cmd:addParam{type = ULib.cmds.PlayersArg}
	cmd:addParam{type = ULib.cmds.NumArg, min = 0, max = 255, default = 255, hint = "red", ULib.cmds.round}
	cmd:addParam{type = ULib.cmds.NumArg, min = 0, max = 255, default = 255, hint = "green", ULib.cmds.round}
	cmd:addParam{type = ULib.cmds.NumArg, min = 0, max = 255, default = 255, hint = "blue", ULib.cmds.round}
	cmd:defaultAccess(ULib.ACCESS_ADMIN)
	cmd:help("Set a player's physgun color (red green blue, 0-255).")

	function ulx.resetphysguncolor(calling_ply, target_plys)
		for _, ply in ipairs(target_plys) do
			hg.SetPhysgunColor(ply)
		end
		ulx.fancyLogAdmin(calling_ply, "#A reset the physgun color of #T", target_plys)
	end

	local reset = ulx.command("Homigrad", "ulx resetphysguncolor", ulx.resetphysguncolor, "!resetphysguncolor")
	reset:addParam{type = ULib.cmds.PlayersArg}
	reset:defaultAccess(ULib.ACCESS_ADMIN)
	reset:help("Reset a player's physgun color back to their own.")
end

RegisterULX()
hook.Add("Initialize", "hg_physguncolor_ulx", RegisterULX)
hook.Add("InitPostEntity", "hg_physguncolor_ulx", RegisterULX)
