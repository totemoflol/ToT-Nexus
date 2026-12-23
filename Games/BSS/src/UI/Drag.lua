--[[
    UI/Drag.lua
    Follows a mouse button or a finger. Used by the window, the toggle button, the resize corner
    and the sliders.

        Drag.attach(handle, {
            Begin = function(position) end,        -- pressed; return false to ignore the press
            Move = function(delta, position) end,  -- every movement once the drag has started
            End = function(moved, position) end,   -- released; moved = false for a tap / click
            Cancel = function() end,               -- a finger that scrolls the page instead
            Sideways = true,                       -- a finger must move sideways to start (sliders
                                                   -- in a page that scrolls up and down)
        })
        Drag.move(handle, frame, { Moved = fn(position), Tapped = fn() })

    UserInputService is only listened to while something is dragged, and only the finger that
    started the drag counts: a second finger (camera, jump button) changes nothing.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Services = require("Core/Services")

local Drag = {}

local SLOP = 7 -- px a press may wander and still be a tap
local MouseButton1, Touch = Enum.UserInputType.MouseButton1, Enum.UserInputType.Touch
local MouseMovement = Enum.UserInputType.MouseMovement

local running = {} -- stop function -> true

local function call(fn, ...)
    if not fn then
        return nil
    end
    local ok, result = pcall(fn, ...)
    if not ok then
        Logger.error("Drag: " .. tostring(result))
    end
    return result
end

function Drag.attach(handle, options)
    local busy = false
    return handle.InputBegan:Connect(function(input)
        local touch = input.UserInputType == Touch
        if busy or not (touch or input.UserInputType == MouseButton1) then
            return
        end
        local origin = Vector2.new(input.Position.X, input.Position.Y)
        if call(options.Begin, origin) == false then
            return
        end
        busy = true
        local moved = false
        local page -- the scrolling page the handle is on, held still while a finger drags
        local connections = {}

        local function stop()
            busy = false
            running[stop] = nil
            for _, connection in ipairs(connections) do
                connection:Disconnect()
            end
            if page then
                page.ScrollingEnabled = true
                page = nil
            end
        end
        running[stop] = true

        connections[1] = Services.UserInputService.InputChanged:Connect(function(changed)
            if changed ~= input and (touch or changed.UserInputType ~= MouseMovement) then
                return
            end
            local position = Vector2.new(changed.Position.X, changed.Position.Y)
            local delta = position - origin
            if not moved then
                if math.max(math.abs(delta.X), math.abs(delta.Y)) < SLOP then
                    return
                end
                if touch and options.Sideways then
                    if math.abs(delta.Y) > math.abs(delta.X) then
                        stop()
                        call(options.Cancel)
                        return
                    end
                    page = handle:FindFirstAncestorWhichIsA("ScrollingFrame")
                    if page then
                        page.ScrollingEnabled = false
                    end
                end
                moved = true
            end
            call(options.Move, delta, position)
        end)
        connections[2] = Services.UserInputService.InputEnded:Connect(function(ended)
            if ended == input or (not touch and ended.UserInputType == MouseButton1) then
                stop()
                call(options.End, moved, Vector2.new(ended.Position.X, ended.Position.Y))
            end
        end)
    end)
end

-- Keeps at least `keep` px of a `size` px wide thing inside 0..limit.
local function inside(low, size, limit, keep)
    return math.clamp(low, math.min(keep - size, 0), math.max(limit - keep, 0))
end

--[[
    The offset for `frame` (a child of the ScreenGui) that keeps it reachable: `position` moved so
    that at least 60 px of it stay on the screen at the sides, and its top edge (the title bar)
    never leaves the screen.
]]
function Drag.clamp(frame, position)
    local screen = frame.Parent and frame.Parent.AbsoluteSize
    if not screen or screen.X < 1 then
        return position
    end
    local size, anchor = frame.AbsoluteSize, frame.AnchorPoint
    local left = position.X.Scale * screen.X + position.X.Offset - anchor.X * size.X
    local top = position.Y.Scale * screen.Y + position.Y.Offset - anchor.Y * size.Y
    local x = inside(left, size.X, screen.X, math.min(60, size.X))
    local y = math.clamp(top, 0, math.max(screen.Y - math.min(40, size.Y), 0))
    return position + UDim2.fromOffset(x - left, y - top)
end

-- Moves `frame` with the pointer. Moved(position) runs when it was let go somewhere else,
-- Tapped() when it was only pressed.
function Drag.move(handle, frame, options)
    options = options or {}
    local start
    return Drag.attach(handle, {
        Begin = function()
            start = frame.Position
            return call(options.Pressed)
        end,
        Move = function(delta)
            frame.Position = Drag.clamp(frame, start + UDim2.fromOffset(delta.X, delta.Y))
        end,
        End = function(moved)
            if moved then
                call(options.Moved, frame.Position)
            else
                call(options.Tapped)
            end
            call(options.Released, moved)
        end,
    })
end

-- Lets go of everything (the window is being removed).
function Drag.stopAll()
    for stop in pairs(table.clone(running)) do
        stop()
    end
end

return Drag
