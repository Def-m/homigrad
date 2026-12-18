-- Class models that only clients have (e.g. the MPD police pack from the workshop).
--
-- If the SERVER can't load a model it has no bones, hitboxes or ragdoll physics for it, which breaks
-- guns (can't holster, shots from the feet), hit detection, and ragdolling (body flies off, camera stuck).
-- So the server uses a stock stand-in model with the same skeleton, and every client draws the real
-- model on top. Once the model is installed on the server, it's simply used directly.

hg = hg or {}

local STANDIN = "models/player/barney.mdl" -- stock GMod model (security guard), always on the server

if SERVER then
	function hg.SetClassModel(ply, mdl)
		if util.IsValidModel(mdl) then
			ply:SetModel(mdl)
			ply:SetNWString("hg_VisualModel", "")
		else
			ply:SetModel(STANDIN)
			ply:SetNWString("hg_VisualModel", mdl)
		end
	end

	function hg.ClearClassModel(ply)
		ply:SetNWString("hg_VisualModel", "")
	end

	local function TagRagdoll(ply, rag)
		if not IsValid(ply) or not IsValid(rag) then return end
		local visual = ply:GetNWString("hg_VisualModel", "")
		if visual ~= "" then rag:SetNWString("hg_VisualModel", visual) end
	end

	-- Ragdolling (fake) - note: must return nothing, a value here would cancel the fake
	hook.Add("Fake", "hg_visualmodel", function(ply, rag)
		TagRagdoll(ply, rag)
	end)

	-- Corpses: grab the model now (the class clears it on death), tag the body once it exists
	hook.Add("DoPlayerDeath", "hg_visualmodel", function(ply)
		local visual = ply:GetNWString("hg_VisualModel", "")
		if visual == "" then return end

		timer.Simple(0, function()
			if not IsValid(ply) then return end
			local rag = ply:GetNWEntity("Ragdoll")
			if IsValid(rag) then rag:SetNWString("hg_VisualModel", visual) end
		end)
	end)

	-- Normal spawns start clean (classes set it again in their On)
	hook.Add("PlayerSpawn", "hg_visualmodel", function(ply)
		if PLYSPAWN_OVERRIDE then return end
		hg.ClearClassModel(ply)
	end)

	return
end

-- Client: draw the real model
local function Apply(ent)
	local visual = ent:GetNWString("hg_VisualModel", "")
	if visual == "" then
		-- went back to normal: drop our local override
		if ent.hg_VisualApplied then
			ent.hg_VisualApplied = nil
			if ent.hg_ServerModel then ent:SetModel(ent.hg_ServerModel) end
		end
		return
	end

	local current = ent:GetModel()
	if current ~= visual then
		ent.hg_ServerModel = current
		ent:SetModel(visual)
		ent.hg_VisualApplied = true
	end
end

local nextCheck = 0
hook.Add("Think", "hg_visualmodel", function()
	if nextCheck > CurTime() then return end
	nextCheck = CurTime() + 0.2

	for _, ply in player.Iterator() do Apply(ply) end

	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do Apply(rag) end
end)
