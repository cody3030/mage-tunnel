-- luacheck: no self
-- luacheck: read globals C_ChatInfo ChatFrame_AddChannel ChatFrame_RemoveChannel DEFAULT_CHAT_FRAME
-- luacheck: read globals GetChannelList GetChannelName GetTime JoinChannelByName
-- luacheck: read globals JoinTemporaryChannel SwapChatChannelByLocalID time

local _, ns = ...
local Compat = ns.Compat

local Comms = {}
ns.Comms = Comms

Comms.channelId = 0
Comms.prefixRegistered = false
Comms.broadcastQueue = {}
Comms.whisperQueue = {}
Comms.broadcastCooldown = 0
Comms.whisperCooldown = 0
Comms.pendingWhoReplyTimer = nil
Comms.deferredJoinTimer = nil
Comms.joinRetryTimer = nil
Comms.joinRetries = 0
Comms.hasRepositionedChannel = false
Comms.lastAutoInvite = nil -- Tracks recent auto-invite attempt for ADDON_ACTION_BLOCKED fallback

local MAX_PAYLOAD_BYTES = 240
local BROADCAST_MIN_INTERVAL = 1.2
local WHISPER_MIN_INTERVAL = 0.35

-------------------------------------------------------------------------------
-- Initialization & Channel Management
-------------------------------------------------------------------------------
function Comms:Init()
    self.prefixRegistered = Compat.RegisterAddonMessagePrefix(ns.ADDON_PREFIX) and true or false
end

function Comms:GetChannelId()
    if GetChannelName then
        local id = GetChannelName(ns.CHANNEL_NAME)
        if id and id > 0 then
            self.channelId = id
            return id
        end
    end
    self.channelId = 0
    return 0
end

function Comms:ApplyChannelVisibility()
    if not DEFAULT_CHAT_FRAME then
        return
    end
    if ns.db and ns.db.hideChannel then
        if ChatFrame_RemoveChannel then
            pcall(ChatFrame_RemoveChannel, DEFAULT_CHAT_FRAME, ns.CHANNEL_NAME)
        end
    else
        if ChatFrame_AddChannel then
            pcall(ChatFrame_AddChannel, DEFAULT_CHAT_FRAME, ns.CHANNEL_NAME)
        end
    end
end

local function GetHighestOtherChannelId()
    if not GetChannelList then
        return 0
    end
    local values = { GetChannelList() }
    local maxId = 0
    local targetLower = string.lower(ns.CHANNEL_NAME)
    local i = 1
    while i <= #values do
        if type(values[i]) == "number" and type(values[i + 1]) == "string" then
            local id = values[i]
            local name = values[i + 1]
            if string.lower(name) ~= targetLower and id > maxId then
                maxId = id
            end
            -- Modern WoW returns (id, name, disabled); older clients return (id, name)
            if type(values[i + 2]) == "boolean" then
                i = i + 3
            else
                i = i + 2
            end
        else
            i = i + 1
        end
    end
    return maxId
end

local function SwapChannelSlots(idxA, idxB)
    if C_ChatInfo and C_ChatInfo.SwapChatChannelsByChannelIndex then
        return pcall(C_ChatInfo.SwapChatChannelsByChannelIndex, idxA, idxB)
    elseif SwapChatChannelByLocalID then
        return pcall(SwapChatChannelByLocalID, idxA, idxB)
    end
    return false
end

-- Bubbles MageTunnel below all existing channels while preserving the relative order
-- of the player's own channels (General, Trade, LocalDefense, custom channels, etc.).
function Comms:MoveChannelToBottom()
    local currentId = self:GetChannelId()
    local highestOther = GetHighestOtherChannelId()
    if currentId <= 0 or highestOther <= 0 or currentId > highestOther then
        return false
    end

    local moved = false
    for _ = 1, 10 do
        currentId = self:GetChannelId()
        highestOther = GetHighestOtherChannelId()
        if currentId <= 0 or currentId >= highestOther then
            break
        end
        local ok = SwapChannelSlots(currentId, currentId + 1)
        if not ok then
            break
        end
        local nextId = self:GetChannelId()
        if nextId == currentId then
            -- Client did not move the slot; avoid spinning
            break
        end
        moved = true
    end
    self:GetChannelId()
    return moved
