-- Automated unit & integration test suite for MageTunnel (WoW Forever)
-- Run with:
--   luajit tests/run_tests.lua   (recommended: Lua 5.1 semantics matching WoW)
--   lua tests/run_tests.lua      (also works under Lua 5.4/5.5)

package.path = "./tests/?.lua;" .. package.path
local MockWoW = require("wow_mock")

local passed = 0
local failed = 0

local function assertEq(actual, expected, msg)
    if actual ~= expected then
        local err = string.format(
            "%s: expected %s, got %s",
            msg or "assertEq failed",
            tostring(expected),
            tostring(actual)
        )
        error(err, 2)
    end
end

local function assertTrue(val, msg)
    if not val then
        error(msg or "Expected truthy value", 2)
    end
end

local function assertFalse(val, msg)
    if val then
        error(msg or "Expected falsy value", 2)
    end
end

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("  [PASS] " .. name)
    else
        failed = failed + 1
        print("  [FAIL] " .. name .. "\n         " .. tostring(err))
    end
end

print("Running MageTunnel Automated Test Suite...\n")

-------------------------------------------------------------------------------
-- 1. Core, Constants, Compatibility & Scroll ID 213548
-------------------------------------------------------------------------------
test("Boot, constants, scroll ID 213548, and SavedVariables defaults", function()
    local client = MockWoW.new({ name = "Jaina", classToken = "MAGE", scrollCount = 7 })
    local ns = client:loadAddon(".")

    assertEq(ns.SCROLL_ITEM_ID, 213548, "Scroll Item ID")
    assertEq(ns.isMage, true, "Mage detection")
    assertEq(ns.State.localPlayer.scrollCount, 7, "Initial scroll count")
    assertTrue(client.state.registeredPrefixes["MAGETUNNEL"], "Prefix registered")
    assertEq(ns.Comms:GetChannelId(), 4, "Joined MageTunnel channel")
    assertTrue(client.state.hiddenChannels["MageTunnel"], "Channel hidden by default")

    -- Bag update refreshes scroll count
    client.state.scrollCount = 3
    client:fireEvent("BAG_UPDATE_DELAYED")
    assertEq(ns.State.localPlayer.scrollCount, 3, "Updated scroll count")
    assertEq(ns.UI.header.scrollBtn.label:GetText(), "Use Scroll (3)", "Header scroll button label")
end)

test("Compat sanitization strips pipes/newlines and truncates safely", function()
    local client = MockWoW.new({ name = "Jaina", classToken = "MAGE" })
    local ns = client:loadAddon(".")

    local clean = ns.Compat.SanitizeField("  Booty|Bay\nFree\r\tPort  ", 20)
    assertEq(clean, "Booty Bay Free Port", "Sanitized field")
    assertEq(ns.Compat.FormatAge(2), "now", "Age < 5s")
    assertEq(ns.Compat.FormatAge(42), "42s", "Age in seconds")
    assertEq(ns.Compat.FormatAge(125), "2m", "Age in minutes")
end)

