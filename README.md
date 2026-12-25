# OverWar

A real-time strategy game for Roblox: grow your country, fight on land, sea and air, and conquer the world.

OverWar is a modified version of [RoWorld](https://github.com/lukechatton/roworld), which is a modified version of
[OpenFront](https://github.com/openfrontio/OpenFrontIO).

**© OpenFront and Contributors.** RoWorld changes © 2026 Snick Co. OverWar changes © 2026 OverWar.
OverWar is not affiliated with or endorsed by OpenFront, RoWorld or Snick Co.

## Licence

The code is free software under the GNU Affero General Public License, version 3, with the additional terms at the end
of [LICENSE](LICENSE). It comes with ABSOLUTELY NO WARRANTY. [NOTICE.md](NOTICE.md) says what was modified, who made
what, and which pictures and sounds are not covered.

## What is here

- `src/`: all the code of the game as it runs on Roblox. `shared` goes to ReplicatedStorage, `server` to
  ServerScriptService and `client` to StarterPlayerScripts.
- `default.project.json`: how those folders and the place's settings fit together.
- `tools/`: the scripts that generate the maps, the flags and the territory patterns in `src`.

## Build

With [Rojo](https://rojo.space) 7: `rojo build -o OverWar.rbxl`, then open the file in Roblox Studio. Pictures and
sounds are referenced by their Roblox id and are not in this repository; those that are private to the original
experience don't load in another one, so use your own. The products' ids in `src/shared/Data/Products.luau` belong to the
original experience too.
