-- luacheck: no self
-- luacheck: globals MageTunnelDB SlashCmdList SLASH_MAGETUNNEL1 SLASH_MAGETUNNEL2
-- luacheck: read globals BackdropTemplateMixin C_ChatInfo C_ClassColor C_Container C_Item C_PartyInfo C_UnitAuras
-- luacheck: read globals ChatFrame_OpenChat CreateFrame DEFAULT_CHAT_FRAME GetItemCount GetItemIcon GetItemInfo
-- luacheck: read globals GetNormalizedRealmName GetNumGroupMembers GetRealZoneText GetRealmName GetSubZoneText
-- luacheck: read globals GetZoneText InCombatLockdown InviteUnit IsInGroup IsInRaid LeaveParty PlaySound
-- luacheck: read globals RAID_CLASS_COLORS RegisterAddonMessagePrefix SOUNDKIT SendAddonMessage
-- luacheck: read globals UnitBuff UnitClass UnitExists UnitIsGroupLeader UnitName time

local ADDON_NAME, ns = ...

-- Expose namespace globally for debugging and macros if needed
_G.MageTunnel = ns

ns.ADDON_NAME = ADDON_NAME
ns.VERSION = "1.0.0"
ns.SCROLL_ITEM_ID = 213548
ns.SCROLL_ITEM_NAME = "Scroll of Liminal Passage"
ns.SLEEPING_BAG_AURA_ID = 1331671 -- Cozy Sleeping Bag active "Resting" aura (ineligible for Scroll)
ns.CHANNEL_NAME = "MageTunnel"
ns.ADDON_PREFIX = "MAGETUNNEL"
ns.PROTOCOL_VERSION = 1

ns.PEER_TIMEOUT_SECONDS = 120
ns.REQUEST_TIMEOUT_SECONDS = 300
ns.INCOMING_TIMEOUT_SECONDS = 90
ns.HEARTBEAT_INTERVAL_SECONDS = 40
ns.CHANNEL_JOIN_DELAY_SECONDS = 6.0

-- Default SavedVariables schema
ns.DEFAULTS = {
    point = "CENTER",
    relativePoint = "CENTER",
    x = 0,
    y = 0,
    width = 660,
    height = 460,
    minimapAngle = 220,
    showMinimap = true,
    soundEnabled = true,
    hideChannel = true,
    autoHostWhenResting = false,
    autoInvite = false,
    hostNote = "",
    hostsOnlyFilter = false,
    magesOnlyFilter = false,
}

-------------------------------------------------------------------------------
-- Lightweight Event / Callback Bus
-------------------------------------------------------------------------------
local callbacks = {}

function ns:RegisterCallback(eventName, fn)
    if not callbacks[eventName] then
        callbacks[eventName] = {}
    end
    table.insert(callbacks[eventName], fn)
end

function ns:Fire(eventName, ...)
    local list = callbacks[eventName]
    if not list then
        return
    end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then
            ns:Print("|cffff5555Callback error (" .. tostring(eventName) .. "):|r " .. tostring(err))
        end
    end
end

-------------------------------------------------------------------------------
-- Chat Output Helpers
-------------------------------------------------------------------------------
function ns:Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff3fc7eb[MageTunnel]|r " .. tostring(msg))
    end
end

-------------------------------------------------------------------------------
-- Modern WoW Forever Compatibility Helpers
-------------------------------------------------------------------------------
local Compat = {}
ns.Compat = Compat

function Compat.GetItemCount(itemId)
    if C_Item and C_Item.GetItemCount then
        return C_Item.GetItemCount(itemId, false, false) or 0
    elseif C_Container and C_Container.GetItemCount then
        return C_Container.GetItemCount(itemId, false, false) or 0
    elseif GetItemCount then
        return GetItemCount(itemId, false, false) or 0
    end
    return 0
end

function Compat.GetItemInfo(itemId)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(itemId)
    elseif GetItemInfo then
        return GetItemInfo(itemId)
    end
    return nil
end

