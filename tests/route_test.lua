-- Route planning: a permutation of the points, close to the best path (brute force) on small cases.
return function(sim, t)
    local R = sim.env.ExplorerForever.Route

    -- Points on a line, start at one end: visits them in order.
    local line = {}
    for i = 1, 6 do line[i] = { x = i / 10, y = 0.5, id = i } end
    local shuffled = { line[4], line[1], line[6], line[2], line[5], line[3] }
    local path = R.Plan({ x = 0, y = 0.5 }, shuffled, 1, 1)
    for i = 1, 6 do t.eq(path[i].id, i, "line in order") end

    -- Deterministic pseudo-random sets: a permutation, within 5% of brute force for n = 7, mostly optimal.
    local seed = 7
    local function rnd()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed / 2147483648
    end
    local function Perms(list, n, out, used, cur)
        if #cur == n then out[#out + 1] = { unpack(cur) } return end
        for i = 1, n do
            if not used[i] then
                used[i] = true
                cur[#cur + 1] = list[i]
                Perms(list, n, out, used, cur)
                cur[#cur] = nil
                used[i] = false
            end
        end
    end
    local worse = 0
    for _ = 1, 30 do
        local n = 7
        local pts = {}
        for i = 1, n do pts[i] = { x = rnd(), y = rnd(), id = i } end
        local start = { x = rnd(), y = rnd() }
        local p = R.Plan(start, pts, 3000, 2000)
        t.eq(#p, n, "same number of points")
        local seen = {}
        for _, q in ipairs(p) do
            t.ok(not seen[q.id], "no point twice")
            seen[q.id] = true
        end
        local all = {}
        Perms(pts, n, all, {}, {})
        local best = math.huge
        for _, perm in ipairs(all) do best = math.min(best, R.Length(start, perm, 3000, 2000)) end
        local got = R.Length(start, p, 3000, 2000)
        if got > best * 1.0001 then worse = worse + 1 end
        t.ok(got <= best * 1.05, "within 5% of the best path")
    end
    t.ok(worse <= 4, "optimal in most small cases (" .. worse .. " of 30 not)")

    -- No start: begins at the first point; an empty list plans to nothing.
    t.eq(#R.Plan(nil, {}, 1, 1), 0, "empty")
    local single = R.Plan(nil, { { x = 0.2, y = 0.2 } }, 1, 1)
    t.eq(#single, 1, "one point")
end
