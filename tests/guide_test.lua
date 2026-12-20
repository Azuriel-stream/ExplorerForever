-- Zone entry, discoveries, zone done, leaving, skip / prefer / reroute, player-removed waypoints, on/off, test mode.
local H = require("helpers")

return function(_, t)
    -- Alterac, two areas already explored, player in the middle of the map.
    local s
    s = t.fresh(function(x)
        H.Install(x, { map = H.ALTERAC, x = 0.5, y = 0.5 })
        x.world.done[944] = true -- Chillwind Point
        x.world.done[945] = true -- Corrahn's Dagger
    end)
    local tt = s.tomtom
    t.eq(tt.count, 13, "a waypoint per unexplored area")
    t.ok(H.Printed(s, "13 of 15 areas left"), "zone summary in chat")
    for uid in pairs(tt.waypoints) do
        t.eq(uid.opts.persistent, false, "not saved by TomTom")
        t.eq(uid.opts.cleardistance, 0, "never cleared by distance")
        t.eq(uid.opts.from, "ExplorerForever", "tagged as ours")
        t.eq(uid[1], H.ALTERAC, "on the zone map")
        t.ok(uid.title:find("^Loc "), "localized criteria name used as title")
    end
    t.ok(tt.arrow ~= nil, "arrow on the next area")
    -- Nearest to (0.5, 0.5) on a 3000x2000 map: Gallows' Corner (0.500, 0.562).
    t.eq(H.ArrowTitle(s), "Loc Gallows' Corner", "arrow starts at the nearest area")

    -- Riding around (subzone changes) keeps the planned order: the arrow doesn't jump.
    local route = s.env.ExplorerForever.Guide.route
    local planned = {}
    for i, a in ipairs(route) do planned[i] = a end
    s.world.x, s.world.y = 0.15, 0.9 -- far corner, next to Lordamere Internment Camp
    s:Fire("ZONE_CHANGED")
    t.eq(H.ArrowTitle(s), "Loc Gallows' Corner", "subzone change: same target")
    -- Passing by another area (discovered on the way) keeps the target and the order of the rest.
    local passed = planned[5]
    H.Discover(s, passed.criteria)
    t.eq(H.ArrowTitle(s), "Loc Gallows' Corner", "discovery on the way: same target")
    local now = s.env.ExplorerForever.Guide.route
    t.eq(now[4], planned[4], "order kept before the passed area")
    t.eq(now[5], planned[6], "order kept after the passed area")
    s.world.done[passed.criteria] = nil -- undo for the checks below
    s.world.x, s.world.y = 0.5, 0.5
    s:Slash("/explorer route")

    -- Discovery: the area leaves, the arrow moves on, chat says so.
    local before = H.ArrowTitle(s)
    H.Discover(s, H.Criteria(s, H.ALTERAC, "Gallows' Corner"))
    t.eq(tt.count, 12, "discovered area removed")
    t.ok(H.ArrowTitle(s) ~= before and H.ArrowTitle(s) ~= nil, "arrow on another area")
    t.ok(H.Printed(s, "Discovered Loc Gallows' Corner%. 12 left"), "discovery in chat")

    -- Skip: next area leaves the route; Re-route brings it back.
    local skipped = H.ArrowTitle(s)
    s:Slash("/explorer skip")
    t.eq(tt.count, 11, "skipped area removed")
    t.ok(H.ArrowTitle(s) ~= skipped, "arrow moved past the skipped area")
    s:Slash("/explorer route")
    t.eq(tt.count, 12, "re-route: skipped area back")

    -- The player removes one of our waypoints in TomTom: it stays off this visit.
    local uid = tt.arrow
    tt:RemoveWaypoint(uid)
    t.eq(tt.count, 11, "removed by the player")
    s:Fire("CRITERIA_UPDATE")
    s:Advance(1)
    t.eq(tt.count, 11, "not added back on the next update")
    t.ok(tt.arrow ~= nil, "arrow on the next area")

    -- Prefer: the window's "go here next".
    local strahn = H.Criteria(s, H.ALTERAC, "Strahnbrad")
    s.env.ExplorerForever.Guide:Prefer(strahn)
    t.eq(H.ArrowTitle(s), "Loc Strahnbrad", "picked area becomes the next")

    -- A city (not a zone) keeps the route; another zone replaces it.
    H.Enter(s, H.CITY)
    t.eq(tt.count, 11, "city: route kept")
    s.world.instance = true
    H.Enter(s, H.HILLSBRAD)
    t.eq(tt.count, 11, "instance: route kept")
    s.world.instance = false
    H.Enter(s, H.CAVE)
    t.eq(tt.count, 11, "a sub-map of the zone is the same zone")
    H.Enter(s, H.ARATHI, 0.4, 0.4)
    local arathi = #s.env.ExplorerForever.zoneByMap[H.ARATHI].areas
    t.eq(tt.count, arathi, "new zone: only its areas")
    for w in pairs(tt.waypoints) do t.eq(w[1], H.ARATHI, "old zone's waypoints gone") end

    -- Zone done: everything cleared, one chat line.
    for _, a in ipairs(s.env.ExplorerForever.zoneByMap[H.ARATHI].areas) do s.world.done[a.criteria] = true end
    s.world.achDone[761] = true
    s:Fire("ACHIEVEMENT_EARNED", 761, false)
    s:Advance(1)
    t.eq(tt.count, 0, "zone done: no waypoints")
    t.ok(tt.arrow == nil, "zone done: arrow cleared")
    t.ok(H.Printed(s, "every area explored"), "zone done in chat")

    -- Test mode in a done zone: every area; again: stop.
    s:Slash("/explorer test")
    t.eq(tt.count, arathi, "test: all areas")
    s:Slash("/explorer test")
    t.eq(tt.count, 0, "test off: cleared again")

    -- Off: nothing on entry; on again: guides.
    s:Slash("/explorer off")
    t.eq(s.env.ExplorerForeverDB.enabled, false, "saved")
    H.Enter(s, H.ALTERAC, 0.5, 0.5)
    t.eq(tt.count, 0, "off: no waypoints")
    s:Slash("/explorer on")
    t.ok(tt.count > 0, "on: waypoints back")

    -- A completed achievement counts as done even if criteria read incomplete (another character earned it).
    local done = t.fresh(function(x)
        H.Install(x, { map = H.ALTERAC })
        x.world.achDone[760] = true
    end)
    t.eq(done.tomtom.count, 0, "achievement done: nothing to guide")
    t.ok(not H.Printed(done, "areas left"), "and silent")

    -- Chat off: still guides, prints nothing.
    local quiet = t.fresh(function(x)
        H.Install(x, { map = H.ALTERAC })
        x.env.ExplorerForeverDB = { chat = false }
    end)
    t.eq(quiet.tomtom.count, 15, "chat off still guides")
    t.ok(not H.Printed(quiet, "areas left"), "chat off: no summary")

    t.eq(#s.violations, 0, "no violations")
end
