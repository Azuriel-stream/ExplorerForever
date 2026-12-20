local ADDON_NAME, NS = ...

-- Route order through a zone's missing areas: an open path from the player. Nearest neighbour first, then two
-- local improvements in turn until neither shortens the path: 2-opt (reverse a stretch) and Or-opt (move a run
-- of 1-3 points elsewhere, either way round). A zone has at most ~27 areas, so this is instant.
local R = NS:RegisterModule("Route")

local function Dist(a, b, w, h)
    if not a or not b then return 0 end
    local dx, dy = (a.x - b.x) * w, (a.y - b.y) * h
    return math.sqrt(dx * dx + dy * dy)
end

-- Length of a route in the same units as w, h.
function R.Length(start, path, w, h)
    w, h = w or 1, h or 1
    local total, prev = 0, start
    for _, p in ipairs(path) do
        if prev then total = total + Dist(prev, p, w, h) end
        prev = p
    end
    return total
end

local function NearestNeighbour(start, points, w, h)
    local left, path = {}, {}
    for i = 1, #points do left[i] = points[i] end
    local cur = start
    if not cur then
        cur = table.remove(left, 1)
        path[1] = cur
    end
    while #left > 0 do
        local best, bestD = 1, math.huge
        for i, p in ipairs(left) do
            local d = Dist(cur, p, w, h)
            if d < bestD then best, bestD = i, d end
        end
        cur = table.remove(left, best)
        path[#path + 1] = cur
    end
    return path
end

-- 2-opt on the open path; path[0] is the fixed start (may be nil). True if it changed anything.
local function TwoOpt(start, path, w, h)
    local n = #path
    local function Node(i) if i == 0 then return start end return path[i] end
    local first = start and 1 or 2
    local changed = false
    for i = first, n - 1 do
        for k = i + 1, n do
            local a, b, c, d = Node(i - 1), path[i], path[k], path[k + 1]
            local before = Dist(a, b, w, h) + Dist(c, d, w, h)
            local after = Dist(a, c, w, h) + Dist(b, d, w, h)
            if after < before - 1e-9 then
                local lo, hi = i, k
                while lo < hi do
                    path[lo], path[hi] = path[hi], path[lo]
                    lo, hi = lo + 1, hi - 1
                end
                changed = true
            end
        end
    end
    return changed
end

-- Or-opt: take path[i..i+len-1] out and put it (as is or reversed) where the path gets shortest. Moves are
-- priced from the edges they change, not by measuring the whole path.
local function OrOpt(start, path, w, h)
    local changed = false
    for len = 1, 3 do
        local i = start and 1 or 2
        while i + len - 1 <= #path do
            local j = i + len - 1
            local prev = (i == 1) and start or path[i - 1]
            local s1, sL, nxt = path[i], path[j], path[j + 1]
            local gain = Dist(prev, s1, w, h) + Dist(sL, nxt, w, h) - (nxt and Dist(prev, nxt, w, h) or 0)
            local rest = {}
            for k = 1, #path do
                if k < i or k > j then rest[#rest + 1] = path[k] end
            end
            local bestCost, bestPos, bestRev = gain - 1e-9, nil, false
            for pos = (start and 0 or 1), #rest do
                local a = (pos == 0) and start or rest[pos]
                local b = rest[pos + 1]
                local ab = b and Dist(a, b, w, h) or 0
                local fwd = Dist(a, s1, w, h) + (b and Dist(sL, b, w, h) or 0) - ab
                local rev = Dist(a, sL, w, h) + (b and Dist(s1, b, w, h) or 0) - ab
                if fwd < bestCost then bestCost, bestPos, bestRev = fwd, pos, false end
                if len > 1 and rev < bestCost then bestCost, bestPos, bestRev = rev, pos, true end
            end
            if bestPos then
                local seg = {}
                for k = i, j do seg[#seg + 1] = path[k] end
                local n = 0
                for k = 1, bestPos do n = n + 1 path[n] = rest[k] end
                for k = 1, len do n = n + 1 path[n] = bestRev and seg[len - k + 1] or seg[k] end
                for k = bestPos + 1, #rest do n = n + 1 path[n] = rest[k] end
                changed = true
            else
                i = i + 1
            end
        end
    end
    return changed
end

-- start = { x =, y = } or nil (then the path starts at the first point); points = { { x =, y = }, ... };
-- w, h = map size in yards (aspect only matters). Returns a new list of the same points in route order.
function R.Plan(start, points, w, h)
    w, h = w or 1, h or 1
    if #points == 0 then return {} end
    local path = NearestNeighbour(start, points, w, h)
    for _ = 1, 50 do
        local a = TwoOpt(start, path, w, h)
        local b = OrOpt(start, path, w, h)
        if not a and not b then break end
    end
    return path
end
