local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Scroll", function(lib)
    local T, Kit = lib.Theme, lib.Kit

    local WHEEL_STEP = 48
    local BAR_WIDTH = 10
    local MIN_THUMB = 28

    local function gameScrollBar(parent)
        local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
        local limit, syncing = 0, false
        function bar:SetMinMaxValues(_, maxValue) limit = math.max(0, maxValue) end
        function bar:SetThumbSize(visible, total)
            if total <= 0 then return end
            syncing = true
            self:Init(math.min(1, visible / total), limit > 0 and math.min(1, WHEEL_STEP / limit) or 0)
            syncing = false
        end
        function bar:SetValue(value)
            syncing = true
            self:SetScrollPercentage(limit > 0 and value / limit or 0, true)
            syncing = false
        end
        bar:RegisterCallback("OnScroll", function(_, percentage)
            if not syncing and bar.onChanged then bar.onChanged(percentage * limit) end
        end, bar)
        bar:HookScript("OnSizeChanged", function(self) if self.refit then self.refit() end end)
        return bar
    end

    function Kit.ScrollBar(parent)
        if lib.Skin.Native() then
            local bar = gameScrollBar(parent)
            lib.Skin.ScrollBar(bar)
            return bar
        end
        local bar = CreateFrame("Frame", nil, parent)
        bar:SetWidth(BAR_WIDTH)
        bar:EnableMouse(true)
        bar.minValue, bar.maxValue, bar.value, bar.thumbHeight = 0, 0, 0, MIN_THUMB

        bar.track = bar:CreateTexture(nil, "BACKGROUND")
        bar.track:SetAllPoints()
        bar.thumb = bar:CreateTexture(nil, "ARTWORK")
        bar.thumb:SetWidth(BAR_WIDTH)

        function bar:Style()
            local p = T.Palette()
            self.track:SetColorTexture(p.track[1], p.track[2], p.track[3], 0.7)
            local alpha = (self.hovered or self.dragging) and 0.95 or 0.65
            self.thumb:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], alpha)
        end

        local function travel()
            return math.max(0, (bar:GetHeight() or 0) - bar.thumbHeight)
        end

        function bar:Layout()
            local height = self:GetHeight() or 0
            local thumbHeight = math.min(self.thumbHeight, math.max(height, 1))
            self.thumb:SetHeight(thumbHeight)
            local fraction = self.maxValue > 0 and self.value / self.maxValue or 0
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -fraction * travel())
        end

        function bar:SetMinMaxValues(minValue, maxValue)
            self.minValue, self.maxValue = minValue, math.max(minValue, maxValue)
            self.value = math.max(self.minValue, math.min(self.value, self.maxValue))
            self:Layout()
        end

        function bar:SetValue(value)
            self.value = math.max(self.minValue, math.min(value, self.maxValue))
            self:Layout()
        end

        function bar:SetThumbSize(visible, total)
            local height = self:GetHeight() or 0
            if total <= 0 or height <= 0 then return end
            self.thumbHeight = math.max(MIN_THUMB, math.min(height, height * visible / total))
            self:Layout()
        end

        local function cursorOffset()
            local _, y = GetCursorPosition()
            return (bar:GetTop() or 0) - y / bar:GetEffectiveScale()
        end

        local function drag()
            local room = travel()
            if room <= 0 then return end
            local top = cursorOffset() - bar.grab
            local value = bar.maxValue * math.max(0, math.min(1, top / room))
            bar:SetValue(value)
            if bar.onChanged then bar.onChanged(bar.value) end
        end

        bar:SetScript("OnMouseDown", function(self, button)
            if button and button ~= "LeftButton" then return end
            local fraction = self.maxValue > 0 and self.value / self.maxValue or 0
            local thumbTop = fraction * travel()
            local offset = cursorOffset()
            self.grab = (offset >= thumbTop and offset <= thumbTop + self.thumbHeight)
                and offset - thumbTop or self.thumbHeight / 2
            self.dragging = true
            self:Style()
            self:SetScript("OnUpdate", drag)
            drag()
        end)
        bar:SetScript("OnMouseUp", function(self)
            self.dragging = false
            self:SetScript("OnUpdate", nil)
            self:Style()
        end)
        bar:HookScript("OnEnter", function(self) self.hovered = true self:Style() end)
        bar:HookScript("OnLeave", function(self) self.hovered = false self:Style() end)
        bar:HookScript("OnSizeChanged", function(self)
            if self.refit then self.refit() else self:Layout() end
        end)
        T.Register(function() bar:Style() end)
        bar:Style()
        bar:Layout()
        return bar
    end

    function Kit.Scroller(parent, onScroll)
        local scroller = { value = 0, barShown = false }
        local frame = CreateFrame("ScrollFrame", nil, parent)
        frame:SetClipsChildren(true)
        local content = CreateFrame("Frame", nil, frame)
        content:SetSize(10, 10)
        frame:SetScrollChild(content)
        scroller.frame, scroller.content = frame, content

        local bar = Kit.ScrollBar(parent)
        bar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 6, 0)
        bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 6, 0)
        scroller.bar = bar

        local function range()
            local limit = frame:GetVerticalScrollRange() or 0
            -- GetVerticalScrollRange lags
            local contentHeight, frameHeight = content:GetHeight(), frame:GetHeight()
            if contentHeight and frameHeight and frameHeight > 0 then
                limit = math.min(limit, math.max(0, contentHeight - frameHeight))
            end
            return limit
        end

        local shownLimit

        local function syncBar(limit)
            if limit == shownLimit then return end
            shownLimit = limit
            bar:SetMinMaxValues(0, limit)
            local height = frame:GetHeight() or 0
            bar:SetThumbSize(height, height + limit)
            bar:SetShown(frame:IsShown() and limit > 0)
        end

        function scroller:Position(value)
            frame:UpdateScrollChildRect()
            local limit = range()
            value = math.max(0, math.min(value, limit))
            frame:SetVerticalScroll(value)
            local changed = value ~= scroller.value
            scroller.value = value
            syncBar(limit)
            bar:SetValue(value)
            local needed = limit > 0
            if needed ~= scroller.barShown then
                scroller.barShown = needed
                if scroller.onBar then scroller.onBar(needed) end
            end
            if changed and onScroll then onScroll(value) end
        end

        bar.onChanged = function(value) scroller:Position(value) end

        local function measure()
            frame:UpdateScrollChildRect()
            shownLimit = nil
            scroller:Position(scroller.value or 0)
        end
        bar.refit = measure

        -- size isn't final yet
        function scroller:Update()
            measure()
            C_Timer.After(0, measure)
            C_Timer.After(0.1, measure)
        end

        frame:EnableMouseWheel(true)
        frame:SetScript("OnMouseWheel", function(_, delta)
            scroller:Position((scroller.value or 0) - delta * WHEEL_STEP)
        end)
        frame:HookScript("OnSizeChanged", function(_, width)
            if width and width > 0 then content:SetWidth(width) end
            scroller:Update()
        end)
        frame:HookScript("OnShow", function() scroller:Update() end)
        frame:HookScript("OnHide", function() bar:Hide() end)
        content:HookScript("OnSizeChanged", function() measure() end)
        return scroller
    end
end)
