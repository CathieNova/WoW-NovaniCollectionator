local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Skin", function()
    local Skin = {}

    local C = {
        ink = { 0.051, 0.063, 0.086 }, panel = { 0.078, 0.094, 0.125 }, panel2 = { 0.110, 0.126, 0.160 },
        sunken = { 0.035, 0.043, 0.060 }, bronzeD = { 0.29, 0.22, 0.13 }, bronze = { 0.54, 0.41, 0.22 },
        gold = { 1, 0.82, 0 }, goldL = { 0.96, 0.84, 0.57 },
        teal = { 0.247, 0.722, 0.690 },
        text = { 0.925, 0.890, 0.812 }, text3 = { 0.46, 0.44, 0.39 },
    }
    Skin.C = C

    function Skin.Texture(name)
        return Toolkit.MEDIA .. name
    end

    function Skin.Slice(frame, file, size, margin, corner, layer, sub, inset)
        local slice = { parts = {} }
        local lo, hi = margin / size, 1 - margin / size
        local cuts = { 0, lo, hi, 1 }
        for row = 1, 3 do
            for col = 1, 3 do
                local part = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
                part:SetTexture(file)
                part:SetTexCoord(cuts[col], cuts[col + 1], cuts[row], cuts[row + 1])
                slice.parts[(row - 1) * 3 + col] = part
            end
        end

        local p, out = slice.parts, inset or 0
        p[1]:SetPoint("TOPLEFT", -out, out)
        p[3]:SetPoint("TOPRIGHT", out, out)
        p[7]:SetPoint("BOTTOMLEFT", -out, -out)
        p[9]:SetPoint("BOTTOMRIGHT", out, -out)
        for _, index in ipairs({ 1, 3, 7, 9 }) do p[index]:SetSize(corner, corner) end
        p[2]:SetPoint("TOPLEFT", p[1], "TOPRIGHT")
        p[2]:SetPoint("BOTTOMRIGHT", p[3], "BOTTOMLEFT")
        p[8]:SetPoint("TOPLEFT", p[7], "TOPRIGHT")
        p[8]:SetPoint("BOTTOMRIGHT", p[9], "BOTTOMLEFT")
        p[4]:SetPoint("TOPLEFT", p[1], "BOTTOMLEFT")
        p[4]:SetPoint("BOTTOMRIGHT", p[7], "TOPRIGHT")
        p[6]:SetPoint("TOPLEFT", p[3], "BOTTOMLEFT")
        p[6]:SetPoint("BOTTOMRIGHT", p[9], "TOPRIGHT")
        p[5]:SetPoint("TOPLEFT", p[1], "BOTTOMRIGHT")
        p[5]:SetPoint("BOTTOMRIGHT", p[9], "TOPLEFT")

        function slice:SetColor(color, alpha)
            for _, part in ipairs(self.parts) do part:SetVertexColor(color[1], color[2], color[3], alpha or 1) end
        end
        return slice
    end

    function Skin.Fill(frame, color, alpha, layer, sub)
        local fill = Skin.Slice(frame, Skin.Texture("fill"), 32, 8, 8, layer or "BACKGROUND", sub or 0)
        fill:SetColor(color, alpha)
        return fill
    end

    function Skin.Edge(frame, color, alpha, layer, sub)
        local edge = Skin.Slice(frame, Skin.Texture("edge"), 32, 8, 8, layer or "BORDER", sub or 0)
        edge:SetColor(color, alpha)
        return edge
    end

    function Skin.Control(frame)
        Skin.Fill(frame, C.panel2, 0.96, "BACKGROUND", 0)
        Skin.Edge(frame, C.bronze, 0.95, "BACKGROUND", 1)
        Skin.Fill(frame, C.teal, 0.14, "HIGHLIGHT")
        Skin.Edge(frame, C.teal, 0.9, "HIGHLIGHT")
    end

    function Skin.Window(frame)
        local function layer(file, sub, alpha, color)
            local texture = frame:CreateTexture(nil, "BACKGROUND", nil, sub)
            texture:SetPoint("TOPLEFT", 5, -5)
            texture:SetPoint("BOTTOMRIGHT", -5, 5)
            texture:SetTexture(Skin.Texture(file))
            if color then texture:SetVertexColor(color[1], color[2], color[3], alpha) else texture:SetAlpha(alpha) end
        end
        layer("window_bg", -8, 1)
        layer("window_map", -7, 0.045, C.goldL)
        layer("window_vignette", -6, 0.75)
        Skin.Slice(frame, Skin.Texture("window_border"), 128, 32, 28, "BORDER", 6, 0)
    end

    function Skin.Icon(parent, size, icon)
        local holder = CreateFrame("Frame", nil, parent)
        holder:SetSize(size, size)
        holder.tex = holder:CreateTexture(nil, "ARTWORK")
        holder.tex:SetPoint("TOPLEFT", 3, -3)
        holder.tex:SetPoint("BOTTOMRIGHT", -3, 3)
        holder.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        holder.frame = holder:CreateTexture(nil, "OVERLAY")
        holder.frame:SetAllPoints()
        holder.frame:SetTexture(Skin.Texture("icon_frame"))
        holder.tex:SetTexture(icon)
        return holder
    end

    return Skin
end)
