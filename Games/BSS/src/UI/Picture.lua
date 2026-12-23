--[[
    UI/Picture.lua
    The ToT Hub picture (Assets/ToT.png in the repository) as something an ImageLabel can show.
    Roblox only shows uploaded pictures or files the executor lends it, so the file is downloaded
    once into the executor's folder (shared by every ToT Hub script) and read from there afterwards.

        local id = Picture.get()              -- the picture, or nil (not there yet, or no executor support)
        Picture.whenReady(function(id) end)   -- now or once it has been downloaded; never without support

    Until then, or for good on an executor that cannot do it, UI/Logo.lua draws its own badge.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")

local Picture = {}

-- A new picture needs a new file name: the old one is on the players' devices.
local ADDRESS = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Assets/ToT.png"
local FOLDER, FILE = "ToTHub", "ToTHub/badge-1.png"
local HEADER = "\137PNG\r\n\26\n"

local content = nil
local state = "new" -- "new", "loading", "ready", "failed"
local waiting = {}

local function read()
    local ok, id = pcall(function()
        return Env.isfile(FILE) and string.sub(Env.readfile(FILE), 1, 8) == HEADER and Env.customAsset(FILE) or nil
    end)
    return ok and type(id) == "string" and id ~= "" and id or nil
end

local function finish(id)
    content = id
    state = id and "ready" or "failed"
    local callbacks = waiting
    waiting = {}
    if id then
        for _, callback in ipairs(callbacks) do
            task.spawn(callback, id)
        end
    end
end

local function start()
    if state ~= "new" then
        return
    end
    if not (Env.customAsset and Env.hasFileSystem()) then
        state = "failed"
        return
    end
    local id = read()
    if id then
        finish(id)
        return
    end
    state = "loading"
    task.spawn(function()
        local ok, body = Env.httpGet(ADDRESS)
        if ok and string.sub(body, 1, 8) == HEADER then
            pcall(function()
                if Env.makefolder and not (Env.isfolder and Env.isfolder(FOLDER)) then
                    Env.makefolder(FOLDER)
                end
                Env.writefile(FILE, body)
            end)
        end
        finish(read())
    end)
end

function Picture.get()
    start()
    return content
end

function Picture.whenReady(callback)
    start()
    if content then
        callback(content)
    elseif state == "loading" then
        table.insert(waiting, callback)
    end
end

return Picture
