-- Starts Atlas X and lets it stand for 20 s: load time, objects, what it costs without doing anything.
SIM.boot()
SIM.check("it starts", SIM.logged("Loaded in") ~= nil)
SIM.check("every tab and feature loads", not SIM.logged("[Error]"))
SIM.print(
    ("ready after %.1f s, %d GUI objects, %d connections"):format(SIM.bootTime, SIM.countObjects(), STAT.connected)
)
SIM.measure("standing still", 20)
SIM.printLogs(1, 30)
SIM.report()