end

function Comms:ScheduleChannelJoin(delaySeconds)
    local delay = delaySeconds or ns.CHANNEL_JOIN_DELAY_SECONDS or 6.0
    if not self.deferredJoinTimer or delay > self.deferredJoinTimer then
        self.deferredJoinTimer = delay
    end
end

function Comms:JoinNetworkChannel()
    self.deferredJoinTimer = nil
    local existingId = self:GetChannelId()

    if existingId == 0 then
        if JoinTemporaryChannel then
            pcall(JoinTemporaryChannel, ns.CHANNEL_NAME)
        elseif JoinChannelByName then
            pcall(JoinChannelByName, ns.CHANNEL_NAME)
        end
    end

    self:GetChannelId()
    if self.channelId > 0 and not self.hasRepositionedChannel then
        self.hasRepositionedChannel = true
        self:MoveChannelToBottom()
    end
    self:ApplyChannelVisibility()

    if self.channelId > 0 then
        self.joinRetries = 0
        self.joinRetryTimer = nil
        self:SendWho()
        self:BroadcastHeartbeat(true)
    else
        -- Chat channels sometimes initialize a couple seconds after PLAYER_LOGIN
        self.joinRetryTimer = 3.0
    end
end

function Comms:EnsureChannelJoined()
    if self:GetChannelId() == 0 then
        if not self.deferredJoinTimer then
            self:JoinNetworkChannel()
        end
    else
        self:ApplyChannelVisibility()
    end
end

function Comms:OnChannelUpdate()
    local prevId = self.channelId
    local newId = self:GetChannelId()
    if newId > 0 then
        if not self.hasRepositionedChannel then
            local highestOther = GetHighestOtherChannelId()
            if highestOther > 0 and newId < highestOther then
                self.hasRepositionedChannel = true
                self:MoveChannelToBottom()
            end
        end
        self:ApplyChannelVisibility()
        if prevId == 0 then
            self:SendWho()
            self:BroadcastHeartbeat(true)
        end
        ns:Fire("STATE_CHANGED")
    end
end

-------------------------------------------------------------------------------
-- Wire Serialization (v1|TYPE|field1|field2|...)
-------------------------------------------------------------------------------
local function SplitPipe(str)
    local parts = {}
    local start = 1
    while true do
        local idx = string.find(str, "|", start, true)
        if not idx then
            table.insert(parts, string.sub(str, start))
            break
        end
        table.insert(parts, string.sub(str, start, idx - 1))
        start = idx + 1
    end
    return parts
end

local function BuildPayload(msgType, fields)
    local parts = { "v" .. tostring(ns.PROTOCOL_VERSION), msgType }
    if fields then
        for i = 1, #fields do
            table.insert(parts, Compat.SanitizeField(fields[i], 60))
        end
    end
    local payload = table.concat(parts, "|")
    if #payload > MAX_PAYLOAD_BYTES then
        payload = string.sub(payload, 1, MAX_PAYLOAD_BYTES)
    end
    return payload
end

-------------------------------------------------------------------------------
-- Transport Abstraction & Throttled Outgoing Queues
--
-- Note: WoW Forever runs on modern Retail-adjacent infrastructure. If a future
-- client patch restricts C_ChatInfo.SendAddonMessage over "CHANNEL", this
-- single SendTransport() function is the central transport boundary to adjust.
-------------------------------------------------------------------------------
function Comms:SendTransport(payload, chatType, target)
    if not self.prefixRegistered then
        self.prefixRegistered = Compat.RegisterAddonMessagePrefix(ns.ADDON_PREFIX) and true or false
    end
    if chatType == "CHANNEL" then
        local chanId = self:GetChannelId()
        if chanId <= 0 then
            return false
        end
        return Compat.SendAddonMessage(ns.ADDON_PREFIX, payload, "CHANNEL", chanId)
    elseif chatType == "WHISPER" then
        if not target or target == "" then
            return false
        end
        return Compat.SendAddonMessage(ns.ADDON_PREFIX, payload, "WHISPER", target)
    end
    return false
