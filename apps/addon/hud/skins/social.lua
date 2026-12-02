-- People: friends (Who, raid, ignore), the guild and communities, group finder (Forever's is the
-- vanilla-style LFGParentFrame), PvP, ready checks, the calendar and chat channels.

local _, ns = ...
local E = ns.E
local K = ns.skinKit
local M = E.modules.skins

M.add("friends", {
    label = "Friends",
    hint = "Friends, Who, raid and ignore lists",
    frames = { "FriendsFrame", "FriendsFrame.IgnoreListWindow", "AddFriendFrame", "FriendsFriendsFrame", "RaidInfoFrame",
        "WhoFrame", "RaidFrame" },
    apply = function(_, f, path)
        -- Who and raid are tab pages inside FriendsFrame: no window of their own.
        if path == "WhoFrame" or path == "RaidFrame" then
            K.strip(f)
            for i = 1, 4 do K.header(_G["WhoFrameColumnHeader" .. i]) end
            K.edit(_G.WhoFrameEditBox)
            K.walk(f)
            return
        end
        K.frame(f)
        K.tabs(f)
        K.walk(f)
    end,
})

M.add("guild", {
    label = "Guild and communities",
    frames = { "CommunitiesFrame", "GuildFrame", "CommunitiesGuildLogFrame", "CommunitiesGuildTextEditFrame",
        "CommunitiesGuildNewsFiltersFrame" },
    apply = M.window(),
})

M.add("lfg", {
    label = "Group finder",
    frames = { "LFGParentFrame", "PVEFrame", "LFGListingFrame", "LFGBrowseFrame" },
    apply = function(_, f, path)
        if path == "LFGListingFrame" or path == "LFGBrowseFrame" then
            K.strip(f)
            K.walk(f)
            return
        end
        K.frame(f)
        K.tabs(f)
        K.walk(f)
    end,
})

M.add("pvp", {
    label = "PvP",
    hint = "Whichever PvP windows this client has",
    frames = { "PVPFrame", "PVPUIFrame", "HonorFrame", "BattlefieldFrame", "PVPMatchResults", "PVPReadyDialog" },
    apply = M.window(),
})

-- The question box players answer is ReadyCheckListenerFrame; ReadyCheckFrame only holds it.
M.add("readycheck", {
    label = "Ready check",
    frames = { "ReadyCheckListenerFrame", "ReadyCheckFrame" },
    apply = function(_, f)
        K.frame(f)
        K.button(_G.ReadyCheckFrameYesButton)
        K.button(_G.ReadyCheckFrameNoButton)
        K.walk(f)
    end,
})

M.add("calendar", {
    label = "Calendar",
    frames = { "CalendarFrame", "CalendarViewHolidayFrame", "CalendarCreateEventFrame", "CalendarViewEventFrame" },
    apply = M.window(),
})

M.add("channels", {
    label = "Chat channels and settings",
    frames = { "ChannelFrame", "ChatConfigFrame" },
    apply = M.window(),
})
