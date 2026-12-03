-- luacheck: no self
-- luacheck: read globals InCombatLockdown IsResting UnitClass UnitLevel UnitName time

local _, ns = ...
local Compat = ns.Compat

local State = {}
ns.State = State

State.localPlayer = {
    fullName = "",
    shortName = "",
    classToken = "UNKNOWN",
    level = 1,
    zone = "Unknown",
    subzone = "",
    isResting = false,
    inSleepingBag = false,
    inCombat = false,
    isHosting = false,
    autoInvite = false,
    hostNote = "",
    scrollCount = 0,
}

State.peers = {}            -- [fullName] = peerTable
State.requests = {}         -- [fullName] = requestTable
State.myRequest = nil       -- { destination, note, timestamp }
State.incomingQueue = {}    -- array of { sender, shortName, fromZone, note, timestamp, blockedAutoInvite }
State.outgoingRequest = nil -- { targetName, targetShortName, timestamp }
State.activeSession = nil   -- { hostName, hostShortName, hostZone, hostSubzone, hostResting, inParty, partyUnit }

function State:Init()
    local lp = self.localPlayer
    lp.autoInvite = ns.db and ns.db.autoInvite or false
    lp.hostNote = ns.db and ns.db.hostNote or ""
    self:RefreshLocalPlayer()
end

function State:RefreshScrollCount()
    self.localPlayer.scrollCount = Compat.GetItemCount(ns.SCROLL_ITEM_ID)
    return self.localPlayer.scrollCount
end

function State:RefreshLocalPlayer()
    local lp = self.localPlayer
    local prevZone = lp.zone
    local prevSubzone = lp.subzone
    local prevResting = lp.isResting
    local prevSleepingBag = lp.inSleepingBag
    local prevCombat = lp.inCombat
    local prevHosting = lp.isHosting

    local zone, subzone = Compat.GetPlayerLocation()
    local rawResting = (IsResting and IsResting()) and true or false
    local inSleepingBag = Compat.HasSleepingBagAura and Compat.HasSleepingBagAura() or false
    -- Cozy Sleeping Bag (aura 1331671) grants IsResting() but does NOT qualify for Scroll of Liminal Passage
    local resting = rawResting and (not inSleepingBag)
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local level = (UnitLevel and UnitLevel("player")) or lp.level or 1

    lp.fullName = ns.playerFullName or Compat.NormalizePlayerName(UnitName("player") or "Unknown")
    lp.shortName = ns.playerShortName or (UnitName("player") or "Unknown")
    lp.classToken = ns.playerClass or select(2, UnitClass("player")) or "UNKNOWN"
    lp.level = level
    lp.zone = zone
    lp.subzone = subzone
    lp.isResting = resting
    lp.inSleepingBag = inSleepingBag
    lp.inCombat = inCombat
    lp.scrollCount = Compat.GetItemCount(ns.SCROLL_ITEM_ID)

    -- Optional auto-host when entering a rested zone
    if ns.db and ns.db.autoHostWhenResting then
        if resting and not prevResting and not lp.isHosting then
            lp.isHosting = true
        end
    end

    -- Keep self present in peer directory
    if lp.fullName ~= "" then
        self.peers[lp.fullName] = {
            fullName = lp.fullName,
            shortName = lp.shortName,
            classToken = lp.classToken,
            level = lp.level,
            zone = lp.zone,
            subzone = lp.subzone,
            isResting = lp.isResting,
            inCombat = lp.inCombat,
            isHosting = lp.isHosting,
            autoInvite = lp.autoInvite,
            note = lp.hostNote,
            lastSeen = time(),
            isSelf = true,
        }
    end

    self:UpdateActiveSessionPartyStatus()

    return (prevZone ~= lp.zone)
        or (prevSubzone ~= lp.subzone)
        or (prevResting ~= lp.isResting)
        or (prevSleepingBag ~= lp.inSleepingBag)
        or (prevCombat ~= lp.inCombat)
        or (prevHosting ~= lp.isHosting)
end