end

function Comms:EnqueueBroadcast(payload, dedupeKey, priority)
    if dedupeKey then
        for i = #self.broadcastQueue, 1, -1 do
            if self.broadcastQueue[i].dedupeKey == dedupeKey then
                table.remove(self.broadcastQueue, i)
            end
        end
    end
    local item = { payload = payload, dedupeKey = dedupeKey }
    if priority then
        table.insert(self.broadcastQueue, 1, item)
    else
        table.insert(self.broadcastQueue, item)
    end
end

function Comms:EnqueueWhisper(target, payload)
    if not target or target == "" then
        return
    end
    table.insert(self.whisperQueue, {
        target = target,
        payload = payload,
    })
end

function Comms:ProcessQueue(elapsed)
    -- Deferred login channel join so default channels (General, Trade, etc.) claim slots first
    if self.deferredJoinTimer then
        self.deferredJoinTimer = self.deferredJoinTimer - elapsed
        if self.deferredJoinTimer <= 0 then
            self.deferredJoinTimer = nil
            self:JoinNetworkChannel()
        end
    end

    -- Retry channel join if login hadn't finished initializing chat channels
    if self.joinRetryTimer then
        self.joinRetryTimer = self.joinRetryTimer - elapsed
        if self.joinRetryTimer <= 0 then
            self.joinRetryTimer = nil
            if self:GetChannelId() == 0 and self.joinRetries < 5 then
                self.joinRetries = self.joinRetries + 1
                self:JoinNetworkChannel()
            end
        end
    end

    -- Jittered response to WHO pings to avoid simultaneous channel bursts
    if self.pendingWhoReplyTimer then
        self.pendingWhoReplyTimer = self.pendingWhoReplyTimer - elapsed
        if self.pendingWhoReplyTimer <= 0 then
            self.pendingWhoReplyTimer = nil
            self:BroadcastHeartbeat(false)
            if ns.State and ns.State.myRequest and ns.isMage then
                self:BroadcastRequest(ns.State.myRequest.destination, ns.State.myRequest.note, false)
            end
        end
    end

    -- Drain whisper queue (higher priority, shorter cooldown)
    if self.whisperCooldown > 0 then
        self.whisperCooldown = self.whisperCooldown - elapsed
    end
    if self.whisperCooldown <= 0 and #self.whisperQueue > 0 then
        local item = table.remove(self.whisperQueue, 1)
        self:SendTransport(item.payload, "WHISPER", item.target)
        self.whisperCooldown = WHISPER_MIN_INTERVAL
    end

    -- Drain broadcast queue
    if self.broadcastCooldown > 0 then
        self.broadcastCooldown = self.broadcastCooldown - elapsed
    end
    if self.broadcastCooldown <= 0 and #self.broadcastQueue > 0 then
        if self:GetChannelId() > 0 then
            local item = table.remove(self.broadcastQueue, 1)
            self:SendTransport(item.payload, "CHANNEL")
            self.broadcastCooldown = BROADCAST_MIN_INTERVAL
        end
    end
end

-------------------------------------------------------------------------------
-- Outgoing Protocol Actions
-------------------------------------------------------------------------------
function Comms:BroadcastHeartbeat(priority)
    if not ns.State then
        return
    end
    local lp = ns.State.localPlayer
    local payload = BuildPayload("HB", {
        lp.classToken or "UNKNOWN",
        tostring(lp.level or 1),
        Compat.SanitizeField(lp.zone or "Unknown", 36),
        Compat.SanitizeField(lp.subzone or "", 36),
        lp.isResting and "1" or "0",
        lp.inCombat and "1" or "0",
        lp.isHosting and "1" or "0",
        lp.autoInvite and "1" or "0",
        Compat.SanitizeField(lp.hostNote or "", 48),
    })
    self:EnqueueBroadcast(payload, "HB", priority)
