--[[
    Configuration/Paused.lua
    Features that are switched off for everybody, whatever a saved config says. Their controls
    are drawn crossed out (Section:AddCrossed) and their settings stay in the config, untouched.

    Precise   touching Precise targets (Farm Precise, Stand In Precise and what belongs to them):
              accounts were kicked again and again with it on, cause unknown. Farm Precise Mark
              is not part of it. Set it to nil to bring everything back.
]]

return {
    Precise = "Switched off for now: it can get you kicked. It comes back once that is fixed.",
}
