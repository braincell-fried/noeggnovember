# Connected region: implementation plan

> **For agentic workers:** superpowers:subagent-driven-development, one builder per task, an Opus lead reviews each. Steps use checkboxes.

**Status, 25 December 2026:** all ten tasks are built and pass every check outside Studio. Nothing has run in Roblox Studio yet.

**Goal:** replace the four one-street maps by one connected region, with all existing gameplay working in it.
**Architecture:** geometry is computed in engine-free modules in `src/shared` (plain numbers, tested with the luau CLI). Thin server modules turn it into Roblox terrain and parts in time slices. Client scripts read the same modules for traffic, skyline and the phone map.
**Tech stack:** Luau strict, Rojo 7 layout, Roblox terrain, existing mock engine in /home/claude/build/sim.
**Spec:** docs/superpowers/specs/2026-12-24-connected-region-design.md. Coordinates: docs/maps/region_plan.py.

## Global constraints
- World X = map x - 760, World Z = map y - 2900. Region 3600 x 4300. Heights: Rustwood lots, streets and yards at y = 0; water surface y = -6; hills up to about 60.
- Everything from SPEC5.md "Rules for everybody" and BRIEF6.md in /home/claude/build: decorative parts have CanCollide, CanQuery and CanTouch false; no invented asset ids; no typed text; nothing claimed as tested in Studio.
- Density limit: at most 5,500 visible parts within 500 studs of any point on a road (cars, people, homes included). Whole region at most 30,000 parts (was 26,000; relaxed because streaming decides what a phone sees).
- Boot: the ground, roads and homes round the spawn (330 studs) ready within 3 s of luau CLI time; the rest continues in the background, never more than about 8 ms per slice; the whole region within 25 s.
- Money per hour stays within 10% of /home/claude/build/baseline6/or_balance.txt plus the known +7%.
- Lot ids, prices, missions, save format and remotes stay. No new RemoteEvents: use the existing Action and Dialog ones.
- Files stay focused: aim below 450 lines each.

## Review focus (each has a test in the named task)
1. A player walks off a road, into the river, up a hill, to the region's edge: never falls out of the world, never gets stuck, comes back to life in the right city (Task 4).
2. A brand-new player who runs straight to Goldcrest: is refused politely, may get a lucky break, breaks nothing in the intro (Task 7).
3. Two players in different cities, one job running (Task 4).
4. Joining while the region is still being built (Task 3, Task 4).
5. An NPC chasing a player up a slope or across the pavement edge: feet stay on the ground (Task 4).

## File map
| File | Does |
|---|---|
| shared/Region.luau | curves, roads, water, hills, city borders, `cityAt` |
| shared/RegionGround.luau | ground height and surface at any point, road heights |
| shared/RegionLots.luau | position and direction of lots, yards, vans, givers, spawns, roadside places, quest spots |
| shared/CityPlan.luau | filler buildings, towers, trees, lamps, landmarks, as data |
| shared/EntryRules.luau | entry levels and the lucky break |
| shared/SideQuests.luau | placeholder quests |
| server/GroundBuilder.luau | terrain |
| server/RoadBuilder.luau | roads, pavements, lines, bridges, lamps |
| server/HouseFronts.luau | the four house styles, taken out of CityDecor |
| server/CityBuilder.luau | filler houses, towers, trees |
| server/Landmarks.luau | malls, factory, school, pier, wheel, square, railway, marina |
| server/Roadside.luau | gas stations, plots, car washes, quest spots |
| client/Skyline.client.luau | far towers |
| client/MenuMap.luau (with MapArt, MapFacts, MapInput, MapPanel) | the map tab |
| client/QuestMarks.client.luau | the floating "?" over quest boards |
| shared/Countryside.luau | fields, hedges and groves between the cities, painted into the terrain |
| server/Pace.luau | spreads building work over frames |
| server/Chase.luau | an owner follows a thief without running through walls |
| rewritten | server/WorldBuilder, Travel, FarmYard, MissionService (givers), Water (removed), CityDecor (removed), shared/Cities, shared/TownRoutes, client/TownLife, Life, Rain, CityLook |

