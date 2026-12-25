--[[
    Loader/Catalog.lua
    Every game the loader supports. To add one: put its files in Games/<name>/
    and add an entry here. Nothing else has to change.

    Name      shown as the title
    About     one line on what the script does
    Path      its file, from the repository root (spaces are encoded by the loader)
    PlaceIds  places it runs in; the first is the one "Play" joins
    UniverseId  optional: also matches the game's other places
    Accent    colour of the loader's bar, ticks and buttons for this game
    Preload   optional: { [getgenv() key] = url } sources the script reuses
]]

return {
    {
        Name = "Bee Swarm Simulator",
        About = "Farming, quests, hive and bosses",
        Path = "Games/BSS/Loader.lua",
        PlaceIds = { 1537690962 },
        Accent = Color3.fromRGB(246, 187, 66),
    },
    {
        Name = "Idle Potato Game",
        About = "Selling, upgrades and rebirths",
        Path = "Games/IPG/MainScript.lua",
        PlaceIds = { 122079988266644 },
        UniverseId = 9655897254,
        Accent = Color3.fromRGB(226, 150, 98),
        Preload = { TatoNexusRayfieldSrc = "https://sirius.menu/rayfield" },
    },
    {
        Name = "AFK Clone Obby",
        About = "Runs the courses, upgrades and rooms",
        Path = "Games/ACO/Main.lua",
        PlaceIds = { 122834286334543 },
        UniverseId = 10748155432,
        Accent = Color3.fromRGB(78, 228, 44),
    },
    {
        Name = "Flee the Facility",
        About = "ESP, autofarm, skill checks and freeing",
        Path = "Games/FTF/Main.lua",
        PlaceIds = { 893973440 },
        Accent = Color3.fromRGB(70, 150, 255),
    },
    {
        Name = "Lumber Tycoon 2",
        About = "Money and session stats, more on the way",
        Path = "Games/LT2/Main.lua",
        PlaceIds = { 13822889 },
        Accent = Color3.fromRGB(120, 200, 90),
    },
}
