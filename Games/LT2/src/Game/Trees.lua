--[[
    Game/Trees.lua
    The trees that stand in the game, and the axes the player carries.

        Trees.NAMES                     what players call them, in the order of the list
        Trees.standing(name) -> { { model, section, volume }, ... }     nobody's, the biggest first; stumps are left out
        Trees.forest() -> all of them, every kind, unsorted: { model, section, volume, count, name }       takes a few frames
        Trees.worth(tree) -> $ for its wood at the dropoff      Trees.swings(tree, axe) -> about how many it takes
        Trees.sections(model) -> parts          Trees.lowest(model) -> the piece with ID 1
        Trees.box(model, section) -> size, middle       the box round all of its wood, in the frame of that piece
        Trees.axe(name, part, carried) -> { tool, damage, cooldown, title, time } or nil     the player's axe that has that piece through first, asked anew before every
                                        swing; without a piece the one that cuts this kind fastest
        Trees.through(name, part)       it is through: the next ones of that kind are judged better
        Trees.carried() -> axes         Trees.axeOf(id) -> axe or nil      { id, title, numbers, tool }        Trees.power(axes, name) -> damage a second
        Trees.cut(tree, axe, height)    one swing, as the game's own axe sends it; without a height as low as the game allows
        Trees.rest(axe) -> os.clock() from which this one may swing, also after another one
        Trees.ready                     os.clock() from which the axe may swing again, whichever feature swung it last
        Trees.logs() -> the folder where cut wood lies
        Trees.mine() -> the player's own logs in it      Trees.isMine(model)     Trees.nameOf(model) -> "Oak"
        Trees.isNobodys(model)          cut wood without an owner
        Trees.planks() -> the player's own planks      Trees.isPlank(model)     they lie with the items, one WoodSection each

    Read live 2026-12-26: a tree is a model in workspace.TreeRegion (sixteen of that name) with TreeClass, Owner, CutEvent and WoodSection parts (ID,
    ParentID); the lowest has ID 1. The axe's client sends Interaction.RemoteProxy(tree.CutEvent, { sectionId, faceVector, height, hitPoints, cooldown,
    cuttingClass, tool }) with the numbers of its class (ReplicatedStorage.AxeClasses: Damage, SwingCooldown, SpecialTrees). The same is sent here, with
    the same numbers and never faster than the axe swings. What is cut off becomes a model Loose_<class> in workspace.LogModels, in one piece, the cutter
    its Owner. The game lets no wood be cut lower than 0.3 studs over the lower end of a piece.

    Left out: LoneCave (Phantom Wood). It stands in the locked cave (Region_MazeCave) that the game watches for cheaters.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Items = require("Game/Items")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LOWEST_CUT = 0.3 -- studs
local SWITCH = 0.25 -- s to put one axe away and draw another
local STUMP = 1 -- studs: a lowest piece shorter than this, with nothing on it
local BREAKS = { GlassAxe = true } -- not used: it shatters

local CLASSES = {
    { "Elm", "Generic" }, { "Oak", "Oak" }, { "Cherry", "Cherry" }, { "Birch", "Birch" }, { "Walnut", "Walnut" }, { "Koa", "Koa" }, { "Pine", "Pine" },
    { "Fir", "Fir" }, { "Blue Spruce", "BlueSpruce" }, { "Palm", "Palm" }, { "Frost", "Frost" }, { "Snowglow", "SnowGlow" }, { "Zombie", "GreenSwampy" },
    { "Gold", "GoldSwampy" }, { "Lava", "Volcano" }, { "Cave Crawler", "CaveCrawler" }, { "Spook", "Spooky" }, { "Sinister", "SpookyNeon" },
}

-- Measured live 2026-12-26: $ for a cubic stud of raw wood at the dropoff, and how much damage a square stud of trunk takes.
local WORTH = {
    Generic = { 1.4, 4 }, Oak = { 0.55, 6 }, Cherry = { 1.3, 3.5 }, Birch = { 2.2, 5 }, Walnut = { 1.1, 6 }, Koa = { 2.6, 5.5 }, Pine = { 3.6, 5 }, Fir = { 4.5, 5 },
    BlueSpruce = { 8, 11.5 }, Palm = { 2.5, 3 }, SnowGlow = { 1.5, 3.3 }, CaveCrawler = { 5, 8 },
    Frost = { 20, 12 }, GoldSwampy = { 6.5, 11 }, GreenSwampy = { 1.3, 4.5 }, Volcano = { 3.5, 7.5 },
}
local UNKNOWN = { 1.5, 8 }
local SLICE = 0.004 -- s of looking at trees in one frame

local Trees = { NAMES = {}, ready = 0 }
local classOf, nameOf = {}, {}
for _, entry in ipairs(CLASSES) do
    table.insert(Trees.NAMES, entry[1])
    classOf[entry[1]], nameOf[entry[2]] = entry[2], entry[1]
end

function Trees.logs()
    return Workspace:FindFirstChild("LogModels")
end

