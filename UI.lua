-- luacheck: read globals CreateFrame GameTooltip GetBuildInfo InCombatLockdown IsInGroup
-- luacheck: read globals UIParent UISpecialFrames time

local _, ns = ...
local Compat = ns.Compat

local UI = {}
ns.UI = UI

UI.activeTab = 1
UI.peerRows = {}
UI.requestRows = {}
UI.pendingSecureRefresh = false

local DARK_BG = { 0.08, 0.09, 0.12, 0.96 }
local PANEL_BG = { 0.12, 0.14, 0.18, 0.95 }
local ROW_ALT_BG = { 0.14, 0.16, 0.21, 0.65 }
local ROW_BG = { 0.10, 0.12, 0.16, 0.45 }
local BORDER_COLOR = { 0.28, 0.33, 0.42, 0.95 }
local ACCENT_COLOR = { 0.25, 0.78, 0.92, 1.0 }

local QUICK_DESTINATIONS = {
    "Booty Bay",
    "Gadgetzan",
    "Ratchet",
    "Everlook",
    "Kargath",
    "Light's Hope",
}

local CLASS_SHORT = {
    MAGE = "Mage",
    WARRIOR = "Warr",
    PALADIN = "Pala",
    HUNTER = "Hunt",
    ROGUE = "Rogue",
    PRIEST = "Priest",
    SHAMAN = "Sham",
    WARLOCK = "Lock",
    DRUID = "Druid",
}

-------------------------------------------------------------------------------
-- UI Styling & Widget Helpers
-------------------------------------------------------------------------------
local function ApplyBackdrop(frame, bgColor, borderColor)
    if not frame.SetBackdrop then
        return
    end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    local bg = bgColor or DARK_BG
    local bd = borderColor or BORDER_COLOR
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
    frame:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4])
end

local function SetTooltip(widget, title, body, r, g, b)
    if widget.SetMotionScriptsWhileDisabled then
        widget:SetMotionScriptsWhileDisabled(true)
    end
    widget:SetScript("OnEnter", function(selfWidget)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(selfWidget, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        if title then
            GameTooltip:AddLine(title, 1, 1, 1)
        end
        if type(body) == "function" then
            local dynText, dr, dg, db = body(selfWidget)
            if dynText and dynText ~= "" then
                GameTooltip:AddLine(dynText, dr or 0.85, dg or 0.85, db or 0.85, true)
            end
        elseif body and body ~= "" then
            GameTooltip:AddLine(body, r or 0.85, g or 0.85, b or 0.85, true)
        end
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

local function CreateActionButton(parent, width, height, text, extraTemplates, globalName)
    local btn = Compat.CreateBackdropFrame("Button", globalName, parent, extraTemplates)
    btn:SetSize(width, height)
    ApplyBackdrop(btn, { 0.16, 0.20, 0.28, 1.0 }, { 0.34, 0.42, 0.54, 1.0 })

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER", 0, 0)
    label:SetText(text or "")
    btn.label = label

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.25, 0.78, 0.92, 0.18)

    if btn.SetMotionScriptsWhileDisabled then
        btn:SetMotionScriptsWhileDisabled(true)
    end

    function btn:SetButtonText(newText)
        self.label:SetText(newText or "")
    end

    function btn:SetVisualEnabled(enabled, accentMode)
        if enabled then
            if accentMode == "ready" then
                ApplyBackdrop(self, { 0.10, 0.34, 0.24, 1.0 }, { 0.28, 0.85, 0.45, 1.0 })
                self.label:SetTextColor(0.85, 1.0, 0.88)
            elseif accentMode == "accent" then
                ApplyBackdrop(self, { 0.11, 0.28, 0.38, 1.0 }, { 0.25, 0.78, 0.92, 1.0 })
                self.label:SetTextColor(0.88, 0.97, 1.0)
            elseif accentMode == "danger" then
                ApplyBackdrop(self, { 0.34, 0.13, 0.15, 1.0 }, { 0.80, 0.32, 0.32, 1.0 })
                self.label:SetTextColor(1.0, 0.85, 0.85)
            else
                ApplyBackdrop(self, { 0.16, 0.20, 0.28, 1.0 }, { 0.34, 0.42, 0.54, 1.0 })
                self.label:SetTextColor(0.92, 0.94, 0.98)
            end
        else
            ApplyBackdrop(self, { 0.12, 0.13, 0.16, 0.75 }, { 0.24, 0.25, 0.28, 0.8 })
            self.label:SetTextColor(0.48, 0.50, 0.55)
        end
    end

    return btn
end

local function CreateCheckbox(parent, labelText)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    text:SetText(labelText or "")
    cb.label = text
    if cb.SetMotionScriptsWhileDisabled then
        cb:SetMotionScriptsWhileDisabled(true)
    end
    return cb
end

local function CreateTextBox(parent, width, height, placeholder, maxLetters)
    local box = Compat.CreateBackdropFrame("EditBox", nil, parent)
    box:SetSize(width, height)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(maxLetters or 48)
    ApplyBackdrop(box, { 0.06, 0.07, 0.10, 1.0 }, { 0.30, 0.35, 0.44, 1.0 })

    local ph = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ph:SetPoint("LEFT", box, "LEFT", 6, 0)
    ph:SetText(placeholder or "")
    box.placeholder = ph

    box:SetScript("OnEscapePressed", function(selfBox)
        selfBox:ClearFocus()
    end)
    box:SetScript("OnTextChanged", function(selfBox)
        local txt = selfBox:GetText() or ""
        if txt == "" then
            selfBox.placeholder:Show()
        else
            selfBox.placeholder:Hide()
        end
        if selfBox.onChangedCallback then
            selfBox.onChangedCallback(txt)
        end
    end)

    return box
end

-------------------------------------------------------------------------------
-- Main Window Creation
-------------------------------------------------------------------------------
function UI:Init()
    if self.frame then
        return
    end

    local f = Compat.CreateBackdropFrame("Frame", "MageTunnelMainFrame", UIParent)
    local width = (ns.db and ns.db.width) or ns.DEFAULTS.width
    local height = (ns.db and ns.db.height) or ns.DEFAULTS.height
    f:SetSize(width, height)
    f:SetPoint(
        (ns.db and ns.db.point) or "CENTER",
        UIParent,
        (ns.db and ns.db.relativePoint) or "CENTER",
        (ns.db and ns.db.x) or 0,
        (ns.db and ns.db.y) or 0
    )
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetFrameStrata("MEDIUM")
    if f.SetResizeBounds then
        f:SetResizeBounds(580, 420, 960, 740)
    elseif f.SetMinResize then
        f:SetMinResize(580, 420)
        if f.SetMaxResize then
            f:SetMaxResize(960, 740)
        end
    end
    ApplyBackdrop(f, DARK_BG, BORDER_COLOR)
    f:Hide()

    -- Allow closing with Escape
    if UISpecialFrames then
        table.insert(UISpecialFrames, "MageTunnelMainFrame")
    end

    self.frame = f

    -- Title Bar
    local titleBar = Compat.CreateBackdropFrame("Frame", nil, f)
    titleBar:SetHeight(28)
    titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    ApplyBackdrop(titleBar, { 0.06, 0.08, 0.12, 1.0 }, { 0.20, 0.25, 0.34, 1.0 })
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function()
        f:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        UI:SavePosition()
    end)

    local titleText = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("LEFT", titleBar, "LEFT", 10, 0)
    titleText:SetText("|cff3fc7ebMage|r|cffffffffTunnel|r  |cff7f8ea3v" .. ns.VERSION .. "|r")

    local roleTag = titleBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    roleTag:SetPoint("LEFT", titleText, "RIGHT", 10, 0)
    f.roleTag = roleTag

    local closeBtn = CreateActionButton(titleBar, 22, 20, "X")
    closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -5, 0)
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    -- Resize Grip
    local resizeGrip = CreateFrame("Button", nil, f)
    resizeGrip:SetSize(16, 16)
    resizeGrip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizeGrip:SetScript("OnMouseDown", function()
        f:StartSizing("BOTTOMRIGHT")
    end)
    resizeGrip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        UI:SavePosition()
        UI:RefreshActiveTab()
    end)

    f:SetScript("OnSizeChanged", function()
        UI:UpdateScrollChildWidths()
    end)

    self:BuildHeaderBar(f)
    self:BuildSessionBanner(f)
    self:BuildTabs(f)
    self:BuildPeersTab()
    self:BuildRequestsTab()
    self:BuildSettingsTab()
    self:BuildIncomingPopup()

    -- Subscribe to addon callbacks
    ns:RegisterCallback("STATE_CHANGED", function()
        UI:RefreshAll()
    end)
    ns:RegisterCallback("SESSION_CHANGED", function()
        UI:RefreshSessionBanner()
        UI:UpdateSecureScrollButtons()
    end)
    ns:RegisterCallback("INCOMING_REQUEST_CHANGED", function()
        UI:RefreshIncomingPopup()
    end)
    ns:RegisterCallback("COMBAT_CHANGED", function(inCombat)
        if not inCombat and UI.pendingSecureRefresh then
            UI.pendingSecureRefresh = false
            UI:UpdateSecureScrollButtons()
        end
    end)

    self:SelectTab(1)
    self:RefreshAll()