function State:SetHosting(enabled)
    enabled = enabled and true or false
    self.localPlayer.isHosting = enabled
    self:RefreshLocalPlayer()
    if ns.Comms then
        ns.Comms:BroadcastHeartbeat(true)
    end
    ns:Fire("STATE_CHANGED")
end

function State:SetAutoInvite(enabled)
    enabled = enabled and true or false
    self.localPlayer.autoInvite = enabled
    if ns.db then
        ns.db.autoInvite = enabled
    end
    self:RefreshLocalPlayer()
    if ns.Comms then
        ns.Comms:BroadcastHeartbeat(true)
    end
    ns:Fire("STATE_CHANGED")
end

function State:SetHostNote(note)
    local clean = Compat.SanitizeField(note or "", 48)
    self.localPlayer.hostNote = clean
    if ns.db then
        ns.db.hostNote = clean
    end
    self:RefreshLocalPlayer()
    if ns.Comms then
        ns.Comms:BroadcastHeartbeat(true)
    end
    ns:Fire("STATE_CHANGED")
end

function State:IsHostReady(peer)
    if not peer then
        return false
    end
    return peer.isHosting and peer.isResting and (not peer.inCombat)
end

function State:GetPeerStatusInfo(peer)
    if not peer then
        return "Online", 0.65, 0.65, 0.65, 4
    end
    if peer.isHosting then
        if peer.inCombat then
            return "Busy (Combat)", 0.95, 0.45, 0.35, 3
        elseif peer.isResting then
            if peer.autoInvite then
                return "Ready (Auto-Inv)", 0.25, 0.90, 0.85, 1
            else
                return "Ready / Resting", 0.30, 0.90, 0.35, 2
            end
        else
            return "Host (Not Resting)", 0.95, 0.72, 0.25, 3
        end
    end
    if peer.isResting then
        return "Online (Resting)", 0.70, 0.75, 0.80, 4
    end
    return "Online", 0.55, 0.58, 0.62, 5
end

function State:UpsertPeer(data)
    if not data or not data.fullName or data.fullName == "" then
        return
    end
    local fullName = Compat.NormalizePlayerName(data.fullName)
    local isSelf = (fullName == self.localPlayer.fullName)

    self.peers[fullName] = {
        fullName = fullName,
        shortName = Compat.ShortPlayerName(fullName),
        classToken = data.classToken or "UNKNOWN",
        level = tonumber(data.level) or 0,
        zone = data.zone or "Unknown",
        subzone = data.subzone or "",
        isResting = data.isResting and true or false,
        inCombat = data.inCombat and true or false,
        isHosting = data.isHosting and true or false,
        autoInvite = data.autoInvite and true or false,
        note = data.note or "",
        lastSeen = data.lastSeen or time(),
        isSelf = isSelf,
    }

    -- Keep active session host info synchronized if we have one
    if self.activeSession and self.activeSession.hostName == fullName then
        self.activeSession.hostZone = data.zone or self.activeSession.hostZone
        self.activeSession.hostSubzone = data.subzone or self.activeSession.hostSubzone
        self.activeSession.hostResting = data.isResting and true or false
    end

    ns:Fire("STATE_CHANGED")
end

function State:RemovePeer(fullName)
    if not fullName then
        return
    end
    local key = Compat.NormalizePlayerName(fullName)
    if key == self.localPlayer.fullName then
        return
    end
    local changed = false
    if self.peers[key] then
        self.peers[key] = nil
        changed = true
    end
    if self.requests[key] then
        self.requests[key] = nil
        changed = true
    end
    if changed then
        ns:Fire("STATE_CHANGED")
    end
end

function State:UpsertRequest(data)
    if not data or not data.fullName or data.fullName == "" then
        return
    end
    local fullName = Compat.NormalizePlayerName(data.fullName)
    local existing = self.requests[fullName]
    local now = time()

    self.requests[fullName] = {
        fullName = fullName,
        shortName = Compat.ShortPlayerName(fullName),
        classToken = data.classToken or (self.peers[fullName] and self.peers[fullName].classToken) or "MAGE",
        destination = data.destination or "Any",
        note = data.note or "",
        timestamp = existing and existing.timestamp or now,
        lastSeen = now,
        isSelf = (fullName == self.localPlayer.fullName),
    }
    ns:Fire("STATE_CHANGED")
