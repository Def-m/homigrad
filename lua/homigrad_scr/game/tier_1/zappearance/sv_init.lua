-- 
util.AddNetworkString("Get_Appearance")
util.AddNetworkString("OnlyGet_Appearance")
hg.Appearance = hg.Appearance or {}
local APmodule = hg.Appearance

hg.PointShop = hg.PointShop or {}
local PSmodule = hg.PointShop

local function CheckAttachments(ply,tbl)
    if !IsValid(ply) or !ply:IsPlayer() then return end
    --print(ply:PS_HasItem(uid))
    if hg.Appearance.GetAccessToAll(ply) then return tbl end
    for i = 1, #tbl.AAttachments do
        local uid = tbl.AAttachments[i]
        if PSmodule.Items[uid] and (!ply:PS_HasItem(uid) and ply:IsPlayer()) then
            tbl.AAttachments[i] = ""
            ply:ChatPrint(uid .. " - not bought, removed")
        end

        if hg.Accessories[uid] and hg.Accessories[uid].disallowinappearance then
            tbl.AAttachments[i] = ""
            if ply.ChatPrint then ply:ChatPrint(uid .. " - is disallowed in default appearance, removed") end
        end
    end

    local tMdl = APmodule.PlayerModels[1][tbl.AModel] or APmodule.PlayerModels[2][tbl.AModel] or tbl.AModel
    tbl.ABodygroups = tbl.ABodygroups or {}
    for k,v in pairs(tbl.ABodygroups) do
        if not hg.Appearance.Bodygroups[k] then continue end
        if not hg.Appearance.Bodygroups[k][tMdl.sex and 2 or 1] then continue end
        local bodygroup = hg.Appearance.Bodygroups[k][tMdl.sex and 2 or 1][v]

        if not bodygroup then continue end

        local uid = bodygroup["ID"]
        --print(bodygroup[2],uid,PSmodule.Items[uid],ply:PS_HasItem(uid))
        if bodygroup[2] and uid and PSmodule.Items[uid] and (!ply:PS_HasItem(uid) and ply:IsPlayer()) then
            tbl.ABodygroups[k] = nil
            ply:ChatPrint(v .. " - not bought, removed")
        end
    end

    return tbl
end

-- only apply textures the server actually has (missing ones would be purple checkers)
local matCache = {}
local function MatExists(path)
    if not isstring(path) or path == "" then return false end
    if matCache[path] == nil then matCache[path] = file.Exists("materials/" .. path .. ".vmt", "GAME") end
    return matCache[path]
end
APmodule.MatExists = MatExists