end

-------------------------------------------------------------------------------
-- Status Header Bar (Location, Resting, Scroll Button, Host & Auto-Invite)
-------------------------------------------------------------------------------
function UI:BuildHeaderBar(parent)
    local header = Compat.CreateBackdropFrame("Frame", nil, parent)
    header:SetHeight(82)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -34)
    header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, -34)
    ApplyBackdrop(header, PANEL_BG, BORDER_COLOR)
    self.header = header

    -- Top row: Location + Resting Badge + Scroll Count + Secure Use Scroll Button
    local locText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    locText:SetPoint("TOPLEFT", header, "TOPLEFT", 10, -10)
    locText:SetJustifyH("LEFT")
    header.locText = locText

    local restBadge = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    restBadge:SetPoint("LEFT", locText, "RIGHT", 10, 0)
    header.restBadge = restBadge

    -- Secure Use Scroll Button (Item ID 213548) - Locked for non-Mages
    local scrollBtn = CreateActionButton(
        header, 168, 24, "Use Scroll (0)", "SecureActionButtonTemplate", "MageTunnelHeaderScrollBtn"
    )
    scrollBtn:SetPoint("TOPRIGHT", header, "TOPRIGHT", -8, -6)
    if scrollBtn.RegisterForClicks then
        scrollBtn:RegisterForClicks("AnyUp")
    end
    SetTooltip(scrollBtn, "Scroll of Liminal Passage (ID " .. ns.SCROLL_ITEM_ID .. ")", function()
        if not ns.isMage then
            return "Mages only — only Mages can use the Scroll of Liminal Passage "
                .. "to teleport to a party member.", 1.0, 0.45, 0.45
        end
        local lp = ns.State.localPlayer
        if lp.inCombat then
            return "Cannot use or reconfigure secure teleport button while in combat.", 1.0, 0.55, 0.35
        end
        if (lp.scrollCount or 0) <= 0 then
            return "You do not have any Scroll of Liminal Passage (ID 213548) in your bags.", 1.0, 0.65, 0.30
        end
        if lp.inSleepingBag then
            return "Cozy Sleeping Bag does not count for Scroll of Liminal Passage. "
                .. "Rest inside an inn or capital city to teleport.", 1.0, 0.78, 0.30
        end
        if not lp.isResting then
            return "You must be resting in an inn or city "
                .. "(and grouped with a resting party member) to teleport.", 1.0, 0.78, 0.30
        end
        return "Click to cast Scroll of Liminal Passage. "
            .. "Both you and your party member must be resting in an inn or city.", 0.35, 0.92, 0.55
    end)
    header.scrollBtn = scrollBtn

    -- Bottom row: Offer Myself as Host + Auto-Invite + Host Note
    local hostCB = CreateCheckbox(header, "Offer Myself as Host")
    hostCB:SetPoint("TOPLEFT", header, "TOPLEFT", 8, -34)
    hostCB:SetScript("OnClick", function(selfCB)
        if ns.State then
            ns.State:SetHosting(selfCB:GetChecked())
        end
    end)
    SetTooltip(
        hostCB,
        "Offer Myself as Host (All Classes)",
        "Advertise your current location so Mages can request a party invite and teleport to you "
            .. "using the Scroll of Liminal Passage. Requires resting in an inn or city to be marked Ready."
    )
    header.hostCB = hostCB

    local autoInvCB = CreateCheckbox(header, "Auto-Invite")
    autoInvCB:SetPoint("LEFT", hostCB.label, "RIGHT", 16, 0)
    autoInvCB:SetScript("OnClick", function(selfCB)
        if ns.State then
            ns.State:SetAutoInvite(selfCB:GetChecked())
        end
    end)
    SetTooltip(
        autoInvCB,
        "Auto-Invite (Host Mode)",
        "Automatically invite Mages who request a port while you are Hosting, Resting, out of combat, "
            .. "and not in a full group. If blocked by client protection, falls back to a 1-click popup."
    )
    header.autoInvCB = autoInvCB

    local noteLabel = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    noteLabel:SetPoint("LEFT", autoInvCB.label, "RIGHT", 16, 0)
    noteLabel:SetText("Note:")

    local noteBox = CreateTextBox(header, 165, 22, "e.g. Free, Parked alt...", 48)
    noteBox:SetPoint("LEFT", noteLabel, "RIGHT", 6, 0)
    noteBox:SetPoint("RIGHT", header, "RIGHT", -60, 0)
    noteBox:SetScript("OnEnterPressed", function(selfBox)
        selfBox:ClearFocus()
        if ns.State then
            ns.State:SetHostNote(selfBox:GetText())
        end
    end)
    noteBox:SetScript("OnEditFocusLost", function(selfBox)
        if ns.State then
            ns.State:SetHostNote(selfBox:GetText())
        end
    end)
    header.noteBox = noteBox

    local saveNoteBtn = CreateActionButton(header, 48, 22, "Save")
    saveNoteBtn:SetPoint("LEFT", noteBox, "RIGHT", 4, 0)
    saveNoteBtn:SetScript("OnClick", function()
        noteBox:ClearFocus()
        if ns.State then
            ns.State:SetHostNote(noteBox:GetText())
        end
    end)
    header.saveNoteBtn = saveNoteBtn

    -- Warning line (e.g. Hosting enabled while not resting)
    local warnText = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    warnText:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 10, 6)
    warnText:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -10, 6)
    warnText:SetJustifyH("LEFT")
    header.warnText = warnText