function Compat.GetItemIcon(itemId)
    if C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(itemId)
    elseif GetItemIcon then
        return GetItemIcon(itemId)
    end
    return 134939 -- fallback scroll icon (INV_Scroll_02)
end

function Compat.RegisterAddonMessagePrefix(prefix)
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        return C_ChatInfo.RegisterAddonMessagePrefix(prefix)
    elseif RegisterAddonMessagePrefix then
        return RegisterAddonMessagePrefix(prefix)
    end
    return false
end

function Compat.SendAddonMessage(prefix, message, chatType, target)
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        return C_ChatInfo.SendAddonMessage(prefix, message, chatType, target)
    elseif SendAddonMessage then
        return SendAddonMessage(prefix, message, chatType, target)
    end
    return false
end

function Compat.InviteUnit(target)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        return C_PartyInfo.InviteUnit(target)
    elseif InviteUnit then
        return InviteUnit(target)
    end
end

function Compat.LeaveParty()
    if C_PartyInfo and C_PartyInfo.LeaveParty then
        return C_PartyInfo.LeaveParty()
    elseif LeaveParty then
        return LeaveParty()
    end
end

function Compat.CreateBackdropFrame(frameType, name, parent, extraTemplates)
    local templates = extraTemplates
    if BackdropTemplateMixin then
        if templates and templates ~= "" then
            templates = templates .. ", BackdropTemplate"
        else
            templates = "BackdropTemplate"
        end
    end
    return CreateFrame(frameType, name, parent, templates)
end

function Compat.HasSleepingBagAura()
    local targetId = ns.SLEEPING_BAG_AURA_ID
    if C_UnitAuras then
        if C_UnitAuras.GetPlayerAuraBySpellID then
            return C_UnitAuras.GetPlayerAuraBySpellID(targetId) ~= nil
        end
        if C_UnitAuras.GetAuraDataByIndex then
            for i = 1, 40 do
                local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
                if not aura then
                    break
                end
                if aura.spellId == targetId then
                    return true
                end
            end
            return false
        end
    end
    if UnitBuff then
        for i = 1, 40 do
            local name, _, _, _, _, _, _, _, _, spellId = UnitBuff("player", i)
            if not name then
                break
            end
            if spellId == targetId then
                return true
            end
        end
    end
    return false
end

function Compat.GetClassColor(classToken)
    if classToken and C_ClassColor and C_ClassColor.GetClassColor then
        local color = C_ClassColor.GetClassColor(classToken)
        if color then
            return color.r, color.g, color.b
        end
    end
    if classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken] then
        local c = RAID_CLASS_COLORS[classToken]
        return c.r, c.g, c.b
    end
    return 0.85, 0.85, 0.85
end

function Compat.ColorizeByClass(text, classToken)
    local r, g, b = Compat.GetClassColor(classToken)
    return string.format(
        "|cff%02x%02x%02x%s|r",
        math.floor(r * 255),
        math.floor(g * 255),
        math.floor(b * 255),
        tostring(text or "")
    )
end