end

function Comms:SendWho()
    local payload = BuildPayload("WHO")
    self:EnqueueBroadcast(payload, "WHO", true)
end

function Comms:SendGoodbye()
    -- Sent synchronously on PLAYER_LOGOUT before client exits
    local payload = BuildPayload("BYE")
    self:SendTransport(payload, "CHANNEL")
end

function Comms:BroadcastRequest(destination, note, priority)
    if not ns.isMage then
        ns:Print("Only Mages can broadcast teleport requests.")
        return false
    end
    local payload = BuildPayload("REQ", {
        ns.playerClass or "MAGE",
        Compat.SanitizeField(destination, 48),
        Compat.SanitizeField(note, 48),
    })
    self:EnqueueBroadcast(payload, "REQ", priority)
    return true
end

function Comms:BroadcastRequestCancel()
    local payload = BuildPayload("REQ_CANCEL")
    self:EnqueueBroadcast(payload, "REQ", true)
end

function Comms:SendPortRequest(targetFullName, note)
    if not ns.isMage then
        ns:Print("Only Mages can request teleports with the Scroll of Liminal Passage.")
        return false
    end
    if not targetFullName or targetFullName == "" or targetFullName == ns.State.localPlayer.fullName then
        return false
    end

    local lp = ns.State.localPlayer
    local payload = BuildPayload("PORT_REQ", {
        ns.playerClass or "MAGE",
        Compat.SanitizeField(Compat.GetLocationDisplay(lp.zone, lp.subzone), 48),
        Compat.SanitizeField(note or "", 48),
    })
    self:EnqueueWhisper(targetFullName, payload)

    ns.State.outgoingRequest = {
        targetName = Compat.NormalizePlayerName(targetFullName),
        targetShortName = Compat.ShortPlayerName(targetFullName),
        timestamp = time(),
    }
    ns:Print("Sent teleport request to " .. Compat.ShortPlayerName(targetFullName) .. ".")
    ns:Fire("STATE_CHANGED")
    return true
end

function Comms:SendPortOffer(targetFullName, autoInvited)
    local lp = ns.State.localPlayer
    local payload = BuildPayload("PORT_OFFER", {
        Compat.SanitizeField(lp.zone or "Unknown", 36),
        Compat.SanitizeField(lp.subzone or "", 36),
        lp.isResting and "1" or "0",
        autoInvited and "1" or "0",
    })
    self:EnqueueWhisper(targetFullName, payload)
end

function Comms:SendPortDecline(targetFullName, reason)
    local payload = BuildPayload("PORT_DECLINE", {
        Compat.SanitizeField(reason or "Unavailable", 48),
    })
    self:EnqueueWhisper(targetFullName, payload)
end

function Comms:SendPortCancel(targetFullName)
    local payload = BuildPayload("PORT_CANCEL")
    self:EnqueueWhisper(targetFullName, payload)
end

-------------------------------------------------------------------------------
-- Host Invite Helpers (Click-driven + Safe Auto-Invite with Fallback)
-------------------------------------------------------------------------------

-- Called strictly from a user click (hardware event) on Accept & Invite or Offer Port.
function Comms:AcceptPortRequest(targetFullName)
    local canInvite, reason = Compat.CanSendPartyInvite()
    if not canInvite then
        ns:Print("Cannot invite " .. Compat.ShortPlayerName(targetFullName) .. ": " .. tostring(reason) .. ".")
        return false
    end

    Compat.InviteUnit(targetFullName)
    self:SendPortOffer(targetFullName, false)
    if ns.State then
        ns.State:RemoveIncomingRequest(targetFullName)
    end
    ns:Print("Invited " .. Compat.ShortPlayerName(targetFullName) .. " for a teleport.")
    return true