end

-------------------------------------------------------------------------------
-- Active Teleport Session Banner (for Mages with an active host offer)
-------------------------------------------------------------------------------
function UI:BuildSessionBanner(parent)
    local banner = Compat.CreateBackdropFrame("Frame", nil, parent)
    banner:SetHeight(42)
    banner:SetPoint("TOPLEFT", self.header, "BOTTOMLEFT", 0, -6)
    banner:SetPoint("TOPRIGHT", self.header, "BOTTOMRIGHT", 0, -6)
    ApplyBackdrop(banner, { 0.08, 0.20, 0.26, 0.96 }, ACCENT_COLOR)
    banner:Hide()
    self.sessionBanner = banner

    local info = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("LEFT", banner, "LEFT", 10, 6)
    info:SetJustifyH("LEFT")
    banner.info = info

    local subInfo = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    subInfo:SetPoint("LEFT", banner, "LEFT", 10, -9)
    subInfo:SetJustifyH("LEFT")
    banner.subInfo = subInfo

    local dismissBtn = CreateActionButton(banner, 22, 24, "X")
    dismissBtn:SetPoint("RIGHT", banner, "RIGHT", -8, 0)
    dismissBtn:SetScript("OnClick", function()
        if ns.State then
            ns.State:ClearActiveSession()
        end
    end)
    SetTooltip(dismissBtn, "Dismiss Session", "Hide this active teleport session banner.")

    local leaveBtn = CreateActionButton(banner, 82, 24, "Leave Party")
    leaveBtn:SetPoint("RIGHT", dismissBtn, "LEFT", -6, 0)
    leaveBtn:SetScript("OnClick", function()
        Compat.LeaveParty()
        if ns.State then
            ns.State:ClearActiveSession()
        end
    end)
    SetTooltip(leaveBtn, "Leave Party", "Leave your current party after completing your teleport.")
    banner.leaveBtn = leaveBtn

    local sessionScrollBtn = CreateActionButton(
        banner, 146, 24, "Use Scroll Now", "SecureActionButtonTemplate", "MageTunnelSessionScrollBtn"
    )
    sessionScrollBtn:SetPoint("RIGHT", leaveBtn, "LEFT", -6, 0)
    if sessionScrollBtn.RegisterForClicks then
        sessionScrollBtn:RegisterForClicks("AnyUp")
    end
    SetTooltip(
        sessionScrollBtn,
        "Cast Scroll of Liminal Passage (ID " .. ns.SCROLL_ITEM_ID .. ")",
        "Uses your Scroll of Liminal Passage (item:213548). "
            .. "Automatically targets your host's party unit when in party and out of combat."
    )
    banner.scrollBtn = sessionScrollBtn
end

-------------------------------------------------------------------------------
-- Navigation Tabs
-------------------------------------------------------------------------------
function UI:BuildTabs(parent)
    local tabBar = CreateFrame("Frame", nil, parent)
    tabBar:SetHeight(26)
    tabBar:SetPoint("TOPLEFT", self.header, "BOTTOMLEFT", 0, -8)
    tabBar:SetPoint("TOPRIGHT", self.header, "BOTTOMRIGHT", 0, -8)
    self.tabBar = tabBar

    local tabDefs = {
        { id = 1, label = "Online Users & Hosts" },
        { id = 2, label = "Open Requests" },
        { id = 3, label = "Settings" },
    }

    self.tabButtons = {}
    local prevBtn = nil
    for i = 1, #tabDefs do
        local def = tabDefs[i]
        local btn = CreateActionButton(tabBar, 155, 24, def.label)
        if prevBtn then
            btn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        else
            btn:SetPoint("LEFT", tabBar, "LEFT", 0, 0)
        end
        btn:SetScript("OnClick", function()
            UI:SelectTab(def.id)
        end)
        self.tabButtons[def.id] = btn
        prevBtn = btn
    end

    local pingBtn = CreateActionButton(tabBar, 92, 24, "Ping Network")
    pingBtn:SetPoint("RIGHT", tabBar, "RIGHT", 0, 0)
    pingBtn:SetScript("OnClick", function()
        if ns.Comms then
            ns.Comms:EnsureChannelJoined()
            ns.Comms:SendWho()
            ns.Comms:BroadcastHeartbeat(true)
        end
    end)
    SetTooltip(
        pingBtn,
        "Ping Network",
        "Broadcast a WHO check on the MageTunnel channel to refresh online users and open requests."
    )

    -- Content container below tabs
    local content = Compat.CreateBackdropFrame("Frame", nil, parent)
    content:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -4)
    content:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -8, 12)
    ApplyBackdrop(content, PANEL_BG, BORDER_COLOR)
    self.content = content
end

function UI:SelectTab(tabId)
    self.activeTab = tabId
    for id, btn in pairs(self.tabButtons) do
        btn:SetVisualEnabled(true, (id == tabId) and "accent" or nil)
    end
    if self.peersPanel then
        self.peersPanel:SetShown(tabId == 1)
    end
    if self.requestsPanel then
        self.requestsPanel:SetShown(tabId == 2)
    end
    if self.settingsPanel then
        self.settingsPanel:SetShown(tabId == 3)
    end
    self:RefreshActiveTab()
end

-------------------------------------------------------------------------------
-- Tab 1: Online Users / Available Hosts
-------------------------------------------------------------------------------
function UI:BuildPeersTab()
    local panel = CreateFrame("Frame", nil, self.content)
    panel:SetAllPoints()
    self.peersPanel = panel

    -- Filter bar
    local searchBox = CreateTextBox(panel, 210, 22, "Search name, zone, or note...", 48)
    searchBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -10)
    searchBox.onChangedCallback = function()
        UI:RefreshPeersList()
    end
    self.peerSearchBox = searchBox

    local hostsOnlyCB = CreateCheckbox(panel, "Hosts Only")
    hostsOnlyCB:SetPoint("LEFT", searchBox, "RIGHT", 12, 0)
    hostsOnlyCB:SetChecked(ns.db and ns.db.hostsOnlyFilter or false)
    hostsOnlyCB:SetScript("OnClick", function(selfCB)
        if ns.db then
            ns.db.hostsOnlyFilter = selfCB:GetChecked() and true or false
        end
        UI:RefreshPeersList()
    end)
    self.hostsOnlyCB = hostsOnlyCB

    local magesOnlyCB = CreateCheckbox(panel, "Mages Only")
    magesOnlyCB:SetPoint("LEFT", hostsOnlyCB.label, "RIGHT", 14, 0)
    magesOnlyCB:SetChecked(ns.db and ns.db.magesOnlyFilter or false)
    magesOnlyCB:SetScript("OnClick", function(selfCB)
        if ns.db then
            ns.db.magesOnlyFilter = selfCB:GetChecked() and true or false
        end
        UI:RefreshPeersList()
    end)
    self.magesOnlyCB = magesOnlyCB

    -- Column header strip
    local colBar = Compat.CreateBackdropFrame("Frame", nil, panel)
    colBar:SetHeight(22)
    colBar:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -38)
    colBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -28, -38)
    ApplyBackdrop(colBar, { 0.08, 0.10, 0.14, 1.0 }, { 0.22, 0.26, 0.34, 1.0 })

    local hPlayer = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hPlayer:SetPoint("LEFT", colBar, "LEFT", 8, 0)
    hPlayer:SetText("Player")

    local hLoc = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hLoc:SetPoint("LEFT", colBar, "LEFT", 130, 0)
    hLoc:SetText("Location")

    local hStatus = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hStatus:SetPoint("LEFT", colBar, "LEFT", 285, 0)
    hStatus:SetText("Status")

    local hNote = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hNote:SetPoint("LEFT", colBar, "LEFT", 392, 0)
    hNote:SetText("Note")

    local hActions = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hActions:SetPoint("RIGHT", colBar, "RIGHT", -16, 0)
    hActions:SetText("Actions")

    -- Scroll frame
    local scrollFrame = CreateFrame("ScrollFrame", "MageTunnelPeersScrollFrame", panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", colBar, "BOTTOMLEFT", 0, -4)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 8)
    self.peersScrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(scrollFrame:GetWidth() or 580, 1)
    scrollFrame:SetScrollChild(scrollChild)
    self.peersScrollChild = scrollChild

    local emptyText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 10)
    emptyText:SetText("No matching users found. Click 'Ping Network' to refresh.")
    emptyText:Hide()
    self.peersEmptyText = emptyText
