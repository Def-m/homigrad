hg.Appearance = hg.Appearance or {}

-- File manager

hg.Appearance.SelectedAppearance = ConVarExists("hg_appearance_selected") and GetConVar("hg_appearance_selected") or CreateClientConVar("hg_appearance_selected","main",true,false,"name of selected appearance json file")
hg.Appearance.ForcedRandom = ConVarExists("hg_appearance_force_random") and GetConVar("hg_appearance_force_random") or CreateClientConVar("hg_appearance_force_random","0",true,false,"forced appearance random",0,1)

local dir = "zcity/appearances/"
function hg.Appearance.CreateAppearanceFile(strFile_name, tblAppearance)
	file.CreateDir(dir)
	file.Write(dir .. strFile_name .. ".json", util.TableToJSON(tblAppearance, true) )
end

function hg.Appearance.LoadAppearanceFile(strFile_name)
	if not file.Exists(dir .. strFile_name .. ".json", "DATA") then return false end
	local tblAppearance = util.JSONToTable(file.Read(dir .. strFile_name .. ".json"))

	if not hg.Appearance.AppearanceValidater(tblAppearance) then return false, "file is damaged [data/zcity/appearances/" .. strFile_name .. ".json]"  end

	return tblAppearance
end

function hg.Appearance.GetAppearanceList()
	local files = file.Find( dir .. "*.json" )
	return files
end

-- Send from client...
net.Receive("Get_Appearance", function()
	local forced_random = hg.Appearance.ForcedRandom:GetBool()
    net.Start("Get_Appearance")
		local tbl,reason

		if not forced_random then
			tbl,reason = hg.Appearance.LoadAppearanceFile(hg.Appearance.SelectedAppearance:GetString())
		end
		
        net.WriteTable(tbl and tbl or {})
        net.WriteBool(not tbl)
    net.SendToServer()

	if not tbl and not forced_random and reason then LocalPlayer():ChatPrint("[Appearance] file load failed - " .. reason) end
end)

local function OnlyGetAppearance()
	local forced_random = hg.Appearance.ForcedRandom:GetBool()
    net.Start("OnlyGet_Appearance")
		local tbl,reason

		if not forced_random then 
			tbl,reason = hg.Appearance.LoadAppearanceFile(hg.Appearance.SelectedAppearance:GetString())
		end

        net.WriteTable(tbl or {})

    net.SendToServer()

	if not tbl and not forced_random and reason then LocalPlayer():ChatPrint("[Appearance] file load failed - " .. reason) end
end

net.Receive("OnlyGet_Appearance", OnlyGetAppearance)

-- Send our saved appearance once we're in, so the first spawn already uses it
hook.Add("InitPostEntity", "ZA_SendAppearance", function()
	timer.Simple(1, OnlyGetAppearance)
end)

-- Render things (homigrad: drawn from HG_PostPlayerDraw, see util_sh.lua)

local whitelist = {
	weapon_physgun = true,
	gmod_tool = true,
	gmod_camera = true,
}

local validModels = {}
local function IsValidAccessoryModel(mdl)
	if validModels[mdl] == nil then validModels[mdl] = isstring(mdl) and file.Exists(mdl, "GAME") or false end
	return validModels[mdl]
end
hg.Appearance.IsValidAccessoryModel = IsValidAccessoryModel

local function RemoveAccessoryModels(ent)
	if not ent.modelAccess then return end
	for k, v in pairs(ent.modelAccess) do
		if IsValid(v) then v:Remove() end
	end
	ent.modelAccess = nil
end

local function GetColorVector(ply, ent)
	if IsValid(ply) and ply:IsPlayer() then return ply:GetPlayerColor() end
	if ent.GetPlayerColor and ent:GetPlayerColor() then return ent:GetPlayerColor() end
	return ent:GetNWVector("plycolor", ent:GetNWVector("PlayerColor", Vector(1, 1, 1)))
end

local huy_addvec = Vector(0.4,0,0.4)

