--[[
    Features/WoodCarry.lua
    What getting trees and selling them have in common: trips of the real character, and cut wood in this client's hands.

        local carry = WoodCarry.new(body, going)        body: Features/Phantom; going() -> false once it is to end
        carry.Travel(cframe)            the character goes there, far trips up, across and down
        carry.Take(model, tries) -> part        the lowest piece of a log that this client may move now, or nil; what is in reach is asked for without a trip
        carry.Keep(part, cframe, seconds)       holds that piece, and all that hangs together with it, there
        carry.Fly(part, cframe, seconds)        the same, but first up, across and down
        WoodCarry.HIGH                  studs that a trip goes up

    Up and down because the server moves things along the straight line, and that line may lead through parked trucks. The game hands over one thing at a
    time, to a character near its first piece, for about 1.75 s.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Trees = require("Game/Trees")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HIGH = 90 -- studs over both ends of a trip
local FAR = 60 -- studs that need no such trip
local LEG = 0.1 -- s for one leg to arrive at the server
local ABOVE = 9 -- studs over the wood while it is asked for
local ARRIVE, AGAIN = 0.2, 0.1 -- s until the server knows that the character is there: the first time, and before every further ask
local ASK, ASKS = 0.35, 8 -- s, tries
local REACH = 15 -- studs from the character: the game hands it over from here

local WoodCarry = { HIGH = HIGH }

function WoodCarry.new(body, going)
    local carry = {}
    local at = body.Home.Position

    function carry.Travel(to)
        if (to.Position - at).Magnitude > FAR then
            local top = math.max(at.Y, to.Position.Y) + HIGH
            body.Put(CFrame.new(at.X, top, at.Z))
            task.wait(LEG)
            body.Put(CFrame.new(to.Position.X, top, to.Position.Z))
            task.wait(LEG)
        end
        body.Put(to)
        at = to.Position
    end

    local function held(part)
        local root = part.AssemblyRootPart or part -- the game tells it of that one only
        return type(isnetworkowner) ~= "function" or isnetworkowner(root) == true
    end

    function carry.Take(model, tries)
        local drag = ReplicatedStorage.Interaction:FindFirstChild("ClientIsDragging")
        for try = 1, tries or ASKS do
            local part = Trees.lowest(model)
            if not (drag and part and model.Parent and going()) then
                return nil
            end
            if try > 1 or (part.Position - at).Magnitude > REACH then
                carry.Travel(CFrame.new(part.Position + Vector3.new(0, ABOVE, 0)))
                task.wait(try == 1 and ARRIVE or AGAIN)
            end
            drag:FireServer(model)
            local over = os.clock() + ASK
            repeat
                RunService.Heartbeat:Wait()
            until not part.Parent or held(part) or os.clock() > over
            if part.Parent and held(part) then
                return part
            end
        end
        return nil
    end

    function carry.Keep(part, frame, seconds)
        local over = os.clock() + seconds
        repeat
            if not part.Parent then
                return false
            end
            local root = part.AssemblyRootPart or part
            if part.AssemblyRootPart then
                root.CFrame = frame * part.CFrame:ToObjectSpace(root.CFrame)
            else
                part.Parent:PivotTo(frame * part.CFrame:ToObjectSpace(part.Parent:GetPivot()))
            end
            root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
            RunService.Heartbeat:Wait()
        until os.clock() >= over
        return true
    end

    function carry.Fly(part, frame, seconds)
        local from = part.Position
        local top = math.max(from.Y, frame.Position.Y) + HIGH
        return carry.Keep(part, frame.Rotation + Vector3.new(from.X, top, from.Z), LEG)
            and carry.Keep(part, frame.Rotation + Vector3.new(frame.Position.X, top, frame.Position.Z), LEG)
            and carry.Keep(part, frame, seconds)
    end
    return carry
end

return WoodCarry
