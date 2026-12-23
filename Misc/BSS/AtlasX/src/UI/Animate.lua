--[[
    UI/Animate.lua
    Smooth open and close for the UI (an ToT Hub extra: Atlas pops its
    dropdowns and folders open at once).

        Animate.reveal(frame, true)    grow `frame` from its current height
                                       to its content, then let it size
                                       itself again
        Animate.reveal(frame, false)   shrink it to nothing, then hide it
        Animate.set(frame, shown)      the same without animation
        Animate.tween(object, props)   a tween that eases out

    `frame` is a Frame that sizes itself to a UIListLayout (AutomaticSize Y).
    The height is tweened on the frame while it clips, so nothing inside has
    to know about the animation. The target is read from the layout and
    follows it if the content changes while the animation runs (a list that
    is filled just before it opens).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Util = require("Core/Util")

local Animate = {}

Animate.Time = 0.2
Animate.Style = Enum.EasingStyle.Quint
Animate.Direction = Enum.EasingDirection.Out
local MIN_RETARGET_TIME = 0.06 -- seconds left when the content changes mid-animation
local RETARGET_DISTANCE = 1 -- pixels the content must change by to restart the tween

local states = Util.instanceMap()

local function info(duration)
    return TweenInfo.new(duration or Animate.Time, Animate.Style, Animate.Direction)
end

-- A tween that eases out (the Theme tween is linear, as in Atlas).
function Animate.tween(object, properties, duration)
    local tween = Services.TweenService:Create(object, info(duration), properties)
    tween:Play()
    return tween
end

local function stateOf(frame)
    local state = states[frame]
    if not state then
        state = { token = 0, width = frame.Size.X }
        states[frame] = state
    end
    return state
end

local function stop(state)
    state.token += 1
    if state.tween then
        state.tween:Cancel()
        state.tween = nil
    end
    if state.connection then
        state.connection:Disconnect()
        state.connection = nil
    end
end

-- Content height: what the layout lays out plus the frame's own padding.
local function contentHeight(frame)
    local layout = frame:FindFirstChildOfClass("UIListLayout")
    local padding = frame:FindFirstChildOfClass("UIPadding")
    local height = layout and layout.AbsoluteContentSize.Y or 0
    if padding then
        height += padding.PaddingTop.Offset + padding.PaddingBottom.Offset
    end
    return height
end

local function settle(frame, state, shown)
    frame.AutomaticSize = Enum.AutomaticSize.Y
    frame.Size = UDim2.new(state.width.Scale, state.width.Offset, 0, 0)
    frame.ClipsDescendants = false
    frame.Visible = shown
end

-- Shows or hides `frame` without animation.
function Animate.set(frame, shown)
    local state = stateOf(frame)
    stop(state)
    settle(frame, state, shown)
end

-- Grows or shrinks `frame` with an animation. `onDone` runs when it has
-- finished (not when another call replaced it).
function Animate.reveal(frame, shown, onDone, duration)
    local state = stateOf(frame)
    if not shown and not frame.Visible then
        return
    end
    duration = duration or Animate.Time
    local startHeight = frame.Visible and frame.AbsoluteSize.Y or 0
    stop(state)
    local token = state.token

    frame.ClipsDescendants = true
    frame.AutomaticSize = Enum.AutomaticSize.None
    frame.Size = UDim2.new(state.width.Scale, state.width.Offset, 0, startHeight)
    frame.Visible = true

    local startedAt = os.clock()
    local target = shown and contentHeight(frame) or 0

    local function run(height, time)
        if state.tween then
            state.tween:Cancel()
        end
        local tween = Services.TweenService:Create(frame, info(time), {
            Size = UDim2.new(state.width.Scale, state.width.Offset, 0, height),
        })
        state.tween = tween
        tween.Completed:Connect(function(playback)
            if state.token ~= token or playback ~= Enum.PlaybackState.Completed then
                return
            end
            stop(state)
            settle(frame, state, shown)
            if onDone then
                onDone()
            end
        end)
        tween:Play()
    end

    run(target, duration)

    if shown then
        local layout = frame:FindFirstChildOfClass("UIListLayout")
        if layout then
            state.connection = layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
                local height = contentHeight(frame)
                if state.token == token and math.abs(height - target) >= RETARGET_DISTANCE then
                    target = height
                    run(height, math.max(duration - (os.clock() - startedAt), MIN_RETARGET_TIME))
                end
            end)
        end
    end
end

return Animate
