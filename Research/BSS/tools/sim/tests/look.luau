-- Pictures of the tabs after two minutes of farming (run.py --pictures). THEMES and TABS are lists
-- with commas; "Farming/Field Settings" opens only that folder.
SIM.layoutEvery = 0
SIM.boot()
SIM.run(2)
SIM.settings("autofarm.enabled=true;autofarm.field1=Sunflower Field;toys.enabled=true;planters.enabled=true")
-- quests as they stood on the owner's account, for the Quests tab
local world = SIM.w
world.quests.Skirmish = {
    Name = "Riley Bee: Skirmish",
    NPC = "Riley Bee",
    Tasks = {
        { Type = "Collect Pollen", Zone = "Mushroom Field", Description = "Collect 313,750,000 Pollen from the Mushroom Field." },
        { Type = "Defeat Monsters", MonsterType = "Ladybug", Description = "Defeat 10 Ladybugs." },
    },
}
world.progress.Skirmish = { { 0.14, 45213366, 313750000 }, { 0.5, 5, 10 } }
world.quests.Sky = {
    Name = "The Sky Over The Stump",
    NPC = "Spirit Bear",
    Tasks = {
        { Type = "Collect Pollen", Color = "White", Description = "Collect 1,300,000,000 White Pollen." },
        { Type = "Use Items", Item = "CloudVial", Description = "Use 3 Cloud Vials." },
        { Type = "Donate To Wind Shrine", Item = "Glue", Description = "Donate 10 Glues to the Wind Shrine" },
    },
}
world.progress.Sky = { { 1, 2e10, 1.3e9 }, { 0, 0, 3 }, { 1, 10, 10 } }
world.stats.Quests.Active = { { Name = "Skirmish" }, { Name = "Sky" } }
SIM.settings("").set("autoquest.npcs", { ["Riley Bee"] = true, ["Spirit Bear"] = true })
SIM.run(120, 1 / 15)
SIM.layoutEvery = 1
local window = SIM.window()
for _, theme in ipairs(string.split(THEMES or "Galaxy", ",")) do
    SIM.settings("ui.theme=" .. theme)
    for _, wanted in
        ipairs(
            string.split(TABS or "Home,Farming,Combat,Quests,Progression,Planters,Hive,Toys,RBC,Config,Debug,Console,Special", ",")
        )
    do
        local name, folder = wanted:match("^([^/]+)/?(.*)$")
        local tab = window.TabsByName[name]
        tab:Select()
        if folder ~= "" then
            for _, section in ipairs(tab.Sections) do
                section:SetCollapsed(section.Name ~= folder)
            end
        end
        SIM.run(1.5)
        SIM.snap((theme .. "-" .. wanted):gsub("%W+", "-"))
    end
end
SIM.report()
