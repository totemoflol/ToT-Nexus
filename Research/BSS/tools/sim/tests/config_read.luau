-- Second half: another build starts with those files (FILESYS) and must have the same settings (WANTED).
SIM.layoutEvery = 0
SIM.boot()
SIM.run(2)
local config = SIM.require("Configuration/ConfigManager")
local Util = SIM.require("Core/Util")
local same, other = 0, 0
local TAKEN_OVER = { ["progression.bestfield"] = true } -- read once and turned into autofarm.fieldchoice (scene fieldchoice)
for flag, value in pairs(Util.jsonDecode(WANTED)) do
    if TAKEN_OVER[flag] or Util.valuesEqual(config.get(flag), value) then
        same += 1
    else
        other += 1
        SIM.print("differs", flag, Util.jsonEncode({ written = value, read = config.get(flag) }))
    end
end
SIM.check(same .. " settings are the same", same > 200)
SIM.check(other .. " are different", other == 0)
SIM.report()
