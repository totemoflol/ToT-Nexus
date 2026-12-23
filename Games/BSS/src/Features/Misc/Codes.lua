--[[
    Features/Misc/Codes.lua
    Redeems promo codes typed in the Misc tab (PromoCodeEvent, as in Atlas).
    Codes can be separated by commas, spaces or new lines.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Remotes = require("Game/Remotes")

local Codes = {}

function Codes.parse(text)
    local codes = {}
    for code in string.gmatch(tostring(text or ""), "[^%s,;]+") do
        table.insert(codes, code)
    end
    return codes
end

function Codes.redeem(text)
    local codes = Codes.parse(text)
    if #codes == 0 then
        return false, "No codes entered"
    end
    for _, code in ipairs(codes) do
        local ok, err = Remotes.event("PromoCodeEvent", code)
        if ok then
            Logger.info("Redeemed code " .. code)
        else
            Logger.warn("Code " .. code .. " failed: " .. tostring(err))
        end
        task.wait(1)
    end
    return true, #codes
end

return Codes
