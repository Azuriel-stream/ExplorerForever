-- Flight paths (v0.3.0): the zone a flight lands in is planned from the landing spot, zones on the way stay quiet,
-- and the landing re-plans from where the player stands (early landing, another flight point, unknown destination).
local H = require("helpers")

-- Alterac → (over Hillsbrad) → Hammerfall in Arathi. Slot 2 = Hammerfall, slot 3 = Refuge Pointe, slot 4 = a city,
-- slot 5 = a flight point in Alterac.
local HAMMERFALL = { 0.731, 0.326 }
local REFUGE = { 0.458, 0.461 }
local function Setup(x, opts)
    opts = opts or {}
    H.Install(x, { map = H.ALTERAC, x = 0.5, y = 0.5 })
    local w = x.world
    w.taxi.nodes = {
        { slotIndex = 1, nodeID = 101, name = "Here", position = H.Pos(0.40, 0.40) },
        { slotIndex = 2, nodeID = 102, name = "Hammerfall", position = H.Pos(HAMMERFALL[1], HAMMERFALL[2]) },
        { slotIndex = 3, nodeID = 103, name = "Refuge Pointe", position = H.Pos(REFUGE[1], REFUGE[2]) },
        { slotIndex = 4, nodeID = 104, name = "Undercity", position = H.Pos(0.2, 0.2) },
        { slotIndex = 5, nodeID = 105, name = "Alterac Camp", position = H.Pos(0.15, 0.85) },
    }
    if not opts.noZoneNodes then
        w.zoneNodes[H.ARATHI] = {
            { nodeID = 102, position = H.Pos(HAMMERFALL[1], HAMMERFALL[2]) },
            { nodeID = 103, position = H.Pos(REFUGE[1], REFUGE[2]) },
        }
        w.zoneNodes[H.ALTERAC] = { { nodeID = 105, position = H.Pos(0.15, 0.85) } }
    end
end

