--[[
    Game/GameMenu.lua
    The game's own menu (eggs, quests, bees, badges ...). Its pages slide in from the left edge of the screen
    and wait outside of it while they are closed.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")

local GameMenu = {}

-- px at the left edge of the screen that an open page takes; 0 while all are closed.
function GameMenu.width()
    local player = Services.Players.LocalPlayer
    local gui = player and player:FindFirstChildOfClass("PlayerGui")
    gui = gui and gui:FindFirstChild("ScreenGui")
    local menus = gui and gui.Enabled and gui:FindFirstChild("Menus")
    local pages = menus and menus.Visible and menus:FindFirstChild("Children")
    local width = 0
    for _, page in ipairs(pages and pages:GetChildren() or {}) do
        if page:IsA("GuiObject") and page.Visible then
            local left, size = page.AbsolutePosition.X, page.AbsoluteSize.X
            if left > -size / 2 then -- (more than half of the way in)
                width = math.max(width, size)
            end
        end
    end
    return width
end

return GameMenu
