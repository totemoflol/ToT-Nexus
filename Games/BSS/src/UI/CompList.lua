--[[
    UI/CompList.lua
    The list of bees a hive comp needs (Hive tab > Comps): one bar per bee type with its name on the
    left and "have/need" on the right. The bar fills as bees are found; a bee type that is complete
    turns its name, its count and its bar green.

        local list = CompList.new(section)
        list:Set(rows)                -- rows from HiveComps.rows(comp, owned): { type, need, have, done, manual }
        list:SetSummary(have, need)   -- one more bar on top: "Comp progress" (hidden while need is 0)

    The bars are rebuilt only when the bees of the list change; every later Set just moves the fills.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bar = require("UI/Bar")
local BeePicker = require("UI/BeePicker")
local Create = require("UI/Create")
local Theme = require("UI/Theme")

local CompList = {}

local MANUAL_NOTE = " (event)"

local function show(bar, text, have, need, done)
    bar:Set(text, ("%d/%d"):format(have, need), need > 0 and have / need or 0, done)
end

function CompList.new(section)
    local list = { Entries = {}, Signature = nil }
    local frame = Create("Frame", {
        Name = "CompList",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.list(3) })
    Theme.layout(frame, function(_, sizes)
        frame.Size = UDim2.new(1, -sizes.SliderInset, 0, 0)
    end)
    list.Frame = frame
    list.Summary = Bar.new(frame, 0)

    function list:SetSummary(have, need)
        list.Summary.Frame.Visible = need > 0
        show(list.Summary, "Comp progress", have, need, need > 0 and have >= need)
    end
    list:SetSummary(0, 0)

    function list:Set(rows)
        local parts = {}
        for _, row in ipairs(rows) do
            table.insert(parts, row.type .. ":" .. row.need .. (row.manual and "m" or ""))
        end
        local signature = table.concat(parts, ",")
        if signature ~= list.Signature then
            for _, entry in ipairs(list.Entries) do
                entry:Destroy()
            end
            table.clear(list.Entries)
            for index in ipairs(rows) do
                list.Entries[index] = Bar.new(frame, index)
            end
            list.Signature = signature
        end
        for index, row in ipairs(rows) do
            show(list.Entries[index], BeePicker.displayName(row.type) .. (row.manual and MANUAL_NOTE or ""), row.have, row.need, row.done)
        end
    end

    return list
end

return CompList
