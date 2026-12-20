# Explorer Forever: design

New addon (no legacy original). Goal: complete Explore Azeroth (achievement 62053) without typing coordinates.

## Data flow

```
zone events ──► Guide:CheckZone ──► NS:CurrentZone (GetBestMapForUnit, walk up parents; none in instances)
                                         │
progress events (debounced 0.5 s) ──► Guide:Update ──► Progress:Read (achievement criteria)
                                         │                   ▲ Data/Zones.lua (criteria ID ► x, y, name)
                                         ▼
                                   Route.Plan (open path from the player)
                                         ▼
                                   Navigator:Show ──► TomTom (waypoint per area + arrow)  or  map pin (next area)
                                         ▼
                                   Window:Refresh (if open)
```

## Modules

| File | Role |
|---|---|
| `Core/Init.lua` | namespace (`ExplorerForever` global), module lifecycle, slash `/explorer` `/exf`, blocked-action interceptor |
| `Core/Config.lua` | `ExplorerForeverDB` (account): enabled, chat, showDone, window position |
| `Core/Utils.lua` | secret-safe reads, player map position, map size in yards, distances |
| `Data/Zones.lua` | **generated** (`tools/gen-explorer-data.ps1`): 43 zones, 548 areas |
| `Modules/Progress.lua` | zone lookup; criteria by index (`GetAchievementCriteriaInfo`, 10th return = criteriaID), fallback by ID (`GetAchievementCriteriaInfoByID`, hidden C function); unreadable = missing |
| `Modules/Route.lua` | nearest neighbour + 2-opt + Or-opt (delta-priced); within 2.6% of brute force on 7-point tests, ~2 ms for 27 points in the interpreter |
| `Modules/Navigator.lua` | TomTom: `AddWaypoint` (persistent false, cleardistance 0, silent, from = addon), `SetCrazyArrow`, `WaypointRemoved` callback = player skip. Else `C_Map.SetUserWaypoint` + `C_SuperTrack.SetSuperTrackedUserWaypoint`; only clears a pin that's still ours |
| `Modules/Guide.lua` | the flow, chat lines, skip / prefer / reroute / test / on-off, route order kept while riding |
| `UI/Kit.lua` | Courier's kit (Bulwark look), trimmed |
| `UI/Window.lua` | banner, zone list, area list (route order), footer settings |

## Decisions

- **TomTom optional** (`OptionalDeps`): the user asked for TomTom; without it the game's map pin works (user's
  rule: no hard third-party dependency).
- **Progress from achievements**, not from map overlays: the achievement is the goal, and its criteria IDs match the
  data one to one (no name matching, works in any client language).
- **No distance clearing**: coordinates are region centres; a point is done when the game says so.
- **Stable order**: re-plan only on entry / Re-route / pick / test, so the arrow doesn't jump while riding.
- **No minimap button** in v0.1.0 (`/explorer` opens the window); add one if wanted.