end

function Comms:DeclinePortRequest(targetFullName, reason)
    self:SendPortDecline(targetFullName, reason or "Host declined")
    if ns.State then
        ns.State:RemoveIncomingRequest(targetFullName)
    end
end

-- Called strictly from a user click (hardware event) on Tab 2 "Offer Port & Invite".
function Comms:OfferPortToRequester(targetFullName)
    if not targetFullName or targetFullName == "" or targetFullName == ns.State.localPlayer.fullName then
        return false
    end
    local lp = ns.State.localPlayer
    if not lp.isResting then
        ns:Print(
            "|cffffcc44Note:|r You are not currently resting in an inn or city. "
                .. "Remember both players must be resting to use the Scroll of Liminal Passage."
        )
    end
    local canInvite, reason = Compat.CanSendPartyInvite()
    if not canInvite then
        ns:Print("Cannot invite " .. Compat.ShortPlayerName(targetFullName) .. ": " .. tostring(reason) .. ".")
        return false
    end

    Compat.InviteUnit(targetFullName)
    self:SendPortOffer(targetFullName, false)
    ns:Print("Offered port and invited " .. Compat.ShortPlayerName(targetFullName) .. ".")
    return true
end

-- Attempts automatic invite when Host Mode + Auto-Invite are enabled.
-- WoW API Caveat: Depending on client protection rules, InviteUnit called outside
-- a hardware click event may be silently blocked and fire ADDON_ACTION_BLOCKED.
-- We wrap in pcall AND monitor ADDON_ACTION_BLOCKED to seamlessly fall back to
-- the 1-click "Accept & Invite" popup if blocked.
function Comms:TryAutoInvite(sender, fromZone, note)
    local lp = ns.State.localPlayer
    if not (lp.isHosting and lp.autoInvite and lp.isResting) then
        return false
    end

    local canInvite = Compat.CanSendPartyInvite()
    if not canInvite then
        return false
    end

    self.lastAutoInvite = {
        sender = sender,
        fromZone = fromZone,
        note = note,
        timestamp = GetTime and GetTime() or time(),
    }

    local ok = pcall(Compat.InviteUnit, sender)
    if not ok then
        self.lastAutoInvite = nil
        return false
    end

    self:SendPortOffer(sender, true)
    ns:Print(
        "Auto-invited " .. Compat.ShortPlayerName(sender)
            .. " (from " .. tostring(fromZone) .. ") to "
            .. Compat.GetLocationDisplay(lp.zone, lp.subzone) .. "."
    )
    Compat.PlayAlertSound()
    return true
end

function Comms:OnAddonActionBlocked(addonName, blockedFunc)
    if addonName ~= ns.ADDON_NAME or not self.lastAutoInvite then
        return
    end
    local now = GetTime and GetTime() or time()
    local pending = self.lastAutoInvite
    self.lastAutoInvite = nil

    if (now - pending.timestamp) <= 1.5 then
        local fnName = string.lower(tostring(blockedFunc or ""))
        if string.find(fnName, "invite", 1, true) or fnName == "" then
            ns:Print(
                "|cffffcc44Auto-Invite was blocked by client protection.|r "
                    .. "Click Accept & Invite in the popup to invite "
                    .. Compat.ShortPlayerName(pending.sender) .. "."
            )
            if ns.State then
                ns.State:AddIncomingRequest({
                    sender = pending.sender,
                    fromZone = pending.fromZone,
                    note = pending.note,
                    blockedAutoInvite = true,
                })
            end
            Compat.PlayAlertSound()
        end
    end
end

