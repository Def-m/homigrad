--[[
    TO-DO: 
    - Appearance menu like hmcd
    - Networking :/    
]]

EasyAppearance = EasyAppearance or {}

EasyAppearance.OpenedMenu = EasyAppearance.OpenedMenu or nil

--[[
    local Models = {
    // Male
    ["Male 01"] = {strPatch = "models/player/group01/male_01.mdl", intSubMat = 3 },
    ["Male 02"] = {strPatch = "models/player/group01/male_02.mdl", intSubMat = 2 },
    ["Male 03"] = {strPatch = "models/player/group01/male_03.mdl", intSubMat = 4 },
    ["Male 04"] = {strPatch = "models/player/group01/male_04.mdl", intSubMat = 4 },
    ["Male 05"] = {strPatch = "models/player/group01/male_05.mdl", intSubMat = 4 },
    ["Male 06"] = {strPatch = "models/player/group01/male_06.mdl", intSubMat = 0 },
    ["Male 07"] = {strPatch = "models/player/group01/male_07.mdl", intSubMat = 4 },
    ["Male 08"] = {strPatch = "models/player/group01/male_08.mdl", intSubMat = 0 },
    ["Male 09"] = {strPatch = "models/player/group01/male_09.mdl", intSubMat = 2 },
    // Female
    ["Female 01"] = {strPatch = "models/player/group01/female_01.mdl", intSubMat = 2 },
    ["Female 02"] = {strPatch = "models/player/group01/female_02.mdl", intSubMat = 3 },
    ["Female 03"] = {strPatch = "models/player/group01/female_03.mdl", intSubMat = 3 },
    ["Female 04"] = {strPatch = "models/player/group01/female_04.mdl", intSubMat = 1 },
    ["Female 05"] = {strPatch = "models/player/group01/female_05.mdl", intSubMat = 2 },
    ["Female 06"] = {strPatch = "models/player/group01/female_06.mdl", intSubMat = 4 },
}
--]]

local Models = {
    // Male
    ["models/player/group01/male_01.mdl"] = {1,3},
    ["models/player/group01/male_02.mdl"] = {1,2},
    ["models/player/group01/male_03.mdl"] = {1,4},
    ["models/player/group01/male_04.mdl"] = {1,4},
    ["models/player/group01/male_05.mdl"] = {1,4},
    ["models/player/group01/male_06.mdl"] = {1,0},
    ["models/player/group01/male_07.mdl"] = {1,4},
    ["models/player/group01/male_08.mdl"] = {1,0},
    ["models/player/group01/male_09.mdl"] = {1,2},
    // Female
    ["models/player/group01/female_01.mdl"] = {2,2},
    ["models/player/group01/female_02.mdl"] = {2,3},
    ["models/player/group01/female_03.mdl"] = {2,3},
    ["models/player/group01/female_04.mdl"] = {2,1},
    ["models/player/group01/female_05.mdl"] = {2,2},
    ["models/player/group01/female_06.mdl"] = {2,4},
}

--------------------------------------------------------------------------------
-- Appearance menu, styled like the GMod spawn menu (see cl_hgui.lua).
-- Left: categories. Middle: options. Right: your character, who waves once
-- (the wave is blended onto his right arm so it fades in and out), then idles.
--------------------------------------------------------------------------------

local function SortedKeys(t)
    local keys = table.GetKeys(t)
    table.sort(keys)
    return keys
end

-- quaternion helpers for smooth rotation blending ------------------------------

local function AngToQuat(a)
    local p, y, r = math.rad(a.p) / 2, math.rad(a.y) / 2, math.rad(a.r) / 2
    local sp, cp = math.sin(p), math.cos(p)
    local sy, cy = math.sin(y), math.cos(y)
    local sr, cr = math.sin(r), math.cos(r)
    return {
        sr * cp * cy - cr * sp * sy,
        cr * sp * cy + sr * cp * sy,
        cr * cp * sy - sr * sp * cy,
        cr * cp * cy + sr * sp * sy,
    }
end

