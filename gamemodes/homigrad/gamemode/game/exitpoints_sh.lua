-- Extraction points for Zombie Survival and Hide and Seek.
-- Uses the map's "exit" points if it has any; otherwise the exits are wherever the
-- National Guard / Special Forces spawn (the blue team spawns). The server works the list
-- out at round start and sends it to everyone, so the EXIT markers always match.

hg = hg or {}
hg.ExitPoints = hg.ExitPoints or {}

local EXIT_RADIUS = 250

if SERVER then
	util.AddNetworkString("hg_exitpoints")

	local function FromData(name)
		local out = {}
		for _, p in ipairs(ReadDataMap(name) or {}) do
			local point = ReadPoint(p)
			if point and point[1] then out[#out + 1] = {point[1], point[3] or EXIT_RADIUS} end
		end
		return out
	end

	function hg.BuildExitPoints()
		local list = FromData("spawnpoints_ss_exit")

		-- no exit points on this map: use where the National Guard / Special Forces spawn
		if #list == 0 then list = FromData("spawnpointsct") end
		if #list == 0 then list = FromData("spawnpoints_ss_police") end

		if #list == 0 and tdm and tdm.SpawnsTwoCommand then
			local _, ct = tdm.SpawnsTwoCommand()
			for _, p in ipairs(ct or {}) do
				local point = ReadPoint(p)
				if point and point[1] then list[#list + 1] = {point[1], EXIT_RADIUS} end
			end
		end

		if #list == 0 then
			for _, class in ipairs({"info_player_counterterrorist", "info_player_combine", "info_player_start"}) do
				for _, ent in ipairs(ents.FindByClass(class)) do list[#list + 1] = {ent:GetPos(), EXIT_RADIUS} end
				if #list > 0 then break end
			end
		end

		hg.ExitPoints = list
		return list
	end

	local function Send(target)
		net.Start("hg_exitpoints")
			net.WriteUInt(#hg.ExitPoints, 12)
			for _, p in ipairs(hg.ExitPoints) do
				net.WriteVector(p[1])
				net.WriteFloat(p[2])
			end
		if target then net.Send(target) else net.Broadcast() end
	end

	function hg.SendExitPoints()
		hg.BuildExitPoints()
		Send()
	end

	hook.Add("PlayerInitialSpawn", "hg_exitpoints", function(ply)
		timer.Simple(3, function() if IsValid(ply) then Send(ply) end end)
	end)
else
	net.Receive("hg_exitpoints", function()
		local list = {}
		for i = 1, net.ReadUInt(12) do
			list[i] = {net.ReadVector(), net.ReadFloat()}
		end
		hg.ExitPoints = list
	end)
end