end

function UI:GetOrCreatePeerRow(index)
    if self.peerRows[index] then
        return self.peerRows[index]
    end

    local row = Compat.CreateBackdropFrame("Frame", nil, self.peersScrollChild)
    row:SetHeight(30)
    ApplyBackdrop(row, (index % 2 == 0) and ROW_ALT_BG or ROW_BG, { 0.20, 0.23, 0.30, 0.5 })

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", row, "LEFT", 8, 5)
    nameText:SetWidth(118)
    nameText:SetJustifyH("LEFT")
    row.nameText = nameText

    local classAgeText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    classAgeText:SetPoint("LEFT", row, "LEFT", 8, -7)
    classAgeText:SetWidth(118)
    classAgeText:SetJustifyH("LEFT")
    row.classAgeText = classAgeText

    local locText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    locText:SetPoint("LEFT", row, "LEFT", 130, 0)
    locText:SetWidth(150)
    locText:SetJustifyH("LEFT")
    row.locText = locText

    local statusText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("LEFT", row, "LEFT", 285, 0)
    statusText:SetWidth(104)
    statusText:SetJustifyH("LEFT")
    row.statusText = statusText

    local noteText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    noteText:SetPoint("LEFT", row, "LEFT", 392, 0)
    noteText:SetPoint("RIGHT", row, "RIGHT", -150, 0)
    noteText:SetJustifyH("LEFT")
    row.noteText = noteText

    local whisperBtn = CreateActionButton(row, 54, 22, "Whisper")
    whisperBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.whisperBtn = whisperBtn

    local reqBtn = CreateActionButton(row, 84, 22, "Request Port")
    reqBtn:SetPoint("RIGHT", whisperBtn, "LEFT", -4, 0)
    SetTooltip(reqBtn, "Request Teleport", function(selfBtn)
        if not ns.isMage then
            return "Mages only — only Mages can teleport to another player "
                .. "using the Scroll of Liminal Passage (ID 213548).", 1.0, 0.45, 0.45
        end
        if selfBtn.peerIsSelf then
            return "This is you.", 0.7, 0.7, 0.7
        end
        return "Send a direct teleport request to this player.", 0.35, 0.88, 1.0
    end)
    row.reqBtn = reqBtn

    self.peerRows[index] = row
    return row
end

