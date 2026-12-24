--[[
    lib.luau
    Helpers for the tests.

        SIM.boot()                      starts Atlas X the way the executor does; from the bundle when
                                        DIST is set, from the files in src/ otherwise; the test build
                                        when BETA is set. It flies at 80 studs a second and walks at the
                                        game's own speed, as the tests were written for; SHIPPED = true
                                        keeps the speeds a new player gets, SETUP = true the questions of
                                        the very first start
        SIM.require("Game/Movement")    a module of the running Atlas X
        SIM.settings("a.b=true;c.d=Text")   changes settings, returns the ConfigManager
        SIM.open("Farming", "Field")    goes to a control the way the search does: its tab, its folder,
                                        its mini windows. Returns its frame
        SIM.panel("Farming", "Make Honey")  opens that mini window (and those it is opened from)
        SIM.push({ [path] = text }, 300)    a commit on GitHub's main branch; the raw files of "main" are the
                                        old ones for that many seconds more (0). SIM.commit is the last one,
                                        SIM.HEAD the address that tells it, SIM.asked[url] how often it was
                                        asked for; SIM.refused = true: that address answers nothing
        SIM.check("what", ok)           one expectation
        SIM.report()                    last line of every test: the errors so far
]]

local BASE = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/"
SIM.http["https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Assets/ToT.png"] = "\137PNG\r\n\26\n(the picture)"