function Trees.isMine(model)
    local owner = model:FindFirstChild("Owner")
    return model:IsA("Model") and model.Parent ~= nil and model.Parent == Trees.logs() and owner ~= nil and owner.Value == Players.LocalPlayer
        and model:FindFirstChild("TreeClass") ~= nil and model:FindFirstChild("WoodSection") ~= nil
end

function Trees.mine()
    local list, folder = {}, Trees.logs()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        if Trees.isMine(model) then
            table.insert(list, model)
        end
    end
    return list
end

-- Cut wood that is nobody's: the game takes the owner off after a few minutes (live).
function Trees.isNobodys(model)
    local owner = model:FindFirstChild("Owner")
    return model:IsA("Model") and model.Parent ~= nil and model.Parent == Trees.logs() and owner ~= nil and owner.Value == nil
        and model:FindFirstChild("TreeClass") ~= nil and model:FindFirstChild("WoodSection") ~= nil
end

-- Not what a blueprint was filled with, nor the sign of the land, which are wood as well.
function Trees.isPlank(model)
    return model.Name == "Plank" and model:IsA("Model") and model.Parent ~= nil and model.Parent == Items.folder() and Items.mine(model)
        and model:FindFirstChild("TreeClass") ~= nil and model:FindFirstChild("WoodSection") ~= nil and Items.loose(model)
end

function Trees.planks()
    local list, folder = {}, Items.folder()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        if Trees.isPlank(model) then
            table.insert(list, model)
        end
    end
    return list
end

function Trees.nameOf(model)
    local class = model:FindFirstChild("TreeClass")
    return class and nameOf[class.Value] or class and class.Value or "wood"
end

function Trees.sections(model)
    local list = {}
    for _, part in ipairs(model:GetChildren()) do
        if part.Name == "WoodSection" and part:IsA("BasePart") then
            table.insert(list, part)
        end
    end
    return list
end

function Trees.lowest(model)
    local biggest = nil
    for _, part in ipairs(Trees.sections(model)) do
        local id = part:FindFirstChild("ID")
        if id and id.Value == 1 then
            return part
        elseif not biggest or part.Size.Magnitude > biggest.Size.Magnitude then
            biggest = part
        end
    end
    return biggest
end

function Trees.className(name)
    return classOf[name]
end

local function volume(model)
    local sum, count = 0, 0
    for _, part in ipairs(Trees.sections(model)) do
        sum += part.Size.X * part.Size.Y * part.Size.Z
        count += 1
    end
    return sum, count
end

function Trees.forest()
    local list, since = {}, os.clock()
    for _, region in ipairs(Workspace:GetChildren()) do
        for _, model in ipairs(region.Name == "TreeRegion" and region:GetChildren() or {}) do
            local kind, owner = model:FindFirstChild("TreeClass"), model:FindFirstChild("Owner")
            local name = kind and nameOf[kind.Value]
            if name and model:FindFirstChild("CutEvent") and not (owner and owner.Value and owner.Value ~= Players.LocalPlayer) then
                local section = Trees.lowest(model)
                local wood, count = volume(model)
                if section and (count > 1 or section.Size.Y > STUMP) then
                    table.insert(list, { model = model, section = section, volume = wood, count = count, name = name, class = kind.Value })
                end
            end
            if os.clock() - since > SLICE then
                task.wait()
                since = os.clock()
            end
        end
    end
    return list
end

function Trees.worth(tree)
    return tree.volume * (WORTH[tree.class] or UNKNOWN)[1]
end


function Trees.standing(name)
    local list, class = {}, classOf[name]
    for _, region in ipairs(Workspace:GetChildren()) do
        if region.Name == "TreeRegion" then
            for _, model in ipairs(region:GetChildren()) do
                local kind, owner = model:FindFirstChild("TreeClass"), model:FindFirstChild("Owner")
                if kind and kind.Value == class and model:FindFirstChild("CutEvent") and not (owner and owner.Value and owner.Value ~= Players.LocalPlayer) then
                    local section = Trees.lowest(model)
                    local wood, count = volume(model)
                    if section and (count > 1 or section.Size.Y > STUMP) then
                        table.insert(list, { model = model, section = section, volume = wood, count = count })
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        return a.volume > b.volume
    end)
    return list
end

function Trees.box(model, section)
    local least, most = Vector3.one * math.huge, Vector3.one * -math.huge
    for _, part in ipairs(Trees.sections(model)) do
        local at, size = section.CFrame:ToObjectSpace(part.CFrame), part.Size
        local x, y, z = at.XVector * size.X, at.YVector * size.Y, at.ZVector * size.Z
        local half = Vector3.new(math.abs(x.X) + math.abs(y.X) + math.abs(z.X), math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y), math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z)) / 2
        least, most = least:Min(at.Position - half), most:Max(at.Position + half)
    end
    return most - least, (most + least) / 2
end

-- What the game's own class says about an axe; asked once.
local known = {}
local function numbers(axe)
    if known[axe] == nil then
        local folder = ReplicatedStorage:FindFirstChild("AxeClasses")
        local module = folder and folder:FindFirstChild("AxeClass_" .. axe)
        local ok, class = Env.gameCall(function()
            return module and require(module).new()
        end)
        known[axe] = ok and type(class) == "table" and class or false
    end
    return known[axe] or nil