function UI:RefreshPeersList()
    if not self.peersScrollChild or not ns.State then
        return
    end
    local searchText = self.peerSearchBox and self.peerSearchBox:GetText() or ""
    local hostsOnly = self.hostsOnlyCB and self.hostsOnlyCB:GetChecked() and true or false
    local magesOnly = self.magesOnlyCB and self.magesOnlyCB:GetChecked() and true or false

    local peers = ns.State:GetFilteredPeers(searchText, hostsOnly, magesOnly)
    local now = time()
    local rowHeight = 32
    local width = math.max(540, (self.peersScrollFrame:GetWidth() or 560) - 4)
    self.peersScrollChild:SetWidth(width)

    for i = 1, #peers do
        local peer = peers[i]
        local row = self:GetOrCreatePeerRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.peersScrollChild, "TOPLEFT", 0, -((i - 1) * rowHeight))
        row:SetPoint("TOPRIGHT", self.peersScrollChild, "TOPRIGHT", 0, -((i - 1) * rowHeight))

        local displayName = Compat.ColorizeByClass(peer.shortName, peer.classToken)
        if peer.isSelf then
            displayName = displayName .. " |cff888888(You)|r"
        end
        row.nameText:SetText(displayName)

        local shortClass = CLASS_SHORT[peer.classToken] or peer.classToken or "?"
        local age = peer.isSelf and "now" or Compat.FormatAge(now - (peer.lastSeen or now))
        row.classAgeText:SetText(shortClass .. "  •  " .. age)

        row.locText:SetText(Compat.GetLocationDisplay(peer.zone, peer.subzone))

        local statusLabel, sr, sg, sb = ns.State:GetPeerStatusInfo(peer)
        row.statusText:SetText(statusLabel)
        row.statusText:SetTextColor(sr, sg, sb)

        row.noteText:SetText(peer.note ~= "" and peer.note or "-")

        -- Whisper button (all classes, disabled for self)
        row.whisperBtn:SetEnabled(not peer.isSelf)
        row.whisperBtn:SetVisualEnabled(not peer.isSelf)
        row.whisperBtn:SetScript("OnClick", function()
            Compat.OpenWhisper(peer.fullName)
        end)

        -- Request Port button (strictly locked to Mages)
        row.reqBtn.peerIsSelf = peer.isSelf
        local canRequest = ns.isMage and (not peer.isSelf)
        row.reqBtn:SetEnabled(canRequest)
        if not ns.isMage then
            row.reqBtn:SetButtonText("Mage Only")
            row.reqBtn:SetVisualEnabled(false)
        elseif peer.isSelf then
            row.reqBtn:SetButtonText("Request Port")
            row.reqBtn:SetVisualEnabled(false)
        else
            row.reqBtn:SetButtonText("Request Port")
            local accent = ns.State:IsHostReady(peer) and "ready" or "accent"
            row.reqBtn:SetVisualEnabled(true, accent)
        end
        row.reqBtn:SetScript("OnClick", function()
            if ns.isMage and not peer.isSelf and ns.Comms then
                ns.Comms:SendPortRequest(peer.fullName, "")
            end
        end)

        row:Show()
    end

    for i = #peers + 1, #self.peerRows do
        self.peerRows[i]:Hide()
    end

    self.peersScrollChild:SetHeight(math.max(1, #peers * rowHeight))
    self.peersEmptyText:SetShown(#peers == 0)
end

-------------------------------------------------------------------------------
-- Tab 2: Open Teleport Requests
-------------------------------------------------------------------------------
function UI:BuildRequestsTab()
    local panel = CreateFrame("Frame", nil, self.content)
    panel:SetAllPoints()
    panel:Hide()
    self.requestsPanel = panel

    -- Request composer box (locked to Mages)
    local composer = Compat.CreateBackdropFrame("Frame", nil, panel)
    composer:SetHeight(76)
    composer:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
    composer:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)
    ApplyBackdrop(composer, { 0.09, 0.11, 0.15, 1.0 }, BORDER_COLOR)
    self.requestComposer = composer

    local destBox = CreateTextBox(composer, 190, 22, "Wanted zone / city / inn...", 48)
    destBox:SetPoint("TOPLEFT", composer, "TOPLEFT", 8, -8)
    self.reqDestBox = destBox

    local reqNoteBox = CreateTextBox(composer, 175, 22, "Optional note (e.g. Tipping 2g)...", 48)
    reqNoteBox:SetPoint("LEFT", destBox, "RIGHT", 6, 0)
    reqNoteBox:SetPoint("RIGHT", composer, "RIGHT", -116, 0)
    self.reqNoteBox = reqNoteBox

    local postBtn = CreateActionButton(composer, 102, 22, "Post Request")
    postBtn:SetPoint("TOPRIGHT", composer, "TOPRIGHT", -8, -8)
    postBtn:SetScript("OnClick", function()
        if not ns.isMage then
            return
        end
        if ns.State.myRequest then
            ns.State:ClearMyRequest(false)
        else
            destBox:ClearFocus()
            reqNoteBox:ClearFocus()
            ns.State:SetMyRequest(destBox:GetText(), reqNoteBox:GetText())
        end
    end)
    SetTooltip(postBtn, "Post Teleport Request", function()
        if not ns.isMage then
            return "Mages only — only Mages can request teleports using the Scroll of Liminal Passage.", 1.0, 0.45, 0.45
        end
        if ns.State and ns.State.myRequest then
            return "Cancel your active broadcast teleport request.", 1.0, 0.7, 0.5
        end
        return "Broadcast a request so any online resting player (of any class) "
            .. "at that destination can invite you.", 0.35, 0.88, 1.0
    end)
    self.postReqBtn = postBtn

    -- Quick destination preset chips OR non-Mage info banner
    local presetLabel = composer:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    presetLabel:SetPoint("TOPLEFT", composer, "TOPLEFT", 8, -40)
    presetLabel:SetText("Quick fill:")
    self.presetLabel = presetLabel

    self.presetButtons = {}
    local prevChip = presetLabel
    for i = 1, #QUICK_DESTINATIONS do
        local destName = QUICK_DESTINATIONS[i]
        local chip = CreateActionButton(composer, 74, 20, destName)
        chip:SetPoint("LEFT", prevChip, "RIGHT", 4, 0)
        chip:SetScript("OnClick", function()
            if ns.isMage then
                destBox:SetText(destName)
            end
        end)
        self.presetButtons[i] = chip
        prevChip = chip
    end

    local nonMageBanner = composer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nonMageBanner:SetPoint("BOTTOMLEFT", composer, "BOTTOMLEFT", 8, 8)
    nonMageBanner:SetPoint("BOTTOMRIGHT", composer, "BOTTOMRIGHT", -8, 8)
    nonMageBanner:SetJustifyH("LEFT")
    nonMageBanner:SetText(
        "|cffffcc44Host Mode:|r Only Mages can post teleport requests, but any class can click "
            .. "|cff3fc7ebOffer Port & Invite|r below to help a Mage teleport!"
    )
    nonMageBanner:Hide()
    self.nonMageComposerBanner = nonMageBanner

    -- Requests header strip
    local colBar = Compat.CreateBackdropFrame("Frame", nil, panel)
    colBar:SetHeight(22)
    colBar:SetPoint("TOPLEFT", composer, "BOTTOMLEFT", 0, -6)
    colBar:SetPoint("TOPRIGHT", composer, "BOTTOMRIGHT", -20, -6)
    ApplyBackdrop(colBar, { 0.08, 0.10, 0.14, 1.0 }, { 0.22, 0.26, 0.34, 1.0 })

    local hReq = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hReq:SetPoint("LEFT", colBar, "LEFT", 8, 0)
    hReq:SetText("Mage")

    local hDest = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hDest:SetPoint("LEFT", colBar, "LEFT", 130, 0)
    hDest:SetText("Wanted Destination")

    local hNote = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hNote:SetPoint("LEFT", colBar, "LEFT", 315, 0)
    hNote:SetText("Note")

    local hAct = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hAct:SetPoint("RIGHT", colBar, "RIGHT", -16, 0)
    hAct:SetText("Action")

    -- Scroll frame
    local scrollFrame = CreateFrame("ScrollFrame", "MageTunnelRequestsScrollFrame", panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", colBar, "BOTTOMLEFT", 0, -4)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 8)
    self.requestsScrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(scrollFrame:GetWidth() or 580, 1)
    scrollFrame:SetScrollChild(scrollChild)
    self.requestsScrollChild = scrollChild

    local emptyText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 10)
    emptyText:SetText("No open teleport requests right now.")
    emptyText:Hide()
    self.requestsEmptyText = emptyText
end

function UI:GetOrCreateRequestRow(index)
    if self.requestRows[index] then
        return self.requestRows[index]
    end

    local row = Compat.CreateBackdropFrame("Frame", nil, self.requestsScrollChild)
    row:SetHeight(30)
    ApplyBackdrop(row, (index % 2 == 0) and ROW_ALT_BG or ROW_BG, { 0.20, 0.23, 0.30, 0.5 })

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", row, "LEFT", 8, 5)
    nameText:SetWidth(118)
    nameText:SetJustifyH("LEFT")
    row.nameText = nameText

    local ageText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ageText:SetPoint("LEFT", row, "LEFT", 8, -7)
    ageText:SetWidth(118)
    ageText:SetJustifyH("LEFT")
    row.ageText = ageText

    local destText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    destText:SetPoint("LEFT", row, "LEFT", 130, 0)
    destText:SetWidth(180)
    destText:SetJustifyH("LEFT")
    row.destText = destText

    local noteText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    noteText:SetPoint("LEFT", row, "LEFT", 315, 0)
    noteText:SetPoint("RIGHT", row, "RIGHT", -132, 0)
    noteText:SetJustifyH("LEFT")
    row.noteText = noteText

    local offerBtn = CreateActionButton(row, 118, 22, "Offer Port & Invite")
    offerBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    SetTooltip(
        offerBtn,
        "Offer Port & Invite (All Classes)",
        "Sends a teleport offer to this Mage and invites them to your party "
            .. "so they can cast Scroll of Liminal Passage to your location."
    )
    row.offerBtn = offerBtn

    self.requestRows[index] = row
    return row
end

function UI:RefreshRequestsList()
    if not self.requestsScrollChild or not ns.State then
        return
    end

    -- Lock/unlock composer based on Mage class
    if ns.isMage then
        self.reqDestBox:Enable()
        self.reqNoteBox:Enable()
        self.postReqBtn:SetEnabled(true)
        self.presetLabel:Show()
        for i = 1, #self.presetButtons do
            self.presetButtons[i]:Show()
        end
        self.nonMageComposerBanner:Hide()

        if ns.State.myRequest then
            self.postReqBtn:SetButtonText("Cancel Request")
            self.postReqBtn:SetVisualEnabled(true, "danger")
        else
            self.postReqBtn:SetButtonText("Post Request")
            self.postReqBtn:SetVisualEnabled(true, "accent")
        end
    else
        self.reqDestBox:Disable()
        self.reqNoteBox:Disable()
        self.postReqBtn:SetEnabled(false)
        self.postReqBtn:SetButtonText("Mage Only")
        self.postReqBtn:SetVisualEnabled(false)
        self.presetLabel:Hide()
        for i = 1, #self.presetButtons do
            self.presetButtons[i]:Hide()
        end
        self.nonMageComposerBanner:Show()
    end

    local reqs = ns.State:GetSortedRequests()
    local now = time()
    local rowHeight = 32
    local width = math.max(540, (self.requestsScrollFrame:GetWidth() or 560) - 4)
    self.requestsScrollChild:SetWidth(width)

    for i = 1, #reqs do
        local req = reqs[i]
        local row = self:GetOrCreateRequestRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.requestsScrollChild, "TOPLEFT", 0, -((i - 1) * rowHeight))
        row:SetPoint("TOPRIGHT", self.requestsScrollChild, "TOPRIGHT", 0, -((i - 1) * rowHeight))

        local displayName = Compat.ColorizeByClass(req.shortName, req.classToken)
        if req.isSelf then
            displayName = displayName .. " |cff888888(You)|r"
        end
        row.nameText:SetText(displayName)
        row.ageText:SetText("Posted " .. Compat.FormatAge(now - (req.timestamp or now)) .. " ago")
        row.destText:SetText(req.destination or "Any")
        row.noteText:SetText(req.note ~= "" and req.note or "-")

        -- All classes can offer a port & invite to any Mage requester (except self)
        local canOffer = not req.isSelf
        row.offerBtn:SetEnabled(canOffer)
        row.offerBtn:SetVisualEnabled(canOffer, canOffer and "ready" or nil)
        row.offerBtn:SetButtonText(req.isSelf and "Your Request" or "Offer Port & Invite")
        row.offerBtn:SetScript("OnClick", function()
            if not req.isSelf and ns.Comms then
                ns.Comms:OfferPortToRequester(req.fullName)
            end
        end)

        row:Show()
    end

    for i = #reqs + 1, #self.requestRows do
        self.requestRows[i]:Hide()
    end

    self.requestsScrollChild:SetHeight(math.max(1, #reqs * rowHeight))
    self.requestsEmptyText:SetShown(#reqs == 0)
end

-------------------------------------------------------------------------------
-- Tab 3: Settings & Diagnostics
-------------------------------------------------------------------------------
function UI:BuildSettingsTab()
    local panel = CreateFrame("Frame", nil, self.content)
    panel:SetAllPoints()
    panel:Hide()
    self.settingsPanel = panel

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -14)
    title:SetText("MageTunnel Settings")

    local soundCB = CreateCheckbox(panel, "Play sound alert on incoming port requests and offers")
    soundCB:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -2, -12)
    soundCB:SetScript("OnClick", function(selfCB)
        if ns.db then
            ns.db.soundEnabled = selfCB:GetChecked() and true or false
        end
    end)
    self.setSoundCB = soundCB

    local hideChanCB = CreateCheckbox(panel, "Hide the MageTunnel addon channel from the default chat tab")
    hideChanCB:SetPoint("TOPLEFT", soundCB, "BOTTOMLEFT", 0, -8)
    hideChanCB:SetScript("OnClick", function(selfCB)
        if ns.db then
            ns.db.hideChannel = selfCB:GetChecked() and true or false
        end
        if ns.Comms then
            ns.Comms:ApplyChannelVisibility()
        end
    end)
    self.setHideChanCB = hideChanCB

    local autoHostCB = CreateCheckbox(panel, "Automatically enable Host Mode when entering a rested zone")
    autoHostCB:SetPoint("TOPLEFT", hideChanCB, "BOTTOMLEFT", 0, -8)
    autoHostCB:SetScript("OnClick", function(selfCB)
        if ns.db then
            ns.db.autoHostWhenResting = selfCB:GetChecked() and true or false
        end
    end)
    self.setAutoHostCB = autoHostCB

    local minimapCB = CreateCheckbox(panel, "Show Minimap toggle button")
    minimapCB:SetPoint("TOPLEFT", autoHostCB, "BOTTOMLEFT", 0, -8)
    minimapCB:SetScript("OnClick", function(selfCB)
        if ns.db then
            ns.db.showMinimap = selfCB:GetChecked() and true or false
        end
        if ns.Minimap then
            ns.Minimap:UpdateVisuals()
        end
    end)
    self.setMinimapCB = minimapCB

    -- Utility buttons
    local rejoinBtn = CreateActionButton(panel, 130, 24, "Rejoin Channel")
    rejoinBtn:SetPoint("TOPLEFT", minimapCB, "BOTTOMLEFT", 2, -16)
    rejoinBtn:SetScript("OnClick", function()
        if ns.Comms then
            ns.Comms.hasRepositionedChannel = false
            ns.Comms:JoinNetworkChannel()
            ns:Print("Checked/rejoined channel '" .. ns.CHANNEL_NAME .. "'.")
        end
        UI:RefreshSettingsTab()
    end)

    local resetPosBtn = CreateActionButton(panel, 145, 24, "Reset Window Position")
    resetPosBtn:SetPoint("LEFT", rejoinBtn, "RIGHT", 8, 0)
    resetPosBtn:SetScript("OnClick", function()
        UI:ResetPosition()
        ns:Print("Window position reset.")
    end)

    -- Diagnostics block
    local diagBox = Compat.CreateBackdropFrame("Frame", nil, panel)
    diagBox:SetHeight(104)
    diagBox:SetPoint("TOPLEFT", rejoinBtn, "BOTTOMLEFT", 0, -16)
    diagBox:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
    ApplyBackdrop(diagBox, { 0.07, 0.08, 0.11, 1.0 }, { 0.22, 0.26, 0.34, 1.0 })

    local diagText = diagBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    diagText:SetPoint("TOPLEFT", diagBox, "TOPLEFT", 10, -10)
    diagText:SetPoint("BOTTOMRIGHT", diagBox, "BOTTOMRIGHT", -10, 10)
    diagText:SetJustifyH("LEFT")
    diagText:SetJustifyV("TOP")
    self.diagText = diagText
end

function UI:RefreshSettingsTab()
    if not self.settingsPanel or not ns.db then
        return
    end
    self.setSoundCB:SetChecked(ns.db.soundEnabled)
    self.setHideChanCB:SetChecked(ns.db.hideChannel)
    self.setAutoHostCB:SetChecked(ns.db.autoHostWhenResting)
    self.setMinimapCB:SetChecked(ns.db.showMinimap ~= false)

    local versionStr, buildNum, _, interfaceNum = "Unknown", "?", "", "?"
    if GetBuildInfo then
        versionStr, buildNum, _, interfaceNum = GetBuildInfo()
    end
    local chanId = ns.Comms and ns.Comms:GetChannelId() or 0
    local scrollCount = ns.State and ns.State.localPlayer.scrollCount or 0
    local roleLine = ns.isMage
        and "|cff3fc7ebMage|r (Can host, request ports, and use Scroll of Liminal Passage)"
        or "|cffffcc44" .. tostring(ns.playerClass) .. "|r (Host / Anchor only; teleport actions locked to Mages)"

    self.diagText:SetText(table.concat({
        "|cff3fc7ebDiagnostics|r",
        "Character Role: " .. roleLine,
        string.format("Network Channel: %s (#%d)  |  Prefix Registered: %s",
            ns.CHANNEL_NAME,
            chanId,
            (ns.Comms and ns.Comms.prefixRegistered) and "|cff44ff44Yes|r" or "|cffff5555No|r"),
        string.format("Scroll of Liminal Passage (Item ID %d) in bags: %d", ns.SCROLL_ITEM_ID, scrollCount),
        string.format(
            "Client Build: %s (%s)  |  TOC Interface: %s",
            tostring(versionStr),
            tostring(buildNum),
            tostring(interfaceNum)
        ),
    }, "\n"))
end

-------------------------------------------------------------------------------
-- Incoming Port Request Popup (1-Click Accept & Invite / Decline)
-------------------------------------------------------------------------------
function UI:BuildIncomingPopup()
    local pop = Compat.CreateBackdropFrame("Frame", "MageTunnelRequestPopup", UIParent)
    pop:SetSize(320, 108)
    pop:SetPoint("TOP", UIParent, "TOP", 0, -130)
    pop:SetFrameStrata("DIALOG")
    pop:SetMovable(true)
    pop:EnableMouse(true)
    pop:RegisterForDrag("LeftButton")
    pop:SetScript("OnDragStart", function(selfPop)
        selfPop:StartMoving()
    end)
    pop:SetScript("OnDragStop", function(selfPop)
        selfPop:StopMovingOrSizing()
    end)
    ApplyBackdrop(pop, { 0.08, 0.10, 0.14, 0.97 }, ACCENT_COLOR)
    pop:Hide()
    self.incomingPopup = pop

    local title = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", pop, "TOPLEFT", 10, -8)
    title:SetText("|cff3fc7ebMageTunnel|r — Incoming Port Request")
    pop.title = title

    local queueBadge = pop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    queueBadge:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -10, -10)
    pop.queueBadge = queueBadge

    local body = pop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", pop, "TOPLEFT", 10, -28)
    body:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -10, -28)
    body:SetJustifyH("LEFT")
    pop.body = body

    local acceptBtn = CreateActionButton(pop, 140, 24, "Accept & Invite")
    acceptBtn:SetPoint("BOTTOMLEFT", pop, "BOTTOMLEFT", 10, 10)
    acceptBtn:SetVisualEnabled(true, "ready")
    pop.acceptBtn = acceptBtn

    local declineBtn = CreateActionButton(pop, 140, 24, "Decline")
    declineBtn:SetPoint("BOTTOMRIGHT", pop, "BOTTOMRIGHT", -10, 10)
    declineBtn:SetVisualEnabled(true, "danger")
    pop.declineBtn = declineBtn