function Compat.PlayAlertSound()
    if not ns.db or not ns.db.soundEnabled then
        return
    end
    if PlaySound then
        local soundId = (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081
        pcall(PlaySound, soundId, "Master")
    end
end

function Compat.GetNormalizedRealm()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName() or ""
    realm = string.gsub(realm, "[%s%-]", "")
    return realm
end

function Compat.NormalizePlayerName(name)
    if not name or name == "" then
        return ""
    end
    if string.find(name, "-", 1, true) then
        return name
    end
    local realm = Compat.GetNormalizedRealm()
    if realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

function Compat.ShortPlayerName(fullName)
    if not fullName or fullName == "" then
        return ""
    end
    local name, realm = string.match(fullName, "^([^%-]+)%-(.+)$")
    if not name then
        return fullName
    end
    if realm == Compat.GetNormalizedRealm() then
        return name
    end
    return fullName
end

function Compat.SanitizeField(text, maxLen)
    local str = tostring(text or "")
    str = string.gsub(str, "[|\r\n\t]", " ")
    str = string.gsub(str, "%s+", " ")
    str = string.gsub(str, "^%s+", "")
    str = string.gsub(str, "%s+$", "")
    if maxLen and #str > maxLen then
        str = string.sub(str, 1, maxLen)
    end
    return str
end

function Compat.FormatAge(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    if seconds < 5 then
        return "now"
    elseif seconds < 60 then
        return tostring(seconds) .. "s"
    elseif seconds < 3600 then
        return tostring(math.floor(seconds / 60)) .. "m"
    else
        return tostring(math.floor(seconds / 3600)) .. "h"
    end
end

function Compat.GetPlayerLocation()
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Unknown"
    if zone == "" then
        zone = (GetZoneText and GetZoneText()) or "Unknown"
    end
    local subzone = (GetSubZoneText and GetSubZoneText()) or ""
    return zone, subzone
end

function Compat.GetLocationDisplay(zone, subzone)
    zone = zone or "Unknown"
    subzone = subzone or ""
    if subzone ~= "" and subzone ~= zone then
        return zone .. " - " .. subzone
    end
    return zone
end

function Compat.FindPartyUnitByName(fullName)
    if not fullName or fullName == "" then
        return nil
    end
    local normalizedTarget = Compat.NormalizePlayerName(fullName)
    local shortTarget = Compat.ShortPlayerName(normalizedTarget)

    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists and UnitExists(unit) then
            local uName, uRealm = UnitName(unit)
            if uName then
                local uFull
                if uRealm and uRealm ~= "" then
                    uFull = uName .. "-" .. string.gsub(uRealm, "[%s%-]", "")
                else
                    uFull = Compat.NormalizePlayerName(uName)
                end
                if uFull == normalizedTarget or uName == shortTarget then
                    return unit
                end
            end
        end
    end
    return nil
end

function Compat.CanSendPartyInvite()
    if InCombatLockdown and InCombatLockdown() then
        return false, "In combat"
    end
    if IsInRaid and IsInRaid() then
        return false, "In a raid group"
    end
    local groupCount = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    if groupCount >= 5 then
        return false, "Party is full"
    end
    if IsInGroup and IsInGroup() then
        if UnitIsGroupLeader and not UnitIsGroupLeader("player") then
            return false, "Not party leader"
        end
    end
    return true, nil
end

function Compat.OpenWhisper(targetName)
    if not targetName or targetName == "" then
        return
    end
    local displayTarget = Compat.ShortPlayerName(targetName)
    if ChatFrame_OpenChat then
        ChatFrame_OpenChat("/w " .. displayTarget .. " ")
    end
end

-------------------------------------------------------------------------------
-- SavedVariables Initialization
-------------------------------------------------------------------------------
local function InitDB()
    if type(MageTunnelDB) ~= "table" then
        MageTunnelDB = {}
    end
    for k, v in pairs(ns.DEFAULTS) do
        if MageTunnelDB[k] == nil then
            MageTunnelDB[k] = v
        end
    end
    ns.db = MageTunnelDB
end

-------------------------------------------------------------------------------
-- Player Identity Helpers
-------------------------------------------------------------------------------
local function InitPlayerIdentity()
    local _, classToken = UnitClass("player")
    ns.playerClass = classToken or "UNKNOWN"
    ns.isMage = (ns.playerClass == "MAGE")
    local name = UnitName("player") or "Unknown"
    ns.playerFullName = Compat.NormalizePlayerName(name)
    ns.playerShortName = name
end

-------------------------------------------------------------------------------
-- Slash Commands
-------------------------------------------------------------------------------
local function HandleSlashCommand(msg)
    local cmd = string.lower(Compat.SanitizeField(msg or "", 64))
    if cmd == "" then
        if ns.UI then
            ns.UI:Toggle()
        end
    elseif cmd == "host" then
        if ns.State then
            local nextState = not ns.State.localPlayer.isHosting
            ns.State:SetHosting(nextState)
            ns:Print("Host mode: " .. (nextState and "|cff44ff44ON|r" or "|cffff6666OFF|r"))
        end
    elseif cmd == "autoinvite" or cmd == "auto" then
        if ns.State then
            local nextState = not ns.State.localPlayer.autoInvite
            ns.State:SetAutoInvite(nextState)
            ns:Print("Auto-Invite: " .. (nextState and "|cff44ff44ON|r" or "|cffff6666OFF|r"))
        end
    elseif cmd == "who" or cmd == "ping" then
        if ns.Comms then
            ns.Comms:SendWho()
            ns.Comms:BroadcastHeartbeat(true)
            ns:Print("Pinged the MageTunnel network.")
        end
    elseif cmd == "status" then
        local lp = ns.State and ns.State.localPlayer
        local counts = ns.State and ns.State:GetCounts() or { totalPeers = 0, readyHosts = 0, openRequests = 0 }
        local chanId = ns.Comms and ns.Comms:GetChannelId() or 0
        ns:Print(string.format(
            "Class: %s | Channel: %s (#%d) | Resting: %s | Hosting: %s | Auto-Invite: %s "
                .. "| Online: %d (%d ready hosts, %d requests)",
            tostring(ns.playerClass),
            ns.CHANNEL_NAME,
            chanId,
            (lp and lp.isResting) and "Yes" or "No",
            (lp and lp.isHosting) and "ON" or "OFF",
            (lp and lp.autoInvite) and "ON" or "OFF",
            counts.totalPeers,
            counts.readyHosts,
            counts.openRequests
        ))
    elseif cmd == "reset" then
        if ns.UI then
            ns.UI:ResetPosition()
            ns:Print("Window position reset.")
        end
    else
        ns:Print("Commands:")
        ns:Print("  /magetunnel (or /mtunnel)            - Toggle MageTunnel window")
        ns:Print("  /magetunnel host                     - Toggle Offer Myself as Host")
        ns:Print("  /magetunnel autoinvite               - Toggle Auto-Invite while hosting")
        ns:Print("  /magetunnel ping                     - Refresh online users and requests")
        ns:Print("  /magetunnel status                   - Show network and local status")
        ns:Print("  /magetunnel reset                    - Reset window position")
    end
end

SLASH_MAGETUNNEL1 = "/magetunnel"
SLASH_MAGETUNNEL2 = "/mtunnel"
SlashCmdList["MAGETUNNEL"] = HandleSlashCommand

-------------------------------------------------------------------------------
-- Main Event Frame & Periodic Ticker
-------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame", "MageTunnelEventFrame")
ns.eventFrame = eventFrame

local tickElapsed = 0
local heartbeatElapsed = 0

eventFrame:SetScript("OnUpdate", function(_, elapsed)
    tickElapsed = tickElapsed + elapsed
    heartbeatElapsed = heartbeatElapsed + elapsed

    if ns.Comms then
        ns.Comms:ProcessQueue(elapsed)
    end

    if tickElapsed >= 2.0 then
        tickElapsed = 0
        if ns.State then
            local changed = ns.State:PruneStale(time())
            if changed then
                ns:Fire("STATE_CHANGED")
            elseif ns.UI and ns.UI:IsShown() then
                -- Keep relative timestamps fresh while visible
                ns.UI:RefreshActiveTab()
            end
        end
    end

    if heartbeatElapsed >= ns.HEARTBEAT_INTERVAL_SECONDS then
        heartbeatElapsed = 0
        if ns.Comms and ns.State then
            ns.State:RefreshLocalPlayer()
            ns.Comms:BroadcastHeartbeat(false)
            if ns.State.myRequest and ns.isMage then
                ns.Comms:BroadcastRequest(ns.State.myRequest.destination, ns.State.myRequest.note, false)
            end
        end
    end
end)

eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local loadedName = ...
        if loadedName == ADDON_NAME then
            InitDB()
            InitPlayerIdentity()
            if ns.State then
                ns.State:Init()
            end
            if ns.Comms then
                ns.Comms:Init()
            end
            if ns.UI then
                ns.UI:Init()
            end
            if ns.Minimap then
                ns.Minimap:Init()
            end
            eventFrame:UnregisterEvent("ADDON_LOADED")
        end
    elseif event == "PLAYER_LOGIN" then
        InitPlayerIdentity()
        if ns.State then
            ns.State:RefreshLocalPlayer()
        end
        if ns.Comms then
            -- Defer channel join so WoW finishes joining General/Trade/existing channels first
            ns.Comms:ScheduleChannelJoin(ns.CHANNEL_JOIN_DELAY_SECONDS)
        end
        if ns.UI then
            ns.UI:RefreshAll()
        end
        if ns.Minimap then
            ns.Minimap:UpdatePosition()
        end
        local roleHint = ns.isMage
            and "Mage mode (can request & cast teleports, or host)"
            or "Host mode (all classes can host; teleporting is Mage-only)"
        ns:Print(
            "v" .. ns.VERSION .. " loaded — " .. roleHint
                .. ". Type |cff3fc7eb/magetunnel|r or |cff3fc7eb/mtunnel|r to open."
        )
    elseif event == "PLAYER_ENTERING_WORLD" then
        if ns.State then
            ns.State:RefreshLocalPlayer()
        end
        if ns.Comms then
            if ns.Comms:GetChannelId() > 0 then
                ns.Comms:EnsureChannelJoined()
                ns.Comms:BroadcastHeartbeat(false)
            else
                ns.Comms:ScheduleChannelJoin(ns.CHANNEL_JOIN_DELAY_SECONDS)
            end
        end
        ns:Fire("STATE_CHANGED")
    elseif event == "PLAYER_UPDATE_RESTING"
        or event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_INDOORS"
        or event == "ZONE_CHANGED_NEW_AREA"
    then
        if ns.State then
            local changed = ns.State:RefreshLocalPlayer()
            if changed and ns.Comms then
                ns.Comms:BroadcastHeartbeat(false)
            end
            ns:Fire("STATE_CHANGED")
        end
    elseif event == "UNIT_AURA" then
        local unit = ...
        if unit == "player" and ns.State then
            local changed = ns.State:RefreshLocalPlayer()
            if changed then
                if ns.Comms then
                    ns.Comms:BroadcastHeartbeat(false)
                end
                ns:Fire("STATE_CHANGED")
            end
        end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        if ns.State then
            ns.State:RefreshLocalPlayer()
            if ns.Comms then
                ns.Comms:BroadcastHeartbeat(false)
            end
            ns:Fire("COMBAT_CHANGED", event == "PLAYER_REGEN_DISABLED")
            ns:Fire("STATE_CHANGED")
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        if ns.State then
            ns.State:UpdateActiveSessionPartyStatus()
            ns:Fire("STATE_CHANGED")
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        if ns.State then
            ns.State:RefreshScrollCount()
            ns:Fire("STATE_CHANGED")
        end
    elseif event == "CHAT_MSG_ADDON" then
        if ns.Comms then
            ns.Comms:OnAddonMessage(...)
        end
    elseif event == "CHANNEL_UI_UPDATE" then
        if ns.Comms then
            ns.Comms:OnChannelUpdate()
        end
    elseif event == "ADDON_ACTION_BLOCKED" then
        if ns.Comms then
            ns.Comms:OnAddonActionBlocked(...)
        end
    elseif event == "PLAYER_LOGOUT" then
        if ns.Comms then
            ns.Comms:SendGoodbye()
        end
    end
end)

eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_UPDATE_RESTING")
eventFrame:RegisterEvent("ZONE_CHANGED")
eventFrame:RegisterEvent("ZONE_CHANGED_INDOORS")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("CHAT_MSG_ADDON")
eventFrame:RegisterEvent("CHANNEL_UI_UPDATE")
eventFrame:RegisterEvent("ADDON_ACTION_BLOCKED")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
if eventFrame.RegisterUnitEvent then
    eventFrame:RegisterUnitEvent("UNIT_AURA", "player")
else
    eventFrame:RegisterEvent("UNIT_AURA")
end
