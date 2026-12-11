--[[
    Core/FileSystem.lua
    Safe wrapper over the executor file API. Every function returns
    (ok, resultOrError) and never throws, so a missing API only disables
    saving instead of breaking Atlas X.

    All paths are relative to the executor workspace folder.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")

local FileSystem = {}

FileSystem.ROOT = "AtlasX"

function FileSystem.available()
    return Env.hasFileSystem()
end

-- Creates every folder in "a/b/c" (makefolder is not recursive everywhere).
function FileSystem.ensureFolder(path)
    if not (Env.makefolder and Env.isfolder) then
        return false, "folder API unavailable"
    end
    local current = ""
    for part in string.gmatch(path, "[^/]+") do
        current = current == "" and part or (current .. "/" .. part)
        local okCheck, exists = pcall(Env.isfolder, current)
        if not (okCheck and exists) then
            local ok, err = pcall(Env.makefolder, current)
            if not ok then
                return false, tostring(err)
            end
        end
    end
    return true
end

local function parentFolder(path)
    return string.match(path, "^(.*)/[^/]+$")
end

function FileSystem.exists(path)
    if not Env.isfile then
        return false
    end
    local ok, result = pcall(Env.isfile, path)
    return ok and result == true
end

function FileSystem.read(path)
    if not Env.readfile then
        return false, "readfile unavailable"
    end
    if not FileSystem.exists(path) then
        return false, "file not found: " .. path
    end
    local ok, result = pcall(Env.readfile, path)
    if not ok then
        return false, tostring(result)
    end
    return true, result
end

--[[
    Writes `content` to `path`.
    Protection against half-written files (the failure Pass 5's config
    protection addressed): the previous content is kept as `<path>.bak`
    and the new file is read back and compared after writing.
]]
function FileSystem.write(path, content, keepBackup)
    if not Env.writefile then
        return false, "writefile unavailable"
    end
    local folder = parentFolder(path)
    if folder then
        FileSystem.ensureFolder(folder)
    end

    if keepBackup and FileSystem.exists(path) then
        local okOld, old = FileSystem.read(path)
        if okOld and old ~= content then
            pcall(Env.writefile, path .. ".bak", old)
        end
    end

    local ok, err = pcall(Env.writefile, path, content)
    if not ok then
        return false, tostring(err)
    end

    local okRead, written = FileSystem.read(path)
    if okRead and written ~= content then
        -- One retry, then report.
        pcall(Env.writefile, path, content)
        okRead, written = FileSystem.read(path)
        if not okRead or written ~= content then
            return false, "verification failed for " .. path
        end
    end
    return true
end

function FileSystem.delete(path)
    if not Env.delfile then
        return false, "delfile unavailable"
    end
    local ok, err = pcall(Env.delfile, path)
    if ok then
        return true
    end
    return false, tostring(err)
end

-- Lists file names (not full paths) in `folder` ending with `extension`.
function FileSystem.list(folder, extension)
    if not Env.listfiles then
        return {}
    end
    local ok, files = pcall(Env.listfiles, folder)
    if not ok or type(files) ~= "table" then
        return {}
    end
    local names = {}
    for _, file in ipairs(files) do
        local normalized = string.gsub(file, "\\", "/")
        local name = string.match(normalized, "([^/]+)$") or normalized
        if not extension or string.sub(name, -#extension) == extension then
            table.insert(names, name)
        end
    end
    table.sort(names)
    return names
end

return FileSystem