-- ply: who the accessories belong to (player or ragdoll), ent: what we draw them on.
-- Clientside models are stored on ply.modelAccess.
-- islply: hide "norender" accessories (glasses, hats) for the local player's own view
-- force: draw even if the player is dead (appearance editor preview)
-- setup: false = only draw bonemerged ones without repositioning
function DrawAccesories(ply, ent, accessories, accessData, islply, force, setup, tAccessories)
	if not accessories then return end
	if not accessData then return end
	if not accessData["model"] then return end

	local fem = ThatPlyIsFemale(ent)
	local mdlPath = fem and accessData["femmodel"] or accessData["model"]
	if not IsValidAccessoryModel(mdlPath) then return end

	ply.modelAccess = ply.modelAccess or {}

	local model = ply.modelAccess[accessories]
	if IsValid(model) and model.ZA_Fem ~= fem then
		model:Remove()
		model = nil
	end

	if not IsValid(model) then
		model = ClientsideModel(mdlPath, RENDERGROUP_BOTH)
		if not IsValid(model) then return end
		ply.modelAccess[accessories] = model
		model.ZA_Fem = fem

		model:SetNoDraw(true)
		model:SetModelScale( accessData[fem and "fempos" or "malepos"][3] )
		model:SetSkin( isfunction(accessData["skin"]) and accessData["skin"](ent) or accessData["skin"] or 0 )
		model:SetBodyGroups( accessData["bodygroups"] or "" )
		model:SetParent(ent)
		if accessData.bonemerge then
			model:AddEffects(EF_BONEMERGE)
		end
		if accessData["bSetColor"] then
			model:SetColor(GetColorVector(ply, ent):ToColor())
		end
		if accessData["SubMat"] then
			model:SetSubMaterial(0,accessData["SubMat"])
		end

		local function cleanup()
			if IsValid(model) then model:Remove() end
		end
		ply:CallOnRemove("ZA_RemoveAccessories" .. accessories, cleanup)
		if ent ~= ply then ent:CallOnRemove("ZA_RemoveAccessories2" .. accessories, cleanup) end
	end

	-- some accessories have flexes named after the player model they're fitted to
	local entMdl = ent:GetModel() or ""
	local mdlName = string.GetFileFromFilename(string.StripExtension(entMdl))
	local flex = mdlName and model:GetFlexIDByName(mdlName)
	if flex then model:SetFlexWeight(flex, 1) end

	if accessData["modelPreRenderCallback"] then
		accessData["modelPreRenderCallback"](ply,ent,model,tAccessories)
	end

	model:SetSkin( isfunction(accessData["skin"]) and accessData["skin"](ent) or accessData["skin"] or 0 )

	-- JMod armor in the same slot replaces the accessory
	local armors = ply.armors or ent.armors
	if istable(armors) and accessData["placement"] and armors[accessData["placement"]] then return end

	if not force and ply:IsPlayer() and not ply:Alive() and ent == ply then return end

	local bone = ent:LookupBone(accessData["bone"])
	if setup ~= false then
		if not bone then return end
		if ent:GetManipulateBoneScale(bone):LengthSqr() < 0.1 then return end -- head hidden in first person
		local matrix = ent:GetBoneMatrix(bone)
		if not matrix then return end

		local bonePos, boneAng = matrix:GetTranslation(), matrix:GetAngles()

		local addvec = ((entMdl == "models/player/group01/male_06.mdl") and ((accessData.placement == "head") or (accessData.placement == "face"))) and huy_addvec or vector_origin

		local pos, ang = LocalToWorld(accessData[fem and "fempos" or "malepos"][1], accessData[fem and "fempos" or "malepos"][2], bonePos, boneAng)
		pos = LocalToWorld(addvec, angle_zero, pos, ang)

		model:SetRenderOrigin(pos)
		model:SetRenderAngles(ang)
	end

	if model:GetParent() ~= ent then model:SetParent(ent) end

	if islply and accessData.norender then return end

	if accessData["bSetColor"] then
		local colorDraw = accessData["vecColorOveride"] or GetColorVector(ply, ent)
		render.SetColorModulation( colorDraw[1],colorDraw[2],colorDraw[3] )
	end

	model:DrawModel()

	if accessData["bSetColor"] then
		render.SetColorModulation( 1, 1, 1 )
	end
end

function RenderAccessories(ply, ent, accessories)
	if not IsValid(ent) or not accessories then return end

	local lp = LocalPlayer()
	local owner = ent:IsPlayer() and ent or (IsValid(ply) and ply:IsPlayer() and ply) or nil
	local islply = owner == lp and lp:Alive() and GetViewEntity() == lp

	-- don't block the view with your own stuff while building/taking pictures
	if islply then
		local wep = lp:GetActiveWeapon()
		if IsValid(wep) and whitelist[wep:GetClass()] then return end
	end

	for k = 1, #accessories do
		local name = accessories[k]
		local accessData = hg.Accessories[name]
		if not accessData then continue end

		DrawAccesories(ent, ent, name, accessData, islply, ent ~= owner, nil, accessories)
	end
end

function DrawAppearance(ent, ply)
	if not IsValid(ent) then return end
	if hg.Appearance.Enabled and not hg.Appearance.Enabled() then return end

	local access = hg.Appearance.GetAccessories(ent)
	if not access or not hg.Appearance.AppearanceMatches(ent) then
		RemoveAccessoryModels(ent)
		return
	end

	ent:SetupBones()
	RenderAccessories(ply, ent, access)
	hook.Run("PostDrawAppearance", ent, ply)
end

hook.Add("HG_PostPlayerDraw", "ZA_DrawAccessories", function(ent, ply)
	DrawAppearance(ent, ply)
end)

-- bandana/mask vignettes
hook.Add("RenderScreenspaceEffects","AppearanceShitty",function()
	local ply = LocalPlayer()
	if not ply:Alive() or ply:GetViewEntity() ~= ply then return end

	local ent = ply:GetNWEntity("Ragdoll")
	if not IsValid(ent) then ent = ply end
	if not hg.Appearance.AppearanceMatches(ent) then return end

	local acsses = hg.Appearance.GetAccessories(ent)
	if not acsses then return end

	for k,accessoriess in ipairs(acsses) do
		local accessData = hg.Accessories[accessoriess]
		if not accessData then continue end
		if ply.armors and accessData["placement"] and ply.armors[accessData["placement"]] then continue end
		if accessData.ScreenSpaceEffects then
			accessData.ScreenSpaceEffects()
		end
	end
end)
