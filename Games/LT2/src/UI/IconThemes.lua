--[[
    UI/IconThemes.lua
    The pictures of the toggle button in this game: the ToT Hub picture and the drawn badge, no bees.
    Takes the place of the Bee Swarm script's file of the same name.
]]

local IconThemes = { ATLAS = "ToT Hub", CRYING = "Crying ToT" }

function IconThemes.names()
    return { IconThemes.ATLAS, IconThemes.CRYING }
end

function IconThemes.get()
    return nil
end

return IconThemes
