-- luacheck: read globals CreateFrame GameTooltip GetCursorPosition Minimap

local _, ns = ...
local Compat = ns.Compat

local MinimapBtn = {}
ns.Minimap = MinimapBtn

function MinimapBtn:Init()
    if self.button or not Minimap then
        return
    end

    local btn = CreateFrame("Button", "MageTunnelMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetMovable(true)
    btn:EnableMouse(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- Circular background
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(22, 22)
    bg:SetPoint("CENTER", 0, 0)
    bg:SetColorTexture(0.06, 0.08, 0.12, 0.92)

    -- Scroll icon
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", 0, 0)
    local itemIcon = Compat.GetItemIcon(ns.SCROLL_ITEM_ID)
    icon:SetTexture(itemIcon or "Interface\\Icons\\INV_Scroll_02")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    -- Standard minimap ring border
    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    -- Tiny status indicator dot (green = hosting & resting, amber = hosting not resting)
    local dot = btn:CreateTexture(nil, "OVERLAY", nil, 2)
    dot:SetSize(8, 8)
    dot:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, 4)
    dot:SetColorTexture(0.25, 0.9, 0.35, 1)
    dot:Hide()
    btn.statusDot = dot

    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if ns.State then
                local nextState = not ns.State.localPlayer.isHosting
                ns.State:SetHosting(nextState)
                ns:Print("Host mode: " .. (nextState and "|cff44ff44ON|r" or "|cffff6666OFF|r"))
            end
        else
            if ns.UI then
                ns.UI:Toggle()
            end
        end
    end)

    btn:SetScript("OnDragStart", function(selfBtn)
        selfBtn.isDragging = true
        selfBtn:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            local angle = math.deg(math.atan2(cy - my, cx - mx))
            if ns.db then
                ns.db.minimapAngle = angle
            end
            MinimapBtn:UpdatePosition()
        end)
    end)

    btn:SetScript("OnDragStop", function(selfBtn)
        selfBtn.isDragging = false
        selfBtn:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then
            return
        end
        local lp = ns.State and ns.State.localPlayer
        local counts = ns.State and ns.State:GetCounts() or { totalPeers = 0, readyHosts = 0, openRequests = 0 }

        GameTooltip:SetOwner(selfBtn, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cff3fc7ebMageTunnel|r |cff888888v" .. ns.VERSION .. "|r")
        GameTooltip:AddLine(" ")

        if lp then
            local hostStatus
            if not lp.isHosting then
                hostStatus = "|cffaaaaaaHost Mode: OFF|r"
            elseif lp.isResting then
                hostStatus = "|cff44ff44Hosting (Ready)|r"
            elseif lp.inSleepingBag then
                hostStatus = "|cffffcc44Hosting (Sleeping Bag — Ineligible)|r"
            else
                hostStatus = "|cffffcc44Hosting (Not Resting)|r"
            end
            GameTooltip:AddDoubleLine("Status:", hostStatus, 0.8, 0.8, 0.8, 1, 1, 1)
            local autoInvStr = lp.autoInvite and "|cff44ffffON|r" or "|cff888888OFF|r"
            GameTooltip:AddDoubleLine("Auto-Invite:", autoInvStr, 0.8, 0.8, 0.8, 1, 1, 1)
            if ns.isMage then
                local scrollLabel = "Scrolls (ID " .. ns.SCROLL_ITEM_ID .. "):"
                GameTooltip:AddDoubleLine(scrollLabel, tostring(lp.scrollCount or 0), 0.8, 0.8, 0.8, 1, 1, 1)
            else
                GameTooltip:AddDoubleLine(
                    "Role:",
                    "Host / Anchor (Teleport is Mage-only)",
                    0.8, 0.8, 0.8, 0.9, 0.8, 0.5
                )
            end
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Online Users:", tostring(counts.totalPeers), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Ready Hosts:", tostring(counts.readyHosts), 0.8, 0.8, 0.8, 0.3, 0.9, 0.4)
        GameTooltip:AddDoubleLine("Open Requests:", tostring(counts.openRequests), 0.8, 0.8, 0.8, 0.4, 0.8, 1.0)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff3fc7ebLeft-Click:|r Toggle Window", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cff3fc7ebRight-Click:|r Toggle Host Mode", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cff3fc7ebDrag:|r Move Button", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    self.button = btn
    self:UpdatePosition()
    self:UpdateVisuals()

    ns:RegisterCallback("STATE_CHANGED", function()
        MinimapBtn:UpdateVisuals()
    end)
end

function MinimapBtn:UpdatePosition()
    if not self.button or not Minimap then
        return
    end
    local angle = (ns.db and ns.db.minimapAngle) or 220
    local rad = math.rad(angle)
    local radius = (Minimap:GetWidth() / 2) + 6
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function MinimapBtn:UpdateVisuals()
    if not self.button then
        return
    end
    if ns.db and ns.db.showMinimap == false then
        self.button:Hide()
        return
    end
    self.button:Show()

    local lp = ns.State and ns.State.localPlayer
    if lp and lp.isHosting then
        self.button.statusDot:Show()
        if lp.isResting and not lp.inCombat then
            if lp.autoInvite then
                self.button.statusDot:SetColorTexture(0.25, 0.90, 0.90, 1)
            else
                self.button.statusDot:SetColorTexture(0.25, 0.90, 0.35, 1)
            end
        else
            self.button.statusDot:SetColorTexture(0.95, 0.72, 0.25, 1)
        end
    else
        self.button.statusDot:Hide()
    end
end