-------------------------------------------------------------------------------
-- 2. Class Locking: All Classes Can Host, Only Mages Can Teleport
-------------------------------------------------------------------------------
test("Non-Mage client locks teleport actions while allowing Host Mode & Offer Port", function()
    local war = MockWoW.new({
        name = "Grom",
        classToken = "WARRIOR",
        zone = "Tanaris",
        subzone = "Gadgetzan",
        isResting = true,
    })
    local ns = war:loadAddon(".")

    assertFalse(ns.isMage, "Warrior should not be Mage")
    assertEq(ns.UI.header.scrollBtn:IsEnabled(), false, "Header scroll button locked for Warrior")
    assertEq(ns.UI.header.scrollBtn:GetAttribute("item"), nil, "Header scroll button has no item attribute for Warrior")
    assertEq(ns.UI.header.scrollBtn.label:GetText(), "Scroll: Mage Only", "Header scroll label")

    -- Tab 2 composer locked for non-Mage
    ns.UI:SelectTab(2)
    assertEq(ns.UI.postReqBtn:IsEnabled(), false, "Post Request locked for Warrior")
    assertEq(ns.UI.reqDestBox:IsEnabled(), false, "Destination input locked for Warrior")
    assertTrue(ns.UI.nonMageComposerBanner:IsShown(), "Non-Mage banner visible")

    -- Defensively blocked at State & Comms layers too
    assertFalse(ns.State:SetMyRequest("Booty Bay", ""), "State:SetMyRequest rejected for non-Mage")
    assertFalse(ns.Comms:SendPortRequest("Jaina-ForeverRealm", ""), "Comms:SendPortRequest rejected for non-Mage")

    -- Add another online peer and confirm Tab 1 Request Port is locked while Whisper works
    ns.State:UpsertPeer({
        fullName = "Thrall-ForeverRealm",
        classToken = "SHAMAN",
        zone = "Stranglethorn Vale",
        subzone = "Booty Bay",
        isResting = true,
        isHosting = true,
        autoInvite = true,
    })
    ns.UI:SelectTab(1)
    local row = ns.UI.peerRows[1]
    assertTrue(row ~= nil, "Peer row created")
    assertEq(row.reqBtn:IsEnabled(), false, "Request Port button locked for Warrior")
    assertEq(row.reqBtn.label:GetText(), "Mage Only", "Request Port shows Mage Only")
    assertEq(row.whisperBtn:IsEnabled(), true, "Whisper button still enabled for Warrior")

    -- Non-Mage CAN toggle Hosting and Auto-Invite
    ns.UI.header.hostCB:SimulateClick()
    assertTrue(ns.State.localPlayer.isHosting, "Warrior can enable Host Mode")
    ns.UI.header.autoInvCB:SimulateClick()
    assertTrue(ns.State.localPlayer.autoInvite, "Warrior can enable Auto-Invite")
end)

