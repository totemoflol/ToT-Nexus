--[[
    UI/Search.lua
    The search box: shows only the controls whose name, or whose folder's name, holds what was
    typed. When no name does, the descriptions are looked through. Tabs with matches show how many
    they have; when the open tab has none, the first tab that does is opened.

    It also decides whether a control is on screen at all: one that is hidden on purpose
    (Section:SetShown, a missing feature while those are hidden) is never brought up by a search.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Util = require("Core/Util")

local Search = {}

function Search.add(window, section, frame, text, tooltip)
    table.insert(window.Controls, {
        Frame = frame,
        Text = string.lower(tostring(text or "")),
        Tooltip = string.lower(tostring(tooltip or "")),
        Section = section.Root or section,
        Group = section.Root and section or nil, -- a branch (UI/Branch) inside the folder
    })
end

local function setVisible(window, frame, shown)
    shown = shown and not window.Hidden[frame]
    if frame.Visible ~= shown then
        frame.Visible = shown
    end
end

-- Hides or shows one control for good (whatever the search says).
function Search.setShown(window, frame, shown)
    window.Hidden[frame] = not shown or nil
    if window.Query ~= "" then
        Search.run(window, window.Query)
    else
        frame.Visible = shown
    end
end

local function matches(window, query, field)
    local found, any = {}, false
    for index, entry in ipairs(window.Controls) do
        local hit = string.find(entry[field], query, 1, true) ~= nil
            or (field == "Text" and string.find(entry.Section.SearchName, query, 1, true) ~= nil)
        if hit and not window.Hidden[entry.Frame] and not window.Hidden[entry.Section.Frame] then
            found[index] = true
            any = true
        end
    end
    return any and found or nil
end

function Search.run(window, query)
    query = Util.trim(string.lower(query or ""))
    window.Query = query
    local all = query == ""
    local found = not all and (matches(window, query, "Text") or matches(window, query, "Tooltip")) or {}

    local frames, sections, groups, counts = {}, {}, {}, {}
    for index, entry in ipairs(window.Controls) do
        local hit = all or found[index] == true
        frames[entry.Frame] = frames[entry.Frame] or hit -- the buttons of a row share its frame
        if entry.Group then
            groups[entry.Group] = groups[entry.Group] or hit
        end
        if hit then
            sections[entry.Section] = true
            counts[entry.Section.Tab] = (counts[entry.Section.Tab] or 0) + 1
        end
    end
    for frame, shown in pairs(frames) do
        setVisible(window, frame, shown)
    end
    for group, shown in pairs(groups) do
        setVisible(window, group.Frame, shown)
        group:Layout()
    end

    local firstTab
    for _, tab in ipairs(window.Tabs) do
        for _, section in ipairs(tab.Sections) do
            setVisible(window, section.Frame, all or sections[section] == true)
            if not all and sections[section] and section.Collapsed then
                section.OpenedBySearch = true
                section:SetCollapsed(false, true)
            elseif all and section.OpenedBySearch then
                section:SetCollapsed(true, true)
            end
        end
        local count = counts[tab] or 0
        tab:SetCount((not all and count > 0) and count or nil)
        if not all and count > 0 and not firstTab then
            firstTab = tab
        end
    end
    if firstTab and not counts[window.SelectedTab] then
        firstTab:Select(true)
    end
end

return Search