-- GitHub: SIM.http holds the files as they are on main
do
    local RAW = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/"
    SIM.HEAD = "https://github.com/totemoflol/ToT-Nexus/info/refs?service=git-upload-pack"
    SIM.RAW = RAW
    local changed, parent = {}, {} -- by commit: the files that are another text than in the one after or before it
    local count = 0
    local function newCommit()
        count += 1
        local id = ("%040x"):format(0xabcdef00 + count)
        changed[id], parent[id] = {}, SIM.commit
        SIM.commit = id
        return id
    end
    newCommit()
    function SIM.push(files, late)
        local before = SIM.commit
        for path in pairs(files) do
            changed[before][path] = SIM.fileAt(before, path) or false
        end
        newCommit()
        for path, text in pairs(files) do
            changed[SIM.commit][path] = text
            if (late or 0) > 0 then
                task.delay(late, function()
                    SIM.http[RAW .. "main/" .. path] = text
                end)
            else
                SIM.http[RAW .. "main/" .. path] = text
            end
        end
        return SIM.commit
    end
    function SIM.fileAt(commit, path)
        while commit do
            local text = changed[commit][path]
            if text ~= nil then
                return text or nil
            end
            commit = parent[commit]
        end
        return SIM.http[RAW .. "main/" .. path] -- never changed
    end
    SIM.httpHandler = function(url)
        if url == SIM.HEAD then
            return not SIM.refused and ("001e# service=git-upload-pack\n00000159%s HEAD\0multi_ack agent=git\n0049%s refs/heads/main-old\n003d%s refs/heads/main\n0000"):format(
                SIM.commit, ("%040x"):format(7), SIM.commit) or nil
        end
        local commit, path = url:sub(#RAW + 1):match("^(%x+)/(.+)$")
        if url:sub(1, #RAW) == RAW and commit and changed[commit] then
            return SIM.fileAt(commit, path)
        end
        return nil
    end
end

do
    -- the app's own module loader becomes SIM.require
    local function expose(file, after)
        local text = SIM.http[BASE .. file]
        local at = text and (after == nil and 1 or text:find(after, 1, true))
        local first, last = nil, nil
        if at then
            first, last = text:find("local require = ...", at, true)
        end
        if first then
            SIM.http[BASE .. file] = text:sub(1, last) .. " SIM.require = require" .. text:sub(last + 1)
        end
    end
    expose("src/Loading/Bootstrap.lua")
    expose("dist/ToTHub.lua", 'BUNDLED_MODULES["Loading/Bootstrap"]')
    expose("Test/ToTHub.lua", 'BUNDLED_MODULES["Loading/Bootstrap"]')
    if BETA then
        SIM.http[BASE .. "src/Configuration/Channel.lua"] = 'return "beta"'
    end
    if not SETUP then
        FILESYS["AtlasX/cache/setup.txt"] = "asked" -- the questions of the first start (test `setup`)
    end
    for _, file in ipairs(SHIPPED and {} or { "src/Configuration/Defaults.lua", "dist/ToTHub.lua", "Test/ToTHub.lua" }) do
        for old, new in pairs({ ["tweenspeed = 1, --"] = "tweenspeed = 8, --", ["walkspeedenabled = true,"] = "walkspeedenabled = false," }) do
            local text = SIM.http[BASE .. file]
            local first, last = nil, nil
            if text then
                first, last = text:find(old, 1, true)
                assert(first, "no longer in the defaults: " .. old)
                SIM.http[BASE .. file] = text:sub(1, first - 1) .. new .. text:sub(last + 1)
            end
        end
    end

    function SIM.logged(text)
        for _, entry in ipairs(LOGS) do
            if entry.text:find(text, 1, true) then
                return entry
            end
        end
        return nil
    end

    function SIM.boot(limit)
        local file = DIST and (BETA and "Test/ToTHub.lua" or "dist/ToTHub.lua") or "Main.lua"
        local chunk, problem = loadstring(SIM.http[BASE .. file], "=AtlasX/" .. file)
        if not chunk then
            error(problem)
        end
        local startedAt = NOW
        task.spawn(chunk)
        SIM.runUntil(function()
            return SIM.logged("Loaded in") or #ERRORS > 10
        end, limit or 90)
        SIM.bootTime = NOW - startedAt
    end

    function SIM.check(what, ok)
        SIM.print(ok and "ok" or "FAIL", what)
    end

    function SIM.report(max)
        for i, entry in ipairs(ERRORS) do
            if i <= (max or 5) then
                SIM.print(("ERR %.2f %s\n%s"):format(entry.t - 100, entry.err, (entry.tb or ""):sub(1, 700)))
            end
        end
        SIM.print("errors", #ERRORS)
    end

    function SIM.printLogs(from, max)
        max = max or 100
        for i = from or 1, math.min(#LOGS, (from or 1) + max - 1) do
            local entry = LOGS[i]
            local text = entry.text:gsub("\n", " | "):sub(1, 260)
            SIM.print(("%7.2f %s %s"):format(entry.t - 100, entry.level:sub(1, 1), text))
        end
    end

    -- "key=value;key=value": true, false, numbers and texts
    function SIM.settings(text)
        local config = SIM.require("Configuration/ConfigManager")
        for pair in string.gmatch(text or "", "[^;]+") do
            local key, value = pair:match("^(.-)=(.*)$")
            if value == "true" then
                value = true
            elseif value == "false" then
                value = false
            else
                value = tonumber(value) or value
            end
            config.set(key, value)
        end
        return config
    end

    function SIM.window()
        return getgenv().AtlasX.Window
    end

    function SIM.find(root, test)
        for _, object in ipairs(root:GetDescendants()) do
            if test(object) then
                return object
            end
        end
        return nil
    end

    function SIM.named(root, name)
        return SIM.find(root, function(object)
            return object.Name == name
        end)
    end

    -- a control as the window keeps it ({ Frame, Text, Section }), brought on the screen. `inside`: a name
    -- on the way to it, when a tab has several of that name
    function SIM.control(tabName, text, inside)
        local window = SIM.window()
        local Search = SIM.require("UI/Search")
        local title = window.TabsByName[tabName].Title
        for _, item in ipairs(Search.find(window, text)) do
            if item.Text == text:lower() and item.Path[1] == title and (not inside or table.find(item.Path, inside)) then
                local entry
                task.spawn(function()
                    entry = Search.reveal(window, item)
                end)
                SIM.run(0.6)
                return assert(entry, "not there after all: " .. text)
            end
        end
        error("no control " .. text)
    end

    function SIM.open(tabName, text, inside)
        return SIM.control(tabName, text, inside).Frame
    end

    -- every mini window of a tab, those inside others too (they are made when the outer one is built)
    function SIM.panels(tabName)
        local list = {}
        for _, panel in ipairs(SIM.window().Panels) do
            if panel.From and panel.From.Tab.Name == tabName then
                table.insert(list, panel)
            end
        end
        return list
    end

    function SIM.panel(tabName, title)
        local window = SIM.window()
        window.TabsByName[tabName]:Select()
        for _, panel in ipairs(SIM.panels(tabName)) do
            if panel.Title == title then
                window:CloseOverlays()
                local chain = {}
                local at = panel
                while at do
                    table.insert(chain, 1, at)
                    at = at.From.Panel
                end
                for _, one in ipairs(chain) do
                    one:Open()
                    SIM.run(0.4)
                end
                return panel
            end
        end
        error("no mini window " .. title)
    end

    -- the names of all ScreenGuis, the game's own "ScreenGui" included
    function SIM.guis()
        local names = {}
        for _, root in ipairs(GUIROOTS) do
            for _, child in ipairs(root.ch) do
                table.insert(names, P(child, "Name"))
            end
        end
        table.sort(names)
        return table.concat(names, " ")
    end

    function SIM.countObjects()
        local count = 0
        for _, root in ipairs(GUIROOTS) do
            for _, child in ipairs(root.ch) do
                if P(child, "Name"):find("AtlasX", 1, true) then
                    count += 1 + #descendantsOf(child, {})
                end
            end
        end
        return count
    end

    -- what `seconds` of play cost
    function SIM.measure(label, seconds)
        local cpu, frames, sets, created = STAT.cpu, STAT.frames, STAT.propSets, STAT.created
        SIM.run(seconds)
        SIM.print(
            ("%-26s %.3f ms per frame, %.0f property sets and %.0f new objects per second"):format(
                label,
                (STAT.cpu - cpu) / (STAT.frames - frames) * 1000,
                (STAT.propSets - sets) / seconds,
                (STAT.created - created) / seconds
            )
        )
    end
end
