-- Atlas configs: the offer at the start, the picker, pasted text and what comes along.
-- DEFAULT is Atlas's own default.json with every key in it (2026-12-23, without its webhook block).
local DEFAULT = [==[
{"hive":{"beetypes":false,"bee":false,"mutas3":false,"stoprjgifted":false,"amount":50,"rjbeetypes":false,"feedtype":"Bitterberry","neonberry":false,"rjrarity":false},"misc":{"mobiletoggle":false,"console":false,"bqbuyconf":false,"followfieldblacklist":false,"anonymous":false,"follow":false,"rolldouble":false,"autorejoin2":false,"bqbuy":false,"bqdel2":false,"realpot":false,"farmmultiplefields":false,"dapperslots":5,"custompatterns":false,"bqdelconf":false},"combat":{"mondochicktime":15,"killmondochick":false,"crabmethod":"Walk","killkingbeetle":false,"killcrab":false,"babylove":false,"donatevials":false,"wlstingers":false,"killScorpion":false,"killtunnelbear":false,"craboil":false,"giftedvicious":false,"killWerewolf":false,"snail":false,"windymax":25,"viciousmin":1,"killMantis":false,"demonmask":false,"lootmondo":false,"killRhinoBeetle":false,"killSpider":false,"windymin":1,"killcommando":false,"viciousmax":12,"stingers":false,"starsaw":false,"killwindy":false,"commandomethod":"Walk","avoidmobs":true,"commandoshell":true,"killvicious":false,"killAphid":true,"commandohelp":false,"dmwhitelist":false,"mondopreptime":20,"mondoprep":false,"killLadybug":false,"wlstarsaw":false},"dispensers":{"coconut":false,"blueberry":false,"royaljelly":false,"treat":false,"strawberry":false,"robopass":false,"glue":false,"honey":false,"antpass":false},"autoquest":{"planters":false,"feedbees":false,"windshrine":false,"rileybee":false,"ragetokens":true,"gummybear":false,"buckobee":false,"treats":false,"enabled":false,"memorymatch":true,"onett":false,"beebear":false,"blackbear2":false,"pollen":true,"sciencebear":false,"puffshrooms":true,"oldtool":false,"goomethod":"Gumdrops","levelbees":false,"sharebeans":false,"pandabear":false,"bestwhitefield":false,"bestredfield":false,"toys":false,"claim2":false,"tools":false,"brownbear":false,"ants":false,"blackbear":false,"dapperbear":false,"dupedtokens":false,"mobs":true,"blooms":false,"rj":false,"honeybee":false,"allowedplanters":false,"craft":false,"goo":true,"xmas":false,"bestbluefield":false,"stickbug":false,"motherbear":false,"spiritbear":false,"rjbl":false,"polarbear":false},"face":{"balloons":false,"blooms":false,"bubbles":false,"refresh":false,"shiftlock":false,"gballoons":false,"gbubbles":false,"fires":false,"sldirection":"South","center":false,"method":"Shift Lock"},"convert":{"standInPreciseAt":75,"convertHiveBalloon":false,"instantType":false,"convertHoneyAt":100,"coconutAt":85,"convertHoney":true,"resetWhenConverting":false,"convert6xBubbleBloat":false,"festivegift":false,"autoHoneyMask":false,"alwaysConvertBalloon":false,"timeToWait":15,"coconut":false,"waitBeforeConverting":false,"standInPrecise":true,"useEnzymesBalloon":false,"convertField":false,"convertHiveBalloonAt":30,"defaultMask":"Diamond Mask","instantToggle":false},"boosters":{"min":1,"wanted":1,"required":false,"enabled2":false,"allowed":false,"fieldsblacklist":false},"vars":{"walkspeedenabled":false,"movement":"Walk","cannon":false,"tweenspeed":6,"walkspeed":45,"jumpshortcuts":false,"walkspeed2":1.5,"walkdynamic":false},"sprouts":{"enabled":false,"plant":false,"plantday":false,"collect":true,"amount":false,"fieldsblacklist":false,"rarity3":false,"left":0,"plantnight":false},"stickbug":{"enabled":false,"loot":false,"totem":true,"maintain":false,"circle":true,"tickets":false,"spawn":false},"amulet":{"ant":false,"rbc3":false,"kb3":false,"rbc4":false,"ant4":false,"sb3":false,"kb2":false,"star3":false,"sb4":false,"sb":false,"snail4":false,"rbc":false,"sb2":false,"moon4":false,"kb4":false,"rbc2":false,"ant2":false,"snail":false,"ant3":false,"snail2":false,"star4":false,"kb":false,"snail3":false},"memorymatch":{"night":false,"basic":false,"mega":false,"extreme":false,"blacklist":false},"rbc":{"passcooldown":0,"rerollmin":10,"upgrades":false,"mask":false,"rerollquests":false,"redtool":"Dark Scythe","bluemask":"Diamond Mask","cogconvert":false,"cogupgrades":true,"rerollupgrades":false,"materialsenabled":false,"buypass":false,"whitemask":"Gummy Mask","trackmobs":false,"preset":"Blue","disableroundend":false,"maskround":5,"homepage":false,"stoproundend":false,"whitetool":"Gummyballer","highestcogmax":9,"maxround":15,"highestcog":false,"precise":false,"rerollbees":false,"bestwhitefield":false,"bestredfield":false,"bestbluefield":false,"buydrives":false,"rerollbeesmax":2,"tool":false,"goldcogmowers":true,"homepagemin":1,"precisemin":5,"enabled":false,"toolround":4,"upgradesenabled":false,"materials":false,"rerollupgmax":2,"goomethod":"Gumdrops","redmask":"Demon Mask","usedrives":false,"bluetool":"Tide Popper"},"beesmas":{"roboparty":false,"snowmachine":false,"gummybeacon3":false,"wintermm":false,"snowflake":false,"stockings":false,"coolbreeze":false,"snowbear":false,"honeymaskforwreath":false,"beesmasfeast":false,"partyspawn":false,"samovar":false,"gummybeacon":false,"partymobsbl2":false,"onettlidart":false,"snowflakeAt":95,"candles":false,"gingerbreadhouse":false,"gummybeacon2":false},"detected":{"fastcoconuttween":false,"fastraretween":false,"rares":false,"background":false,"fastshowertween":false},"antilag":{"stations":false,"precise":false,"balloons":false,"flowers":false,"norender":false,"bssui":false,"dupedtokens":false,"tokens":false,"main":false,"textures":false,"bees":false,"decorations":false,"particles":false,"players":false},"toys":{"windshrine":false,"conversions":2,"stickerprinter":false,"stackselect":false,"enabled":false,"sproutsummoner":false,"meteor":false,"route":false,"hiddenstickers":false,"discardselect":false,"stickerstacker":false,"intwhitelist":false,"wealthclock":false,"prog":false,"farmwinds":false,"shrineamount":1,"interrupt":true,"stackmethod":"Tickets","materials2":false,"printereggs":false,"discardstickers":false,"windsblacklist":false,"materials":false,"nectarcondenser":false,"honeystorm":false,"nectars":false,"progblender":true,"shrineitem":""},"ant":{"enabled":false,"antpass":false},"planters":{"manual":{"farmfield":false,"planter3":{"harvestatpercentage":true,"plant":false,"ignoresmoking":false,"lastfield":false,"field2":"None","field1":"Dandelion Field","harvest":false,"harvestat":100,"planter":"Plastic Planter","field4":"None","field3":"None","harvestaftertime":false,"timetoharvest":4},"planter2":{"harvestatpercentage":true,"plant":false,"ignoresmoking":false,"lastfield":false,"field2":"None","field1":"Dandelion Field","harvest":false,"harvestat":100,"planter":"Plastic Planter","field4":"None","field3":"None","harvestaftertime":false,"timetoharvest":4},"planter1":{"harvestatpercentage":true,"plant":false,"ignoresmoking":false,"lastfield":false,"field2":"None","field1":"Dandelion Field","harvest":false,"harvestat":100,"planter":"Plastic Planter","field4":"None","field3":"None","harvestaftertime":false,"timetoharvest":4}},"method":"Manual","cycles":{"cycle1":{"planter2":{"planter":"None","field":"Dandelion Field"},"planter1":{"planter":"None","field":"Dandelion Field"},"harvestat":100,"ignoresmoking":false,"harvestatpercentage":true,"planter3":{"planter":"None","field":"Dandelion Field"},"harvestaftertime":false,"timetoharvest":2},"cycle2":{"planter2":{"planter":"None","field":"Dandelion Field"},"planter1":{"planter":"None","field":"Dandelion Field"},"harvestat":100,"ignoresmoking":false,"harvestatpercentage":true,"planter3":{"planter":"None","field":"Dandelion Field"},"harvestaftertime":false,"timetoharvest":2},"started":false,"lastcycle":false},"rewards":{"enabled":false,"swirledwax":false,"causticwaxp":false,"smoothie":false,"causticwax":false,"swirledwaxp":false},"enabled":false,"nectar":{"satisfying":false,"ignoresmoking":false,"invigoratinglastfield":"","motivating":false,"motivatingp":2,"comfortingp":1,"invigorating":false,"comforting":false,"harvestat":100,"invigoratingmin2":16,"satisfyinglastfield":"","comfortinglastfield":"","harvestaftertime":true,"timetoharvest":2,"farmfield":false,"harvestatpercentage":false,"blacklistedfields":false,"ignorefielddeg":true,"satisfyingmin2":16,"preset":"Custom","motivatingmin2":16,"invigoratingp":5,"refreshing":false,"refreshinglastfield":"","satisfyingp":3,"refreshingmin2":16,"motivatinglastfield":"","refreshingp":4,"comfortingmin2":16,"allowedplanters":false}},"autofarm":{"patternblacklist":false,"smileytime":4,"farmshowers":true,"badgebl":false,"farmfires":false,"farmbadges":false,"guidingfieldblacklist":false,"enabled":false,"autosprinkler":false,"farmcoconuts":true,"farmprecisemark":true,"farmblooms":false,"patternstart":"Center","scorchingscore":0,"farmfireflies":false,"badgep":"Lowest Pollen Needed","autopopstar":true,"badgesclaim":false,"farmprecise":true,"farmtriangulate":false,"autoscorchingstar":true,"farmdupedtokens":true,"pattern":"CornerXSnake","dupedtokens":false,"prioritytokens":false,"farmpetals":true,"farmfuzzbombs":false,"farmcombococonuts":true,"farmleaves":false,"farmbubbles":false,"autogummystar":true,"combofield":false,"ignorehoneytokens":false,"field3":"None","farmballoons2":false,"sprinklerpos":"Center","farmposition":false,"farmmarks":false,"farmpuppyball":true,"autoxflame":false,"field1":"Dandelion Field","field2":"None","farmmeteorshowers":false,"farmclouds":true,"fieldinterval":10,"trackprecise":false,"autoguidingstar":false,"comboamount":0,"farmposenabled":false,"patternenabled":false,"autodig":false,"precisemin":30},"puffshrooms":{"enabled":false,"rarity":"Common","max":15,"maintain":false,"highlvlpriority":false,"mintime":30,"blacklistedfields":false,"min":1,"priorityfields":false}}
]==]

