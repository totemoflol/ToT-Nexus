--[[
    Features/Movement.lua
    Noclip and Infinite Jump (Player tab).
    Noclip: the character's parts collide with nothing. The engine makes them solid again all the time, so this is done before every
    physics step; what was solid is solid again when it goes off.
    Infinite Jump: every press of the jump key or button jumps, in the air as well.

        Movement.setNoclip(on)    Movement.setInfiniteJump(on)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local JUMP_EVERY = 0.15 -- s: a held key asks again and again

local Movement = {}
local clip, jump = nil, nil
local solid = {} -- part -> true: ours to make solid again

local function step()
    local character = Players.LocalPlayer.Character
    for _, part in ipairs(character and character:GetDescendants() or {}) do
        if part:IsA("BasePart") and part.CanCollide then
            solid[part] = true
            part.CanCollide = false
        end
    end
    for part in pairs(solid) do
        if not part.Parent then
            solid[part] = nil
        end
    end
end

function Movement.setNoclip(on)
    if on and not clip then
        clip = RunService.Stepped:Connect(step)
    elseif not on and clip then
        clip:Disconnect()
        clip = nil
        for part in pairs(solid) do
            if part.Parent then
                part.CanCollide = true
            end
        end
        table.clear(solid)
    end
end

function Movement.setInfiniteJump(on)
    if on and not jump then
        local last = -math.huge
        jump = UserInputService.JumpRequest:Connect(function()
            local character = Players.LocalPlayer.Character
            local human = character and character:FindFirstChildOfClass("Humanoid")
            if not human or human.Health <= 0 or human.PlatformStand or human.SeatPart or os.clock() - last < JUMP_EVERY then
                return -- PlatformStand: flying
            end
            last = os.clock()
            human:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
    elseif not on and jump then
        jump:Disconnect()
        jump = nil
    end
end

return Movement