end

function UI:RefreshIncomingPopup()
    if not self.incomingPopup or not ns.State then
        return
    end
    local req = ns.State:GetNextIncomingRequest()
    if not req then
        self.incomingPopup:Hide()
        return
    end

    local total = #ns.State.incomingQueue
    self.incomingPopup.queueBadge:SetText(total > 1 and ("+" .. tostring(total - 1) .. " more") or "")

    local msg = Compat.ColorizeByClass(req.shortName, "MAGE")
        .. " wants to teleport to you (from " .. tostring(req.fromZone) .. ")."
    if req.note and req.note ~= "" then
        msg = msg .. "\nNote: " .. req.note
    end
    if req.blockedAutoInvite then
        msg = msg .. "\n|cffffcc44Auto-Invite was blocked by client protection — click to invite.|r"
    end
    self.incomingPopup.body:SetText(msg)

    self.incomingPopup.acceptBtn:SetScript("OnClick", function()
        if ns.Comms then
            ns.Comms:AcceptPortRequest(req.sender)
        end
    end)
    self.incomingPopup.declineBtn:SetScript("OnClick", function()
        if ns.Comms then
            ns.Comms:DeclinePortRequest(req.sender, "Host declined")
        end
    end)

    self.incomingPopup:Show()
end

-------------------------------------------------------------------------------
-- Refresh & Secure Button Synchronization
-------------------------------------------------------------------------------
function UI:UpdateSecureScrollButtons()
    -- Never mutate secure button attributes or enabled state during combat lockdown
    if InCombatLockdown and InCombatLockdown() then
        self.pendingSecureRefresh = true
        return
    end

    local lp = ns.State and ns.State.localPlayer
    local count = (lp and lp.scrollCount) or 0
    local isResting = (lp and lp.isResting) or false
    local session = ns.State and ns.State.activeSession

    -- Header Scroll Button
    if self.header and self.header.scrollBtn then
        local btn = self.header.scrollBtn
        if ns.isMage then
            btn:SetAttribute("type", "item")
            btn:SetAttribute("type1", "item")
            btn:SetAttribute("item", "item:" .. tostring(ns.SCROLL_ITEM_ID))
            btn:SetAttribute("item1", "item:" .. tostring(ns.SCROLL_ITEM_ID))
            btn:SetAttribute("unit", session and session.partyUnit or nil)

            local canCast = (count > 0) and isResting
            btn:SetEnabled(count > 0)
            btn:SetButtonText(string.format("Use Scroll (%d)", count))
            if canCast and IsInGroup and IsInGroup() then
                btn:SetVisualEnabled(true, "ready")
            elseif count > 0 then
                btn:SetVisualEnabled(true, "accent")
            else
                btn:SetVisualEnabled(false)
            end
        else
            btn:SetAttribute("type", nil)
            btn:SetAttribute("type1", nil)
            btn:SetAttribute("item", nil)
            btn:SetAttribute("item1", nil)
            btn:SetAttribute("unit", nil)
            btn:SetEnabled(false)
            btn:SetButtonText("Scroll: Mage Only")
            btn:SetVisualEnabled(false)
        end
    end

    -- Active Session Banner Scroll Button (Mages only)
    if self.sessionBanner and self.sessionBanner.scrollBtn then
        local sbtn = self.sessionBanner.scrollBtn
        if ns.isMage and session then
            sbtn:SetAttribute("type", "item")
            sbtn:SetAttribute("type1", "item")
            sbtn:SetAttribute("item", "item:" .. tostring(ns.SCROLL_ITEM_ID))
            sbtn:SetAttribute("item1", "item:" .. tostring(ns.SCROLL_ITEM_ID))
            sbtn:SetAttribute("unit", session.partyUnit or nil)

            local readyToPort = (count > 0) and isResting and session.inParty
            sbtn:SetEnabled(count > 0)
            sbtn:SetButtonText(string.format("Use Scroll (%d)", count))
            sbtn:SetVisualEnabled(count > 0, readyToPort and "ready" or "accent")
        else
            sbtn:SetAttribute("type", nil)
            sbtn:SetAttribute("type1", nil)
            sbtn:SetAttribute("item", nil)
            sbtn:SetAttribute("item1", nil)
            sbtn:SetAttribute("unit", nil)
            sbtn:SetEnabled(false)
            sbtn:SetVisualEnabled(false)
        end
    end