end

function State:RemoveRequest(fullName)
    if not fullName then
        return
    end
    local key = Compat.NormalizePlayerName(fullName)
    if self.requests[key] then
        self.requests[key] = nil
        ns:Fire("STATE_CHANGED")
    end
end

function State:SetMyRequest(destination, note)
    if not ns.isMage then
        ns:Print("Only Mages can post teleport requests.")
        return false
    end
    local cleanDest = Compat.SanitizeField(destination or "", 48)
    if cleanDest == "" then
        ns:Print("Please enter a destination zone, city, or inn.")
        return false
    end
    local cleanNote = Compat.SanitizeField(note or "", 48)
    local now = time()

    self.myRequest = {
        destination = cleanDest,
        note = cleanNote,
        timestamp = now,
    }

    self:UpsertRequest({
        fullName = self.localPlayer.fullName,
        classToken = self.localPlayer.classToken,
        destination = cleanDest,
        note = cleanNote,
        timestamp = now,
    })

    if ns.Comms then
        ns.Comms:BroadcastRequest(cleanDest, cleanNote, true)
    end
    return true
end

function State:ClearMyRequest(silent)
    if not self.myRequest then
        return
    end
    self.myRequest = nil
    self:RemoveRequest(self.localPlayer.fullName)
    if not silent and ns.Comms then
        ns.Comms:BroadcastRequestCancel()
    end
    ns:Fire("STATE_CHANGED")
end

-------------------------------------------------------------------------------
-- Incoming 1-on-1 Port Requests (for Hosts of any class)
-------------------------------------------------------------------------------
function State:AddIncomingRequest(req)
    if not req or not req.sender then
        return
    end
    local sender = Compat.NormalizePlayerName(req.sender)
    -- Replace any existing request from the same sender
    for i = #self.incomingQueue, 1, -1 do
        if self.incomingQueue[i].sender == sender then
            table.remove(self.incomingQueue, i)
        end
    end
    table.insert(self.incomingQueue, {
        sender = sender,
        shortName = Compat.ShortPlayerName(sender),
        fromZone = req.fromZone or "Unknown",
        note = req.note or "",
        timestamp = time(),
        blockedAutoInvite = req.blockedAutoInvite and true or false,
    })
    ns:Fire("INCOMING_REQUEST_CHANGED")
end

function State:RemoveIncomingRequest(sender)
    if not sender then
        return
    end
    local key = Compat.NormalizePlayerName(sender)
    for i = #self.incomingQueue, 1, -1 do
        if self.incomingQueue[i].sender == key then
            table.remove(self.incomingQueue, i)
        end
    end
    ns:Fire("INCOMING_REQUEST_CHANGED")
end

function State:GetNextIncomingRequest()
    return self.incomingQueue[1]
end

-------------------------------------------------------------------------------
-- Active Teleport Session (for Mages)
-------------------------------------------------------------------------------
function State:SetActiveSession(session)
    if not ns.isMage then
        return
    end
    local hostName = Compat.NormalizePlayerName(session.hostName)
    local partyUnit = Compat.FindPartyUnitByName(hostName)
    self.activeSession = {
        hostName = hostName,
        hostShortName = Compat.ShortPlayerName(hostName),
        hostZone = session.hostZone or "Unknown",
        hostSubzone = session.hostSubzone or "",
        hostResting = session.hostResting and true or false,
        autoInvited = session.autoInvited and true or false,
        inParty = (partyUnit ~= nil),
        partyUnit = partyUnit,
        timestamp = time(),
    }
    -- Clear pending outgoing request once we have a live offer
    if self.outgoingRequest and self.outgoingRequest.targetName == hostName then
        self.outgoingRequest = nil
    end
    ns:Fire("SESSION_CHANGED")
    ns:Fire("STATE_CHANGED")
end

