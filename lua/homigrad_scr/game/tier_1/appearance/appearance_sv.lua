--[[
    TO-DO: 
    - Networking of saved data on client
    - Applying appearance
]]

util.AddNetworkString("EasyAppearance_SendData")
util.AddNetworkString("EasyAppearance_SendReqData")

EasyAppearance = EasyAppearance or {}

net.Receive( "EasyAppearance_SendData", function( len, ply ) 

    ply.bRandomAppearance = net.ReadBool()
    ply.tAppearance = net.ReadTable()
    --PrintTable(ply.tAppearance)
    --print(ply.bRandomAppearance)
end)

--[[
local tDefaultAppearance = {
    strModel = "Male 01",
    strColthesStyle = "Casual 1"
}
--]]

function EasyAppearance.GetRandomAppearance()
    local tRandomAppearance = {}

    tRandomAppearance.strModel = table.Random( table.GetKeys( EasyAppearance.Models ) )
    tRandomAppearance.strColthesStyle = "Random"
    
    return tRandomAppearance
end

function EasyAppearance.SendRequest( ply )
    net.Start( "EasyAppearance_SendReqData" )
    net.Send( ply )
end

local function DoInvalid( ply )
    ply:ChatPrint( "Your appearance not valid. Check Appearance menu or data/homigrad/appearancedata.json\nYour appearance set as random" ) 
    ply.tAppearance = EasyAppearance.GetRandomAppearance()

    return ply.tAppearance
end

-- A sponsor/staff playermodel picked in the Appearance menu. Returns true if it was applied.
local function ApplyPlayermodel( ply )
    local tAppearance = ply.tAppearance
    local mdl = istable( tAppearance ) and tAppearance.strPlayermodel
    if not isstring( mdl ) or mdl == "" then return false end
    if not hg.CanUsePlayermodel( ply ) then return false end

    mdl = string.lower( mdl )
    if not util.IsValidModel( mdl ) then
        ply:ChatPrint( "Your playermodel isn't installed on the server, using your normal appearance." )
        return false
    end

    ply:SetSubMaterial()
    ply:SetModel( mdl )
    ply:SetSkin( 0 )
    ply:SetBodyGroups( "000000000" )
    EasyAppearance.SendRequest( ply )
    return true
end

function EasyAppearance.SetAppearance( ply )
    if ApplyPlayermodel( ply ) then return end

    -- old playermodel_selector path: only for sponsors/staff, regular users can't just flip the convar
    if ply:GetInfo("hg_usecustommodel") ~= "true" or not hg.CanUsePlayermodel( ply ) then
        EasyAppearance.SendRequest( ply )

        if ply.bRandomAppearance then
            ply.tAppearance = EasyAppearance.GetRandomAppearance()
        end
        local tAppearance = ply.tAppearance
        if not tAppearance then
            ply.tAppearance = EasyAppearance.GetRandomAppearance()
            tAppearance = ply.tAppearance  
        end
        --PrintTable(tAppearance)
        if not EasyAppearance.Models[tAppearance.strModel] then
            tAppearance = DoInvalid( ply )
        end

        local tModelParms = EasyAppearance.Models[tAppearance.strModel]
        --PrintTable(tAppearance)
        ply:SetModel( tModelParms.strPatch )
        
        local sex = EasyAppearance.Sex[ ply:GetModelSex() ]

    
        if not EasyAppearance.Appearances[sex][tAppearance.strColthesStyle] or tAppearance.strColthesStyle == "Random" then
            tAppearance.strColthesStyle = table.Random( table.GetKeys( EasyAppearance.Appearances[sex] ) )
        end

        ply:SetSubMaterial()
        ply:SetSubMaterial( tModelParms.intSubMat, EasyAppearance.Appearances[ sex ][ tAppearance.strColthesStyle ] )
        EasyAppearance.SendRequest( ply )
    else
        local selectedModel = ply:GetInfo("cl_playermodel") -- Retrieve the model selected by the player
        local modelToUse = player_manager.TranslatePlayerModel( selectedModel )
        
        if modelToUse == "models/player/kleiner.mdl" then 
            print("Model being utilised is invalid. Most likely set to another model we don't have on the server!")
            return 
        end

        ply:SetSubMaterial()
        ply:SetModel(modelToUse)
    end
end