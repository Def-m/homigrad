-- Support for Z-City appearance mods (extra clothes, accessories, faces, models).
--
-- Z-City loads everything under lua/homigrad/, and appearance mods usually drop their
-- files into lua/homigrad/new_appearance/ so Z-City picks them up. Chudigrad loads
-- lua/homigrad_scr/ instead, so this file loads that folder for them.
-- Mods that use lua/autorun work on their own; the code below also puts back anything
-- a mod wipes when it replaces a whole table.

hg = hg or {}
local AP = hg.Appearance
local MOD_DIR = "homigrad/new_appearance/"

-- Z-City's own copies of these are replaced by this port, so never load them
local skip = {
	["cl_init.lua"] = true,
	["sv_init.lua"] = true,
	["derma/cl_appearance_editor.lua"] = true,
}

local function Snapshot()
	local clothes = {}
	for sex = 1, 2 do clothes[sex] = table.Copy(AP.Clothes[sex] or {}) end
	return {
		accessories = table.Copy(hg.Accessories or {}),
		clothes = clothes,
		clothesDesc = table.Copy(AP.ClothesDesc or {}),
		models = {table.Copy(AP.PlayerModels[1] or {}), table.Copy(AP.PlayerModels[2] or {})},
		validator = AP.AppearanceValidater,
		validateFuncs = AP.ValidateFunctions,
	}
end

local function MergeMissing(into, from)
	for k, v in pairs(from) do
		if into[k] == nil then into[k] = v end
	end
end

-- puts our entries back after a mod replaced a whole table, keeps the mod's additions
local function Restore(snap)
	hg.Accessories = istable(hg.Accessories) and hg.Accessories or {}
	MergeMissing(hg.Accessories, snap.accessories)

	AP.Clothes = istable(AP.Clothes) and AP.Clothes or {}
	for sex = 1, 2 do
		AP.Clothes[sex] = AP.Clothes[sex] or {}
		MergeMissing(AP.Clothes[sex], snap.clothes[sex])
	end
	AP.ClothesDesc = AP.ClothesDesc or {}
	MergeMissing(AP.ClothesDesc, snap.clothesDesc)

	AP.PlayerModels = istable(AP.PlayerModels) and AP.PlayerModels or {{}, {}}
	for sex = 1, 2 do
		AP.PlayerModels[sex] = AP.PlayerModels[sex] or {}
		for name, data in pairs(snap.models[sex]) do
			local cur = AP.PlayerModels[sex][name]
			if cur == nil then
				AP.PlayerModels[sex][name] = data
			elseif istable(cur) and cur.mdl == data.mdl and not cur.fallback then
				cur.fallback = data.fallback
			end
		end
	end

	-- model path -> data lookup, including models mods added
	AP.FuckYouModels = {{}, {}}
	for sex = 1, 2 do
		for _, data in pairs(AP.PlayerModels[sex]) do
			if not istable(data) or not data.mdl then continue end
			AP.FuckYouModels[sex][data.mdl] = data
			if data.fallback then AP.FuckYouModels[sex][data.fallback] = data end
		end
	end

	-- Chudigrad rules: everyone keeps their Steam name, so a mod's validator can't bring the name check back
	AP.AppearanceValidater = snap.validator
	AP.ValidateFunctions = snap.validateFuncs

	if AP.AddHomigradClothes then AP.AddHomigradClothes() end
end

local loaded = {}

local function LoadDir(dir)
	local files, dirs = file.Find(MOD_DIR .. dir .. "*", "LUA")

	for _, f in ipairs(files or {}) do
		if string.GetExtensionFromFilename(f) ~= "lua" then continue end
		local rel = dir .. f
		if skip[rel] then continue end

		local ok, err = pcall(hg.includeFile, MOD_DIR .. rel)
		if ok then
			loaded[#loaded + 1] = rel
		else
			MsgC(Color(255, 120, 80), "[Appearance] Z-City appearance mod file failed to load: " .. MOD_DIR .. rel .. "\n" .. tostring(err) .. "\n")
		end
	end

	for _, d in ipairs(dirs or {}) do
		LoadDir(dir .. d .. "/")
	end
end

local snap = Snapshot()
AP.ModSnapshot = snap
LoadDir("")
Restore(snap)

if #loaded > 0 then
	MsgC(Color(120, 200, 255), "[Appearance] loaded " .. #loaded .. " Z-City appearance mod file(s): " .. table.concat(loaded, ", ") .. "\n")
end

-- autorun mods that load after us and replace whole tables
hook.Add("InitPostEntity", "ZA_RestoreAfterMods", function()
	timer.Simple(0, function() Restore(snap) end)
end)
