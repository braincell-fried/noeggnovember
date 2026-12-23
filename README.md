# Detail a Car: Open World (noeggnovember)
Prototype of the first 10 minutes: knock on doors, detail cars, and choose whether to stay honest.
One server is one company (1-4 players, one job at a time). Nothing is saved between sessions yet.

Run `rojo serve` in this folder, then click Connect in the Rojo plugin inside Roblox Studio.
Shared code goes to ReplicatedStorage.Shared, server code to ServerScriptService.Server, client code to StarterPlayerScripts.Client.
Remotes and the JobState and GameState folders are declared in default.project.json, so they exist before any script runs.
The template baseplate and SpawnLocation are used as they are; the street is built by code when you press Play.

Press Play (solo) and watch the Output window for "[Game] Ready: 8 lots, 4 clients".
Lines and houses are in src/shared/Clients.luau; numbers are in src/shared/Config.luau.
Washer and foam sounds are placeholders (Config.SOUNDS).