end

-- One kind of axe as this feature knows it: { id, title, numbers }, or nil when it is none that cuts.
function Trees.axeOf(id)
    local own = not BREAKS[id] and numbers(id)
    if not own or (own.Damage or 0) <= 0 then
        return nil
    end
    local info = ReplicatedStorage:FindFirstChild("ClientItemInfo")
    local item = info and info:FindFirstChild(id)
    local title = item and item:FindFirstChild("ItemName")
    return { id = id, title = (string.gsub(title and title.Value or id, "^The ", "")), numbers = own }
end

function Trees.carried()
    local player, list = Players.LocalPlayer, {}
    for _, place in ipairs({ player:FindFirstChildOfClass("Backpack") or false, player.Character or false }) do
        for _, tool in ipairs(place and place:GetChildren() or {}) do
            local kind = tool:IsA("Tool") and tool:FindFirstChild("CuttingTool") and tool:FindFirstChild("ToolName")
            local axe = kind and Trees.axeOf(kind.Value)
            if axe then
                axe.tool = tool
                table.insert(list, axe)
            end
        end
    end
    return list
end

local function against(axe, class)
    local special = axe.numbers.SpecialTrees and axe.numbers.SpecialTrees[class] or {}
    return special.Damage or axe.numbers.Damage or 0, special.SwingCooldown or axe.numbers.SwingCooldown or 1
end

-- Damage a second of the best of them against that kind.
function Trees.power(axes, name)
    local most = 0
    for _, axe in ipairs(axes) do
        local damage, cooldown = against(axe, classOf[name])
        most = math.max(most, damage / cooldown)
    end
    return most
end

-- What was measured, corrected by what the trees of this session took.
local learned = {}
local function hardness(class)
    return learned[class] or (WORTH[class] or UNKNOWN)[2]
end

local dealt = setmetatable({}, { __mode = "k" }) -- piece -> { all, last, height, area }: what was dealt to it at that height

-- The axe that has the piece through first, counting whole swings: for the last bit a small quick one may be faster than one more swing of a big slow one.
function Trees.axe(name, part, carried)
    local class, character = classOf[name], Players.LocalPlayer.Character
    local best, least = nil, math.huge
    local left = nil
    if part then
        local whole, done = part.Size.X * part.Size.Z * hardness(class), dealt[part]
        left = whole - (done and done.all or 0)
        left = left > whole * 0.02 and left or whole * 0.08 -- tougher than thought
    end
    for _, axe in ipairs(carried or Trees.carried()) do
        local damage, cooldown = against(axe, class)
        if damage > 0 then
            local time = cooldown / damage
            if left then
                time = math.max(math.ceil(left / damage - 0.03), 1) * cooldown + (axe.tool and axe.tool.Parent ~= character and SWITCH or 0)
            end
            if time < least then
                best, least = { tool = axe.tool, damage = damage, cooldown = cooldown, title = axe.title, time = time }, time
            end
        end
    end
    return best
end

-- That piece is through: how tough this kind really is lies between what was dealt before the last swing and after it.
function Trees.through(name, part)
    local done, class = dealt[part], classOf[name]
    if done and class then
        local usual = (WORTH[class] or UNKNOWN)[2]
        local value = math.clamp(hardness(class), (done.all - done.last) / done.area, done.all / done.area)
        learned[class] = math.clamp(value, usual / 2, usual * 2)
        dealt[part] = nil
    end
end

function Trees.swings(tree, axe)
    local size = tree.section.Size
    return math.ceil(size.X * size.Z * hardness(tree.class) / axe.damage)
end

function Trees.cutHeight()
    return LOWEST_CUT
end

local swung = -math.huge
-- Until when that axe has to rest: as long as the one before it needs, and never less than it takes itself.
function Trees.rest(axe)
    return math.max(Trees.ready, swung + axe.cooldown)
end

function Trees.cut(tree, axe, height)
    swung = os.clock()
    Trees.ready = swung + axe.cooldown -- the game counts it for the player, not for the axe
    local part, at = tree.section, height or LOWEST_CUT
    local done = dealt[part]
    if not done or math.abs(done.height - at) > 0.05 then
        done = { all = 0, height = at, area = part.Size.X * part.Size.Z }
        dealt[part] = done
    end
    done.all, done.last = done.all + axe.damage, axe.damage
    local ping = 0.05
    pcall(function()
        ping = Players.LocalPlayer:GetNetworkPing()
    end)
    ReplicatedStorage.Interaction.RemoteProxy:FireServer(tree.model.CutEvent, {
        sectionId = tree.section.ID.Value,
        faceVector = Vector3.new(1, 0, 0),
        height = height or LOWEST_CUT,
        hitPoints = axe.damage,
        cooldown = 0.65 * axe.cooldown - ping,
        cuttingClass = "Axe",
        tool = axe.tool,
    })
end

return Trees
