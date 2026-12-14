local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Anim", function(lib)
    local Anim = {}

    local SPEED = { instant = 0, fast = 1, normal = 1.6, slow = 2.4 }
    Anim.Options = {
        { value = "instant", text = "Instant" },
        { value = "fast", text = "Fast" },
        { value = "normal", text = "Normal" },
        { value = "slow", text = "Slow (default)" },
    }

    local tweens = {}
    local driver = CreateFrame("Frame")
    driver:Hide()

    local function cancel(key)
        for i = #tweens, 1, -1 do
            if tweens[i].key == key then table.remove(tweens, i) end
        end
    end

    function Anim.Lerp(from, to, progress)
        return from + (to - from) * progress
    end

    function Anim.Tween(key, duration, update)
        cancel(key)
        local factor = SPEED[lib.Config.Get("animationSpeed")] or SPEED.slow
        if factor == 0 then
            update(1)
            return
        end
        tweens[#tweens + 1] = { key = key, elapsed = 0, duration = duration * factor, update = update }
        driver:Show()
    end

    function Anim.Fade(frame, key, from, to, duration)
        frame:SetAlpha(from)
        Anim.Tween(key, duration, function(progress)
            frame:SetAlpha(Anim.Lerp(from, to, progress))
        end)
    end

    function Anim.Reveal(frame, key)
        frame:SetAlpha(0)
        Anim.Tween(key, 0.2, function(progress)
            frame:SetAlpha(progress)
            frame:SetScale(0.97 + 0.03 * progress)
        end)
    end

    driver:SetScript("OnUpdate", function(_, elapsed)
        for i = #tweens, 1, -1 do
            local tween = tweens[i]
            tween.elapsed = tween.elapsed + elapsed
            local progress = math.min(1, tween.elapsed / tween.duration)
            tween.update(1 - (1 - progress) ^ 3)
            if progress >= 1 then table.remove(tweens, i) end
        end
        if #tweens == 0 then driver:Hide() end
    end)

    return Anim
end)
