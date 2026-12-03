-- Luacheck configuration for MageTunnel (WoW Forever / Lua 5.1)

std = "lua51"
max_line_length = 120
self = false

-- WoW Forever client API globals and namespaces (read-only)
read_globals = {
    -- Core UI & Frames
    "CreateFrame",
    "UIParent",
    "Minimap",
    "GameTooltip",
    "DEFAULT_CHAT_FRAME",
    "UISpecialFrames",
    "BackdropTemplateMixin",
    "RAID_CLASS_COLORS",
    "SOUNDKIT",

    -- Modern Namespaces
    "C_ChatInfo",
    "C_PartyInfo",
    "C_Item",
    "C_Container",
    "C_ClassColor",
    "C_UnitAuras",

    -- Unit, Location & Combat APIs
    "UnitBuff",
    "UnitClass",
    "UnitName",
    "UnitExists",
    "UnitLevel",
    "UnitIsGroupLeader",
    "IsResting",
    "InCombatLockdown",
    "IsInGroup",
    "IsInRaid",
    "GetNumGroupMembers",
    "GetRealZoneText",
    "GetZoneText",
    "GetSubZoneText",
    "GetRealmName",
    "GetNormalizedRealmName",

    -- Chat & Channel APIs
    "GetChannelList",
    "GetChannelName",
    "JoinTemporaryChannel",
    "JoinChannelByName",
    "SwapChatChannelByLocalID",
    "ChatFrame_OpenChat",
    "ChatFrame_RemoveChannel",
    "ChatFrame_AddChannel",
    "RegisterAddonMessagePrefix",
    "SendAddonMessage",

    -- Party, Item & System APIs
    "InviteUnit",
    "LeaveParty",
    "GetItemCount",
    "GetItemInfo",
    "GetItemIcon",
    "PlaySound",
    "GetBuildInfo",
    "GetCursorPosition",
    "GetTime",
    "time",
}

-- Intentional globals defined or persisted by MageTunnel
globals = {
    "MageTunnel",
    "MageTunnelDB",
    "SlashCmdList",
    "SLASH_MAGETUNNEL1",
    "SLASH_MAGETUNNEL2",
}

-- Test harness uses Lua 5.1/5.5 cross-version helpers
files["tests/*.lua"] = {
    read_globals = {
        "setfenv",
    },
}
