local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Minimap", function(lib)
    local Anim = lib.Anim

    local Launcher = {}

    local ICON_SIZE = 18
    local EDGE_MARGIN = 4

    local function minimapIsSquare()
        if GetMinimapShape then
            local shape = GetMinimapShape()
            if shape and shape ~= "ROUND" then return true end
        end
        return math.abs((Minimap:GetWidth() or 0) - (Minimap:GetHeight() or 0)) > 2
    end

    local function edgeOffset(angle)
        local radians = math.rad(tonumber(angle) or 200)
        local cos, sin = math.cos(radians), math.sin(radians)
        local halfWidth = (Minimap:GetWidth() or 140) * 0.5 + EDGE_MARGIN
        local halfHeight = (Minimap:GetHeight() or 140) * 0.5 + EDGE_MARGIN

        if minimapIsSquare() then
            local toSide = math.abs(cos) > 0.0001 and halfWidth / math.abs(cos) or math.huge
            local toTop = math.abs(sin) > 0.0001 and halfHeight / math.abs(sin) or math.huge
            local distance = math.min(toSide, toTop)
            return cos * distance, sin * distance
        end
        local radius = math.min(halfWidth, halfHeight)
        return cos * radius, sin * radius
    end

    local function cursorAngle()
        local centerX, centerY = Minimap:GetCenter()
        if not (centerX and centerY) then return nil end
        local scale = UIParent:GetEffectiveScale()
        local cursorX, cursorY = GetCursorPosition()
        local angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX))
        return angle < 0 and angle + 360 or angle
    end

    -- def: icon, hints, onClick(button), getAngle(), setAngle(degrees), isShown()
    function Launcher.New(def)
        local launcher = {}
        local button, icon, glow
        
        local function place()
            local x, y = edgeOffset(def.getAngle())
            button:ClearAllPoints()
            button:SetPoint("CENTER", Minimap, "CENTER", x, y)
        end

        local function showTooltip(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(lib.title, 1, 0.82, 0)
            GameTooltip:AddLine(" ")
            for _, hint in ipairs(def.hints) do
                GameTooltip:AddLine(hint[1] .. ": " .. hint[2], 0.7, 0.7, 0.7)
            end
            GameTooltip:Show()
        end

        local function create()
            button = CreateFrame("Button", lib.name .. "MinimapButton", Minimap)
            button:SetSize(31, 31)
            button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
            button:SetFrameStrata("MEDIUM")
            button:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
            button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            button:RegisterForDrag("LeftButton")

            -- The ring is off-centre in its file (offsets from LibDBIcon)
            local compartment = _G.AddonCompartmentFrame ~= nil
            local function anchorToRing(region)
                region:ClearAllPoints()
                if compartment then
                    region:SetPoint("CENTER", button, "CENTER", 0, 0)
                else
                    region:SetPoint("CENTER", button, "TOPLEFT", 15.5, -14.5)
                end
            end

            local border = button:CreateTexture(nil, "OVERLAY")
            border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
            border:SetPoint("TOPLEFT")
            border:SetSize(compartment and 50 or 53, compartment and 50 or 53)

            local backdrop = button:CreateTexture(nil, "BACKGROUND")
            backdrop:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
            backdrop:SetSize(compartment and 24 or 20, compartment and 24 or 20)
            anchorToRing(backdrop)

            icon = button:CreateTexture(nil, "ARTWORK")
            icon:SetTexture(def.icon)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            icon:SetSize(ICON_SIZE, ICON_SIZE)
            anchorToRing(icon)

            local mask = button:CreateMaskTexture()
            mask:SetTexture("Interface\\Minimap\\UI-Minimap-Background", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(icon)
            icon:AddMaskTexture(mask)

            glow = button:CreateTexture(nil, "OVERLAY", nil, 2)
            anchorToRing(glow)
            glow:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
            glow:SetBlendMode("ADD")
            glow:SetVertexColor(0.25, 0.85, 0.8)
            glow:SetAlpha(0)

            button:SetScript("OnClick", function(_, mouseButton)
                def.onClick(mouseButton)
            end)
            button:SetScript("OnDragStart", function(self)
                GameTooltip:Hide()
                self:SetScript("OnUpdate", function()
                    local angle = cursorAngle()
                    if angle then
                        def.setAngle(angle)
                        place()
                    end
                end)
            end)
            button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
            button:SetScript("OnEnter", function(self)
                Anim.Tween("minimapHover" .. lib.name, 0.12, function(progress)
                    local size = Anim.Lerp(icon:GetWidth(), ICON_SIZE + 3, progress)
                    icon:SetSize(size, size)
                end)
                showTooltip(self)
            end)
            button:SetScript("OnLeave", function()
                Anim.Tween("minimapHover" .. lib.name, 0.12, function(progress)
                    local size = Anim.Lerp(icon:GetWidth(), ICON_SIZE, progress)
                    icon:SetSize(size, size)
                end)
                GameTooltip:Hide()
            end)
        end

        function launcher.Update()
            if not def.isShown() then
                if button then button:Hide() end
                return
            end
            if not button then create() end
            place()
            button:Show()
        end

        local function later() C_Timer.After(0, launcher.Update) end
        lib.On("SETTINGS_CHANGED", launcher.Update)
        lib.RegisterEvent("PLAYER_LOGIN", later)
        lib.RegisterEvent("PLAYER_ENTERING_WORLD", later)
        lib.RegisterEvent("UI_SCALE_CHANGED", later)
        return launcher
    end

    -- Globals named in the TOC
    function Launcher.Compartment(prefix, def)
        _G[prefix .. "_OnAddonCompartmentClick"] = function(_, mouseButton)
            def.onClick(mouseButton)
        end
        _G[prefix .. "_OnAddonCompartmentEnter"] = function()
            local owner = _G.AddonCompartmentFrame
            if not owner then return end
            GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
            GameTooltip:SetText(lib.title)
            for _, hint in ipairs(def.hints) do
                GameTooltip:AddLine(hint[1] .. ": " .. hint[2], 1, 1, 1)
            end
            GameTooltip:Show()
        end
        _G[prefix .. "_OnAddonCompartmentLeave"] = function()
            GameTooltip:Hide()
        end
    end

    return Launcher
end)
