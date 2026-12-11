--!strict
--=============================================================================
-- Atlas lifter runtime: recovered semantics of U, __vm, __closure, ref, up, val
--
-- The Pass 5 source is the output of a Luraph lifter. The names it leaves
-- undefined are not Atlas code; they are the lifter's notation for pieces of
-- the Luraph interpreter in recovery/atlas-recovered-vm.lua. This module is a
-- re-implementation of those pieces, written from the interpreter source and
-- checked against the captured interpreter itself (tests/test-runtime.luau).
--
-- Evidence: snippets below are quoted from the interpreter table in
-- recovery/atlas-recovered-vm.lua (keys are its table keys). Opcode numbers
-- are build-specific, so the snippets are given instead; grep the StyLua
-- output of tools/format_vm.sh for them.
--
--   U          interpreter [3707] prologue: `local ..., W, U = ..., E[119], E.vl`
--              E[119] = coroutine.wrap, E.vl = the generic-for trampoline
--                 vl = function(E, s, M, Q)
--                     local Y = E[47]            -- E[47] = coroutine.yield
--                     Y()
--                     for E, p in s, M, Q do Y(true, E, p) end
--                 end
--   __vm(E)    E is the interpreter table itself (the receiver of :ul(...)).
--              The lifter wraps it in __vm() to mark "VM state, not an Atlas
--              value". It is only ever passed to U.
--   TFORPREP   [3707]: `I, C, Z = { [7] = g, [8] = i, [5] = a, [6] = S, [9] = m }, s[f], W(U)`
--              `Z(E, x[C], x[C + 1], x[C + 2])` ... `f, i = J[f], Z`
--              (one coroutine, primed once, then used as the loop iterator i)
--   TFORLOOP   `local m, hm, Tm = i(); if m then x[C], x[C+1] = hm, Tm ...`
--   cells      an upvalue is a table { [5] = index, [6] = container }.
--              open cell : container = the frame's register array
--              closed    : cell[6] = cell, cell[4] = value, cell[5] = 4
--              GETUPVAL  : x[A] = G[B][6][G[B][5]]
--              SETUPVAL  : C = G[B]; C[6][C[5]] = value
--   CLOSURE    [3707]: `local hm, Tm, km = s[f], Q[f], M[f]; local vm = km[-1]`
--              descriptor triples (index, kind, extra) in km[-1]:
--                kind 3 -> open cell on register `index`, cached per frame (ref)
--                kind 2 -> G[index], the enclosing closure's own cell   (up)
--                kind 0 -> x[index], the register value copied          (val)
--                kind 1 -> cell over a register range [index, index+extra-1]
--              km[km[0]] = upvalue array; fn = Tm(unpack(km, 1, km[-2]))
--   RETURN     [3707]: `Tm[6] = Tm; Tm[4] = x[hm]; Tm[5] = 4` for every open cell,
--              then `return Q[f]`
--
-- What this module deliberately does NOT do: it cannot make the Pass 5 text
-- runnable on its own. The lifter renders a frame register as an ordinary Lua
-- local, so `ref(x)` in Pass 5 receives x's VALUE, and no cell can alias a
-- Lua local. See docs/03-compatibility-report.md.
--=============================================================================

local Runtime = {}

export type Cell = { [number]: any }
export type Descriptor = { kind: number, index: number?, cell: Cell?, value: any, count: number? }
export type Template = { factory: (...any) -> any, slot: number, argc: number }

-------------------------------------------------------------------------------
-- VM self table (__vm / E)
-------------------------------------------------------------------------------

-- The interpreter table entries the recovered helpers rely on. Only the two
-- builtin aliases U and TFORPREP need are populated; other slots are absent.
local VM: { [any]: any } = {
    [47] = coroutine.yield,
    [119] = coroutine.wrap,
}
Runtime.VM = VM

-- __vm(E): identity. The lifter marks VM-internal operands with it.
function Runtime.__vm(e: any): any
    return e
end

-------------------------------------------------------------------------------
-- U: generic-for trampoline (E.vl)
-------------------------------------------------------------------------------

-- Byte-for-byte behavioural copy of E.vl. The first resume only primes the
-- coroutine (it yields nothing); every later resume yields true, k, v; when
-- the iterator is exhausted the function returns and coroutine.wrap returns
-- no values, which TFORLOOP reads as "exit loop".
function Runtime.U(e: any, iterator: any, state: any, control: any)
    local yield = e[47]
    yield()
    for k, v in iterator, state, control do
        yield(true, k, v)
    end