return function(_, t)
    local function Env(s) return s.env.ExplorerForever end
    -- The first area of a plan from (x, y) in zone map m, through every missing area.
    local function FirstFrom(s, m, x, y)
        local ns = Env(s)
        local z = ns.zoneByMap[m]
        local route = ns.Route.Plan({ x = x, y = y }, z.areas, 3000, 2000)
        return route[1]
    end

    ---------------------------------------------------------------------------------------------------------------
    -- 1. The normal case: over Hillsbrad quietly, Arathi planned from Hammerfall while still in the air.
    local s = t.fresh(function(x) Setup(x) end)
    local G, F = Env(s).Guide, Env(s).Flight
    local alteracArrow = H.ArrowTitle(s)
    t.ok(alteracArrow ~= nil, "Alterac guided before the flight")
    H.TakeFlight(s, 2)
    t.ok(F.dest and F.dest.zone == Env(s).zoneByMap[H.ARATHI], "destination: Arathi")
    t.eq(F.dest and F.dest.how, "node", "found by node ID")
    t.eq(F.dest and F.dest.name, "Hammerfall", "flight point name")
    t.eq(H.ArrowTitle(s), alteracArrow, "takeoff: the arrow stays (the flight lands elsewhere)")

    local lines = #s.output
    H.Enter(s, H.HILLSBRAD, 0.5, 0.2)
    s:Advance(4)
    t.eq(G.zone, Env(s).zoneByMap[H.ALTERAC], "over Hillsbrad: still guiding Alterac")
    t.eq(H.ArrowTitle(s), alteracArrow, "over Hillsbrad: arrow unchanged")
    t.eq(#s.output, lines, "over Hillsbrad: no chat line")

    H.Enter(s, H.ARATHI, 0.05, 0.5) -- crossing the western border
    t.eq(G.zone, Env(s).zoneByMap[H.ARATHI], "Arathi guided once the flight enters it")
    local fromLanding = FirstFrom(s, H.ARATHI, HAMMERFALL[1], HAMMERFALL[2])
    local fromBorder = FirstFrom(s, H.ARATHI, 0.05, 0.5)
    t.ok(fromLanding ~= fromBorder, "test is meaningful: landing and border plans start differently")
    t.eq(G.route[1], fromLanding, "planned from Hammerfall, not from the border")
    t.ok(H.Printed(s, "Map 1417: %d+ of %d+ areas left%. Landing at Hammerfall; first: Loc .- %(%d+ yd from there%)%."),
        "chat says where it lands")
    s:Slash("/explorer")
    t.eq(s.env.ExplorerForeverWindow.zoneSub:GetText(), "16 of 16 left · landing at Hammerfall", "window header")
    s:Slash("/explorer")

    -- Flying on across Arathi: the order holds (auto re-route waits for the ground).
    local planned = G.route[1]
    s.world.x, s.world.y = 0.4, 0.45
    s:Fire("ZONE_CHANGED")
    s:Advance(30)
    t.eq(G.route[1], planned, "in the air: order kept")

    s:Slash("/explorer debug")
    t.ok(H.Printed(s, "On a flight to Hammerfall %(Map 1417, found by node%)"), "debug: destination")

    -- Landing where planned: same first area, no "Landed" line, auto re-route back on.
    H.Land(s, H.ARATHI, HAMMERFALL[1], HAMMERFALL[2])
    t.eq(G.route[1], planned, "landed at Hammerfall: same first area")
    t.ok(not H.Printed(s, "Landed;"), "no Landed line when nothing changed")
    t.eq(G.fromLanding, nil, "landing spot forgotten")
    t.eq(F.dest, nil, "destination forgotten")
    t.eq(#s.violations, 0, "no violations (normal flight)")

    ---------------------------------------------------------------------------------------------------------------
    -- 2. Early landing over Hillsbrad: the arrow goes as soon as it's asked for; Hillsbrad is announced on landing.
    s = t.fresh(function(x) Setup(x) end)
    G, F = Env(s).Guide, Env(s).Flight
    H.TakeFlight(s, 2)
    H.Enter(s, H.HILLSBRAD, 0.5, 0.2)
    s.env.TaxiRequestEarlyLanding()
    t.eq(s.world.earlyAsked, 1, "the game got the request")
    t.ok(F.early and F.dest == nil, "destination dropped")
    t.eq(H.ArrowTitle(s), nil, "arrow cleared")
    t.eq(s.tomtom.count, 0, "waypoints cleared")
    s:Slash("/explorer debug")
    t.ok(H.Printed(s, "landing spot unknown %(early landing asked for%)"), "debug: early landing")
    H.Enter(s, H.ARATHI, 0.05, 0.5) -- doesn't happen in the game, but must stay quiet too
    t.eq(G.zone, Env(s).zoneByMap[H.ALTERAC], "unknown landing: no zone taken over in the air")
    H.Land(s, H.HILLSBRAD, 0.5, 0.3)
    t.eq(G.zone, Env(s).zoneByMap[H.HILLSBRAD], "landed in Hillsbrad: guided")
    t.ok(H.Printed(s, "Map 1424: %d+ of %d+ areas left%. Next: Loc .- %(%d+ yd%)%."), "Hillsbrad announced")
    t.eq(G.route[1], FirstFrom(s, H.HILLSBRAD, 0.5, 0.3), "planned from where we landed")
    t.ok(H.ArrowTitle(s) ~= nil, "arrow back")
    t.eq(G.awaiting, false, "not waiting any more")
    t.eq(#s.violations, 0, "no violations (early landing)")

    ---------------------------------------------------------------------------------------------------------------
    -- 3. Landing in Arathi but at Refuge Pointe instead of Hammerfall: re-planned from Refuge Pointe at once.
    s = t.fresh(function(x) Setup(x) end)
    G = Env(s).Guide
    H.TakeFlight(s, 2)
    H.Enter(s, H.ARATHI, 0.05, 0.5)
    local fromRefuge = FirstFrom(s, H.ARATHI, REFUGE[1], REFUGE[2])
    t.ok(G.route[1] ~= fromRefuge, "test is meaningful: Refuge Pointe starts elsewhere")
    s:Advance(G.AUTO_COOLDOWN - 5) -- inside the auto re-route cooldown: the landing ignores it
    H.Land(s, H.ARATHI, REFUGE[1], REFUGE[2])
    t.eq(G.route[1], fromRefuge, "landed elsewhere: planned from where we stand")
    t.ok(H.Printed(s, "Landed; next: Loc .- %(%d+ yd%)%."), "chat: Landed; next")
    t.eq(H.Count(s, "Map 1417: "), 1, "the zone isn't announced twice")

    ---------------------------------------------------------------------------------------------------------------
    -- 4. Destination unknown (lookup failed, or a /reload mid-flight): no arrow in the air, everything on landing.
    s = t.fresh(function(x) Setup(x, { noZoneNodes = true }) end) -- no node IDs, no position fallback either
    G, F = Env(s).Guide, Env(s).Flight
    H.TakeFlight(s, 2)
    t.eq(F.dest, nil, "destination not found")
    t.eq(F.last and F.last.name, "Hammerfall", "but the pick was seen")
    t.eq(H.ArrowTitle(s), nil, "unknown landing: arrow cleared")
    t.eq(G.awaiting, true, "waiting for the landing")
    s:Slash("/explorer")
    t.eq(s.env.ExplorerForeverWindow.zoneSub:GetText(), "On a flight: the route starts when you land", "window header")
    s:Slash("/explorer")
    s:Slash("/explorer debug")
    t.ok(H.Printed(s, "landing spot unknown %(no flight picked"), "debug: unknown")
    t.ok(H.Printed(s, "Last flight picked %d+ s ago: Hammerfall → not found %(%-%)"), "debug: last pick")
    lines = #s.output
    H.Enter(s, H.ARATHI, 0.05, 0.5)
    s:Advance(10)
    t.eq(#s.output, lines, "entering Arathi in the air: quiet")
    H.Land(s, H.ARATHI, HAMMERFALL[1], HAMMERFALL[2])
    t.eq(G.zone, Env(s).zoneByMap[H.ARATHI], "landed: Arathi guided")
    t.eq(G.route[1], FirstFrom(s, H.ARATHI, HAMMERFALL[1], HAMMERFALL[2]), "planned from the landing")
    t.ok(H.Printed(s, "Map 1417: %d+ of %d+ areas left%. Next:"), "announced on landing")

    -- Unknown flight that lands back in the guided zone: the arrow returns, with the zone line again.
    s = t.fresh(function(x) Setup(x, { noZoneNodes = true }) end)
    G = Env(s).Guide
    H.TakeFlight(s, 5)
    t.eq(H.ArrowTitle(s), nil, "unknown landing: arrow cleared")
    H.Land(s, H.ALTERAC, 0.15, 0.85)
    t.eq(G.route[1], FirstFrom(s, H.ALTERAC, 0.15, 0.85), "landed in Alterac: planned from here")
    t.eq(H.Count(s, "Map 1416: %d+ of %d+ areas left"), 2, "zone line again after the wait")
    t.ok(not H.Printed(s, "Landed;"), "no extra Landed line")

    -- A /reload in the air: same as unknown.
    s = t.fresh(function(x)
        Setup(x)
        x.onTaxi = true
    end)
    G = Env(s).Guide
    t.eq(G.awaiting, true, "loaded mid-flight: waiting")
    t.eq(H.ArrowTitle(s), nil, "loaded mid-flight: no arrow")
    H.Land(s, H.ALTERAC, 0.5, 0.5)
    t.ok(H.ArrowTitle(s) ~= nil, "landed: arrow")
    t.eq(H.Count(s, "areas left"), 1, "announced once, on landing")

    ---------------------------------------------------------------------------------------------------------------
    -- 5. A flight within the guided zone: planned from where it lands at takeoff.
    s = t.fresh(function(x) Setup(x) end)
    G = Env(s).Guide
    local fromCamp = FirstFrom(s, H.ALTERAC, 0.15, 0.85)
    t.ok(G.route[1] ~= fromCamp, "test is meaningful: the camp starts elsewhere")
    H.TakeFlight(s, 5)
    t.eq(G.route[1], fromCamp, "planned from the camp")
    t.ok(H.Printed(s, "Flying to Alterac Camp; route planned from there%. First: Loc .- %(%d+ yd from there%)%."),
        "chat says so")

    ---------------------------------------------------------------------------------------------------------------
    -- 6. No node IDs on the zone maps: found by position on the flight map instead.
    s = t.fresh(function(x)
        Setup(x, { noZoneNodes = true })
        x.world.underMap = H.ARATHI
    end)
    F = Env(s).Flight
    H.TakeFlight(s, 2)
    t.eq(F.dest and F.dest.how, "position", "found by position")
    t.ok(F.dest and math.abs(F.dest.x - HAMMERFALL[1]) < 1e-6, "at Hammerfall")
    H.Enter(s, H.ARATHI, 0.05, 0.5)
    t.eq(Env(s).Guide.route[1], FirstFrom(s, H.ARATHI, HAMMERFALL[1], HAMMERFALL[2]), "planned from it")

    ---------------------------------------------------------------------------------------------------------------
    -- 7. A flight to a city (not an Explore zone): every zone on the way stays quiet, the route stays.
    s = t.fresh(function(x)
        Setup(x, { noZoneNodes = true })
        x.world.underMap = H.CITY
    end)
    G, F = Env(s).Guide, Env(s).Flight
    local before = H.ArrowTitle(s)
    H.TakeFlight(s, 4)
    t.ok(F.dest and F.dest.zone == false, "destination: not an Explore zone")
    t.eq(G.awaiting, false, "known, so not waiting")
    lines = #s.output
    H.Enter(s, H.ARATHI, 0.05, 0.5)
    t.eq(#s.output, lines, "over Arathi: quiet")
    t.eq(H.ArrowTitle(s), before, "arrow unchanged")
    H.Land(s, H.CITY, 0.5, 0.5)
    t.eq(G.zone, Env(s).zoneByMap[H.ALTERAC], "landed in the city: Alterac kept")
    t.eq(H.ArrowTitle(s) ~= nil, true, "arrow still there")

    ---------------------------------------------------------------------------------------------------------------
    -- 8. A pick that never flew (no money, closed the map): forgotten after a while.
    s = t.fresh(function(x) Setup(x) end)
    F = Env(s).Flight
    s.world.taxiOpen = true
    s.env.TakeTaxiNode(2)
    s.world.taxiOpen = false
    t.ok(F.dest ~= nil, "picked")
    s:Advance(F.TAKE_WAIT + 3)
    t.eq(F.dest, nil, "forgotten")
    t.eq(#s.violations, 0, "no violations")
end
