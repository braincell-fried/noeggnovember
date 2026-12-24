# Detail a Car: Open World (noeggnovember)
Knock on doors, detail cars, choose whether to stay honest, then grow your company across four cities in one connected region.
One server is one company (1-4 players, one job at a time). Each player's progress is saved.

Run `rojo serve` in this folder, then click Connect in the Rojo plugin inside Roblox Studio.
Shared code goes to ReplicatedStorage.Shared, server code to ServerScriptService.Server, client code to StarterPlayerScripts.Client.
Remotes and the JobState and GameState folders are declared in default.project.json, so they exist before any script runs.
Start from the Baseplate template. The whole region is built by code when you press Play; the template's Baseplate and SpawnLocation are removed while the game runs and come back when you stop.
Once per place, click Workspace in Studio and set these (scripts cannot):
- StreamingEnabled on, StreamingMinRadius 128, StreamingTargetRadius 512, StreamOutBehavior Opportunistic, StreamingIntegrityMode PauseOutsideLoadedArea.
- On Workspace > Terrain: Decoration off, or grass blades will poke through the pavements (it is off in a new place).
The region is built for that: about 5,500 parts at most lie within 500 studs of any road. With Roblox's normal radius of 1024 a phone would load about 40% more.

Press Play (solo) and watch the Output window for "[Game] Ready: <lots> lots, <clients> clients".

## Saving
Saves use ProfileStore (loleris, Apache-2.0), in src/server/Vendor with its license. One key per player, `User_<UserId>`.
To test saving in Studio: publish the place, then Game Settings > Security > "Enable Studio Access to API Services".
Without it the game runs, but nothing is kept after you stop (Output says so).
With it on, Studio reads and writes the same saves as the live game.
The data format is in src/shared/SaveTypes.luau. If you change it, raise VERSION and add a step in PlayerData `migrate`.

## Changing the map
The map is worked out on your computer, not in the game. `tools/region` holds the numbers and the code that places everything; the game only reads the result from the generated files in `src/shared` (`RegionData`, `RoadData`, `GroundData`, `LotsData`, `CityData`). Never edit those by hand. You need the `luau` command line tool.

1. Edit the numbers in `tools/region`: `MapRoads.luau` (roads, water, city borders, hills), `MapLots.luau` (lots, roadside places, quest spots), `MapCity.luau` (landmarks, houses, towers), `MapGreens.luau` (lamps, trees).
2. Run `tools/region/build.sh` (if `luau` is not on your PATH: `LUAU=/path/to/luau tools/region/build.sh`).
3. Run the tests: `tests/RegionData.test.sh` (the generated files are up to date and match a fresh computation), then the specs from inside `tests/`, for example `luau Region.spec.luau`.

The fields, hedges and groves between the cities come from `src/shared/Countryside.luau` (plot size, what grows, how often). They are painted into the terrain and cost no parts; only the trees in the groves do, so run step 2 again after changing them.

## Where to change things
Lines and houses: src/shared/Clients.luau. Who may work in which city, and the lucky break: src/shared/EntryRules.luau.
Side quests (placeholders): src/shared/SideQuests.luau. Gas stations, plots, car washes and quest boards: src/server/Roadside.luau. Cities, missions, skins: Cities, Missions and Skins in src/shared.
Prices and odds: Progress, Business, Farm and Gifts in src/shared. Other numbers: src/shared/Config.luau.
Washer and foam sounds are placeholders (Config.SOUNDS).
