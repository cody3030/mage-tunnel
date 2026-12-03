-- luacheck: no self
-- Lightweight World of Warcraft Forever API mock for automated unit testing.
-- Supports both LuaJIT (Lua 5.1, matching WoW's runtime) and Lua 5.4/5.5.

local MockWoW = {}

local function LoadChunkInEnv(path, env)
    if setfenv then
        -- Lua 5.1 / LuaJIT
        local chunk, err = loadfile(path)
        if not chunk then
            error("Failed to load " .. path .. ": " .. tostring(err))
        end
        setfenv(chunk, env)
        return chunk
    else
        -- Lua 5.2+
        local chunk, err = loadfile(path, "t", env)
        if not chunk then
            error("Failed to load " .. path .. ": " .. tostring(err))
        end
        return chunk
    end
end

local function CreateWidget(frameType, name, parent, templates, state)
    local isSecure = templates and string.find(templates, "SecureActionButtonTemplate", 1, true) ~= nil
    local w = {
        _type = frameType,
        _name = name,
        _parent = parent,
        _templates = templates or "",
        _isSecure = isSecure,
        _shown = true,
        _enabled = true,
        _checked = false,
        _text = "",
        _width = 100,
        _height = 24,
        _points = { { "CENTER", parent, "CENTER", 0, 0 } },
        _scripts = {},
        _attrs = {},
        _events = {},
        _focused = false,
        _children = {},
        _backdrop = nil,
    }

    local function AssertNotCombatSecure(op)
        if w._isSecure and state.inCombat then
            error(
                "COMBAT LOCKDOWN VIOLATION: " .. op .. " called on secure frame "
                    .. tostring(w._name or frameType) .. " during InCombatLockdown()!"
            )
        end
    end

    function w:SetSize(width, height) self._width = width; self._height = height end
    function w:SetWidth(width) self._width = width end
    function w:SetHeight(height) self._height = height end
    function w:GetWidth() return self._width end
    function w:GetHeight() return self._height end
    function w:SetPoint(...) table.insert(self._points, { ... }) end
    function w:GetPoint()
        local p = self._points[#self._points] or { "CENTER", nil, "CENTER", 0, 0 }
        return p[1], p[2], p[3], p[4] or 0, p[5] or 0
    end
    function w:ClearAllPoints() self._points = {} end
    function w:SetAllPoints() end
    function w:Show() self._shown = true end
    function w:Hide() self._shown = false end
    function w:SetShown(v) self._shown = v and true or false end
    function w:IsShown() return self._shown end
    function w:SetEnabled(v)
        AssertNotCombatSecure("SetEnabled")
        self._enabled = v and true or false
    end
    function w:Enable()
        AssertNotCombatSecure("Enable")
        self._enabled = true
    end
    function w:Disable()
        AssertNotCombatSecure("Disable")
        self._enabled = false
    end
    function w:IsEnabled() return self._enabled end
    function w:SetChecked(v) self._checked = v and true or false end
    function w:GetChecked() return self._checked end
    function w:SetText(t)
        self._text = tostring(t or "")
        if self._scripts["OnTextChanged"] then
            self._scripts["OnTextChanged"](self)
        end
    end
    function w:GetText() return self._text end
    function w:SetTextColor(r, g, b, a) self._textColor = { r, g, b, a } end
    function w:SetJustifyH() end
    function w:SetJustifyV() end
    function w:SetFontObject() end
    function w:SetTextInsets() end
    function w:SetMaxLetters() end
    function w:SetAutoFocus() end
    function w:HasFocus() return self._focused end
    function w:ClearFocus() self._focused = false end
    function w:SetMovable() end
    function w:SetResizable() end
    function w:SetResizeBounds() end
    function w:SetMinResize() end
    function w:SetMaxResize() end
    function w:SetClampedToScreen() end
    function w:EnableMouse() end
    function w:SetFrameStrata() end
    function w:SetFrameLevel() end
    function w:RegisterForClicks() end
    function w:RegisterForDrag() end
    function w:SetMotionScriptsWhileDisabled(v) self._motionWhileDisabled = v end
    function w:SetNormalTexture() end
    function w:SetHighlightTexture() end
    function w:SetPushedTexture() end
    function w:SetTexture(t) self._texture = t end
    function w:SetTexCoord() end
    function w:SetColorTexture(r, g, b, a) self._colorTexture = { r, g, b, a } end
    function w:SetBackdrop(bd) self._backdrop = bd end
    function w:SetBackdropColor(r, g, b, a) self._backdropColor = { r, g, b, a } end
    function w:SetBackdropBorderColor(r, g, b, a) self._backdropBorderColor = { r, g, b, a } end
    function w:SetScrollChild(child) self._scrollChild = child end
    function w:StartMoving() end
    function w:StartSizing() end
    function w:StopMovingOrSizing() end
    function w:GetCenter() return 100, 100 end
    function w:GetEffectiveScale() return 1 end
    function w:SetAttribute(k, v)
        AssertNotCombatSecure("SetAttribute(" .. tostring(k) .. ")")
        self._attrs[k] = v
    end
    function w:GetAttribute(k) return self._attrs[k] end
    function w:SetScript(ev, fn) self._scripts[ev] = fn end
    function w:GetScript(ev) return self._scripts[ev] end
    function w:RegisterEvent(ev)
        self._events[ev] = true
        table.insert(state.eventFrames, self)
    end
    function w:RegisterUnitEvent(ev, unit)
        self._events[ev] = unit or true
        table.insert(state.eventFrames, self)
    end
    function w:UnregisterEvent(ev) self._events[ev] = nil end
    function w:CreateFontString()
        return CreateWidget("FontString", nil, self, nil, state)
    end
    function w:CreateTexture()
        return CreateWidget("Texture", nil, self, nil, state)
    end
    function w:SimulateClick(mouseButton)
        if not self._enabled then
            return false
        end
        local prevHardware = state.inHardwareEvent
        state.inHardwareEvent = true
        if self._type == "CheckButton" then
            self._checked = not self._checked
        end
        local ok, err = true, nil
        if self._scripts["OnClick"] then
            ok, err = pcall(self._scripts["OnClick"], self, mouseButton or "LeftButton")
        end
        state.inHardwareEvent = prevHardware
        if not ok then
            error(err)
        end
        return true
    end

    if name then
        state.env[name] = w
    end
    return w
end

function MockWoW.new(opts)
    opts = opts or {}
    local state = {
        name = opts.name or "Jaina",
        realm = opts.realm or "ForeverRealm",
        classToken = opts.classToken or "MAGE",
        level = opts.level or 60,
        zone = opts.zone or "Stormwind City",
        subzone = opts.subzone or "Mage Quarter",
        isResting = (opts.isResting ~= nil) and opts.isResting or true,
        inCombat = opts.inCombat or false,
        scrollCount = (opts.scrollCount ~= nil) and opts.scrollCount or 5,
        inGroup = opts.inGroup or false,
        inRaid = opts.inRaid or false,
        groupMembers = opts.groupMembers or 0,
        isGroupLeader = (opts.isGroupLeader ~= nil) and opts.isGroupLeader or true,
        partyUnits = opts.partyUnits or {},
        auras = opts.auras or {},
        channels = opts.channels or { General = 1, Trade = 2, LocalDefense = 3 },
        hiddenChannels = {},
        registeredPrefixes = {},
        sentMessages = {},
        invitedUnits = {},
        chatLog = {},
        whispersOpened = {},
        soundsPlayed = 0,
        leftPartyCount = 0,
        blockNonClickInvite = opts.blockNonClickInvite or false,
        inHardwareEvent = false,
        now = opts.now or 1700000000,
        uptime = 100.0,
        eventFrames = {},
        env = {},
    }

    local env = state.env
    setmetatable(env, { __index = _G })
    env._G = env

    -- Lua 5.1 math.atan2 shim when running under Lua 5.4/5.5
    local mathShim = setmetatable({
        atan2 = math.atan2 or function(y, x) return math.atan(y, x) end,
    }, { __index = math })
    env.math = mathShim

    env.time = function() return state.now end
    env.GetTime = function() return state.uptime end
    env.BackdropTemplateMixin = {}
    env.UISpecialFrames = {}
    env.SlashCmdList = {}
    env.SOUNDKIT = { TELL_MESSAGE = 3081 }
    env.RAID_CLASS_COLORS = {
        MAGE = { r = 0.25, g = 0.78, b = 0.92 },
        WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
        PRIEST = { r = 1.0, g = 1.0, b = 1.0 },
        PALADIN = { r = 0.96, g = 0.55, b = 0.73 },
        DRUID = { r = 1.0, g = 0.49, b = 0.04 },
    }

    env.UIParent = CreateWidget("Frame", "UIParent", nil, nil, state)
    env.Minimap = CreateWidget("Frame", "Minimap", env.UIParent, nil, state)
    env.Minimap:SetSize(140, 140)
    env.GameTooltip = CreateWidget("GameTooltip", "GameTooltip", env.UIParent, nil, state)
    function env.GameTooltip:SetOwner() end
    function env.GameTooltip:ClearLines() self._lines = {} end
    function env.GameTooltip:AddLine(t) self._lines = self._lines or {}; table.insert(self._lines, t) end
    function env.GameTooltip:AddDoubleLine(l, r)
        self._lines = self._lines or {}
        table.insert(self._lines, l .. " " .. r)
    end

    env.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg)
            table.insert(state.chatLog, msg)
        end,
    }

    env.CreateFrame = function(frameType, name, parent, templates)
        return CreateWidget(frameType, name, parent, templates, state)
    end

    env.UnitClass = function() return state.classToken, state.classToken end
    env.UnitName = function(unit)
        if unit == "player" then
            return state.name, state.realm
        end
        local u = state.partyUnits[unit]
        if u then
            return u.name, u.realm
        end
        return nil
    end
    env.UnitExists = function(unit)
        if unit == "player" then return true end
        return state.partyUnits[unit] ~= nil
    end
    env.UnitLevel = function() return state.level end
    env.GetRealmName = function() return state.realm end
    env.GetNormalizedRealmName = function() return string.gsub(state.realm, "[%s%-]", "") end
    env.GetRealZoneText = function() return state.zone end
    env.GetZoneText = function() return state.zone end
    env.GetSubZoneText = function() return state.subzone end
    env.IsResting = function() return state.isResting end
    env.InCombatLockdown = function() return state.inCombat end
    env.IsInGroup = function() return state.inGroup end
    env.IsInRaid = function() return state.inRaid end
    env.GetNumGroupMembers = function() return state.groupMembers end
    env.UnitIsGroupLeader = function() return state.isGroupLeader end
    env.GetBuildInfo = function() return "1.60.1", "58001", "Dec 2 2026", 16001 end
    env.GetCursorPosition = function() return 120, 120 end

    env.PlaySound = function()
        state.soundsPlayed = state.soundsPlayed + 1
    end

    env.ChatFrame_OpenChat = function(msg)
        table.insert(state.whispersOpened, msg)
    end

    env.ChatFrame_RemoveChannel = function(_, chanName)
        state.hiddenChannels[chanName] = true
    end

    env.ChatFrame_AddChannel = function(_, chanName)
        state.hiddenChannels[chanName] = false
    end

    env.JoinTemporaryChannel = function(chanName)
        if not state.channels[chanName] then
            local used = {}
            for _, id in pairs(state.channels) do
                used[id] = true
            end
            for slot = 1, 10 do
                if not used[slot] then
                    state.channels[chanName] = slot
                    break
                end
            end
        end
    end

    env.GetChannelName = function(chanName)
        return state.channels[chanName] or 0, chanName
    end

    env.GetChannelList = function()
        local ordered = {}
        for name, id in pairs(state.channels) do
            table.insert(ordered, { id = id, name = name })
        end
        table.sort(ordered, function(a, b) return a.id < b.id end)
        local flat = {}
        for i = 1, #ordered do
            table.insert(flat, ordered[i].id)
            table.insert(flat, ordered[i].name)
            table.insert(flat, false)
        end
        local unpackFn = _G.unpack or rawget(table, "unpack")
        return unpackFn(flat)
    end

    env.C_Item = {
        GetItemCount = function(itemId)
            if itemId == 213548 then
                return state.scrollCount
            end
            return 0
        end,
        GetItemInfo = function(itemId)
            if itemId == 213548 then
                return "Scroll of Liminal Passage"
            end
            return nil
        end,
        GetItemIconByID = function()
            return 134939
        end,
    }

    env.C_UnitAuras = {
        GetPlayerAuraBySpellID = function(spellId)
            for i = 1, #state.auras do
                if state.auras[i].spellId == spellId then
                    return state.auras[i]
                end
            end
            return nil
        end,
        GetAuraDataByIndex = function(unit, index)
            if unit ~= "player" then
                return nil
            end
            return state.auras[index]
        end,
    }

    local instance = { state = state, env = env }

    function instance:fireEvent(eventName, ...)
        local seen = {}
        for i = 1, #state.eventFrames do
            local f = state.eventFrames[i]
            if not seen[f] and f._events[eventName] and f._scripts["OnEvent"] then
                seen[f] = true
                f._scripts["OnEvent"](f, eventName, ...)
            end
        end
    end

    env.C_PartyInfo = {
        InviteUnit = function(target)
            if state.blockNonClickInvite and not state.inHardwareEvent then
                -- Simulate WoW client silently blocking protected InviteUnit and firing ADDON_ACTION_BLOCKED
                instance:fireEvent("ADDON_ACTION_BLOCKED", "MageTunnel", "C_PartyInfo.InviteUnit")
                return
            end
            table.insert(state.invitedUnits, target)
        end,
        LeaveParty = function()
            state.leftPartyCount = state.leftPartyCount + 1
            state.inGroup = false
            state.groupMembers = 0
            state.partyUnits = {}
        end,
    }

    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function(prefix)
            state.registeredPrefixes[prefix] = true
            return true
        end,
        SwapChatChannelsByChannelIndex = function(idxA, idxB)
            local nameA, nameB = nil, nil
            for name, id in pairs(state.channels) do
                if id == idxA then
                    nameA = name
                elseif id == idxB then
                    nameB = name
                end
            end
            if nameA then
                state.channels[nameA] = idxB
            end
            if nameB then
                state.channels[nameB] = idxA
            end
        end,
        SendAddonMessage = function(prefix, payload, chatType, target)
            assert(#payload <= 255, "Addon message exceeded 255 bytes: " .. tostring(#payload))
            table.insert(state.sentMessages, {
                prefix = prefix,
                payload = payload,
                chatType = chatType,
                target = target,
                sender = state.name .. "-" .. string.gsub(state.realm, "[%s%-]", ""),
            })
            return true
        end,
    }

    function instance:advanceTime(seconds)
        local step = 0.25
        local remaining = seconds
        while remaining > 0 do
            local dt = math.min(step, remaining)
            state.uptime = state.uptime + dt
            state.now = state.now + dt
            local seen = {}
            for i = 1, #state.eventFrames do
                local f = state.eventFrames[i]
                if not seen[f] and f._scripts["OnUpdate"] then
                    seen[f] = true
                    f._scripts["OnUpdate"](f, dt)
                end
            end
            remaining = remaining - dt
        end
    end

    function instance:loadAddon(addonDir, loadOpts)
        addonDir = addonDir or "."
        local ns = {}
        local files = { "Core.lua", "State.lua", "Comms.lua", "UI.lua", "Minimap.lua" }
        for i = 1, #files do
            local chunk = LoadChunkInEnv(addonDir .. "/" .. files[i], env)
            chunk("MageTunnel", ns)
        end
        self.ns = ns
        self:fireEvent("ADDON_LOADED", "MageTunnel")
        self:fireEvent("PLAYER_LOGIN")
        self:fireEvent("PLAYER_ENTERING_WORLD")
        if not (loadOpts and loadOpts.skipInitialDelay) then
            self:advanceTime(6.5)
        end
        return ns
    end

    return instance
end

-- Routes queued addon messages between multiple MockWoW client instances
function MockWoW.deliverMessages(clients)
    local delivered = 0
    for i = 1, #clients do
        local src = clients[i]
        while #src.state.sentMessages > 0 do
            local msg = table.remove(src.state.sentMessages, 1)
            delivered = delivered + 1
            for j = 1, #clients do
                local dst = clients[j]
                if msg.chatType == "CHANNEL" then
                    dst:fireEvent("CHAT_MSG_ADDON", msg.prefix, msg.payload, "CHANNEL", msg.sender)
                elseif msg.chatType == "WHISPER" then
                    local dstFull = dst.state.name .. "-" .. string.gsub(dst.state.realm, "[%s%-]", "")
                    if msg.target == dstFull or msg.target == dst.state.name then
                        dst:fireEvent("CHAT_MSG_ADDON", msg.prefix, msg.payload, "WHISPER", msg.sender)
                    end
                end
            end
        end
    end
    return delivered
end

return MockWoW
