-- ULX commands for karma (show up in the ULX/XGUI menu under "Karma")

local CATEGORY = "Karma"

local function Register()
if hg_KarmaULXRegistered or not (ulx and ulx.command and ULib) then return end
hg_KarmaULXRegistered = true

function ulx.addkarma(calling_ply, target_plys, amount)
	if SERVER then
		local K = hg and hg.Karma
		if not K then return end

		for _, ply in ipairs(target_plys) do
			K.Set(ply, K.Get(ply) + amount, true)
			K.UpdateScoreboard(ply)
		end
	end

	ulx.fancyLogAdmin(calling_ply, "#A gave #T #s karma", target_plys, amount)
end

local addkarma = ulx.command(CATEGORY, "ulx addkarma", ulx.addkarma, "!addkarma")
addkarma:addParam{type = ULib.cmds.PlayersArg}
addkarma:addParam{type = ULib.cmds.NumArg, min = -1000, max = 1000, default = 100, hint = "karma", ULib.cmds.round}
addkarma:defaultAccess(ULib.ACCESS_ADMIN)
addkarma:help("Adds karma to player(s). Use a negative number to remove karma.")

function ulx.setkarma(calling_ply, target_plys, amount)
	if SERVER then
		local K = hg and hg.Karma
		if not K then return end

		for _, ply in ipairs(target_plys) do
			K.Set(ply, amount, true)
			K.UpdateScoreboard(ply)
		end
	end

	ulx.fancyLogAdmin(calling_ply, "#A set the karma of #T to #s", target_plys, amount)
end

local setkarma = ulx.command(CATEGORY, "ulx setkarma", ulx.setkarma, "!setkarma")
setkarma:addParam{type = ULib.cmds.PlayersArg}
setkarma:addParam{type = ULib.cmds.NumArg, min = 0, max = 1000, default = 1000, hint = "karma", ULib.cmds.round}
setkarma:defaultAccess(ULib.ACCESS_ADMIN)
setkarma:help("Sets player(s) karma (0-1000).")

end

-- ULX may load after the gamemode on clients; register as soon as it exists
Register()
hook.Add("Initialize", "hg_karma_ulx", Register)
hook.Add("InitPostEntity", "hg_karma_ulx", Register)