## Interfaces (fixed names)
```lua
-- Region
export type Point = { x: number, z: number }
export type Road = { id: string, kind: "ring" | "main" | "street", half: number, city: string?, points: { Point }, length: number }
Region.roads: { Road }            -- points every 8 to 12 studs along smooth curves
Region.water: { river: { Point }, riverHalf: number, lake: { Point }, sea: { Point } }
Region.cities: { [string]: { x: number, z: number, border: { Point } } }
Region.cityAt(x: number, z: number): string?      -- nil outside every border
Region.nearestRoad(x, z, maxDistance): (Road?, number, number)   -- road, distance along it, distance from its middle
Region.at(road: Road, s: number): (number, number, number, number) -- x, z, dx, dz (unit direction)
Region.bridges: { { road: string, from: number, to: number } }
Region.isWater(x, z): boolean
-- RegionGround
RegionGround.height(x, z): number                 -- top of the ground (under roads: 0.3 below the road)
RegionGround.roadHeight(road: Road, s: number): number
RegionGround.standing(x, z): number               -- what feet stand on: road, pavement, bridge, lot or ground
RegionGround.surface(x, z): "grass" | "dry" | "sand" | "rock" | "mud"
-- RegionLots; yaw in radians, a pose looks along local -Z towards its road
export type Pose = { x: number, y: number, z: number, yaw: number }
RegionLots.lot(id: string): Pose                  -- same meaning as WorldBuilder's old lot origin: 16 studs from the road's middle
RegionLots.yard(index: number): Pose ; RegionLots.van(city): Pose ; RegionLots.giver(city, "honest" | "shady"): Pose? ; RegionLots.spawn(city): Pose
RegionLots.roadside: { { id: string, kind: "gas" | "plot" | "wash", name: string, pose: Pose } }   -- 5, 6, 4
RegionLots.quests: { [string]: Pose }             -- by SideQuests id
RegionLots.keepClear(x, z, radius): boolean       -- true if a building may stand here
-- CityPlan
export type Building = { style: string, x: number, y: number, z: number, yaw: number, w: number, d: number, h: number, city: string, seed: number }
CityPlan.buildings: { Building } ; CityPlan.towers: { Building } ; CityPlan.trees: { { x, y, z, scale, style, seed } } ; CityPlan.lamps: { Pose }
CityPlan.landmarks: { { id: string, kind: string, pose: Pose, w: number, d: number } }
-- EntryRules
EntryRules.LEVEL = { rustwood = 1, maple = 4, neon = 12, goldcrest = 20 }
EntryRules.mayWork(city, craftLevel, streetLevel): boolean
EntryRules.luckyChance(reputation): number        -- 0.10, from 80 on 0.15
EntryRules.trialPrice(fair): number               -- half, whole dollars
```

