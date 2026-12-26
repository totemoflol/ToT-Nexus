--[[
    Features/CarryMask.lua
    What the player sees while things are carried (Features/Carry.lua): one that the game took back stays to be seen at its new place, by a stand-in, until
    it is really brought there. Only the look: whether it is there is judged by the real one, and what never gets there is shown where it is.

        local mask = CarryMask.new()
        mask.hide(entry, frame)     the real one is not drawn, its stand-in is, with the middle of the thing at frame
        mask.show(entry)            the real one again
        mask.watch(fn)              fn at every Heartbeat, until clear
        mask.clear()                all of them
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MOST = 150 -- parts of one thing; bigger ones are left as they are

local CarryMask = {}

local function standIn(entry, frame)
    local copy = Instance.new("Model")
    local count = 0
    local base = entry.part.CFrame * CFrame.new(entry.offset)
    for _, part in ipairs(entry.model:GetDescendants()) do
        if part:IsA("BasePart") and part.Transparency < 1 then
            count += 1
            if count > MOST then
                copy:Destroy()
                return nil
            end
            local archivable = part.Archivable
            part.Archivable = true
            local twin = part:Clone()
            part.Archivable = archivable
            if twin then
                for _, object in ipairs(twin:GetDescendants()) do
                    if object:IsA("LuaSourceContainer") or object:IsA("JointInstance") or object:IsA("Constraint") or object:IsA("BasePart") or object:IsA("ValueBase") then
                        object:Destroy()
                    end
                end
                twin.Anchored, twin.CanCollide, twin.CanTouch, twin.CanQuery = true, false, false, false
                twin.LocalTransparencyModifier = 0
                twin.CFrame = frame * base:ToObjectSpace(part.CFrame)
                twin.Parent = copy
            end
        end
    end
    return copy
end

function CarryMask.new()
    local mask, hidden = {}, {} -- entry -> { copy, looks = { [object] = before } }
    local folder, link = nil, nil

    function mask.hide(entry, frame)
        if hidden[entry] or not entry.part.Parent then
            return
        end
        local copy = standIn(entry, frame)
        if not copy then
            return
        end
        if not folder then
            folder = Instance.new("Folder")
            folder.Name = "ToTCarried"
            folder.Parent = Workspace
        end
        local looks = {}
        for _, object in ipairs(entry.model:GetDescendants()) do
            if object:IsA("BasePart") or object:IsA("Decal") then
                looks[object] = object.LocalTransparencyModifier
                object.LocalTransparencyModifier = 1
            end
        end
        copy.Parent = folder
        hidden[entry] = { copy = copy, looks = looks }
    end

    function mask.show(entry)
        local one = hidden[entry]
        if one then
            hidden[entry] = nil
            one.copy:Destroy()
            for object, before in pairs(one.looks) do
                if object.Parent then
                    object.LocalTransparencyModifier = before
                end
            end
        end
    end

    function mask.watch(fn)
        link = RunService.Heartbeat:Connect(fn)
    end

    function mask.clear()
        if link then
            link:Disconnect()
            link = nil
        end
        for entry in pairs(table.clone(hidden)) do
            mask.show(entry)
        end
        if folder then
            folder:Destroy()
            folder = nil
        end
    end
    return mask
end

return CarryMask
