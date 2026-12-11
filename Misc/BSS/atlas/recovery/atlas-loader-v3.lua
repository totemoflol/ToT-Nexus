--=============================================================================
-- Atlas client loader v3 - guarded restoration candidate
--
-- This executes the captured original Luraph runtime, not the readable
-- pass-5 reconstruction. The latter is analysis output and still lacks the
-- U/__vm/__closure/upvalue runtime scaffold required to run independently.
--
-- Execution chain:
--   fetch captured VM source + matching buffer
--   -> compile VM source as "Luraph"
--   -> call compiled chunk with the decoded VM buffer
--   -> call the returned entry function with the loader's varargs
--
-- Runtime status: user-confirmed on Delta; the UI and feature interactions work.
-- Startup pacing spreads the VM's central instruction-dispatch loop across
-- scheduler frames while the Atlas entry starts. The encoded Atlas buffer is
-- unchanged; the original VM source remains preserved beside this paced copy.
--
-- Payloads are hosted in:
--   totemoflol/ToT-Nexus, branch main
--   Misc/BSS/atlas/recovery/
--=============================================================================

local SRC_URL = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/atlas/recovery/atlas-recovered-vm-paced.lua"
local BUF_URL = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/atlas/recovery/atlas-vm-buffer.bin.b64"

local EXPECTED_SOURCE_FILE_BYTES = 232954
local EXPECTED_VM_SOURCE_BYTES = 232808
local EXPECTED_BUFFER_BYTES = 1859437
local EXPECTED_BUFFER_B64_BYTES = 2479252

-- Pure-Luau decoder workload per frame. Lower this to spread the decode more
-- gently (at the cost of more frames); the native crypt decoder is preferred.
local BASE64_BLOCKS_PER_FRAME = 4096

-- Values published in Misc/BSS/atlas/recovery/README.md.
local EXPECTED_SOURCE_SHA256 = "463d2c444210a62d0d3fe4eea68eef6bc15bd9f2c9e5d37fbaf6b3efc1cf0cab"
local EXPECTED_BUFFER_SHA256 = "d0d5ef978112ed5a1cf9c8fe397e29076b86e6c5503d682184eab39ef32a9a28"

-- Keep the duplicate-load guard, but do not set it until the executor check
-- passes. Pre-entry failures clear it; post-entry failures keep it set.
if _G.loading then
    return
end

local identityFn = getthreadidentity
local identityOk, identity = false, nil
if type(identityFn) == "function" then
    identityOk, identity = pcall(identityFn)
end

if not identityOk or type(identity) ~= "number" or identity < 8 then
    local function notifyUnsupported()
        local ok, starterGui = pcall(function()
            return game:GetService("StarterGui")
        end)
        if not ok or not starterGui then
            return
        end

        if type(cloneref) == "function" then
            local cloneOk, clone = pcall(cloneref, starterGui)
            if cloneOk and clone then
                starterGui = clone
            end
        end

        pcall(function()
            starterGui:SetCore("SendNotification", {
                Title = "Warning",
                Text = "Your executor is not supported.",
                Duration = 10,
            })
        end)
    end

    notifyUnsupported()
    return
end

_G.loading = true

-- Once Atlas's entry function is entered, a failure may have left partial UI
-- or hooks behind. In that case keep the guard set to avoid duplicate startup.
-- Failures before entry are safe to retry, so those clear the guard.
local atlasEntryStarted = false
local atlasPacingEnabled = false
local atlasPreviousPacingFlag

local function pack(...)
    return { n = select("#", ...), ... }
end

local unpackValues = table.unpack or unpack

local function getCryptoApi()
    if type(getgenv) == "function" then
        local ok, environment = pcall(getgenv)
        if ok and type(environment) == "table" and environment.crypt then
            return environment.crypt
        end
    end
    return crypt
end