### Task 1: Region and ground
Files: shared/Region.luau, shared/RegionGround.luau, tests/Region.spec.luau, tests/RegionGround.spec.luau, /home/claude/build/look/region_map.py (draws the modules' output from above).
- [x] Test: all roads joined (each city's streets reach the ring road by road; no dead ends except named ones), curve radius >= 40 on ring and main, >= 18 on streets; every river crossing is a bridge at least 4 above the water; slope of every road <= 12%; `cityAt` right for each city middle and nil at the roundabout; height continuous (<= 1.2 per stud off cliffs); shore walkable every 60 studs; 200,000 random `height` calls under 1 s.
- [x] Implement from the numbers in region_plan.py. Ring road does not cut through a city's homes. A spatial grid makes `nearestRoad` and `height` fast.
- [x] Draw the picture; it must match docs/maps/connected_region_plan.png.
### Task 2: Lots, places and the city plan
Files: shared/RegionLots.luau, shared/CityPlan.luau, shared/SideQuests.luau, shared/EntryRules.luau, their specs.
- [x] Test: 26 lots, 4 yards, 4 vans, givers, spawns, 5+6+4 roadside, 14 quests, each on dry ground beside a road, facing it, none overlapping (lot area: x -half-5..half+18, z 0..14+depth+6 in house coordinates); each client has another client within 330 studs of road walk, Rustwood's intro houses (rosa, dave, tanya, three refusers) within 220 studs of the spawn, lucky within 420, victor within 700; buildings, towers, trees, lamps overlap nothing (roads with pavement, water, lots, each other).
- [x] Amounts: about 170/150/60/70 filler houses (Rustwood, Maple, Neon edges, Goldcrest), 150 towers in Neon (heights 40 to 190, tallest in the middle), 26 in Goldcrest, 10 blocks of flats in Rustwood, 1,100 trees.
- [x] SideQuests: `{ id, title, city: string?, level, teaser }` x 14, funny, family friendly, levels 2 to 28 spread evenly.
### Task 3: Ground and roads in the engine
Files: server/GroundBuilder.luau, server/RoadBuilder.luau, scenario r3_ground.
- [x] `GroundBuilder.build(near: Vector3): ()` writes terrain with WriteVoxels in chunks, nearest first; `GroundBuilder.isReady(x, z): boolean`. `RoadBuilder.build(parent, near)`. Pieces at most 60 studs long where level and straight, 28 on slopes, overlap at bends without gaps wider than 0.2, no flicker between coplanar pieces.
- [x] Test: no hole between road and ground, bridges have railings and collide, budget and boot times, Baseplate removed only once the ground near the spawn exists.
### Task 4: The game lives in the region
Files: server/WorldBuilder, HouseFronts, Travel, FarmYard, MissionService, Npc (ground height), ClientService (only positions), shared/Cities (drop street fields), Interiors call, remove CityDecor and Water; all scenarios.
- [x] `buildLot(parent, data, origin: CFrame)` takes RegionLots poses; house styles unchanged in looks. City attribute follows `Region.cityAt` (stays when nil). Travel button keeps van rule; walking has no rule. Region edge: invisible walls plus a rescue that brings anybody below y = -40 or outside back to their city's spawn.
- [x] Test: every old scenario (positions updated through one helper, not one by one), plus the review-focus cases 1, 3, 4, 5.
### Task 5: Buildings, towers, trees
Files: server/CityBuilder.luau. Filler houses <= 9 parts in the city's style (Goldcrest villas 16 with their gardens), towers <= 14 with lit bands and shop windows, flats <= 10, trees <= 4 (the few inside parks may use TreeBuilder). Groups of about 60 studs as Models for streaming. Density test over every road point.
### Task 6: Landmarks
Files: server/Landmarks.luau. Three malls with an open ground floor (shops with preset funny names, benches, escalator look; <= 260 parts each), factory with chimney, school, market street, railway with a goods train, Neon pier, big wheel, marina, raised highway piece, Goldcrest old square with fountain, city hall, park furniture. All walkable parts collide, nothing blocks a road.
### Task 7: Entry levels, lucky break, roadside, side quests
Files: server/Roadside.luau, ClientService (offer), Bookings (respect entry level), Clients.luau (lines `tooSmall`, `lucky`, one each per client), GrowthShop texts if needed.
- [x] Test: refused below the level; chance measured over 20,000 tries; one try per client and game day; trial pays half and no quoting; intro untouched; a rusher who only fishes for lucky breaks earns no more than 25% above normal Rustwood pay; prompts of placeholders change nothing.
### Task 8: Life on curved roads
Files: shared/TownRoutes, client/TownLife, Life, Rain, CityLook. Cars drive on `Region.roads` near the player, keep right, turn at crossings or fade at the ends, follow slopes; walkers on pavements; fish in river, lake, sea and fountains; rain and puddles use `RegionGround.standing`; between cities the light blends to the nearest city. Same part limits and tests as in SPEC6 contracts P3 and P4.
### Task 9: Skyline and phone map
Files: client/Skyline.client.luau, client/MenuMap.luau, Menu.client.luau (tab), HudLayout. Skyline: at most 90 blocks, from CityPlan.towers and landmarks, hidden within 450 studs, soft change. Map: roads, river, cities, you (arrow), teammates, open clients, van, roadside places, quests (grey or gold), current goal; drag and two zoom steps on touch, mouse and gamepad; built once, at most 420 UI pieces.
### Task 10: Whole-branch review
Opus lead: all checks of SPEC6 "Orchestrator" 5 and 6, pictures from the air and at eye height of every city, density map, one 60-minute session across all cities, README and docs.
