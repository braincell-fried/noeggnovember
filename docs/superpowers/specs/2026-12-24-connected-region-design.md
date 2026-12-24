# One connected region — design

Approved by Ricardo on 2026-12-24 (picture: docs/maps/connected_region_plan.png; its script docs/maps/region_plan.py holds every coordinate).

## Intent
The maps should feel like real places: "twisted roads in neighbourhoods, skyscrapers in the modern cities, hills, rivers, parks, malls". His reference was a map of London: a winding river, a ring road, radial main roads, districts. The four cities become ONE region he can later drive through in his van.

## Goals
1. One region of 3,600 x 4,300 studs with Rustwood, Maple Heights, Neon Bay and Goldcrest, joined by a ring road, main roads, a central roundabout, a river with bridges, hills, a lake, parks, malls, a beach and the sea.
2. Clients, prices, missions, homes and saves keep working. Lot ids do not change. Clients stand in groups: from most clients another one is 10-20 s away on foot.
3. Open roads. Anybody can go anywhere from the start. Clients of a richer city refuse you until your level is high enough, with a small chance that one gives you a try anyway.
4. Roadside places as buildings now, function later: 5 gas stations, 6 plots, 4 old car washes with "For sale" signs.
5. Side quests, GTA style: spots all over the region that unlock as you progress. Placeholders for now; the content is filled in after testing.
6. A map in the phone menu, because a region this size cannot be played without one.
7. Runs on phones: only what is near a player is loaded.

## Non-goals (later)
Driving the van (after the first Studio test), filling up fuel, buying plots or car washes, finding clients at gas stations, side quest content, real 3D models, new sounds.

## Anti-goals
Empty distance with nothing to see; a city that is one straight street with decor; getting lost; a phone that stutters; a rich lucky job that makes the first city pointless.

## Approaches considered
- **Hand-planned region from drawn curves, built by code (picked).** Roads, river, hills and districts are data; code turns them into Roblox terrain, road pieces and buildings. Looks planned, can be tested outside Studio, and any road can be moved by changing numbers.
- Random city generator: endless variety, but roads without character and hard to place story houses well.
- Building by hand in Studio: best control, but weeks of his time, and Rojo does not manage it.
Four separate maps (the first drawing) were replaced by the connected region at his request.

## How the world works
- **Coordinates.** Map x, y in studs from the drawing. World X = x - 760, World Z = y - 2900, so Rustwood is around the world origin.
- **Ground.** Roblox terrain written by the server in time slices: grass, sand, rock on steep parts, mud in Rustwood; water for the river, lake and sea at a constant level of -6 with banks you can walk out of. Hills up to about 60 studs in Maple, Goldcrest and the woods. The ground is levelled under roads and buildings. The template Baseplate is removed while the game runs.
- **Roads.** Flat pieces along smooth curves, tilted with the ground: ring road (46 wide), main roads (34), streets (20-24). Pavements in the cities, lane lines, lamps, bridges with railings. Largest slope 12%.
- **Buildings.** The 26 existing lots get a position and a direction instead of "north/south side of a street", and keep their houses, homes and cars. Filler houses and towers line the streets: outside only, few parts, in each city's style. Landmarks: three malls (ground floor open), factory, school, flats, market, marina, pier, big wheel, old square, villas, parks, railway.
- **Loading.** Nobody may have more than about 5,500 visible parts within 500 studs. Everything is built in small groups so that streaming can load and unload it. Each player's own game draws a cheap far skyline (at most 90 blocks), so towers are visible from far away.
- **Which city am I in?** Worked out from the position: inside a city's border it is that city; outside, the last city stays. Light, weather, traffic and missions follow it.
- **Traffic and walkers** follow the curves of nearby roads.

## Rules
- **Entry level per city** (higher of Craft and Street): Rustwood 1, Maple Heights 4, Neon Bay 12, Goldcrest 20. Extra `needs` of single clients stay.
- **Lucky break.** Below the level, knocking gives a funny refusal. Once per client and game day there is a 10% chance (15% with reputation 80+) that the client offers a one-off trial for half the fair price, whatever the player would quote. It counts for stars and XP. It never opens the rest of the city. Decided on the server; not saved.
- **Vans.** Prices and van levels stay. Walking is free for all. The instant travel button stays until driving exists and needs the same van as today. Later, bigger vans are faster and carry more.
- **Side quests.** 14 spots, each with id, working title, place, unlock level and a teaser line. Locked: a grey "?" and "Come back at level N". Unlocked: a gold "?" and the teaser plus "Coming soon". No rewards yet.
- **Roadside places.** Walk up: name, "For sale: coming soon" or "Fuel: coming soon". No money changes hands.

## Constraints
Everything in the project instructions: strict Luau, server decides, streaming on, phones first, no invented asset ids, no typed text, public repo without secrets. Nothing can be tested in Roblox Studio before 25-31 December, so all geometry is computed in engine-free modules with tests, and the engine part stays thin.

## Left to the builder
Exact filler positions, building shapes, tree positions, wording of refusals and teasers (short, funny, family friendly).

## Order
1. Foundation (region data, ground, roads) and Rustwood, fully tested. 2. Maple Heights, Neon Bay, Goldcrest. 3. Roadside places, side quests, lucky break, phone map. 4. Full test and review.