end

-- TFORPREP as the interpreter performs it: one coroutine, primed once, then
-- used as the loop iterator. Returns the iterator function `i`.
function Runtime.forPrep(iterator: any, state: any, control: any): () -> (boolean?, any, any)
    local step = coroutine.wrap(Runtime.U)
    step(VM, iterator, state, control)
    return step :: any
end

-------------------------------------------------------------------------------
-- Upvalue cells
-------------------------------------------------------------------------------

function Runtime.cellGet(cell: Cell): any
    return cell[6][cell[5]]
end

function Runtime.cellSet(cell: Cell, value: any)
    cell[6][cell[5]] = value
end

function Runtime.isClosed(cell: Cell): boolean
    return cell[6] == cell and cell[5] == 4
end

-- A frame is the register array `x` plus the two open-cell caches the
-- interpreter keeps (D for single registers, d for register ranges).
export type Frame = { registers: { [number]: any }, open: { [number]: Cell }, ranges: { [number]: Cell } }

function Runtime.newFrame(): Frame
    return { registers = {}, open = {}, ranges = {} }
end

-- Descriptor constructors, named as the lifter names them.
function Runtime.ref(index: number): Descriptor
    return { kind = 3, index = index }
end

function Runtime.up(cell: Cell): Descriptor
    return { kind = 2, cell = cell }
end

function Runtime.val(value: any): Descriptor
    return { kind = 0, value = value }
end

function Runtime.refRange(index: number, count: number): Descriptor
    return { kind = 1, index = index, count = count }
end

-- Materialise descriptors into the upvalue array exactly as the CLOSURE
-- opcode does, reusing an existing open cell for the same register so that
-- two closures capturing one local share it.
function Runtime.buildUpvalues(frame: Frame, descriptors: { Descriptor }): { any }
    local upvalues = {}
    for i, d in ipairs(descriptors) do
        if d.kind == 3 then
            local index = d.index :: number
            local cell = frame.open[index]
            if not cell then
                cell = { [5] = index, [6] = frame.registers }
                frame.open[index] = cell
            end
            upvalues[i] = cell
        elseif d.kind == 0 then
            upvalues[i] = d.value
        elseif d.kind == 2 then
            upvalues[i] = d.cell
        elseif d.kind == 1 then
            local index = d.index :: number
            local cell = frame.ranges[index]
            if not cell then
                cell = { [5] = index, [4] = d.count, [6] = frame.registers }
                frame.ranges[index] = cell
            end
            upvalues[i] = cell
        else
            error("unknown upvalue descriptor kind " .. tostring(d.kind))
        end
    end
    return upvalues
end

-- RETURN-time close of all open cells (interpreter opcode with `return Q[f]`).
function Runtime.closeFrame(frame: Frame)
    for index, cell in pairs(frame.open) do
        cell[6] = cell
        cell[4] = frame.registers[index]
        cell[5] = 4
        frame.open[index] = nil
    end
    for index, cell in pairs(frame.ranges) do
        local count = cell[4]
        local copy = table.create(count)
        table.move(frame.registers, index, index + count - 1, 1, copy)
        cell[6] = copy
        cell[5] = 1
        frame.ranges[index] = nil
    end
end

-------------------------------------------------------------------------------
-- __closure: CLOSURE opcode for native templates
-------------------------------------------------------------------------------

-- Build a Template from an interpreter-table entry. `entry` is the outer
-- factory found at vmTable[key]; slot/argc come from
-- data/native-templates.csv (tests/fixtures/native_templates.luau).
function Runtime.template(vmTable: any, key: number, slot: number, argc: number): Template
    local outer = vmTable[key]
    assert(type(outer) == "function", "no native template at key " .. tostring(key))
    return { factory = outer(vmTable), slot = slot, argc = argc }
end

function Runtime.__closure(template: Template, upvalues: { any }): any
    local args = table.create(template.argc)
    args[template.slot] = upvalues
    return template.factory(table.unpack(args, 1, template.argc))
end

-- Convenience: descriptors -> upvalue array -> closure.
function Runtime.instantiate(template: Template, frame: Frame, descriptors: { Descriptor }): any
    return Runtime.__closure(template, Runtime.buildUpvalues(frame, descriptors))
end

return Runtime