function State:ClearActiveSession()
    if not self.activeSession then
        return
    end
    self.activeSession = nil
    ns:Fire("SESSION_CHANGED")
    ns:Fire("STATE_CHANGED")
end

function State:UpdateActiveSessionPartyStatus()
    if not self.activeSession then
        return
    end
    local unit = Compat.FindPartyUnitByName(self.activeSession.hostName)
    local wasInParty = self.activeSession.inParty
    local prevUnit = self.activeSession.partyUnit
    self.activeSession.inParty = (unit ~= nil)
    self.activeSession.partyUnit = unit
    if wasInParty ~= self.activeSession.inParty or prevUnit ~= unit then
        ns:Fire("SESSION_CHANGED")
    end
end

-------------------------------------------------------------------------------
-- Stale Entry Pruning
-------------------------------------------------------------------------------
function State:PruneStale(now)
    now = now or time()
    local changed = false

    for key, peer in pairs(self.peers) do
        if not peer.isSelf and (now - (peer.lastSeen or 0)) > ns.PEER_TIMEOUT_SECONDS then
            self.peers[key] = nil
            changed = true
        end
    end

    for key, req in pairs(self.requests) do
        if not req.isSelf and (now - (req.lastSeen or 0)) > ns.REQUEST_TIMEOUT_SECONDS then
            self.requests[key] = nil
            changed = true
        end
    end

    local incomingChanged = false
    for i = #self.incomingQueue, 1, -1 do
        if (now - (self.incomingQueue[i].timestamp or 0)) > ns.INCOMING_TIMEOUT_SECONDS then
            table.remove(self.incomingQueue, i)
            incomingChanged = true
        end
    end
    if incomingChanged then
        ns:Fire("INCOMING_REQUEST_CHANGED")
        changed = true
    end

    if self.outgoingRequest and (now - self.outgoingRequest.timestamp) > 60 then
        self.outgoingRequest = nil
        changed = true
    end

    return changed
end

-------------------------------------------------------------------------------
-- Query & Sorting Helpers
-------------------------------------------------------------------------------
function State:GetFilteredPeers(searchText, hostsOnly, magesOnly)
    local results = {}
    local needle = string.lower(Compat.SanitizeField(searchText or "", 64))

    for _, peer in pairs(self.peers) do
        local include = true
        if hostsOnly and not peer.isHosting then
            include = false
        end
        if include and magesOnly and peer.classToken ~= "MAGE" then
            include = false
        end
        if include and needle ~= "" then
            local haystack = string.lower(table.concat({
                peer.shortName or "",
                peer.zone or "",
                peer.subzone or "",
                peer.note or "",
                peer.classToken or "",
            }, " "))
            if not string.find(haystack, needle, 1, true) then
                include = false
            end
        end
        if include then
            table.insert(results, peer)
        end
    end

    table.sort(results, function(a, b)
        local _, _, _, _, rankA = self:GetPeerStatusInfo(a)
        local _, _, _, _, rankB = self:GetPeerStatusInfo(b)
        if rankA ~= rankB then
            return rankA < rankB
        end
        return (a.shortName or "") < (b.shortName or "")
    end)

    return results
end

function State:GetSortedRequests()
    local results = {}
    for _, req in pairs(self.requests) do
        table.insert(results, req)
    end
    table.sort(results, function(a, b)
        if (a.timestamp or 0) ~= (b.timestamp or 0) then
            return (a.timestamp or 0) > (b.timestamp or 0)
        end
        return (a.shortName or "") < (b.shortName or "")
    end)
    return results
end

function State:GetCounts()
    local totalPeers = 0
    local readyHosts = 0
    local openRequests = 0

    for _, peer in pairs(self.peers) do
        totalPeers = totalPeers + 1
        if self:IsHostReady(peer) then
            readyHosts = readyHosts + 1
        end
    end

    for _ in pairs(self.requests) do
        openRequests = openRequests + 1
    end

    return {
        totalPeers = totalPeers,
        readyHosts = readyHosts,
        openRequests = openRequests,
    }
end
