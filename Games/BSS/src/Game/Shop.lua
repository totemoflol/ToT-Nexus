--[[
    Game/Shop.lua
    Buys things the game sells for honey alone and tells what really came.

        Shop.cost("Treat", 500)     -> honey for so many now (some get dearer with each one bought), or nil
        Shop.buy("Treat", 500)      -> how many came, the honey paid; 0 and the reason
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local GameModules = require("Game/GameModules")
local Remotes = require("Game/Remotes")
local Util = require("Core/Util")

local Shop = {}

local ANSWER_SECONDS = 4

function Shop.cost(item, amount)
    local price = GameModules.price(item, "Eggs", amount)
    return price and #price.materials == 0 and price.honey or nil
end

function Shop.buy(item, amount)
    local cost = Shop.cost(item, amount)
    if not cost then
        return 0, "the shop does not sell it"
    end
    local before = GameModules.itemCount(item)
    local ok, problem = Remotes.purchase(item, "Eggs", amount)
    if ok then
        Util.waitFor(function()
            return GameModules.itemCount(item) > before
        end, ANSWER_SECONDS, 0.25)
    end
    local came = GameModules.itemCount(item) - before
    if came < 1 then
        return 0, ok and "it did not arrive" or tostring(problem)
    end
    return came, came >= amount and cost or math.ceil(cost * came / amount)
end

return Shop