local function verifySha256(data, expected, label)
    -- SHA-256 checking is enabled only when the executor exposes crypt.hash.
    -- Size and format checks remain active when this optional API is absent.
    local crypto = getCryptoApi()
    local hashFn = crypto and crypto.hash
    if type(hashFn) ~= "function" then
        return false
    end

    local ok, digest = pcall(hashFn, data, "sha256")
    if not ok or type(digest) ~= "string" then
        return false
    end

    digest = string.lower(digest)
    if digest ~= expected then
        error("Atlas loader: SHA-256 mismatch for " .. label, 0)
    end

    return true
end

local function buildRecoveryReport(vmChunk, entryFunction, environment)
    local lines = {
        "Atlas V3 runtime recovery probe",
        "This file contains metadata only; it does not dump player data.",
        "",
    }

    local debugger = debug
    local getUpvalueFn = type(debugger) == "table" and debugger.getupvalue or nil
    local getInfoFn = type(debugger) == "table" and debugger.getinfo or nil

    if type(getUpvalueFn) ~= "function" then
        getUpvalueFn = getupvalue
    end

    if type(getUpvalueFn) ~= "function" then
        lines[#lines + 1] = "No supported getupvalue API was found."
        return table.concat(lines, "\n")
    end

    local visited = {}
    local inspectedFunctions = 0
    local maxFunctions = 64
    local maxLines = 300

    local function describe(value)
        local valueType = type(value)

        if valueType == "string" then
            return "string(len=" .. #value .. ")"
        elseif valueType == "table" then
            local keyCount = 0
            local functionCount = 0
            local tableCount = 0

            for _, nested in pairs(value) do
                keyCount = keyCount + 1
                if type(nested) == "function" then
                    functionCount = functionCount + 1
                elseif type(nested) == "table" then
                    tableCount = tableCount + 1
                end
                if keyCount >= 256 then
                    break
                end
            end

            return "table(keys_seen=" .. keyCount ..
                ", functions_seen=" .. functionCount ..
                ", tables_seen=" .. tableCount .. ")"
        elseif valueType == "function" then
            if type(getInfoFn) == "function" then
                local ok, info = pcall(getInfoFn, value, "nS")
                if ok and type(info) == "table" then
                    return "function(name=" .. tostring(info.name or "?") ..
                        ", source=" .. tostring(info.short_src or "?") .. ")"
                end
            end
            return "function"
        end

        return valueType
    end

    local inspectFunction
    inspectFunction = function(fn, label, depth)
        if type(fn) ~= "function" or visited[fn] or inspectedFunctions >= maxFunctions then
            return
        end

        visited[fn] = true
        inspectedFunctions = inspectedFunctions + 1
        lines[#lines + 1] = ""
        lines[#lines + 1] = label

        for index = 1, 96 do
            if #lines >= maxLines then
                return
            end

            local ok, upvalueName, upvalueValue = pcall(getUpvalueFn, fn, index)
            if not ok then
                lines[#lines + 1] = "  upvalue reader error at " .. index
                break
            end
            if upvalueName == nil then
                break
            end

            lines[#lines + 1] = "  [" .. index .. "] " ..
                tostring(upvalueName) .. " = " .. describe(upvalueValue)

            if depth > 0 and type(upvalueValue) == "function" then
                inspectFunction(upvalueValue, label .. " -> " .. tostring(upvalueName), depth - 1)
            elseif depth > 0 and type(upvalueValue) == "table" then
                local found = 0
                for key, nested in pairs(upvalueValue) do
                    if type(nested) == "function" then
                        found = found + 1
                        inspectFunction(
                            nested,
                            label .. " -> " .. tostring(upvalueName) .. "[" .. tostring(key) .. "]",
                            depth - 1
                        )
                        if found >= 8 or inspectedFunctions >= maxFunctions or #lines >= maxLines then
                            break
                        end
                    end
                end
            end
        end
    end

    inspectFunction(vmChunk, "Compiled VM chunk", 1)
    inspectFunction(entryFunction, "Returned Atlas entry", 2)

    lines[#lines + 1] = ""
    lines[#lines + 1] = "Global visibility check (these may be lexical upvalues, not globals):"
    local names = {"U", "__vm", "__closure", "ref", "up", "val"}
    for _, name in ipairs(names) do
        lines[#lines + 1] = "  " .. name .. " = " .. type(environment[name])
    end

    for index = 1, 53 do
        local name = "u" .. index
        if environment[name] ~= nil then
            lines[#lines + 1] = "  " .. name .. " = " .. describe(environment[name])
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "Functions inspected: " .. inspectedFunctions
    return table.concat(lines, "\n")
end

local function executeAtlas(...)
    local env = _G
    if type(getgenv) == "function" then
        local envOk, candidateEnv = pcall(getgenv)
        if envOk and type(candidateEnv) == "table" then
            env = candidateEnv
        end
    end

    -- Capture the scheduler wait function once. The helper yields only when
    -- task.wait exists, keeping compatibility with reduced executor globals.
    local taskApi = task
    local taskWait = type(taskApi) == "table" and taskApi.wait or nil
    local function yieldFrame()
        if type(taskWait) == "function" then
            taskWait()
        end
    end

    -- Expose the common request alias expected by some executor payloads.
    local requestAlias = env.request or request
    if env.http_request == nil and type(requestAlias) == "function" then
        env.http_request = requestAlias
    end

    local function fetch(url)
        local failures = {}

        local function attempt(name, callback)
            local ok, result = pcall(callback)
            if not ok then
                failures[#failures + 1] = name .. ": " .. tostring(result)
                return nil
            end

            if type(result) == "string" and #result > 0 then
                return result
            end

            if type(result) == "table" then
                local status = result.StatusCode or result.Status
                if result.Success == false or
                    (type(status) == "number" and (status < 200 or status >= 300)) then
                    failures[#failures + 1] = name .. ": HTTP status " .. tostring(status)
                    return nil
                end

                local body = result.Body or result.body
                if type(body) == "string" and #body > 0 then
                    return body
                end
            end

            failures[#failures + 1] = name .. ": empty or unsupported response"
            return nil
        end

        -- Try Roblox/executor HttpGet first.
        local gameHttpGet
        local gotMethod, method = pcall(function()
            return game and game.HttpGet
        end)
        if gotMethod and type(method) == "function" then
            gameHttpGet = function()
                return game:HttpGet(url)
            end
        end
        if gameHttpGet then
            local body = attempt("game:HttpGet", gameHttpGet)
            if body then
                return body
            end
        end

        -- Some executors expose a lowercase httpget function.
        local httpGetFn = env.httpget or httpget
        if type(httpGetFn) == "function" then
            local body = attempt("httpget", function()
                return httpGetFn(url)
            end)
            if body then
                return body
            end
        end

        -- Most executor request APIs return a response table with Body.
        local requestFn = env.http_request or env.request or http_request or request
        if type(requestFn) == "function" then
            local body = attempt("request", function()
                return requestFn({ Url = url, Method = "GET" })
            end)
            if body then
                return body
            end
        end

        error(
            "Atlas loader: unable to fetch payload. Tried available HTTP APIs. " ..
            table.concat(failures, " | "),
            0
        )
    end

    -- Ensure the Roblox buffer library has the operations this loader needs.
    if type(buffer) ~= "table" or
        type(buffer.create) ~= "function" or
        type(buffer.writeu8) ~= "function" or
        type(buffer.fromstring) ~= "function" then
        error("Atlas loader: required buffer library functions are unavailable", 0)
    end

    -- Payload 1: recovered VM source.
    local sourceFile = fetch(SRC_URL)
    if #sourceFile ~= EXPECTED_SOURCE_FILE_BYTES then
        error(
            "Atlas loader: source payload size mismatch (got " .. #sourceFile ..
            ", expected " .. EXPECTED_SOURCE_FILE_BYTES .. ")",
            0
        )
    end
    verifySha256(sourceFile, EXPECTED_SOURCE_SHA256, "recovered VM source")

    -- Strip the two-line capture header. The first executable byte must begin
    -- at the exact marker recorded by the recovery process.
    local marker = "\nreturn setmetatable"
    local markerPos = sourceFile:find(marker, 1, true)
    if not markerPos then
        error("Atlas loader: VM source payload has an unexpected header or format", 0)
    end

    local vmSource = sourceFile:sub(markerPos + 1)
    if #vmSource ~= EXPECTED_VM_SOURCE_BYTES then
        error(
            "Atlas loader: VM source body size mismatch (got " .. #vmSource ..
            ", expected " .. EXPECTED_VM_SOURCE_BYTES .. ")",
            0
        )
    end

    -- The source body is now independent of the fetched header string.
    sourceFile = nil
    yieldFrame()

    -- Payload 2: base64-encoded VM buffer.
    local encoded = fetch(BUF_URL):gsub("%s", "")
    if #encoded ~= EXPECTED_BUFFER_B64_BYTES then
        error(
            "Atlas loader: encoded buffer size mismatch (got " .. #encoded ..
            ", expected " .. EXPECTED_BUFFER_B64_BYTES .. ")",
            0
        )
    end

    if #encoded % 4 ~= 0 or encoded:find("[^A-Za-z0-9+/=]") then
        error("Atlas loader: VM buffer payload is not valid base64 text", 0)
    end

    local padding = 0
    if encoded:sub(-2) == "==" then
        padding = 2
    elseif encoded:sub(-1) == "=" then
        padding = 1
    end

    local nonPaddingLength = #encoded - padding
    if encoded:sub(1, nonPaddingLength):find("=", 1, true) then
        error("Atlas loader: base64 padding appears before the end of the payload", 0)
    end
    if (#encoded / 4) * 3 - padding ~= EXPECTED_BUFFER_BYTES then
        error("Atlas loader: base64 decoded-size calculation does not match expected buffer size", 0)
    end

    local vmBuffer
    local crypto = getCryptoApi()
    if crypto and type(crypto.base64decode) == "function" then
        local decodeOk, decoded = pcall(crypto.base64decode, encoded)
        if decodeOk and type(decoded) == "string" and #decoded == EXPECTED_BUFFER_BYTES then
            verifySha256(decoded, EXPECTED_BUFFER_SHA256, "decoded VM buffer")
            vmBuffer = buffer.fromstring(decoded)
        end
    end

    -- Low-memory fallback: decode directly into a Roblox buffer instead of
    -- creating millions of one-byte Lua strings/tables.
    if not vmBuffer then
        local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        local lookup = {}
        for i = 1, #alphabet do
            lookup[alphabet:sub(i, i)] = i - 1
        end

        local output = buffer.create(EXPECTED_BUFFER_BYTES)
        local outputIndex = 0
        local blocksSinceYield = 0

        for i = 1, #encoded, 4 do
            local c1 = encoded:sub(i, i)
            local c2 = encoded:sub(i + 1, i + 1)
            local c3 = encoded:sub(i + 2, i + 2)
            local c4 = encoded:sub(i + 3, i + 3)

            local a = lookup[c1]
            local b = lookup[c2]
            local c = c3 == "=" and 0 or lookup[c3]
            local d = c4 == "=" and 0 or lookup[c4]

            if a == nil or b == nil or c == nil or d == nil then
                error("Atlas loader: invalid base64 character in VM buffer", 0)
            end
            if c3 == "=" and c4 ~= "=" then
                error("Atlas loader: invalid base64 padding in VM buffer", 0)
            end
            if (c3 == "=" or c4 == "=") and i + 3 ~= #encoded then
                error("Atlas loader: base64 padding found before final block", 0)
            end

            local value = a * 262144 + b * 4096 + c * 64 + d
            buffer.writeu8(output, outputIndex, math.floor(value / 65536) % 256)
            outputIndex = outputIndex + 1

            if c3 ~= "=" then
                buffer.writeu8(output, outputIndex, math.floor(value / 256) % 256)
                outputIndex = outputIndex + 1
            end
            if c4 ~= "=" then
                buffer.writeu8(output, outputIndex, value % 256)
                outputIndex = outputIndex + 1
            end

            -- Yield after a bounded batch so a large fallback decode does not
            -- monopolise one uninterrupted scheduler slice.
            blocksSinceYield = blocksSinceYield + 1
            if blocksSinceYield >= BASE64_BLOCKS_PER_FRAME then
                blocksSinceYield = 0
                yieldFrame()
            end
        end

        if outputIndex ~= EXPECTED_BUFFER_BYTES then
            error(
                "Atlas loader: decoded buffer size mismatch (got " .. outputIndex ..
                ", expected " .. EXPECTED_BUFFER_BYTES .. ")",
                0
            )
        end

        vmBuffer = output
    end

    -- Release the 2.48 MB text payload before compiling/booting the VM.
    encoded = nil
    yieldFrame()

    -- Recovered execution tail. Check both stages before invoking them.
    if type(loadstring) ~= "function" then
        error("Atlas loader: this executor does not expose loadstring", 0)
    end

    yieldFrame()
    local compiled, compileError = loadstring(vmSource, "Luraph")
    if type(compiled) ~= "function" then
        error(
            "Luraph compilation failed: " .. tostring(compileError or compiled),
            0
        )
    end

    -- The compiler no longer needs the source text; release it before VM boot.
    vmSource = nil
    yieldFrame()

    local vmChunk = compiled
    local entry = vmChunk(vmBuffer)
    compiled = nil
    if type(entry) ~= "function" then
        error(
            "Atlas loader: recovered VM returned " .. type(entry) ..
            " instead of the expected entry function",
            0
        )
    end

    -- Save only closure metadata. The delayed pass samples the entry again
    -- after startup has had time to populate its runtime state.
    local function saveRecoveryReport()
        local recoveryReportOk, recoveryReport = pcall(
            buildRecoveryReport,
            vmChunk,
            entry,
            env
        )

        if recoveryReportOk and type(recoveryReport) == "string" then
            local reportSaved = false
            pcall(function()
                environment.__ATLAS_RECOVERY_REPORT = recoveryReport
            end)

            if type(writefile) == "function" then
                reportSaved = pcall(writefile, "atlas-recovery-probe.txt", recoveryReport)
            end

            if type(warn) == "function" then
                if reportSaved then
                    warn("[Atlas] Runtime metadata saved to atlas-recovery-probe.txt")
                else
                    warn("[Atlas] Runtime metadata is available at getgenv().__ATLAS_RECOVERY_REPORT")
                end
            end
        end
    end

    pcall(saveRecoveryReport)

    local taskDelay = type(taskApi) == "table" and taskApi.delay or nil
    if type(taskDelay) == "function" then
        pcall(taskDelay, 5, function()
            pcall(saveRecoveryReport)
        end)
    end

    -- Give Roblox one scheduler frame between VM initialisation and Atlas UI
    -- startup. The Atlas entry itself remains unchanged.
    yieldFrame()

    -- Enable cooperative VM pacing only while the Atlas entry is starting.
    -- The outer protected call restores this flag even if the entry errors.
    if type(taskWait) == "function" then
        atlasPreviousPacingFlag = _G.__ATLAS_BOOT_PACING
        _G.__ATLAS_BOOT_PACING = true
        atlasPacingEnabled = true
    end

    atlasEntryStarted = true
    return entry(...)
end

-- Preserve multiple return values. A pre-entry error clears the guard; an
-- error after Atlas starts keeps it set to prevent duplicate partial startup.
local args = pack(...)
local results = pack(pcall(function()
    return executeAtlas(unpackValues(args, 1, args.n))
end))

-- Restore the shared VM pacing flag after Atlas entry returns or errors.
if atlasPacingEnabled then
    _G.__ATLAS_BOOT_PACING = atlasPreviousPacingFlag
    atlasPacingEnabled = false
end

if not results[1] then
    if not atlasEntryStarted then
        _G.loading = nil
    end
    error(results[2], 0)
end

return unpackValues(results, 2, results.n)