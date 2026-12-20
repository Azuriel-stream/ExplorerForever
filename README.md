# Explorer Forever

A WoW: Forever (1.60.x, Interface 16001) addon for the **Explore Azeroth** achievement. Enter a zone with areas you
haven't discovered yet and Explorer plans a route through them: **TomTom** shows a waypoint per area and points its
arrow at the next one. Each discovery takes that area off and points at the next. When the zone is done, nothing is
shown.

Without TomTom, the game's own map pin (super-tracked) marks the next area instead.

## How it works

- **What's explored** comes from the game: each zone's *Explore &lt;zone&gt;* achievement and its criteria (Forever's
  Legacy Challenges are achievements). Per character: each character has its own explored areas and its own route.
- **Where the areas are**: `Data/Zones.lua`, 43 zones and 548 areas with the achievement criteria IDs, built from the
  Wowhead guide *Explore Azeroth Legacy Challenge Coordinates and TomTom Commands* (by minikori). The coordinates
  are the centre of each area, so the discovery may trigger before you reach the point.
- **The route**: an open path from where you stand (nearest neighbour, then 2-opt and Or-opt improvements). The
  order stays put while you ride; it's planned again on zone entry, with **Re-route**, or when you pick an area.
- **Auto re-route** (on by default): if you end up somewhere else (a detour), Explorer plans again from
  where you are when that saves at least 50 yards of riding. At most once every 10
  seconds, and never over an area you picked yourself.
- **Flight paths**: when you take a flight, Explorer notes where it lands. The zone you land in gets its route
  planned from that flight point as soon as you fly into it; zones you only fly over stay quiet. When you land
  (where you meant to or not, e.g. after an early landing), the route is planned again from where you stand. If the
  landing spot isn't known (an early landing, a `/reload` in the air), the arrow waits until you land.
- Waypoints aren't saved by TomTom and never clear by distance: an area leaves the route when the game says it's
  discovered.
- Cities and instances keep the current route; entering another Explore Azeroth zone replaces it.

## Commands

| Command | What it does |
|---|---|
| `/explorer` (or `/exf`) | show/hide the window: zones with areas left, the picked zone's areas in route order |
| `/explorer on` / `off` | guide on zone entry |
| `/explorer skip` | skip the next area for now |
| `/explorer route` | plan again from here; skipped areas come back |
| `/explorer auto on` / `off` | auto re-route (also a checkbox in the window) |
| `/explorer chat on` / `off` | chat lines (zone summary, discoveries, zone done) |
| `/explorer minimap on` / `off` | minimap button (click: the window; hover: guided zone, areas left, next area) |
| `/explorer test` | route through every area of the zone you're in, explored or not; again to stop |
| `/explorer status` | version, settings, waypoint backend, guided zone |
| `/explorer debug` | last blocked action, how this zone's progress was read, your map position, the last auto re-route check |

The window lists the zones under their continent (gold headers). Click an area of the zone you're in to go there next. Removing one of Explorer's waypoints in TomTom
(right-click the arrow or a pin) skips that area.

## Data

`tools/gen-explorer-data.ps1` (workspace) regenerates `Data/Zones.lua` from the guide. It decodes the guide's
per-zone `/run` lines (criteria IDs) and matches each to its table row; it stops if anything doesn't line up.

## License

GPL-3.0 (LICENSE). Coordinates: Wowhead guide 35397 by minikori. TomTom by Cladhaire and Ludovicus (separate addon,
optional).
