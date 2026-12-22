--[[
    Loader/Catalog.lua
    Every game the loader supports. To add one: put its files in Games/<name>/
    and add an entry here. Nothing else has to change.

    Name      shown as the title
    Script    name of the script that is loaded
    Path      its file, from the repository root (spaces are encoded by the loader)
    PlaceIds  places it runs in; the first is the one "Play" joins
    UniverseId  optional: also matches the game's other places
    Accent    colour of the loader's bar, ticks and buttons for this game
    Preload   optional: { [getgenv() key] = url } sources the script reuses
]]

return {
    {
        Name = "Bee Swarm Simulator",
        Script = "Atlas X",
        Path = "Games/BSS/Atlas X Loader.lua",
        PlaceIds = { 1537690962 },
        Accent = Color3.fromRGB(246, 187, 66),
    },
    {
        Name = "Idle Potato Game",
        Script = "Tato Hub",
        Path = "Games/Idle Potato Game/MainScript.lua",
        PlaceIds = { 122079988266644 },
        UniverseId = 9655897254,
        Accent = Color3.fromRGB(226, 150, 98),
        Preload = { TatoNexusRayfieldSrc = "https://sirius.menu/rayfield" },
    },
}
