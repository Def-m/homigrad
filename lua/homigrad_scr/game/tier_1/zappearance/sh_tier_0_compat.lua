-- Z-City appearance port for homigrad/chudigrad.
-- Z-City's appearance code leans on a few Z-City-only systems (pointshop, netvars,
-- fonts, ZFrame). This file stands in for them so the rest of the module can stay
-- close to upstream (https://github.com/uzelezz123/Z-City, lua/homigrad/new_appearance).
-- Loaded before the other files in this folder (tier_0).

hg = hg or {}
hg.Appearance = hg.Appearance or {}

-- Master switch. 0 = fall back to homigrad's old EasyAppearance system.
local cv = ConVarExists("hg_zappearance") and GetConVar("hg_zappearance") or CreateConVar("hg_zappearance", 1, {FCVAR_REPLICATED, FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Use the Z-City appearance system (1) or the old homigrad one (0)", 0, 1)

function hg.Appearance.Enabled()
	return cv:GetBool()
end

if SERVER then
	-- Z-City player models, accessories and textures. The server needs these addons
	-- installed too, otherwise models fall back to the stock citizens.
	resource.AddWorkshop("3657897364") -- Z-City main content
	resource.AddWorkshop("3257937532") -- distac content (accessories, gloves)
end

-- Pointshop stand-in: homigrad has no pointshop, so nothing is locked behind one.
hg.PointShop = hg.PointShop or {}
local PS = hg.PointShop
PS.Items = PS.Items or {}
function PS:CreateItem() end
function PS:SendNET(_, _, callback)
	if callback then callback() end
end

local plymeta = FindMetaTable("Player")
if not plymeta.PS_HasItem then
	function plymeta:PS_HasItem() return true end
end

-- Z-City frame-time lerp
if not LerpFT then
	function LerpFT(lerp, source, set)
		return Lerp(math.Clamp(lerp * FrameTime() * 150, 0, 1), source, set)
	end
end

-- Accessories are networked as a "|" separated NW string (Z-City used its own netvar lib).
function hg.Appearance.SetAccessories(ent, tbl)
	if not IsValid(ent) then return end
	local list = {}
	for _, v in ipairs(istable(tbl) and tbl or {}) do
		if isstring(v) and v ~= "" and v ~= "none" then list[#list + 1] = v end
	end
	ent:SetNWString("ZA_Accessories", table.concat(list, "|"))
end

function hg.Appearance.GetAccessories(ent)
	if not IsValid(ent) then return end
	local str = ent:GetNWString("ZA_Accessories", "")
	if str == "" then return end
	if ent.ZA_AccStr ~= str then
		ent.ZA_AccStr = str
		ent.ZA_AccList = string.Explode("|", str)
	end
	return ent.ZA_AccList
end

-- The model the appearance was put on. Accessories only draw while the entity still
-- has this model, so team/class models (police, SWAT, zombies...) don't wear hats.
function hg.Appearance.AppearanceMatches(ent)
	local mdl = ent:GetNWString("ZA_Model", "")
	return mdl ~= "" and mdl == ent:GetModel()
end

if CLIENT then
	surface.CreateFont("ZCity_Tiny", {
		font = "Roboto",
		size = ScreenScale(8),
		weight = 200,
		extended = true
	})
end
