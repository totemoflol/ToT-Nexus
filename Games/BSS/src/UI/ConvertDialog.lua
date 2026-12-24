--[[
    UI/ConvertDialog.lua
    Asks before an Atlas config is taken over, and lists what does not come along
    (Configuration/AtlasImport.lua).

        ConvertDialog.show(window, decoded, "Preset 1", done)    -- done(ok, name or message, loaded)
        ConvertDialog.offer(window, playerName)                  -- once per player: there are Atlas configs

    The offer comes when the window is open and nothing else lies over it. Whatever the answer, it is
    not asked again; Settings > Create And Rename does the same at any time.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local FileSystem = require("Core/FileSystem")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Pacer = require("Loading/Pacer")
local Dialog = require("UI/Dialog")

local ConvertDialog = {}

local ASKED = Info.Folder .. "/cache/atlas-offer.json" -- { [player] = true }

function ConvertDialog.show(window, decoded, name, done, closed)
    local result = Config.convertAtlas(decoded)
    local function finish(use)
        -- converted again: the window's own settings are taken from now
        local ok, saved = Config.addConverted(Config.convertAtlas(decoded).Settings, name)
        local loaded = false
        if ok and use then
            local err
            loaded, err = Config.load(saved)
            if not loaded then
                ok, saved = false, err
            end
        end
        if ok then
            Logger.info(("Atlas config converted to %s%s"):format(saved, loaded and " and loaded" or ""))
        end
        done(ok, saved, loaded)
    end
    Dialog.open(window, {
        Title = "Convert this Atlas config?",
        Text = ("%s becomes a new ToT Hub config. Your Atlas file is not changed, and neither is the config you use now. %s"):format(
            name and ('"%s"'):format(name) or "It",
            #result.Groups > 0 and "These parts of it do not come along:" or "Everything in it works here."),
        Groups = result.Groups,
        Buttons = {
            { Text = "Convert And Use", Kind = "primary", Callback = function()
                finish(true)
            end },
            { Text = "Only Convert", Callback = function()
                finish(false)
            end },
            { Text = "Cancel" },
        },
        Closed = closed,
    })
end

local function askedBefore()
    local ok, text = FileSystem.read(ASKED)
    local asked = ok and Util.jsonDecode(text) or nil
    return type(asked) == "table" and asked or {}
end

function ConvertDialog.offer(window, playerName, done)
    if not FileSystem.available() or askedBefore()[playerName] then
        return
    end
    local name = Config.atlasInUse(playerName)
    local decoded = name and Config.readAtlas(name)
    if not decoded then
        return
    end
    TaskManager:Loop("atlas.offer", 1, function()
        if not Pacer.isComplete() or not window:IsOpen() or window.OverlayPanel then
            return true
        end
        ConvertDialog.show(window, decoded, name, done, function()
            if window:IsOpen() then -- closed with the whole window is no answer: ask at the next start
                local asked = askedBefore()
                asked[playerName] = true
                FileSystem.write(ASKED, Util.jsonEncode(asked), false)
            end
        end)
        return false -- ends the loop
    end)
end

return ConvertDialog
