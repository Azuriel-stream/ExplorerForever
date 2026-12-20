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
| `Core/Config.lua` | `ExplorerForeverDB` (account): enabled, chat, autoReroute, showDone, window position, minimap (angle, hide) |
| `Core/Utils.lua` | secret-safe reads, player map position, map size in yards, distances |
| `Data/Zones.lua` | **generated** (`tools/gen-explorer-data.ps1`): 43 zones, 548 areas |
| `Modules/Progress.lua` | zone lookup; criteria by index (`GetAchievementCriteriaInfo`, 10th return = criteriaID), fallback by ID (`GetAchievementCriteriaInfoByID`, hidden C function); unreadable = missing |
| `Modules/Route.lua` | nearest neighbour + 2-opt + Or-opt (delta-priced); within 2.6% of brute force on 7-point tests, ~2 ms for 27 points in the interpreter |
| `Modules/Navigator.lua` | TomTom: `AddWaypoint` (persistent false, cleardistance 0, silent, from = addon), `SetCrazyArrow`, `WaypointRemoved` callback = player skip. Else `C_Map.SetUserWaypoint` + `C_SuperTrack.SetSuperTrackedUserWaypoint`; only clears a pin that's still ours |
| `Modules/Flight.lua` | flight paths: `hooksecurefunc` on `TakeTaxiNode` → the destination (node ID on the zones' `GetTaxiNodesForMap`, else its flight-map position → world → zone map); takeoff / landing from `UnitOnTaxi` (ticker + `PLAYER_CONTROL_LOST/GAINED`); `TaxiRequestEarlyLanding` hook drops the destination |
| `Modules/Guide.lua` | the flow, chat lines, skip / prefer / reroute / test / on-off, route order kept while riding, auto re-route (`G:AutoCheck`, 2 s ticker) |
| `UI/Kit.lua` | Courier's kit (Bulwark look), trimmed |
| `UI/Window.lua` | banner, zone list (gold continent headers, a blank row between continents), area list (route order), footer settings |
| `UI/Minimap.lua` | minimap button (Courier's): click = window, drag along the edge, tooltip = guided zone, areas left, next area; `/explorer minimap on/off` |

## Decisions

- **TomTom optional** (`OptionalDeps`): the user asked for TomTom; without it the game's map pin works (user's
  rule: no hard third-party dependency).
- **Progress from achievements**, not from map overlays: the achievement is the goal, and its criteria IDs match the
  data one to one (no name matching, works in any client language).
- **No distance clearing**: coordinates are region centres; a point is done when the game says so.
- **Stable order**: re-plan only on entry / Re-route / pick / test, so the arrow doesn't jump while riding.
- **Auto re-route** (v0.2.0, user's pick "option A"): every 2 s, `Route.Plan` from the player vs `Route.Length` of the
  current order from the player; switch when the gain is ≥30 yd (150 yd in round 2, 50 yd in round 3, lowered at the user's request; absolute: a 15% bar as well kept a 320 yd saving
  on a 5800 yd route in Darkshore [in-game 2026-12-20]), ≥10 s after the last plan. `/explorer debug` prints the
  last measured check (lengths, saving) and the latest skip reason (`G.lastAuto`, `G.autoSkip`). Skipped:
  setting off, guide off, test mode, a picked area (`G.prefer`), fewer than 2 areas, on a taxi, in an instance,
  unknown map size. Not "nearest wins": that undoes the planned order (dead-end corners first) and zigzags. TomTom's
  own `arrow.setclosest` acts only when the arrow's target clears, which ours never do by distance.
- **Flight paths** (v0.3.0, user request after flying into a zone with the arrow stuck on the area nearest the
  border): the destination is a guess used only in the air. The zone it lands in is planned from the landing spot
  when the flight enters it (or at takeoff for a flight within the guided zone); zones flown over are ignored (no chat,
  route kept). Unknown landing (lookup failed, early landing asked for, `/reload` in the air): arrow cleared
  (`G.awaiting`) until the landing. **Landing always re-plans from where the player stands**, no cooldown; a zone flown
  over quietly is entered then. Auto re-route still skips while on a taxi.
- **Minimap button** since v0.2.0 (user request); default angle 175° so it doesn't sit on Courier's (200°) or
  Bulwark's (225°).
