-- Progress fallbacks (criteria by ID, unreadable) and the map-pin backend without TomTom.
local H = require("helpers")

return function(_, t)
    -- Criteria by index give no criteriaID: the by-ID call answers.
    local s = t.fresh(function(x)
        H.Install(x, { map = H.ALTERAC, noIndex = true })
        x.world.done[944] = true
    end)
    t.eq(s.tomtom.count, 14, "by-ID fallback reads progress")
    local r = s.env.ExplorerForever.Guide.read
    t.eq(r.byID, 15, "all read by ID")
    t.eq(r.byIndex, 0, "none by index")
    t.ok(H.ArrowTitle(s):find("^ByID "), "name from the by-ID call")

    -- Nothing readable: every area is on the route, with one warning.
    local u = t.fresh(function(x) H.Install(x, { map = H.ALTERAC, noIndex = true, noByID = true }) end)
    t.eq(u.tomtom.count, 15, "unknown progress: all areas")
    t.ok(H.Printed(u, "Couldn't read"), "warned once")
    t.ok(H.ArrowTitle(u) and not H.ArrowTitle(u):find("^Loc "), "English data name when the game gives none")

    -- No TomTom: the game's map pin on the next area, moved on discovery, cleared when the zone is done.
    local b = t.fresh(function(x) H.Install(x, { map = H.ALTERAC, x = 0.5, y = 0.5, tomtom = false }) end)
    local w = b.world
    t.ok(w.pin ~= nil, "map pin set")
    t.eq(w.pin.uiMapID, H.ALTERAC, "on the zone map")
    t.eq(w.superTracked, true, "super-tracked")
    local gallows = H.Criteria(b, H.ALTERAC, "Gallows' Corner")
    t.eq(w.pin.position.x, 0.5, "nearest area first (x)")
    t.eq(w.pin.position.y, 0.562, "nearest area first (y)")
    H.Discover(b, gallows)
    t.ok(w.pin and not (w.pin.position.x == 0.5 and w.pin.position.y == 0.562), "pin moved to the next area")
    local pins = w.pins
    b:Fire("CRITERIA_UPDATE")
    b:Advance(1)
    t.eq(w.pins, pins, "same next area: pin not set again")

    -- The player's own pin is not cleared by us.
    w.pin = { uiMapID = H.ALTERAC, position = { x = 0.01, y = 0.01 } }
    for _, a in ipairs(b.env.ExplorerForever.zoneByMap[H.ALTERAC].areas) do w.done[a.criteria] = true end
    w.achDone[760] = true
    b:Fire("ACHIEVEMENT_EARNED", 760, false)
    b:Advance(1)
    t.ok(w.pin ~= nil and w.pin.position.x == 0.01, "player's own pin kept")
    t.eq(#b.violations, 0, "no violations")
end