end

function UI:RefreshSessionBanner()
    if not self.sessionBanner or not self.tabBar then
        return
    end
    local session = ns.isMage and ns.State and ns.State.activeSession or nil
    if not session then
        self.sessionBanner:Hide()
        self.tabBar:ClearAllPoints()
        self.tabBar:SetPoint("TOPLEFT", self.header, "BOTTOMLEFT", 0, -8)
        self.tabBar:SetPoint("TOPRIGHT", self.header, "BOTTOMRIGHT", 0, -8)
        return
    end

    local lp = ns.State.localPlayer
    local hostLoc = Compat.GetLocationDisplay(session.hostZone, session.hostSubzone)
    self.sessionBanner.info:SetText("Active Port Offer from |cff3fc7eb" .. session.hostShortName .. "|r — " .. hostLoc)

    local partyBadge = session.inParty and "|cff44ff44In Party|r" or "|cffffcc44Accept Party Invite|r"
    local restBadge
    if lp.isResting then
        restBadge = "|cff44ff44You: Resting|r"
    elseif lp.inSleepingBag then
        restBadge = "|cffffcc44You: Sleeping Bag|r"
    else
        restBadge = "|cffff5555You: Not Resting|r"
    end
    local hostRestBadge = session.hostResting and "|cff44ff44Host: Resting|r" or "|cffffcc44Host: Check Resting|r"
    self.sessionBanner.subInfo:SetText(partyBadge .. "  •  " .. restBadge .. "  •  " .. hostRestBadge)

    self.sessionBanner.leaveBtn:SetEnabled(IsInGroup and IsInGroup() or false)
    self.sessionBanner.leaveBtn:SetVisualEnabled(IsInGroup and IsInGroup() or false)

    self.sessionBanner:Show()
    self.tabBar:ClearAllPoints()
    self.tabBar:SetPoint("TOPLEFT", self.sessionBanner, "BOTTOMLEFT", 0, -6)
    self.tabBar:SetPoint("TOPRIGHT", self.sessionBanner, "BOTTOMRIGHT", 0, -6)
