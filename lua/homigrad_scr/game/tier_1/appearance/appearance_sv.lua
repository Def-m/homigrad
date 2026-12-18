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
    -- kept apart so random appearance / invalid data can't wipe it
    local pm = istable( ply.tAppearance ) and ply.tAppearance.strPlayermodel
    ply.hg_Playermodel = isstring( pm ) and pm ~= "" and pm or nil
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

local function SetCustomModel( ply, mdl, skin, groups )
    ply:SetSubMaterial()
    ply:SetModel( mdl )
    ply:SetSkin( skin or 0 )
    ply:SetBodyGroups( groups or "000000000" )
end

-- A sponsor/staff playermodel picked in the Appearance menu. Returns true if it was applied.
local function ApplyPlayermodel( ply )
    local mdl = ply.hg_Playermodel
    if not isstring( mdl ) or mdl == "" then return false end
    if not hg.CanUsePlayermodel( ply ) then return false end

    mdl = string.lower( mdl )
    if hg.IsPlayermodelBlacklisted( nil, mdl, ply ) then
        ply:ChatPrint( "That playermodel is admin-only, using your normal appearance." )
        return false
    end
    if not util.IsValidModel( mdl ) then
        ply:ChatPrint( "Your playermodel (" .. mdl .. ") isn't installed on the server, using your normal appearance." )
        return false
    end

    SetCustomModel( ply, mdl )
    EasyAppearance.SendRequest( ply )
    return true
end

-- The C menu "Player Model" (playermodel_selector) pick. Returns true if it was applied.
local function ApplySelectorModel( ply )
    if ply:GetInfo( "hg_usecustommodel" ) ~= "true" then return false end
    if not hg.CanUsePlayermodel( ply ) then return false end

    local name = ply:GetInfo( "cl_playermodel" )
    local mdl = player_manager.TranslatePlayerModel( name )

    if hg.IsPlayermodelBlacklisted( name, mdl, ply ) then
        ply:ChatPrint( "That playermodel is admin-only, using your normal appearance." )
        return false
    end

    -- TranslatePlayerModel falls back to kleiner when the server doesn't know the name
    if not mdl or ( mdl == "models/player/kleiner.mdl" and string.lower( name or "" ) ~= "kleiner" ) or not util.IsValidModel( mdl ) then
        ply:ChatPrint( "Your playermodel (" .. tostring( name ) .. ") isn't installed on the server, using your normal appearance." )
        return false
    end

    local groups = string.Explode( " ", ply:GetInfo( "cl_playerbodygroups" ) or "" )
    SetCustomModel( ply, mdl, ply:GetInfoNum( "cl_playerskin", 0 ) )
    for k = 0, ply:GetNumBodyGroups() - 1 do
        ply:SetBodygroup( k, tonumber( groups[ k + 1 ] ) or 0 )
    end
    return true
end

function EasyAppearance.SetAppearance( ply )
    if ApplyPlayermodel( ply ) then return end
    if ApplySelectorModel( ply ) then return end

    do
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
    end
end