-------------------------------------------------------------------------------
-- Incoming Message Dispatch
-------------------------------------------------------------------------------
function Comms:OnAddonMessage(prefix, payload, chatType, sender)
    if prefix ~= ns.ADDON_PREFIX or type(payload) ~= "string" then
        return
    end

    local fullSender = Compat.NormalizePlayerName(sender or "")
    if fullSender == "" then
        return
    end

    -- Ignore our own channel echoes
    if ns.State and fullSender == ns.State.localPlayer.fullName then
        return
    end

    local parts = SplitPipe(payload)
    local versionTag = parts[1]
    local msgType = parts[2]

    if versionTag ~= ("v" .. tostring(ns.PROTOCOL_VERSION)) or not msgType then
        return
    end

    if msgType == "HB" then
        ns.State:UpsertPeer({
            fullName = fullSender,
            classToken = parts[3] or "UNKNOWN",
            level = tonumber(parts[4]) or 0,
            zone = parts[5] or "Unknown",
            subzone = parts[6] or "",
            isResting = (parts[7] == "1"),
            inCombat = (parts[8] == "1"),
            isHosting = (parts[9] == "1"),
            autoInvite = (parts[10] == "1"),
            note = parts[11] or "",
            lastSeen = time(),
        })
    elseif msgType == "BYE" then
        ns.State:RemovePeer(fullSender)
    elseif msgType == "WHO" then
        if not self.pendingWhoReplyTimer then
            self.pendingWhoReplyTimer = 0.5 + (math.random() * 3.0)
        end
    elseif msgType == "REQ" then
        local reqClass = parts[3] or "MAGE"
        if reqClass ~= "MAGE" then
            -- Defensive guard: only Mages can use Scroll of Liminal Passage
            return
        end
        ns.State:UpsertRequest({
            fullName = fullSender,
            classToken = reqClass,
            destination = parts[4] or "Any",
            note = parts[5] or "",
        })
    elseif msgType == "REQ_CANCEL" then
        ns.State:RemoveRequest(fullSender)
    elseif msgType == "PORT_REQ" and chatType == "WHISPER" then
        local reqClass = parts[3] or "UNKNOWN"
        local fromZone = parts[4] or "Unknown"
        local note = parts[5] or ""
        if reqClass ~= "MAGE" then
            -- Defensive protocol enforcement: only Mages can request teleports
            self:SendPortDecline(fullSender, "Only Mages can teleport")
            return
        end

        if not self:TryAutoInvite(fullSender, fromZone, note) then
            ns.State:AddIncomingRequest({
                sender = fullSender,
                fromZone = fromZone,
                note = note,
                blockedAutoInvite = false,
            })
            Compat.PlayAlertSound()
            ns:Print(Compat.ShortPlayerName(fullSender) .. " requested a teleport to your location.")
        end
    elseif msgType == "PORT_OFFER" and chatType == "WHISPER" then
        if not ns.isMage then
            return
        end
        local hostZone = parts[3] or "Unknown"
        local hostSubzone = parts[4] or ""
        local hostResting = (parts[5] == "1")
        local autoInvited = (parts[6] == "1")

        ns.State:SetActiveSession({
            hostName = fullSender,
            hostZone = hostZone,
            hostSubzone = hostSubzone,
            hostResting = hostResting,
            autoInvited = autoInvited,
        })
        Compat.PlayAlertSound()
        local loc = Compat.GetLocationDisplay(hostZone, hostSubzone)
        ns:Print(
            Compat.ShortPlayerName(fullSender) .. " offered a teleport to |cff3fc7eb" .. loc
                .. "|r. Accept the party invite and use your Scroll of Liminal Passage!"
        )
    elseif msgType == "PORT_DECLINE" and chatType == "WHISPER" then
        local reason = parts[3] or "Unavailable"
        if ns.State.outgoingRequest and ns.State.outgoingRequest.targetName == fullSender then
            ns.State.outgoingRequest = nil
        end
        ns:Print(Compat.ShortPlayerName(fullSender) .. " declined your teleport request (" .. tostring(reason) .. ").")
        ns:Fire("STATE_CHANGED")
    elseif msgType == "PORT_CANCEL" and chatType == "WHISPER" then
        ns.State:RemoveIncomingRequest(fullSender)
    end
end
