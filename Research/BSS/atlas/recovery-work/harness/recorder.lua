--!nonstrict
--=============================================================================
-- Recording proxies: a generic stand-in for objects whose real
-- implementation is missing (Roblox instances, Atlas helpers).
--
-- A proxy accepts any field read, field write, call, method call or
-- arithmetic, appends one line per operation to the recorder's log, and
-- returns another proxy named after the access path (e.g. "p2.Gadgets
-- .ChildAdded"). Reads of a written field return the written value, so a
-- table used as a set behaves like one.
--
-- Use it to compare two implementations of the same function. Drive both on
-- fresh recorders with the same inputs; if they perform the same observable
-- operations in the same order, their logs are identical. It does NOT model
-- Roblox: every read returns a truthy proxy, every call "succeeds", and
-- lists returned by GetChildren/GetDescendants/GetPlayers hold two proxies.
-- So it checks *equivalence*, not *correctness*.
--
-- Deterministic by construction: names depend only on the access path and
-- a per-recorder call counter.
--=============================================================================

local Recorder = {}

local LIST_METHODS = { GetChildren = true, GetDescendants = true, GetPlayers = true }

function Recorder.new(options)
    options = options or {}
    local R = {
        log = {},
        ops = 0,
        budget = options.budget or 3000,
        callbacks = {}, -- functions handed to proxies (Connect, spawn, hook, ...)
        calls = 0,
    }

    local names = setmetatable({}, { __mode = "k" })
    local shadow = setmetatable({}, { __mode = "k" })
    local meta = {}

    local function isProxy(v)
        return type(v) == "table" and names[v] ~= nil
    end
    R.isProxy = isProxy

    local describe
    function describe(v, depth)
        depth = depth or 0
        local t = type(v)
        if t == "string" then
            return string.format("%q", v)
        elseif t == "function" then
            return "fn"
        elseif t ~= "table" then
            return tostring(v)
        elseif isProxy(v) then
            return names[v]
        elseif rawget(v, "__stub") then
            local parts = {}
            for i = 1, #v do
                parts[i] = describe(v[i], depth + 1)
            end
            return v.__stub .. "(" .. table.concat(parts, ",") .. ")"
        elseif depth > 3 then
            return "{...}"
        end
        local keys = {}
        for k in pairs(v) do
            table.insert(keys, k)
        end
        table.sort(keys, function(a, b)
            return describe(a, 9) < describe(b, 9)
        end)
        local parts = {}
        for _, k in ipairs(keys) do
            table.insert(parts, "[" .. describe(k, depth + 1) .. "]=" .. describe(v[k], depth + 1))
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    R.describe = describe

    local function add(line)
        R.ops += 1
        if R.ops > R.budget then
            error("RECORDER_BUDGET_EXHAUSTED", 0)
        end
        table.insert(R.log, line)
    end
    R.add = add

    local function newProxy(name)
        local p = setmetatable({}, meta)
        names[p] = name
        shadow[p] = {}
        return p
    end
    R.proxy = newProxy

    local function keyText(k)
        if type(k) == "string" and string.match(k, "^[%a_][%w_]*$") then
            return "." .. k
        end
        return "[" .. describe(k) .. "]"
    end

    meta.__index = function(p, k)
        local store = shadow[p]
        local v = store[k]
        if v == nil then
            v = newProxy(names[p] .. keyText(k))
            store[k] = v
            add("get " .. names[p] .. keyText(k))
        else
            add("get " .. names[p] .. keyText(k) .. " -> " .. describe(v))
        end
        return v
    end

    meta.__newindex = function(p, k, v)
        add("set " .. names[p] .. keyText(k) .. " = " .. describe(v))
        shadow[p][k] = v
    end

    meta.__call = function(p, ...)
        R.calls += 1
        local n = select("#", ...)
        local args = {}
        for i = 1, n do
            local a = select(i, ...)
            args[i] = describe(a)
            if type(a) == "function" then
                table.insert(R.callbacks, { owner = names[p], fn = a })
            end
        end
        add("call " .. names[p] .. "(" .. table.concat(args, ", ") .. ")")
        local method = string.match(names[p], "%.([%w_]+)$")
        if method and LIST_METHODS[method] then
            local base = names[p] .. "()#" .. R.calls
            return { newProxy(base .. "[1]"), newProxy(base .. "[2]") }
        end
        return newProxy(names[p] .. "()#" .. R.calls)
    end

    local function arith(op)
        return function(a, b)
            local r = newProxy("(" .. describe(a) .. op .. describe(b) .. ")")
            add("op " .. names[r])
            return r
        end
    end
    meta.__add = arith("+")
    meta.__sub = arith("-")
    meta.__mul = arith("*")
    meta.__div = arith("/")
    meta.__mod = arith("%")
    meta.__pow = arith("^")
    meta.__concat = arith("..")
    meta.__unm = function(a)
        local r = newProxy("(-" .. describe(a) .. ")")
        add("op " .. names[r])
        return r
    end
    meta.__len = function(p)
        add("len " .. names[p])
        return 0
    end
    meta.__lt = function(a, b)
        add("cmp " .. describe(a) .. " < " .. describe(b))
        return false
    end
    meta.__le = function(a, b)
        add("cmp " .. describe(a) .. " <= " .. describe(b))
        return false
    end
    meta.__tostring = function(p)
        return names[p]
    end

    function R.text()
        return table.concat(R.log, "\n")
    end

    return R
end

return Recorder