end

function UI:RefreshHeader()
    if not self.header or not ns.State then
        return
    end
    local lp = ns.State.localPlayer
    local locDisplay = Compat.GetLocationDisplay(lp.zone, lp.subzone)
    self.header.locText:SetText("Location: |cffffffff" .. locDisplay .. "|r")

    if lp.isResting then
        self.header.restBadge:SetText("|cff44ff44[Resting]|r")
    elseif lp.inSleepingBag then
        self.header.restBadge:SetText("|cffffcc44[Sleeping Bag]|r")
    else
        self.header.restBadge:SetText("|cffff5555[Not Resting]|r")
    end

    self.header.hostCB:SetChecked(lp.isHosting)
    self.header.autoInvCB:SetChecked(lp.autoInvite)
    self.header.autoInvCB:SetEnabled(lp.isHosting)
    if lp.isHosting then
        self.header.autoInvCB.label:SetTextColor(1, 1, 1)
    else
        self.header.autoInvCB.label:SetTextColor(0.5, 0.5, 0.5)
    end

    if not self.header.noteBox:HasFocus() then
        self.header.noteBox:SetText(lp.hostNote or "")
    end

    if lp.isHosting and lp.inCombat then
        self.header.warnText:SetText(
            "|cffff6644Hosting paused while in combat — automatically resumes when combat ends.|r"
        )
    elseif lp.isHosting and lp.inSleepingBag then
        self.header.warnText:SetText(
            "|cffffcc44Warning: Cozy Sleeping Bag does not count for Scroll of Liminal Passage. "
                .. "Rest in an inn or capital city.|r"
        )
    elseif lp.isHosting and not lp.isResting then
        self.header.warnText:SetText(
            "|cffffcc44Warning: You are not resting. "
                .. "Move into an inn or major city so Mages can teleport to you.|r"
        )
    elseif lp.isHosting and lp.isResting then
        local aiText = lp.autoInvite and " (Auto-Invite ON)" or " (Manual popup)"
        self.header.warnText:SetText("|cff44ff44Advertising as Ready Host at " .. locDisplay .. aiText .. ".|r")
    elseif not ns.isMage then
        self.header.warnText:SetText(
            "|cff9aa8bdNon-Mage class: Host Mode & Offer Port are enabled. "
                .. "Teleport actions are locked to Mages.|r"
        )
    else
        self.header.warnText:SetText(
            "|cff9aa8bdTip: Enable 'Offer Myself as Host' while resting in an inn/city "
                .. "to help fellow Mages travel.|r"
        )
    end

    if self.frame and self.frame.roleTag then
        if ns.isMage then
            self.frame.roleTag:SetText("|cff3fc7eb[Mage]|r")
        else
            self.frame.roleTag:SetText("|cffffcc44[Host Mode]|r")
        end
    end
end

function UI:RefreshTabCounts()
    if not self.tabButtons or not ns.State then
        return
    end
    local counts = ns.State:GetCounts()
    self.tabButtons[1]:SetButtonText(string.format("Online & Hosts (%d/%d)", counts.readyHosts, counts.totalPeers))
    self.tabButtons[2]:SetButtonText(string.format("Open Requests (%d)", counts.openRequests))
end

function UI:RefreshActiveTab()
    if self.activeTab == 1 then
        self:RefreshPeersList()
    elseif self.activeTab == 2 then
        self:RefreshRequestsList()
    elseif self.activeTab == 3 then
        self:RefreshSettingsTab()
    end
end

function UI:RefreshAll()
    if not self.frame then
        return
    end
    self:RefreshHeader()
    self:RefreshSessionBanner()
    self:UpdateSecureScrollButtons()
    self:RefreshTabCounts()
    self:RefreshActiveTab()
    self:RefreshIncomingPopup()
end

function UI:UpdateScrollChildWidths()
    if self.peersScrollFrame and self.peersScrollChild then
        self.peersScrollChild:SetWidth(math.max(540, (self.peersScrollFrame:GetWidth() or 560) - 4))
    end
    if self.requestsScrollFrame and self.requestsScrollChild then
        self.requestsScrollChild:SetWidth(math.max(540, (self.requestsScrollFrame:GetWidth() or 560) - 4))
    end
end

-------------------------------------------------------------------------------
-- Window Visibility & Position Persistence
-------------------------------------------------------------------------------
function UI:Toggle()
    if not self.frame then
        return
    end
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        if ns.State then
            ns.State:RefreshLocalPlayer()
        end
        self:RefreshAll()
        self.frame:Show()
    end
end

function UI:IsShown()
    return self.frame and self.frame:IsShown() or false
end

function UI:SavePosition()
    if not self.frame or not ns.db then
        return
    end
    local point, _, relativePoint, x, y = self.frame:GetPoint()
    ns.db.point = point or "CENTER"
    ns.db.relativePoint = relativePoint or "CENTER"
    ns.db.x = math.floor((x or 0) + 0.5)
    ns.db.y = math.floor((y or 0) + 0.5)
    ns.db.width = math.floor((self.frame:GetWidth() or ns.DEFAULTS.width) + 0.5)
    ns.db.height = math.floor((self.frame:GetHeight() or ns.DEFAULTS.height) + 0.5)
end

function UI:ResetPosition()
    if not self.frame or not ns.db then
        return
    end
    ns.db.point = ns.DEFAULTS.point
    ns.db.relativePoint = ns.DEFAULTS.relativePoint
    ns.db.x = ns.DEFAULTS.x
    ns.db.y = ns.DEFAULTS.y
    ns.db.width = ns.DEFAULTS.width
    ns.db.height = ns.DEFAULTS.height

    self.frame:ClearAllPoints()
    self.frame:SetSize(ns.DEFAULTS.width, ns.DEFAULTS.height)
    self.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
end
