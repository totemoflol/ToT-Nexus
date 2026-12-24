-- A session: SET ("key=value;key=value") for MINUTES at FPS. Prints where the time went.
SIM.layoutEvery = 0
SIM.boot()
SIM.run(3)
SIM.settings(SET or "autofarm.enabled=true;autofarm.field1=Sunflower Field")

local Runner = SIM.require("Features/Runner")
local world = SIM.w
local step = 1 / (FPS or 30)
local shares, honey = {}, world.honey.p.Value
local cpu, frames, worst = STAT.cpu, STAT.frames, 0
local stop = NOW + (MINUTES or 4) * 60
while NOW < stop do
    SIM.step(step)
    worst = math.max(worst, SIM.frameCpu)
    local status = Runner.status():gsub("%d+", "#")
    shares[status] = (shares[status] or 0) + step
end

local list = {}
for status, seconds in pairs(shares) do
    table.insert(list, { status, seconds })
end
table.sort(list, function(a, b)
    return a[2] > b[2]
end)
for i = 1, math.min(#list, 14) do
    SIM.print(("%8.1f s  %s"):format(list[i][2], list[i][1]))
end
SIM.print(
    ("honey +%d, tokens %d, deaths %d, monsters %d, sent back %d"):format(
        world.honey.p.Value - honey,
        world.collected,
        world.deaths,
        world.kills or 0,
        world.sentBack or 0
    )
)
SIM.print(
    ("%.2f ms per frame, longest %.0f ms, %d connections, %d threads"):format(
        (STAT.cpu - cpu) / (STAT.frames - frames) * 1000,
        worst * 1000,
        STAT.connected,
        SIM.threads()
    )
)
SIM.check("honey is made", world.honey.p.Value > honey)
SIM.check("tokens are collected", world.collected > 20)
-- tokens and mobs are random: a strong Mantis wins once in about one session of six (120 runs), never twice
SIM.check("dies once at most", world.deaths <= 1)
SIM.printLogs(4, LOG_LINES or 60)
SIM.report()
