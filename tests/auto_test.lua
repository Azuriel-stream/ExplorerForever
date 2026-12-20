-- Auto re-route: a clearly shorter route from where the player is replaces the planned one (cooldown, thresholds,
-- off switch, flights, a picked area and test mode leave it alone).
local H = require("helpers")

return function(_, t)
    local s = t.fresh(function(x)
        H.Install(x, { map = H.ALTERAC, x = 0.5, y = 0.5 })
    end)
    local G = s.env.ExplorerForever.Guide
    local db = s.env.ExplorerForeverDB
    t.eq(db.autoReroute, true, "on by default")
    t.eq(G.AUTO_MIN_YD, 30, "switch bar: 30 yd saved (user, 2026-12-20)")
    t.eq(H.ArrowTitle(s), "Loc Gallows' Corner", "planned from the middle")
    local function Order()
        local list = {}
        for i, a in ipairs(G.route) do list[i] = a.criteria end
        return table.concat(list, ",")
    end

    -- Standing where the route starts: nothing to gain, nothing changes, however long we wait.
    local planned = Order()
    s:Advance(30)
    t.eq(Order(), planned, "on the planned path: order kept")
    t.ok(not H.Printed(s, "Shorter way"), "no chat line")

    -- A detour to the far corner (next to Lordamere Internment Camp): the route switches within a tick or two.
    s.world.x, s.world.y = 0.15, 0.9
    s:Advance(G.AUTO_EVERY * 2)
    t.ok(H.ArrowTitle(s) ~= "Loc Gallows' Corner", "arrow moved to a nearer start: " .. tostring(H.ArrowTitle(s)))
    t.ok(H.Printed(s, "Shorter way from here; next: Loc .+ %(%d+ yd%)"), "chat says so")
    t.eq(s.tomtom.count, #G.route, "waypoints still one per area")
    local corner = Order()

    -- Back to the middle: the fresh plan saves 884 yd. Under a (test) bar of 1000 yd: kept, and debug says why.
    s.world.x, s.world.y = 0.5, 0.5
    G.AUTO_MIN_YD = 1000
    s:Advance(G.AUTO_COOLDOWN + G.AUTO_EVERY)
    t.eq(Order(), corner, "a saving under the bar doesn't switch")
    s:Slash("/explorer debug")
    t.ok(H.Printed(s, "Auto re%-route, %d+ s ago: kept%. Route left %d+ yd, planned from here %d+ yd: saves 884 yd %(needs 1000%)"),
        "debug shows the last check")
    G.AUTO_MIN_YD = 30
    s:Advance(G.AUTO_EVERY + 1)
    t.ok(Order() ~= corner, "884 yd saved: switches")
    s:Advance(G.AUTO_COOLDOWN)
    corner = Order()

    -- Off to the opposite corner: switches. Straight back to the first corner: not for AUTO_COOLDOWN seconds.
    s.world.x, s.world.y = 0.9, 0.1
    s:Advance(G.AUTO_EVERY * 2)
    t.ok(Order() ~= corner, "opposite corner: switches")
    local opposite = Order()
    s.world.x, s.world.y = 0.15, 0.9
    s:Advance(G.AUTO_COOLDOWN - G.AUTO_EVERY * 2 - 1)
    t.eq(Order(), opposite, "no switch inside the cooldown")
    s:Advance(G.AUTO_EVERY * 2 + 1)
    t.ok(Order() ~= opposite, "switches after the cooldown")

    -- The rest of the checks start from a fresh plan in the middle.
    s.world.x, s.world.y = 0.5, 0.5
    s:Slash("/explorer route")
    s:Advance(G.AUTO_COOLDOWN + 1)
    planned = Order()

    -- Off: no switch; the setting is saved; status shows it.
    s:Slash("/explorer auto off")
    t.eq(db.autoReroute, false, "off saved")
    s.world.x, s.world.y = 0.15, 0.9
    s:Advance(30)
    t.eq(Order(), planned, "off: order kept")
    s:Slash("/explorer status")
    t.ok(H.Printed(s, "auto re%-route off"), "status shows it")
    s:Slash("/explorer auto on")
    t.eq(db.autoReroute, true, "on again")

    -- On a flight with no known landing spot (v0.3.0): no route in the air, a fresh plan from where we land,
    -- straight away (no cooldown wait). Known landing spots: flight_test.lua.
    s.onTaxi = true
    s:Advance(30)
    t.eq(Order(), "", "flying, landing unknown: route waits")
    s.onTaxi = false
    s:Advance(G.AUTO_EVERY + 1)
    t.ok(Order() ~= "" and Order() ~= planned, "landed: planned from here")

    -- A picked area stays next.
    s.world.x, s.world.y = 0.5, 0.5
    local pick = G.route[#G.route]
    G:Prefer(pick.criteria)
    s.world.x, s.world.y = 0.15, 0.9
    s:Advance(30)
    t.eq(G.route[1], pick, "picked area kept as next")

    -- Test mode: left alone.
    s:Slash("/explorer test")
    local testOrder = Order()
    s.world.x, s.world.y = 0.9, 0.1
    s:Advance(30)
    t.eq(Order(), testOrder, "test mode: order kept")
    s:Slash("/explorer test")

    -- Skipped checks are recorded too.
    s:Slash("/explorer auto off")
    s:Advance(G.AUTO_EVERY + 1)
    s:Slash("/explorer debug")
    t.ok(H.Printed(s, "not checked %(off%)"), "debug shows a skipped check")
    s:Slash("/explorer auto on")

    -- The footer checkbox flips it too.
    s:Slash("/explorer")
    s.env.ExplorerForeverOptAuto:Click()
    t.eq(db.autoReroute, false, "footer checkbox turns it off")
    s.env.ExplorerForeverOptAuto:Click()
    t.eq(db.autoReroute, true, "and on")
    t.eq(#s.violations, 0, "no violations")

    -- In-game 2026-12-20, Darkshore (real map size): the arrow on Auberdine (470 yd west), Bashal'Aran 270 yd
    -- north-east, all 9 areas left. Starting at Bashal'Aran saves ~320 yd of a ~5800 yd route (5.5%): switch.
    local d = t.fresh(function(x)
        H.Install(x, { map = 1439, x = 0.375, y = 0.431 })
        x.env.C_Map.GetMapWorldSize = function() return 6550, 4366 end
    end)
    local DG, DR = d.env.ExplorerForever.Guide, d.env.ExplorerForever.Route
    local areas = d.env.ExplorerForever.zoneByMap[1439].areas
    local aub, rest = areas[1], {}
    for i = 2, #areas do rest[#rest + 1] = areas[i] end
    local route = DR.Plan(aub, rest, 6550, 4366)
    table.insert(route, 1, aub)
    DG.route = route -- the order the player had, planned earlier from elsewhere
    d.world.x, d.world.y = 0.4468, 0.4341
    d:Advance(DG.AUTO_COOLDOWN + DG.AUTO_EVERY)
    t.eq(DG.route[1].enName, "Bashal'Aran", "Darkshore: switches to Bashal'Aran")
    d:Slash("/explorer debug")
    t.ok(H.Printed(d, "Nearest area: Loc Bashal.Aran %(2%d%d yd%), the arrow's target%."), "debug: nearest is next")
    -- Put Auberdine back first: debug says what starting at the nearest one would save (negative = shorter).
    for i, a in ipairs(DG.route) do
        if a == aub then table.remove(DG.route, i) break end
    end
    table.insert(DG.route, 1, aub)
    local nearest, _, cost = DG:NearestCost()
    t.eq(nearest.enName, "Bashal'Aran", "nearest found")
    t.ok(cost < -300, "starting there saves over 300 yd: " .. tostring(cost))
    d:Slash("/explorer debug")
    t.ok(H.Printed(d, "Nearest area: Loc Bashal.Aran %(2%d%d yd%)%. Starting there instead: %-3%d%d yd"), "debug: cost shown")
    t.ok(DG.lastAuto and DG.lastAuto.gain > 300 and DG.lastAuto.gain < 350, "saves ~320 yd: "
        .. tostring(DG.lastAuto and DG.lastAuto.gain))
    t.eq(#d.violations, 0, "no violations (Darkshore)")
end