-------------------------------------------------------------------------------
-- 3. End-to-End Two-Client Flow: Discovery, Manual Request, Accept & Secure Scroll
-------------------------------------------------------------------------------
test("Two-client flow: Mage discovers Non-Mage host, requests port, joins party, casts Scroll 213548", function()
    local mage = MockWoW.new({
        name = "Khadgar",
        classToken = "MAGE",
        zone = "Stormwind City",
        subzone = "Trade District",
        isResting = true,
        scrollCount = 4,
    })
    local host = MockWoW.new({
        name = "Uther",
        classToken = "PALADIN",
        zone = "Tanaris",
        subzone = "Gadgetzan",
        isResting = true,
        scrollCount = 0,
    })

    local mageNS = mage:loadAddon(".")
    local hostNS = host:loadAddon(".")

    -- Host enables hosting + note (manual invite mode)
    hostNS.State:SetHostNote("Free Gadgetzan port")
    hostNS.State:SetHosting(true)

    -- Advance time to flush throttled broadcast queues & deliver channel messages
    host:advanceTime(3)
    mage:advanceTime(3)
    MockWoW.deliverMessages({ host, mage })

    -- Mage sees Paladin host in Tab 1 as Ready / Resting
    local peers = mageNS.State:GetFilteredPeers("Gadgetzan", true, false)
    assertEq(#peers, 1, "Mage finds 1 Gadgetzan host")
    assertEq(peers[1].shortName, "Uther", "Host name matches")
    assertEq(peers[1].classToken, "PALADIN", "Host class matches")
    assertTrue(mageNS.State:IsHostReady(peers[1]), "Host is marked ready")

    -- Mage clicks Request Port on Uther
    mageNS.UI:SelectTab(1)
    local utherRow = nil
    for i = 1, #mageNS.UI.peerRows do
        local r = mageNS.UI.peerRows[i]
        if r:IsShown() and string.find(r.nameText:GetText(), "Uther", 1, true) then
            utherRow = r
            break
        end
    end
    assertTrue(utherRow ~= nil, "Found Uther row in Mage UI")
    assertTrue(utherRow.reqBtn:IsEnabled(), "Mage can click Request Port")
    utherRow.reqBtn:SimulateClick()

    mage:advanceTime(1)
    MockWoW.deliverMessages({ mage, host })

    -- Host receives incoming 1-click popup
    assertTrue(hostNS.UI.incomingPopup:IsShown(), "Host sees incoming request popup")
    assertEq(#hostNS.State.incomingQueue, 1, "Incoming queue has 1 request")

    -- Host clicks Accept & Invite (hardware click)
    hostNS.UI.incomingPopup.acceptBtn:SimulateClick()
    assertEq(#host.state.invitedUnits, 1, "Host invited Mage")
    assertEq(host.state.invitedUnits[1], "Khadgar-ForeverRealm", "Invited target is Khadgar")
    assertFalse(hostNS.UI.incomingPopup:IsShown(), "Popup closed after accept")

    host:advanceTime(1)
    MockWoW.deliverMessages({ host, mage })

    -- Mage receives Active Session Banner
    assertTrue(mageNS.State.activeSession ~= nil, "Mage has active session")
    assertTrue(mageNS.UI.sessionBanner:IsShown(), "Active session banner visible")
    assertEq(mageNS.UI.sessionBanner.scrollBtn:GetAttribute("item"), "item:213548", "Session button uses item:213548")
    assertEq(mageNS.UI.sessionBanner.scrollBtn:GetAttribute("unit"), nil, "No party unit before accepting invite")

    -- Mage accepts party invite (GROUP_ROSTER_UPDATE)
    mage.state.inGroup = true
    mage.state.groupMembers = 2
    mage.state.partyUnits = { party1 = { name = "Uther", realm = "ForeverRealm" } }
    mage:fireEvent("GROUP_ROSTER_UPDATE")

    assertTrue(mageNS.State.activeSession.inParty, "Session detected Mage joined host party")
    assertEq(mageNS.State.activeSession.partyUnit, "party1", "Session resolved host party unit")
    assertEq(mageNS.UI.sessionBanner.scrollBtn:GetAttribute("unit"), "party1", "Secure button targets party1")
    assertEq(mageNS.UI.header.scrollBtn:GetAttribute("unit"), "party1", "Header secure button targets party1")
end)

-------------------------------------------------------------------------------
-- 4. Host Auto-Invite (Normal + ADDON_ACTION_BLOCKED Client Protection Fallback)
-------------------------------------------------------------------------------
test("Host Auto-Invite automatically invites Mage when permitted", function()
    local mage = MockWoW.new({ name = "Medivh", classToken = "MAGE", isResting = true })
    local host = MockWoW.new({
        name = "Baine",
        classToken = "WARRIOR",
        zone = "Winterspring",
        subzone = "Everlook",
        isResting = true,
    })

    local mageNS = mage:loadAddon(".")
    local hostNS = host:loadAddon(".")

    hostNS.State:SetHosting(true)
    hostNS.State:SetAutoInvite(true)

    mageNS.Comms:SendPortRequest("Baine-ForeverRealm", "Need Everlook!")
    mage:advanceTime(1)
    MockWoW.deliverMessages({ mage, host })

    -- Host auto-invited without showing manual popup
    assertEq(#host.state.invitedUnits, 1, "Auto-invite sent")
    assertEq(host.state.invitedUnits[1], "Medivh-ForeverRealm", "Auto-invited Medivh")
    assertFalse(hostNS.UI.incomingPopup:IsShown(), "No manual popup needed when auto-invite succeeds")

    host:advanceTime(1)
    MockWoW.deliverMessages({ host, mage })
    assertTrue(mageNS.State.activeSession ~= nil, "Mage received PORT_OFFER from auto-invite")
    assertTrue(mageNS.State.activeSession.autoInvited, "Session marked autoInvited")
end)

test("Host Auto-Invite falls back to 1-click popup on ADDON_ACTION_BLOCKED", function()
    local mage = MockWoW.new({ name = "Medivh", classToken = "MAGE", isResting = true })
    local host = MockWoW.new({
        name = "Baine",
        classToken = "WARRIOR",
        zone = "Winterspring",
        subzone = "Everlook",
        isResting = true,
        blockNonClickInvite = true, -- Simulate strict client hardware-event protection
    })

    local mageNS = mage:loadAddon(".")
    local hostNS = host:loadAddon(".")

    hostNS.State:SetHosting(true)
    hostNS.State:SetAutoInvite(true)

    mageNS.Comms:SendPortRequest("Baine-ForeverRealm", "")
    mage:advanceTime(1)
    MockWoW.deliverMessages({ mage, host })

    -- Invite was blocked -> fallback popup must appear with blockedAutoInvite flag!
    assertEq(#host.state.invitedUnits, 0, "Non-click invite was blocked by mock client")
    assertTrue(hostNS.UI.incomingPopup:IsShown(), "Fallback 1-click popup shown")
    assertTrue(hostNS.State.incomingQueue[1].blockedAutoInvite, "Flagged as blockedAutoInvite")

    -- Clicking Accept & Invite IS a hardware event, so it succeeds!
    hostNS.UI.incomingPopup.acceptBtn:SimulateClick()
    assertEq(#host.state.invitedUnits, 1, "Manual hardware click invite succeeded")
end)

-------------------------------------------------------------------------------
-- 5. Open Teleport Requests (Tab 2)
-------------------------------------------------------------------------------
test("Tab 2 Open Requests: Mage posts request, Non-Mage host offers port & invites", function()
    local mage = MockWoW.new({ name = "Aegwynn", classToken = "MAGE", isResting = true })
    local host = MockWoW.new({
        name = "Malfurion",
        classToken = "DRUID",
        zone = "Silithus",
        subzone = "Cenarion Hold",
        isResting = true,
    })

    local mageNS = mage:loadAddon(".")
    local hostNS = host:loadAddon(".")

    -- Mage posts request
    mageNS.UI:SelectTab(2)
    mageNS.UI.reqDestBox:SetText("Cenarion Hold")
    mageNS.UI.reqNoteBox:SetText("Tipping 5g")
    mageNS.UI.postReqBtn:SimulateClick()

    mage:advanceTime(2)
    MockWoW.deliverMessages({ mage, host })

    -- Druid sees open request and clicks Offer Port & Invite
    hostNS.UI:SelectTab(2)
    local reqs = hostNS.State:GetSortedRequests()
    assertEq(#reqs, 1, "Druid sees 1 open request")
    assertEq(reqs[1].destination, "Cenarion Hold", "Destination matches")
    assertEq(reqs[1].note, "Tipping 5g", "Note matches")

    local row = hostNS.UI.requestRows[1]
    assertTrue(row.offerBtn:IsEnabled(), "Druid can click Offer Port & Invite")
    row.offerBtn:SimulateClick()

    assertEq(#host.state.invitedUnits, 1, "Druid invited Mage")
    assertEq(host.state.invitedUnits[1], "Aegwynn-ForeverRealm", "Invited Aegwynn")

    host:advanceTime(1)
    MockWoW.deliverMessages({ host, mage })
    assertTrue(mageNS.State.activeSession ~= nil, "Mage received port offer from Druid")
end)

-------------------------------------------------------------------------------
-- 6. Combat Lockdown Safety & Stale Pruning
-------------------------------------------------------------------------------
test("Combat lockdown prevents secure button mutation and defers until combat ends", function()
    local mage = MockWoW.new({ name = "Rhonin", classToken = "MAGE", isResting = true, scrollCount = 2 })
    local ns = mage:loadAddon(".")

    -- Enter combat; mock throws if any SecureActionButtonTemplate has SetAttribute/SetEnabled called!
    mage.state.inCombat = true
    mage:fireEvent("PLAYER_REGEN_DISABLED")
    mage.state.scrollCount = 1
    mage:fireEvent("BAG_UPDATE_DELAYED")

    assertTrue(ns.UI.pendingSecureRefresh, "Secure refresh deferred during combat")

    -- Leave combat -> deferred refresh flushes cleanly
    mage.state.inCombat = false
    mage:fireEvent("PLAYER_REGEN_ENABLED")
    assertFalse(ns.UI.pendingSecureRefresh, "Deferred refresh flushed after combat")
    assertEq(ns.UI.header.scrollBtn.label:GetText(), "Use Scroll (1)", "Scroll button updated after combat")
end)

test("Stale peers and requests are pruned after timeout, while self stays present", function()
    local client = MockWoW.new({ name = "Antonidas", classToken = "MAGE" })
    local ns = client:loadAddon(".")

    ns.State:UpsertPeer({
        fullName = "OldHost-ForeverRealm",
        classToken = "PRIEST",
        zone = "Booty Bay",
        isResting = true,
        isHosting = true,
        lastSeen = client.state.now - 130,
    })
    ns.State:UpsertRequest({
        fullName = "OldMage-ForeverRealm",
        classToken = "MAGE",
        destination = "Kargath",
    })
    ns.State.requests["OldMage-ForeverRealm"].lastSeen = client.state.now - 310

    local changed = ns.State:PruneStale(client.state.now)
    assertTrue(changed, "PruneStale reported changes")
    assertEq(ns.State.peers["OldHost-ForeverRealm"], nil, "Stale peer removed")
    assertEq(ns.State.requests["OldMage-ForeverRealm"], nil, "Stale request removed")
    assertTrue(ns.State.peers["Antonidas-ForeverRealm"] ~= nil, "Local player retained")
end)

-------------------------------------------------------------------------------
-- 7. Minimap Button & Slash Commands
-------------------------------------------------------------------------------
test("Minimap clicks and slash commands toggle window and Host Mode", function()
    local client = MockWoW.new({ name = "KelThuzad", classToken = "MAGE", isResting = true })
    local ns = client:loadAddon(".")

    assertFalse(ns.UI:IsShown(), "Main window starts hidden")
    ns.Minimap.button:SimulateClick("LeftButton")
    assertTrue(ns.UI:IsShown(), "Left-click opens main window")

    assertFalse(ns.State.localPlayer.isHosting, "Hosting starts off")
    ns.Minimap.button:SimulateClick("RightButton")
    assertTrue(ns.State.localPlayer.isHosting, "Right-click enables Host Mode")

    assertEq(client.env.SLASH_MAGETUNNEL1, "/magetunnel", "Primary slash command")
    assertEq(client.env.SLASH_MAGETUNNEL2, "/mtunnel", "Short slash command avoids built-in /mt")

    client.env.SlashCmdList["MAGETUNNEL"]("host")
    assertFalse(ns.State.localPlayer.isHosting, "/mtunnel host toggles Host Mode off")

    client.env.SlashCmdList["MAGETUNNEL"]("autoinvite")
    assertTrue(ns.State.localPlayer.autoInvite, "/mtunnel autoinvite toggles Auto-Invite on")
end)

-------------------------------------------------------------------------------
-- 8. Cozy Sleeping Bag (Aura 1331671) vs Inn / Capital City Resting
-------------------------------------------------------------------------------
test("Cozy Sleeping Bag aura 1331671 is excluded from Scroll rest while Well-Rested 429959 is allowed", function()
    local host = MockWoW.new({
        name = "Rexxar",
        classToken = "HUNTER",
        zone = "Feralas",
        subzone = "Dire Maul Road",
        isResting = false,
    })
    local mage = MockWoW.new({
        name = "Jaina",
        classToken = "MAGE",
        isResting = true,
    })

    local hostNS = host:loadAddon(".")
    local mageNS = mage:loadAddon(".")

    -- Enable autoHostWhenResting to ensure sleeping bag does NOT auto-trigger Host Mode
    hostNS.db.autoHostWhenResting = true

    -- Lie down in Cozy Sleeping Bag: IsResting() becomes true, aura 1331671 "Resting" appears
    host.state.isResting = true
    host.state.auras = {
        { spellId = 1331671, name = "Resting" },
        { spellId = 429959, name = "Well-Rested" },
    }
    host:fireEvent("UNIT_AURA", "player")
    host:fireEvent("PLAYER_UPDATE_RESTING")

    assertTrue(hostNS.State.localPlayer.inSleepingBag, "Detected Cozy Sleeping Bag aura 1331671")
    assertFalse(hostNS.State.localPlayer.isResting, "Sleeping bag does not count as eligible rest")
    assertFalse(hostNS.State.localPlayer.isHosting, "Sleeping bag does not trigger autoHostWhenResting")
    assertTrue(
        string.find(hostNS.UI.header.restBadge:GetText(), "Sleeping Bag", 1, true) ~= nil,
        "UI shows Sleeping Bag badge"
    )

    -- Even if Host Mode + Auto-Invite are manually enabled, sleeping bag host is NOT ready and does NOT auto-invite
    hostNS.State:SetHosting(true)
    hostNS.State:SetAutoInvite(true)
    assertFalse(hostNS.State:IsHostReady(hostNS.State.localPlayer), "Sleeping bag host is not Ready")

    mageNS.Comms:SendPortRequest("Rexxar-ForeverRealm", "")
    mage:advanceTime(1)
    MockWoW.deliverMessages({ mage, host })
    assertEq(#host.state.invitedUnits, 0, "Auto-invite does not fire while resting in Cozy Sleeping Bag")

    -- Stand up and walk into an inn: aura 1331671 drops, lingering 429959 Well-Rested stays, IsResting() is true
    host.state.zone = "Feralas"
    host.state.subzone = "Camp Mojache"
    host.state.isResting = true
    host.state.auras = {
        { spellId = 429959, name = "Well-Rested" },
    }
    host:fireEvent("UNIT_AURA", "player")

    assertFalse(hostNS.State.localPlayer.inSleepingBag, "No longer in Cozy Sleeping Bag")
    assertTrue(hostNS.State.localPlayer.isResting, "Inn rest counts even with lingering Well-Rested 429959 buff")
    assertTrue(hostNS.State:IsHostReady(hostNS.State.localPlayer), "Host is now Ready inside inn")
    assertTrue(
        string.find(hostNS.UI.header.restBadge:GetText(), "[Resting]", 1, true) ~= nil,
        "UI shows [Resting] badge inside inn"
    )
end)

-------------------------------------------------------------------------------
-- 9. Channel Ordering (Never Steals Channel #1; Moves After Existing Channels)
-------------------------------------------------------------------------------
test("Deferred channel join waits for General/Trade/LFG and claims next higher slot", function()
    local client = MockWoW.new({
        name = "Velen",
        classToken = "PRIEST",
        channels = {}, -- Simulate login before default channels have loaded
    })
    local ns = client:loadAddon(".", { skipInitialDelay = true })

    -- Immediately after PLAYER_LOGIN, MageTunnel has NOT claimed slot #1
    assertEq(ns.Comms:GetChannelId(), 0, "Does not steal channel #1 during login")

    -- Server populates standard channels at t=2s
    client:advanceTime(2.0)
    client.state.channels = {
        General = 1,
        Trade = 2,
        LocalDefense = 3,
        LookingForGroup = 4,
    }
    client:fireEvent("CHANNEL_UI_UPDATE")
    assertEq(ns.Comms:GetChannelId(), 0, "Still waiting for settle timer")

    -- Settle timer finishes -> MageTunnel joins at #5 (strictly after existing channels)
    client:advanceTime(4.5)
    assertEq(ns.Comms:GetChannelId(), 5, "MageTunnel joined at slot #5 after existing channels")
    assertEq(client.state.channels.General, 1, "General stays #1")
    assertEq(client.state.channels.Trade, 2, "Trade stays #2")
end)

test("If MageTunnel starts in slot #1, MoveChannelToBottom bubbles it past existing channels", function()
    local client = MockWoW.new({
        name = "Velen",
        classToken = "PRIEST",
        channels = {
            MageTunnel = 1,
            General = 2,
            Trade = 3,
            LookingForGroup = 4,
        },
    })
    local ns = client:loadAddon(".")

    -- MageTunnel bubbled to #4 while preserving General (#1), Trade (#2), LFG (#3)
    assertEq(ns.Comms:GetChannelId(), 4, "MageTunnel moved to highest channel slot #4")
    assertEq(client.state.channels.General, 1, "General shifted cleanly to #1")
    assertEq(client.state.channels.Trade, 2, "Trade shifted cleanly to #2")
    assertEq(client.state.channels.LookingForGroup, 3, "LookingForGroup shifted cleanly to #3")
end)

print(string.format("\nSummary: %d passed, %d failed.", passed, failed))
if failed > 0 then
    os.exit(1)
end