local function QuatToAng(q)
    local x, y, z, w = q[1], q[2], q[3], q[4]
    local fwd = Vector(1 - 2 * y * y - 2 * z * z, 2 * x * y + 2 * w * z, 2 * x * z - 2 * w * y)
    local up = Vector(2 * x * z + 2 * w * y, 2 * y * z - 2 * w * x, 1 - 2 * x * x - 2 * y * y)
    return fwd:AngleEx(up)
end

local function Slerp(a, b, t)
    local dot = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
    if dot < 0 then b = {-b[1], -b[2], -b[3], -b[4]} dot = -dot end
    local q
    if dot > 0.9995 then
        q = {Lerp(t, a[1], b[1]), Lerp(t, a[2], b[2]), Lerp(t, a[3], b[3]), Lerp(t, a[4], b[4])}
    else
        local th = math.acos(dot)
        local s = math.sin(th)
        local wa, wb = math.sin((1 - t) * th) / s, math.sin(t * th) / s
        q = {a[1] * wa + b[1] * wb, a[2] * wa + b[2] * wb, a[3] * wa + b[3] * wb, a[4] * wa + b[4] * wb}
    end
    local len = math.sqrt(q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 + q[4] ^ 2)
    return {q[1] / len, q[2] / len, q[3] / len, q[4] / len}
end

local function BlendMatrix(a, b, t)
    local m = Matrix()
    m:SetTranslation(LerpVector(t, a:GetTranslation(), b:GetTranslation()))
    m:SetAngles(QuatToAng(Slerp(AngToQuat(a:GetAngles()), AngToQuat(b:GetAngles()), t)))
    return m
end

-- wave layering ------------------------------------------------------------------

local WAVE_ROOT = "ValveBiped.Bip01_R_Clavicle" -- the arm that waves
local WAVE_FADE_IN, WAVE_FADE_OUT = 0.3, 0.45   -- seconds

