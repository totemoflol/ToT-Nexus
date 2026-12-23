-- Pictures of the tabs after two minutes of farming (run.py --pictures). THEMES and TABS are lists
-- with commas; "Farming/Field Settings" opens only that folder.
SIM.layoutEvery = 0
SIM.boot()
SIM.run(2)
SIM.settings("autofarm.enabled=true;autofarm.field1=Sunflower Field;toys.enabled=true;planters.enabled=true")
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
