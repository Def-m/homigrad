--[[
    TO-DO: 
    - Networking of saved data on client
    - Applying appearance
]]

util.AddNetworkString("EasyAppearance_SendData")
util.AddNetworkString("EasyAppearance_SendReqData")
util.AddNetworkString("hg_playermodel_apply")

EasyAppearance = EasyAppearance or {}

net.Receive( "EasyAppearance_SendData", function( len, ply ) 

    ply.bRandomAppearance = net.ReadBool()
    ply.tAppearance = net.ReadTable()
    -- kept apart so random appearance / invalid data can't wipe it
    local pm = istable( ply.tAppearance ) and ply.tAppearance.strPlayermodel
    ply.hg_Playermodel = isstring( pm ) and pm ~= "" and pm or nil
    ply.hg_PlayermodelSkin = ply.hg_Playermodel and tonumber( ply.tAppearance.iPlayermodelSkin ) or 0
    local bg = ply.hg_Playermodel and ply.tAppearance.strPlayermodelBodygroups
    ply.hg_PlayermodelBodygroups = isstring( bg ) and string.match( bg, "^%d*$" ) and bg or ""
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

    -- below superadmin you may only use real, registered playermodels (no NPC models or made-up paths)
    if not ply:IsSuperAdmin() then
        local registered = false
        for _, p in pairs( player_manager.AllValidModels() ) do
            if string.lower( p ) == mdl then registered = true break end
        end
        if not registered then
            ply:ChatPrint( "That model isn't a playermodel on this server, using your normal appearance." )
            return false
        end
    end

    if hg.IsPlayermodelBlacklisted( nil, mdl, ply ) then
        ply:ChatPrint( "That playermodel is superadmin-only, using your normal appearance." )
        return false
    end
    if not util.IsValidModel( mdl ) then
        ply:ChatPrint( "Your playermodel (" .. mdl .. ") isn't installed on the server, using your normal appearance." )
        return false
    end

    SetCustomModel( ply, mdl, math.floor( ply.hg_PlayermodelSkin or 0 ), ply.hg_PlayermodelBodygroups ~= "" and ply.hg_PlayermodelBodygroups or nil )
    ply.hg_WearingPlayermodel = true
    EasyAppearance.SendRequest( ply )
    return true
end

hg.ApplyPlayermodel = ApplyPlayermodel

function EasyAppearance.SetAppearance( ply )
    if ApplyPlayermodel( ply ) then return end
    ply.hg_WearingPlayermodel = nil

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


-- Apply pressed in the Appearance menu: sponsors/staff get their playermodel right away
-- (the appearance data is sent just before this, net messages arrive in order)
net.Receive( "hg_playermodel_apply", function( len, ply )
    if ( ply.hg_NextPMApply or 0 ) > CurTime() then return end
    ply.hg_NextPMApply = CurTime() + 2

    if not hg.CanUsePlayermodel( ply ) then
        ply:ChatPrint( "Only sponsors and staff can pick a playermodel." )
        return
    end

    if not ply:Alive() or ply:Team() == 1002 then
        ply:ChatPrint( "Playermodel saved. It applies when you spawn." )
        return
    end

    if IsValid( ply.FakeRagdoll ) then
        ply:ChatPrint( "Playermodel saved. Get up first to put it on now, or it applies when you spawn." )
        return
    end

    if ply.PlayerClassName and ply.PlayerClassName ~= "" and ply.PlayerClassName ~= "none" then
        ply:ChatPrint( "Playermodel saved. It applies next time you spawn (you're in a uniform right now)." )
        return
    end

    if ply.hg_Playermodel then
        if ApplyPlayermodel( ply ) then
            if hg.Appearance and hg.Appearance.Clear then hg.Appearance.Clear( ply ) end
            ply:ChatPrint( "Playermodel set: " .. ply.hg_Playermodel )
        end
    elseif ply.hg_WearingPlayermodel then
        EasyAppearance.SetAppearance( ply )
        ply:ChatPrint( "Back to your normal appearance." )
    else
        ply:ChatPrint( "Appearance saved. It applies next time you spawn." )
    end
end )

concommand.Add( "hg_playermodel_debug", function( ply )
    if not IsValid( ply ) then return end
    ply:ChatPrint( "group: " .. ply:GetUserGroup() .. " | can use playermodels: " .. tostring( hg.CanUsePlayermodel( ply ) ) .. " | saved playermodel: " .. tostring( ply.hg_Playermodel ) )
end )
