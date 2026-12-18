-- Homigrad's own blood decal. The stock "Blood" decal was showing up with a green box
-- around it, so blood now uses these textures (materials/homigrad/decals).

local mats = {
	"homigrad/decals/blood1",
	"homigrad/decals/blood2",
	"homigrad/decals/blood3",
	"homigrad/decals/bld4",
	"homigrad/decals/bld5",
	"homigrad/decals/bld6",
}

game.AddDecal("HGBlood", mats)

if SERVER then
	for _, m in ipairs(mats) do
		resource.AddFile("materials/" .. m .. ".vmt")
		resource.AddSingleFile("materials/" .. m .. "_model.vmt")
	end
end