local function ForceApplyAppearance(ply, tbl, noModelChange)
    local tMdl = APmodule.PlayerModels[1][tbl.AModel] or APmodule.PlayerModels[2][tbl.AModel] or tbl.AModel
    local mdl = APmodule.ResolveModel(tMdl)
    if mdl ~= ply:GetModel() and !noModelChange then
        ply:SetModel(mdl)
    end

    local clr = istable(tbl.AColor) and tbl.AColor or Color(180, 0, 0)
    tbl.AClothes = istable(tbl.AClothes) and tbl.AClothes or {}
    if ply.SetPlayerColor then
        ply:SetPlayerColor(Vector(clr.r / 255,clr.g / 255,clr.b / 255))
    end
    ply:SetNWVector( "PlayerColor", Vector(clr.r / 255,clr.g / 255,clr.b / 255) )

    ply:SetSubMaterial()

    local mats = ply:GetMaterials()
    --PrintTable(mats)
    if istable(tMdl) then
        for k, v in pairs(tMdl.submatSlots) do
            --print(k)
            local slot = APmodule.FindMaterialSlot(mats, v)
            if not slot then continue end -- stock models have no pants/boots/hands slots
            local clothes = hg.Appearance.Clothes[tMdl.sex and 2 or 1][tbl.AClothes[k]] or hg.Appearance.Clothes[tMdl.sex and 2 or 1]["normal"]
            if MatExists(clothes) then ply:SetSubMaterial(slot, clothes) end
            ply:SetNWString("Colthes" .. k,tbl.AClothes[k] or "normal")
            --print("true")
        end
    end
    for i = 1, #mats do
        local face = hg.Appearance.FacemapsSlots[mats[i]] and hg.Appearance.FacemapsSlots[mats[i]][tbl.AFacemap]
        if face and face ~= "" and MatExists(face) then
            ply:SetSubMaterial(i - 1, face)
        end
    end

    ply:SetSkin(0)
    ply:SetBodyGroups( "00000000000000000000" )
    --print(mdl)
    --if mdl == "models/zcity/m/male_09.mdl" and ply:SteamID() == "STEAM_0:1:163575696" then
    --    timer.Simple(0,function()
    --    ply:SetBodygroup( 1,7 )
    --    end)
    --end

    local bodygroups = ply:GetBodyGroups()
    tbl.ABodygroups = tbl.ABodygroups or {}
    for k, v in ipairs(bodygroups) do
        if !v.name then continue end
        if !tbl.ABodygroups[v.name] then continue end
        if !hg.Appearance.Bodygroups[v.name] then continue end
        --PrintTable(hg.Appearance.Bodygroups[v.name][tMdl.sex and 2 or 1])
        for i = 0, #v.submodels do
            local b = v.submodels[i]
            if !hg.Appearance.Bodygroups[v.name][tMdl.sex and 2 or 1][tbl.ABodygroups[v.name]] then continue end
            if hg.Appearance.Bodygroups[v.name][tMdl.sex and 2 or 1][tbl.ABodygroups[v.name]][1] != b then continue end
            ply:SetBodygroup(k-1,i)
        end
    end

    APmodule.SetAccessories(ply, tbl.AAttachments)
    ply:SetNWString("ZA_Model", ply:GetModel())
    ply:SetNWString("EA_Attachments", "") -- old homigrad hat system

    ply.CurAppearance = {}
    table.CopyFromTo(tbl, ply.CurAppearance)
end


local function WearAppearance(ply,tbl)
    local checked = CheckAttachments(ply,tbl)
    ForceApplyAppearance(ply,checked)
end

APmodule.ForceApplyAppearance = ForceApplyAppearance

local tWaitResponse = {}

function ApplyAppearance(Client,tAppearance,bRandom,bResponeIsValid,bUseCahsed)
    if not IsValid(Client) then return end
    if bRandom or (Client.IsBot and Client:IsBot()) or (Client.IsRagdoll and Client:IsRagdoll()) then
        tAppearance = APmodule.GetRandomAppearance()
        WearAppearance(Client,tAppearance)
        return
    end
    if bUseCahsed then
        tAppearance = APmodule.GetRandomAppearance()
        tAppearance = Client.CachedAppearance or tAppearance
        --Client:ChatPrint(tAppearance.AModel)
        if !APmodule.AppearanceValidater(tAppearance) then tAppearance = APmodule.GetRandomAppearance() end
        net.Start("OnlyGet_Appearance")
        net.Send(Client)
        WearAppearance(Client,tAppearance)
        return
    end

    if !bResponeIsValid then
        tWaitResponse[Client] = CurTime() + 3
        net.Start("Get_Appearance")
        net.Send(Client)
    return end
    if !tWaitResponse[Client] then return end
    if tWaitResponse[Client] > CurTime() then
        ApplyAppearance(Client,nil,true)
    return end

    if !tAppearance then ApplyAppearance(Client,nil,true) return end
    if !APmodule.AppearanceValidater(tAppearance) then ApplyAppearance(Client,nil,true) return end

    WearAppearance(Client,tAppearance)
end

net.Receive("Get_Appearance",function(len,client)
    local tAppearance = net.ReadTable()
    local bRandom = net.ReadBool()
    if !APmodule.AppearanceValidater(tAppearance) then bRandom = true end

    ApplyAppearance(client,tAppearance, table.IsEmpty(tAppearance) and true or bRandom,true)
end)

net.Receive("OnlyGet_Appearance",function(len,client)
    local tAppearance = net.ReadTable()
    local bRandom = !tAppearance or table.IsEmpty(tAppearance)
    --client:ChatPrint(bRandom)
    client.CachedAppearance = bRandom and APmodule.GetRandomAppearance() or tAppearance
end)