SIM.layoutEvery = 1
local Http = game:GetService("HttpService")
local PLAYER = game:GetService("Players").LocalPlayer.Name

-- DEFAULT with some of its values changed: { ["autofarm.enabled"] = true, ... }
local function variant(changes)
    local config = Http:JSONDecode(DEFAULT)
    for path, value in pairs(changes) do
        local node, parts = config, string.split(path, ".")
        for index = 1, #parts - 1 do
            node = node[parts[index]]
        end
        node[parts[#parts]] = value
    end
    return Http:JSONEncode(config)
end

local MINE = variant({ -- a real one
    ["autofarm.enabled"] = true, ["autofarm.autodig"] = true, ["autofarm.field1"] = "Pepper Patch", ["autofarm.farmmarks"] = true,
    ["autoquest.enabled"] = true, ["autoquest.claim2"] = { ["Spirit Bear"] = true }, ["autoquest.spiritbear"] = true,
    ["autoquest.tools"] = true, ["autoquest.toys"] = true, ["autoquest.bestbluefield"] = "Bamboo Field",
    ["combat.killMantis"] = true, ["combat.killWerewolf"] = true, ["convert.standInPreciseAt"] = 32, ["toys.wealthclock"] = true,
    ["vars.movement"] = "Tween", ["vars.walkspeed"] = 73, ["vars.walkspeedenabled"] = true, ["rbc.usedrives"] = { Red = true },
})
local FULL = variant({ -- what else differs between the two
    ["autofarm.pattern"] = "My Zigzag", ["autofarm.prioritytokens"] = { ["1674871631"] = true, ["999"] = true },
    ["combat.wlstingers"] = { ["Coconut Crab"] = true }, ["boosters.enabled2"] = true, ["boosters.allowed"] = { ["Red Field Booster"] = true },
    ["memorymatch.mega"] = true, ["dispensers.honey"] = true, ["toys.discardstickers"] = true, ["misc.bqdel2"] = true,
    ["planters.enabled"] = true, ["planters.manual.planter1"] = { plant = true, planter = "Tacky Planter", field1 = "Rose Field",
        field2 = "Clover Field", field3 = "None", field4 = "None", timetoharvest = 3 },
    ["planters.nectar.comforting"] = true, ["planters.rewards.enabled"] = true,
    ["puffshrooms.rarity"] = "Epic", ["puffshrooms.blacklistedfields"] = { ["Rose Field"] = true },
    ["sprouts.fieldsblacklist"] = { ["Clover Field"] = true }, ["rbc.enabled"] = true, ["rbc.mask"] = true, ["rbc.usedrives"] = { Red = true },
    ["rbc.upgrades"] = { Beta = true, Alpha = true }, ["vars.walkdynamic"] = true, ["vars.walkspeed2"] = 3, ["detected.fastshowertween"] = true,
    ["amulet.kb2"] = true, ["toys.route"] = { { Type = "Purchase", Data = { "Jar" } } }, ["toys.prog"] = true,
    ["beesmas.snowbear"] = true, ["beesmas.samovar"] = true,
    webhook = { enabled = true, url = "https://example.com/SECRET", key = "SECRET" },
})

FOLDERS["atlas"] = true
FILESYS["atlas/default.json"] = DEFAULT
FILESYS["atlas/Preset 1.json"] = MINE
FILESYS["atlas/Big One.json"] = FULL
FILESYS["atlas-" .. PLAYER .. ".json"] = "Preset 1.json"
local before = table.clone(FILESYS)

SIM.boot()
SIM.run(4)
local Config = SIM.require("Configuration/ConfigManager")
local window = SIM.window()

local function dialog()
    return window.Main:FindFirstChild("Dialog", true)
end
local function items()
    local list = {}
    for _, label in ipairs(dialog().List:GetChildren()) do
        list[label.Text] = label.Name
    end
    return list
end
local function press(text)
    for _, button in ipairs(dialog().Buttons:GetChildren()) do
        if button:IsA("GuiButton") and button.Label.Text == text then
            SIM.check("pressed " .. text, (SIM.press(button)))
            break
        end
    end
    SIM.run(1)
end

SIM.check("asked at the start, about the one Atlas loads", dialog() ~= nil and dialog().Text.Text:find('"Preset 1"', 1, true) ~= nil)
local shown = items()
for text, kind in pairs(shown) do
    SIM.print(kind .. "\t" .. text)
end
SIM.check("it lists what is on and not here", shown["Quest tasks: tools"] == "Item" and shown["Aphids"] == "Item" and shown["Puppy balls"] == "Item")
SIM.check("not what is off, or belongs to something off", not shown["Sticker Printer"] and not shown["Robo Bear: using drives"])
SIM.check("Precise is said to be off for now", shown["Precise Targets"] == "Item")
if PICTURE then
    SIM.snap("offer")
end
local theme, own = Config.get("ui.theme"), Config.currentName()
SIM.settings("ui.theme=Ocean")
press("Convert And Use")
SIM.check("the panel is gone", dialog() == nil)
SIM.check("a config of its own, loaded", Config.currentName() == "Preset 1" and Config.exists("Preset 1") and Config.exists(own))
SIM.check("farming", Config.get("autofarm.enabled") and Config.get("autofarm.field1") == "Pepper Patch" and Config.get("autofarm.farmmarks"))
SIM.check("walking", Config.get("vars.walkspeed") == 73 and Config.get("vars.movement") == "Tween")
SIM.check("mobs", Config.get("combat.bugtypes").Mantis and Config.get("combat.bugtypes").Werewolf and not Config.get("combat.bugtypes").Ladybug)
local givers = Config.get("autoquest.npcs")
SIM.check("quests: the giver, and it farms for them", givers["Spirit Bear"] and not givers["Black Bear"] and Config.get("autoquest.farm"))
SIM.check("the Wealth Clock needs the main switch here", Config.get("toys.enabled") and Config.isMember("toys.list", "Wealth Clock"))
SIM.check("a corner Atlas has and we do not", Config.get("autofarm.patternstart") == "Closest")
SIM.check("the window stays the player's", Config.get("ui.theme") == "Ocean" and theme ~= "Ocean")

-- a setting that is off in Atlas and a list here is saved like any other
Config.set("combat.dmwhitelist", { ["King Beetle"] = true })
SIM.settings("autofarm.enabled=false")
SIM.run(4)
Config.load("Preset 1")
SIM.check("changed after the conversion, saved, loaded", Config.isMember("combat.dmwhitelist", "King Beetle"))

-- the other file, through the list in the Config tab's code
SIM.require("UI/ConvertDialog").show(window, Config.readAtlas("Big One"), "Big One", function(ok, name, loaded)
    SIM.check("only converted", ok and name == "Big One" and not loaded)
end)
SIM.run(0.5)
shown = items()
for _, text in ipairs({ "Robo Bear: using drives", "Planter rewards", "King Beetle Amulet rolls", "Deleting stickers", "Deleting beequips",
    "Fast flights to showers (they can get you kicked)", "Ability tokens to pick up first: 1", "Pattern My Zigzag: now Snake", "Beesmas: Snow Bear" }) do
    SIM.check("listed: " .. text, shown[text] == "Item")
end
if PICTURE then
    SIM.snap("long")
end
press("Only Convert")
SIM.check("the webhook is listed, its address is not taken", shown["Discord webhook"] == "Item"
    and not FILESYS["AtlasX/configs/Big One.json"]:find("SECRET", 1, true))
SIM.check("the loaded one stays", Config.currentName() == "Preset 1")
Config.load("Big One")
SIM.settings("autofarm.enabled=false;planters.enabled=false;progression.enabled=false")
local slot = Config.get("planters.slot1")
SIM.check("planters", slot.enabled and slot.planter == "Tacky Planter" and slot.field == "Rose Field" and slot.field2 == "Clover Field"
    and slot.planter2 == "Same" and slot.hours == 3 and Config.get("planters.cycles") == 2 and Config.isMember("planters.nectars", "Comforting"))
SIM.check("sets", Config.isMember("combat.wlstingers", "Coconut Crab") and not Config.isMember("combat.wlstingers", "Vicious Bee")
    and Config.isMember("toys.boosters", "Red Field Booster") and not Config.isMember("toys.boosters", "Blue Field Booster")
    and Config.isMember("autofarm.prioritytokens", "Ticket") and Config.isMember("toys.list", "Samovar") and Config.isMember("toys.list", "Honey Dispenser"))
SIM.check("puffshrooms and sprouts", Config.isMember("puffshrooms.rarities", "Epic") and not Config.isMember("puffshrooms.rarities", "Rare")
    and Config.isMember("puffshrooms.blacklist", "Rose Field") and not Config.isMember("sprouts.fields", "Clover Field") and Config.isMember("sprouts.fields", "Rose Field"))
SIM.check("Robo Bear", Config.get("rbc.usemask") and Config.get("rbc.preset") == "Blue" and Config.get("rbc.redtool") == "Dark Scythe" and Config.get("rbc.upgrades") == "Alpha, Beta")
SIM.check("speed", Config.get("vars.dynamicwalkspeed") and Config.get("vars.dynamicwalkspeedmult") == 2)
SIM.check("the route", #Config.get("progression.route") == 1)
SIM.check("nothing that deletes or gets you kicked", not Config.get("hive.bqdelete") and not Config.get("toys.autodelete") and not Config.get("detected.fastshowertween"))

-- a file in which a value has another type than the setting: what is set is saved all the same (seen live:
-- Stay A Bit Longer came back on after every start, an old version had saved it as a number)
FILESYS["AtlasX/configs/Old One.json"] = [==[{"convert":{"waitBeforeConverting":6,"timeToWait":6},"combat":{"wlstingers":false},"autofarm":{"enabled":false}}]==]
Config.load("Old One")
SIM.check("the number is read as a switch and its seconds", Config.get("convert.waitBeforeConverting") == true and Config.get("convert.timeToWait") == 6)
Config.set("convert.waitBeforeConverting", false)
Config.set("combat.wlstingers", { ["King Beetle"] = true })
SIM.run(4)
Config.load("Preset 1")
Config.load("Old One")
SIM.check("switched off, it stays off", Config.get("convert.waitBeforeConverting") == false)
SIM.check("a list over Atlas's false", Config.isMember("combat.wlstingers", "King Beetle") and not Config.isMember("combat.wlstingers", "Vicious Bee"))
SIM.settings("autofarm.enabled=false")
-- converted before ToT Hub could feed bees: Atlas's own switch is still in the file, ours stays off
FILESYS["AtlasX/configs/Old Two.json"] = [==[{"autoquest":{"feedbees":true,"treats":true,"enabled":true},"atlasx":{"autoquest":{"farm":true}}}]==]
Config.load("Old Two")
SIM.check("an old converted config does not start feeding bees", Config.get("autoquest.farm") == true and Config.get("autoquest.feedbees") == false)
Config.load("Preset 1")

-- pasted
SIM.check("an Atlas config is told by its text", Config.pastedAtlas(MINE) ~= nil)
SIM.check("our own is not one", Config.pastedAtlas(Config.encode()) == nil and Config.pastedAtlas("{}") == nil and Config.pastedAtlas("hello") == nil)
local box = SIM.find(SIM.open("Config", "Import Config"), function(object)
    return object:IsA("TextBox")
end)
box:CaptureFocus()
box.Text = MINE
SIM.unfocus(true)
SIM.run(1)
SIM.check("pasting it asks too, over the mini window", dialog() ~= nil and #window.Layers == 2)
press("Cancel")
SIM.check("Cancel does nothing", dialog() == nil and not Config.exists("Preset 2") and #window.Layers == 1)
SIM.check("Settings has the list", SIM.open("Config", "Convert Atlas Config") ~= nil)
window:CloseOverlays()

for path, text in pairs(before) do
    SIM.check("untouched: " .. path, FILESYS[path] == text)
end
-- answered: not asked again
SIM.require("UI/ConvertDialog").offer(window, PLAYER, function() end)
SIM.run(3)
SIM.check("asked only once", dialog() == nil)
SIM.printLogs(2, 20)
SIM.report()