-- bones under the waving arm, in parent-first order
local function ArmBones(ent)
    local root = ent:LookupBone(WAVE_ROOT)
    if not root then return {} end

    local set, list = {[root] = true}, {root}
    for i = 0, ent:GetBoneCount() - 1 do
        local p = ent:GetBoneParent(i)
        if p >= 0 and set[p] and not set[i] then
            set[i] = true
            list[#list + 1] = i
        end
    end
    table.sort(list)
    return list, set
end

local function SetupPreview(view, getAppearance, getSex)
    local function Cleanup()
        if IsValid(view.waveEnt) then view.waveEnt:Remove() end
        view.waveEnt = nil
    end
    view.OnRemove = Cleanup

    -- always faces the camera
    local function FaceAngle()
        local cam = view:GetCamPos()
        return Angle(0, math.deg(math.atan2(cam.y, cam.x)), 0)
    end

    function view:LayoutEntity(ent)
        if self.animEnt ~= ent then
            -- new model: idle on the main model, wave plays on a hidden copy
            self.animEnt = ent
            Cleanup()

            local idle = ent:LookupSequence("idle_all_01")
            if idle < 0 then idle = ent:LookupSequence("idle_subtle") end
            ent:ResetSequence(idle)

            local wave = ent:LookupSequence("gesture_wave")
            if wave < 0 then wave = ent:SelectWeightedSequence(ACT_GMOD_GESTURE_WAVE) end

            if wave and wave >= 0 then
                local w = ClientsideModel(ent:GetModel(), RENDERGROUP_OTHER)
                w:SetNoDraw(true)
                w:SetPos(ent:GetPos())
                w:ResetSequence(wave)
                self.waveEnt = w
                self.waveSeq = wave
                self.waveLen = math.max(w:SequenceDuration(wave), 0.1)
                self.waveStart = RealTime() + 0.4
            end

            self.armBones = ArmBones(ent)
            self.waveWeight = 0
            self.waveLocal = {}

            ent:AddCallback("BuildBonePositions", function(e)
                local weight = self.waveWeight or 0
                if weight <= 0.001 or not self.waveLocal then return end

                local idleWorld, final = {}, {}
                for _, i in ipairs(self.armBones) do
                    local p = e:GetBoneParent(i)
                    idleWorld[i] = e:GetBoneMatrix(i)
                    idleWorld[p] = idleWorld[p] or e:GetBoneMatrix(p)
                end

                for _, i in ipairs(self.armBones) do
                    local p = e:GetBoneParent(i)
                    local waveLocal = self.waveLocal[i]
                    local idleW, parentIdle = idleWorld[i], idleWorld[p]

                    if waveLocal and idleW and parentIdle then
                        local idleLocal = parentIdle:GetInverseTR() * idleW
                        local parentFinal = final[p] or parentIdle
                        final[i] = parentFinal * BlendMatrix(idleLocal, waveLocal, weight)
                        e:SetBoneMatrix(i, final[i])
                    end
                end
            end)
        end

        -- wave once, fading in and out on the arm
        local w = self.waveEnt
        if IsValid(w) and self.waveStart then
            local t = RealTime() - self.waveStart
            if t < 0 then
                self.waveWeight = 0
            elseif t >= self.waveLen then
                self.waveWeight = 0
                Cleanup()
            else
                local fadeIn = math.Clamp(t / WAVE_FADE_IN, 0, 1)
                local fadeOut = math.Clamp((self.waveLen - t) / WAVE_FADE_OUT, 0, 1)
                self.waveWeight = math.ease.InOutSine(math.min(fadeIn, fadeOut))

                w:SetCycle(t / self.waveLen)
                w:SetAngles(ent:GetAngles())
                w:InvalidateBoneCache()
                w:SetupBones()

                for _, i in ipairs(self.armBones) do
                    local m, pm = w:GetBoneMatrix(i), w:GetBoneMatrix(w:GetBoneParent(i))
                    if m and pm then self.waveLocal[i] = pm:GetInverseTR() * m end
                end
            end
        end

        ent:SetAngles(FaceAngle())
        ent:SetEyeTarget(self:GetCamPos())
        ent:InvalidateBoneCache()

        -- custom playermodel: skin + bodygroups
        local app = getAppearance()
        if app.strPlayermodel then
            ent:SetSkin(app.iPlayermodelSkin or 0)
            ent:SetBodyGroups(app.strPlayermodelBodygroups or "")
        end

        -- clothing
        ent:SetSubMaterial()
        local info = Models[ent:GetModel()]
        local sex = getSex()
        local style = getAppearance().strColthesStyle
        if info and style and EasyAppearance.Appearances[sex][style] then
            ent:SetSubMaterial(info[2], EasyAppearance.Appearances[sex][style])
        end

        self:RunAnimation()
    end
end

-- Builds the appearance editor inside `parent` (the pause menu's side panel).
-- onClose is called by Back and after Apply.
function EasyAppearance.BuildPanel( parent, onClose )
    local _, Appearance = EasyAppearance.GetData()
    Appearance = table.Copy(Appearance or {})
    if not EasyAppearance.Models[Appearance.strModel or ""] then
        Appearance.strModel = SortedKeys(EasyAppearance.Models)[1]
    end

    local function CurrentSex()
        local m = EasyAppearance.Models[Appearance.strModel]
        local info = m and Models[m.strPatch]
        return EasyAppearance.Sex[info and info[1] or 1] or "Male"
    end

    local S = HGUI.Scale
    local w, h = ScrW(), ScrH()

    local win = vgui.Create("EditablePanel", parent)
    win:Dock(FILL)
    local winW = parent:GetWide()

    -- tab
    local userIcon = Material("icon16/user.png")
    local tab = vgui.Create("DPanel", win)
    tab:Dock(TOP)
    tab:SetTall(S(24))
    tab.Paint = function(s, pw, ph)
        surface.SetFont("HGUI_Text")
        local tw = surface.GetTextSize("Appearance")
        local is = S(16)
        draw.RoundedBoxEx(4, 0, 0, tw + is + S(20), ph, HGUI.FRAME, true, true, false, false)
        surface.SetMaterial(userIcon)
        surface.SetDrawColor(255, 255, 255)
        surface.DrawTexturedRect(S(6), ph / 2 - is / 2, is, is)
        draw.SimpleText("Appearance", "HGUI_Text", S(10) + is, ph / 2, HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local frame = vgui.Create("DPanel", win)
    frame:Dock(FILL)
    frame:DockPadding(S(6), S(6), S(6), S(6))
    frame.Paint = function(s, pw, ph)
        draw.RoundedBoxEx(4, 0, 0, pw, ph, HGUI.FRAME, false, true, true, true)
    end

    local function Column(dock, wide)
        local col = vgui.Create("DPanel", frame)
        col:Dock(dock)
        if wide then col:SetWide(wide) end
        if dock ~= FILL then col:DockMargin(dock == RIGHT and S(6) or 0, 0, dock == LEFT and S(6) or 0, 0) end
        col.Paint = function(s, pw, ph) HGUI.Inset(pw, ph) end
        return col
    end

    local left = Column(LEFT, math.Round(winW * 0.17))
    local right = Column(RIGHT, math.Round(winW * 0.34))
    local middle = Column(FILL)

    local function TitleBar(parent, getText)
        local bar = vgui.Create("DPanel", parent)
        bar:Dock(TOP)
        bar:DockMargin(1, 1, 1, 0)
        bar:SetTall(S(20))
        bar.Paint = function(s, pw, ph)
            HGUI.BlueBar(0, 0, pw, ph)
            draw.SimpleText(getText(), "HGUI_Bold", S(6), ph / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        return bar
    end

    ------------------------------------------------------------------------
    -- Right: preview + buttons
    ------------------------------------------------------------------------

    TitleBar(right, function() return "Preview" end)

    local footer = vgui.Create("DPanel", right)
    footer:Dock(BOTTOM)
    footer:SetTall(S(40))
    footer:DockPadding(S(8), S(6), S(8), S(8))
    footer.Paint = nil

    local view = vgui.Create("DModelPanel", right)
    view:Dock(FILL)
    view:DockMargin(1, 0, 1, 0)
    view:SetFOV(30)
    view:SetCamPos(Vector(115, 0, 46))
    view:SetLookAt(Vector(0, 0, 37))

    local function SetPreviewModel()
        if Appearance.strPlayermodel and hg.CanUsePlayermodel(LocalPlayer()) then
            view:SetModel(Appearance.strPlayermodel)
            return
        end
        local m = EasyAppearance.Models[Appearance.strModel]
        if m then view:SetModel(m.strPatch) end
    end
    SetPreviewModel()
    SetupPreview(view, function() return Appearance end, CurrentSex)

    ------------------------------------------------------------------------
    -- Middle: options for the selected category
    ------------------------------------------------------------------------

    local Categories = {
        {name = "Model", desc = "Pick who you play as.", field = "strModel", list = function()
            local t = {}
            for _, k in ipairs(SortedKeys(EasyAppearance.Models)) do t[#t + 1] = {k, k} end
            return t
        end},
        {name = "Clothing", desc = "Pick an outfit. Outfits depend on the model.", field = "strColthesStyle", list = function()
            local t = {{"Random", "Random"}}
            for _, k in ipairs(SortedKeys(EasyAppearance.Appearances[CurrentSex()])) do t[#t + 1] = {k, k} end
            return t
        end},
        {name = "Accessories", desc = "Hats and other extras.", field = "strAttachmets", list = function()
            local t = {{"None", nil}}
            for _, k in ipairs(SortedKeys(EasyAppearance.Attachmets)) do t[#t + 1] = {k, k} end
            return t
        end},
    }

    -- Sponsors and staff: the playermodel selector, merged in here
    if hg.CanUsePlayermodel(LocalPlayer()) then
        Categories[#Categories + 1] = {name = "Playermodel", desc = "Sponsor & staff: play as any playermodel. Pick Default to go back to the Model + Clothing tabs.", custom = true}
    else
        Appearance.strPlayermodel = nil
        Appearance.iPlayermodelSkin = nil
        Appearance.strPlayermodelBodygroups = nil
    end

    local current
    TitleBar(middle, function() return current and current.name or "" end)

    local desc = vgui.Create("DLabel", middle)
    desc:Dock(TOP)
    desc:DockMargin(S(8), S(6), S(8), S(6))
    desc:SetFont("HGUI_Text")
    desc:SetTextColor(HGUI.TEXT)
    desc:SetText("")

    local optionList = vgui.Create("DScrollPanel", middle)
    optionList:Dock(FILL)
    optionList:DockMargin(S(8), 0, S(8), S(8))
    optionList.Paint = function(s, pw, ph)
        surface.SetDrawColor(HGUI.BORDER)
        surface.DrawOutlinedRect(0, 0, pw, ph, 1)
    end
    HGUI.StyleScroll(optionList)

    local catButtons = {}
    local BuildPlayermodelPage

    --------------------------------------------------------------------
    -- Playermodel page (what the old playermodel_selector did):
    -- search, model grid, skin + bodygroups for the picked model
    --------------------------------------------------------------------

    local function Label(parent, text)
        local l = parent:Add("DLabel")
        l:Dock(TOP)
        l:DockMargin(S(6), S(6), S(6), S(2))
        l:SetFont("HGUI_Bold")
        l:SetTextColor(HGUI.TEXT)
        l:SetText(text)
        l:SizeToContentsY()
        return l
    end

    local function Slider(parent, text, max, value, onChange)
        local sl = parent:Add("DNumSlider")
        sl:Dock(TOP)
        sl:DockMargin(S(6), 0, S(6), 0)
        sl:SetTall(S(22))
        sl:SetText(text)
        sl:SetMinMax(0, max)
        sl:SetDecimals(0)
        sl:SetValue(value)
        if sl.Label then sl.Label:SetTextColor(HGUI.TEXT) sl.Label:SetFont("HGUI_Text") end
        sl.OnValueChanged = function(_, v) onChange(math.Round(v)) end
        return sl
    end

    local customizeBox

    local function BuildCustomize()
        if not IsValid(customizeBox) then return end
        customizeBox:Clear()

        local ent = view.Entity
        if not Appearance.strPlayermodel or not IsValid(ent) then
            customizeBox:SetTall(0)
            return
        end

        Label(customizeBox, "Customize")
        local height = S(26)

        local groups = {}
        for i = 0, ent:GetNumBodyGroups() - 1 do
            groups[i] = tonumber(string.sub(Appearance.strPlayermodelBodygroups or "", i + 1, i + 1)) or 0
        end
        local function SaveGroups()
            local str = ""
            for i = 0, ent:GetNumBodyGroups() - 1 do str = str .. tostring(math.min(groups[i] or 0, 9)) end
            Appearance.strPlayermodelBodygroups = str
        end

        local rows = 0
        local skins = ent:SkinCount() - 1
        if skins > 0 then
            Slider(customizeBox, "Skin", skins, Appearance.iPlayermodelSkin or 0, function(v) Appearance.iPlayermodelSkin = v end)
            rows = rows + 1
            height = height + S(22)
        end

        for i = 0, ent:GetNumBodyGroups() - 1 do
            local count = ent:GetBodygroupCount(i) - 1
            if count > 0 then
                local name = ent:GetBodygroupName(i)
                Slider(customizeBox, name ~= "" and name or ("Bodygroup " .. i), math.min(count, 9), groups[i], function(v) groups[i] = v SaveGroups() end)
                rows = rows + 1
                height = height + S(22)
            end
        end

        if rows == 0 then
            local l = Label(customizeBox, "This model has no skins or bodygroups.")
            l:SetFont("HGUI_Text")
            l:SetTextColor(HGUI.TEXT_DIM or HGUI.TEXT)
            height = height + S(24)
        end

        customizeBox:SetTall(height + S(6))
    end

    local function PickPlayermodel(path)
        Appearance.strPlayermodel = path
        Appearance.iPlayermodelSkin = 0
        Appearance.strPlayermodelBodygroups = ""
        SetPreviewModel()
        timer.Simple(0, BuildCustomize)
    end

    BuildPlayermodelPage = function()
        -- Default button
        local default = optionList:Add("DButton")
        default:Dock(TOP)
        default:DockMargin(1, 0, 1, 0)
        default:SetTall(S(26))
        default:SetText("")
        default.OnCursorEntered = HGUI.Hover
        default.DoClick = function() HGUI.Click() PickPlayermodel(nil) end
        default.Paint = function(s2, pw, ph)
            local selected = Appearance.strPlayermodel == nil
            HGUI.PaintRow(s2, pw, ph, 1, selected and HGUI.YELLOW or nil)
            draw.SimpleText("Default (citizen)", "HGUI_Text", S(8), ph / 2, selected and color_black or HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            return true
        end

        customizeBox = optionList:Add("DPanel")
        customizeBox:Dock(TOP)
        customizeBox:DockMargin(0, 0, 0, 0)
        customizeBox:DockPadding(0, 0, 0, S(4))
        customizeBox.Paint = nil
        BuildCustomize()

        Label(optionList, "Models")

        local search = optionList:Add("DTextEntry")
        search:Dock(TOP)
        search:DockMargin(S(6), 0, S(6), S(6))
        search:SetTall(S(22))
        search:SetPlaceholderText("Search models...")

        local grid = optionList:Add("DIconLayout")
        grid:Dock(TOP)
        grid:DockMargin(S(6), 0, S(6), S(6))
        grid:SetSpaceX(S(4))
        grid:SetSpaceY(S(4))

        local function Populate()
            grid:Clear()
            local filter = string.lower(string.Trim(search:GetValue() or ""))
            local seen = {}

            for name, path in SortedPairs(player_manager.AllValidModels()) do
                local lpath = string.lower(path)
                if not seen[lpath] and not hg.IsPlayermodelBlacklisted(name, nil, LocalPlayer())
                    and (filter == "" or string.find(string.lower(name), filter, 1, true) or string.find(lpath, filter, 1, true)) then
                    seen[lpath] = true

                    local icon = grid:Add("SpawnIcon")
                    icon:SetSize(S(64), S(64))
                    icon:SetModel(path)
                    icon:SetTooltip(name)
                    icon.DoClick = function() HGUI.Click() PickPlayermodel(lpath) end
                    icon.PaintOver = function(s2, pw, ph)
                        if Appearance.strPlayermodel == lpath then
                            surface.SetDrawColor(HGUI.YELLOW)
                            surface.DrawOutlinedRect(0, 0, pw, ph, 2)
                        end
                    end
                end
            end

            grid:Layout()
        end

        search.OnChange = function()
            timer.Create("hg_pm_search", 0.25, 1, function() if IsValid(grid) then Populate() end end)
        end

        Populate()
    end

    local function ShowCategory(cat)
        current = cat
        desc:SetText(cat.desc)
        optionList:Clear()

        if cat.custom then
            BuildPlayermodelPage()
            return
        end

        local entries = cat.list()
        for i, entry in ipairs(entries) do
            local label, value = entry[1], entry[2]

            local row = optionList:Add("DButton")
            row:Dock(TOP)
            row:DockMargin(1, 0, 1, 0)
            row:SetTall(S(26))
            row:SetText("")
            row.OnCursorEntered = HGUI.Hover
            row.DoClick = function()
                HGUI.Click()
                Appearance[cat.field] = value

                if cat.name == "Playermodel" then
                    SetPreviewModel()
                elseif cat.name == "Model" then
                    Appearance.strPlayermodel = nil
                    Appearance.iPlayermodelSkin = nil
                    Appearance.strPlayermodelBodygroups = nil
                    -- male and female outfits have different names
                    local sex = CurrentSex()
                    if Appearance.strColthesStyle and Appearance.strColthesStyle ~= "Random" and not EasyAppearance.Appearances[sex][Appearance.strColthesStyle] then
                        Appearance.strColthesStyle = nil
                    end
                    SetPreviewModel()
                end
            end
            row.Paint = function(s, pw, ph)
                local selected = Appearance[cat.field] == value
                HGUI.PaintRow(s, pw, ph, i, selected and HGUI.YELLOW or nil)
                draw.SimpleText(label, "HGUI_Text", S(8), ph / 2, selected and color_black or HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                return true
            end
        end

        if cat.name == "Accessories" and #entries == 1 then
            local note = optionList:Add("DLabel")
            note:Dock(TOP)
            note:DockMargin(S(8), S(8), 0, 0)
            note:SetFont("HGUI_Text")
            note:SetTextColor(HGUI.TEXT_DIM)
            note:SetText("No accessories yet.")
            note:SizeToContentsY()
        end
    end

    ------------------------------------------------------------------------
    -- Left: categories
    ------------------------------------------------------------------------

    TitleBar(left, function() return "Character" end)

    for i, cat in ipairs(Categories) do
        local btn = vgui.Create("DButton", left)
        btn:Dock(TOP)
        btn:DockMargin(1, 0, 1, 0)
        btn:SetTall(S(20))
        btn:SetText("")
        btn.OnCursorEntered = HGUI.Hover
        btn.DoClick = function() HGUI.Click() ShowCategory(cat) end
        btn.Paint = function(s, pw, ph)
            local selected = current == cat
            HGUI.PaintRow(s, pw, ph, i, selected and HGUI.YELLOW or nil)
            draw.SimpleText(cat.name, "HGUI_Text", S(6), ph / 2, selected and color_black or HGUI.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            return true
        end
        catButtons[#catButtons + 1] = btn
    end

    -- opened straight to a tab (e.g. the C menu "Player Model" button)
    local openTab = EasyAppearance.OpenTab
    EasyAppearance.OpenTab = nil
    local first = Categories[1]
    for _, cat in ipairs(Categories) do
        if cat.name == openTab then first = cat end
    end
    ShowCategory(first)

    ------------------------------------------------------------------------
    -- Buttons
    ------------------------------------------------------------------------

    local back = HGUI.Button(footer, "Back")
    back:Dock(LEFT)
    back:SetWide(S(100))
    back.DoClick = function() HGUI.Click() if onClose then onClose() end end

    local apply = HGUI.Button(footer, "Apply", "primary")
    apply:Dock(RIGHT)
    apply:SetWide(S(100))
    apply.DoClick = function()
        HGUI.Click()
        if not Appearance.strPlayermodel and (not Appearance.strColthesStyle or not Appearance.strModel) then
            LocalPlayer():ChatPrint("Pick a model and clothing first.")
            return
        end

        EasyAppearance.SaveData( Appearance )

        if hg.CanUsePlayermodel(LocalPlayer()) then
            -- sponsors/staff: put the playermodel on right away (the server answers in chat)
            net.Start("hg_playermodel_apply")
            net.SendToServer()
        else
            LocalPlayer():ChatPrint("Appearance saved. It applies next time you spawn.")
        end
        if onClose then onClose() end
    end
end

-- opens the pause menu with the Appearance panel showing
function EasyAppearance.Menu( ply )
    if HG_OpenPauseMenuPage then HG_OpenPauseMenuPage("Appearance") end
end

concommand.Add("hg_appearance_menu",function()
    EasyAppearance.Menu( LocalPlayer() )
end)

-- opens the Appearance menu on the Playermodel tab (sponsors & staff)
concommand.Add("hg_playermodel_menu",function()
    if not hg.CanUsePlayermodel(LocalPlayer()) then
        LocalPlayer():ChatPrint("Only sponsors and staff can pick a playermodel.")
        return
    end
    EasyAppearance.OpenTab = "Playermodel"
    EasyAppearance.Menu( LocalPlayer() )
end)

function EasyAppearance.SendNet( bRandom, tAppearanceData )

    net.Start( "EasyAppearance_SendData" )
        net.WriteBool( bRandom or false )
        net.WriteTable( tAppearanceData )
    net.SendToServer()

end

function EasyAppearance.SaveData( tAppearanceData )

    if not file.Exists( "homigrad", "DATA" ) then file.CreateDir( "homigrad" ) end

    file.Write( "homigrad/appearancedata.json", util.TableToJSON( tAppearanceData, true ) )

    --SaveData() should call SendNet(). W/o this - Old skins/mdls are the same as the new for the host - Niik
	EasyAppearance.SendNet(bRandom, tAppearanceData or {})
end

function EasyAppearance.GetData( bForceRandom )

    if not file.Exists( "homigrad", "DATA" ) then file.CreateDir( "homigrad" ) end
    if bForceRandom then return true end
    if not file.Exists( "homigrad/appearancedata.json", "DATA" ) then return true end

    local tAppearanceData = util.JSONToTable( file.Read( "homigrad/appearancedata.json", "DATA" ) )
    return false, tAppearanceData

end

// -- Net Recives

local cvrForceRandom = CreateClientConVar( "hg_random_appearance", 0, true, false, "", 0, 1 )

net.Receive( "EasyAppearance_SendReqData", function()

    local bRandom, tAppearanceData = EasyAppearance.GetData( cvrForceRandom:GetBool() )
    tAppearanceData = tAppearanceData or {}

    -- keep a sponsor/staff playermodel even with random appearance on
    if bRandom then
        local _, saved = EasyAppearance.GetData()
        if istable( saved ) and saved.strPlayermodel then
            tAppearanceData.strPlayermodel = saved.strPlayermodel
            tAppearanceData.iPlayermodelSkin = saved.iPlayermodelSkin
            tAppearanceData.strPlayermodelBodygroups = saved.strPlayermodelBodygroups
        end
    end

    EasyAppearance.SendNet( bRandom, tAppearanceData )
    --PrintTable(tAppearanceData)
end)

--self:SetNWEntity("Ragdoll", rag )

local hg_appearance_dis = CreateClientConVar("hg_appearance_dis","6000",true,false)

--[[
    ["HatExample"] = {
        strModel = strModel,
        strMaterial = strMaterial,
        strBone = strBone,
        vPos = vPos or Vector( 0, 0, 0 ),
        vFPos = vFPos or Vector( 0, 0, 0 ),
        aAng = aAng or Angle( 0, 0, 0 ),
        aFAng = aFAng or Angle( 0, 0, 0 ),
        iSkin = iSkin or 0,
        strBodyGroups = strBodyGroups or "0000000"
    }
--]]

function EasyAppearance.DrawAttachment( eEnt, strAtt, ply )

    local att = EasyAppearance.Attachmets[strAtt]
    local firstPerson = DRAWMODEL

    if not IsValid(eEnt) or not att then return end

    local iBone = eEnt:LookupBone( att.strBone )
    if not iBone then return end

    local matrix = eEnt:GetBoneMatrix( iBone )
    if not matrix then return end
    
    if eEnt:GetManipulateBoneScale( iBone ):IsZero() then return end

    local pos = matrix:GetTranslation()
    local ang = matrix:GetAngles()

    local modelSex = eEnt:GetModelSex()

    if not IsValid(eEnt.AttachModel) then
        eEnt.AttachModel = ClientsideModel( att.strModel )
        eEnt:CallOnRemove("RemoveAttach",function()
            eEnt.AttachModel:Remove()
        end)

        eEnt.AttachModel:SetNoDraw( true )
        if att.strMaterial then
            eEnt.AttachModel:SetMaterial( att.strMaterial )
        end
        if att.iSkin then
            eEnt.AttachModel:SetSkin( att.iSkin )
        end

        eEnt.AttachModel:AddEffects( EF_BONEMERGE )
        --eEnt.AttachModel:AddEffects( EF_FOLLOWBONE )  
    elseif IsValid(eEnt.AttachModel) then
        --if not IsValid(eEnt.AttachModel) then eEnt.AttachModel = nil return end
        if IsValid(eEnt.AttachModel) and eEnt.AttachModel:GetModel() ~= att.strModel then
            eEnt.AttachModel:SetModel(att.strModel)
        end
        
        if att.bDrawOnLocal or GetViewEntity() != ply then
            local lPos,lAng = LocalToWorld( modelSex > 1 and att.vFPos or att.vPos, modelSex > 1 and att.aFAng or att.aAng, pos, ang)
            --eEnt.AttachModel:SetPos( lPos )
            eEnt.AttachModel:SetParent( eEnt, iBone )

            eEnt.AttachModel:SetRenderOrigin( lPos )
            eEnt.AttachModel:SetRenderAngles( lAng )
            eEnt.AttachModel:SetupBones()
            eEnt.AttachModel:DrawModel()
            
        end
    end 

end

hook.Add( "HG_PostPlayerDraw", "EA_AttachmentsRender", function( ent, ply ) 
    local lply = LocalPlayer()
    local firstPerson = DRAWMODEL

    local cameraPos = EyePos()
    local dis = hg_appearance_dis:GetInt()

    local Attachmets = ent:GetNWString("EA_Attachments",nil)
    if Attachmets == nil then return end
    ent:SetupBones()
    EasyAppearance.DrawAttachment(ent,Attachmets,ply)
    --print(ent,ply)
end)