APmodule.ApplyAppearance = ApplyAppearance

-- Ragdoll apply (called from sv_fake.lua when homigrad makes a ragdoll)
function ApplyAppearanceRagdoll(ent, ply)
    if not IsValid(ent) or not IsValid(ply) then return end

    ent:SetNWString("ZA_Accessories", ply:GetNWString("ZA_Accessories", ""))
    ent:SetNWString("ZA_Model", ply:GetNWString("ZA_Model", ""))
    ent:SetNWVector("PlayerColor", ply:GetNWVector("PlayerColor", Vector(1, 1, 1)))

    -- clothes and face live on submaterials, which ragdolls don't inherit.
    -- Only when the appearance is actually on this model: a class model (combine, police...)
    -- would get citizen clothes slapped on the wrong slots.
    if APmodule.AppearanceMatches(ply) and ent:GetModel() == ply:GetModel() then
        for i = 0, #ply:GetMaterials() - 1 do
            local sub = ply:GetSubMaterial(i)
            if sub ~= "" then ent:SetSubMaterial(i, sub) end
        end
    end

    for i = 0, ply:GetNumBodyGroups() - 1 do
        ent:SetBodygroup(i, ply:GetBodygroup(i))
    end

    local tMdl = APmodule.FuckYouModels[1][ent:GetModel()] or APmodule.FuckYouModels[2][ent:GetModel()]
    if istable(tMdl) then
        for k,v in pairs(tMdl.submatSlots) do
            ent:SetNWString("Colthes" .. k,ply:GetNWString("Colthes" .. k,"normal"))
        end
    end
end
APmodule.ApplyRagdoll = ApplyAppearanceRagdoll

-- Clears Z-City accessories (used when a mode/class gives the player a different model)
function APmodule.Clear(ply)
    APmodule.SetAccessories(ply, {})
    ply:SetNWString("ZA_Model", "")
end

--------------------------------------------------------------------------------
-- homigrad hookup: every mode that dresses citizens calls EasyAppearance.SetAppearance,
-- so route that through Z-City's appearance.
--------------------------------------------------------------------------------

APmodule.ZAFuncs = APmodule.ZAFuncs or setmetatable({}, {__mode = "k"})

local function ZA_SetAppearance(ply)
    local original = EasyAppearance.ZA_Original

    if not APmodule.Enabled() then
        APmodule.Clear(ply)
        if original then return original(ply) end
        return
    end

    -- sponsors/staff with a playermodel picked in the Playermodel tab spawn as it
    if not ply:IsBot() and hg.ApplyPlayermodel and hg.ApplyPlayermodel(ply) then
        APmodule.Clear(ply)
        return
    end
    ply.hg_WearingPlayermodel = nil

    ApplyAppearance(ply, nil, nil, nil, true)

    -- the modes call SetPlayerColor (usually a random color) right after this; put
    -- the player's chosen color back once they're done, unless a class model took over
    timer.Simple(0, function()
        if not IsValid(ply) or not ply:Alive() then return end
        if not APmodule.AppearanceMatches(ply) then return end
        local clr = ply.CurAppearance and ply.CurAppearance.AColor
        if not istable(clr) then return end

        local vec = Vector((clr.r or 255) / 255, (clr.g or 255) / 255, (clr.b or 255) / 255)
        ply:SetPlayerColor(vec)
        ply:SetNWVector("PlayerColor", vec)
    end)
end
APmodule.ZAFuncs[ZA_SetAppearance] = true

local function Hookup()
    EasyAppearance = EasyAppearance or {}
    local cur = EasyAppearance.SetAppearance
    if cur == ZA_SetAppearance then return end
    if cur and not APmodule.ZAFuncs[cur] then EasyAppearance.ZA_Original = cur end
    EasyAppearance.SetAppearance = ZA_SetAppearance
end

Hookup()
hook.Add("Initialize", "ZA_HookEasyAppearance", Hookup)
hook.Add("HomigradRun", "ZA_HookEasyAppearance", Hookup)
