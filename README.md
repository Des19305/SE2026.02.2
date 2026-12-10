# SE2026.02.2
## Sprites

Map tiles, characters, projectiles, and bosses use **DungeonTileset II v1.7** by **0x72** (https://0x72.itch.io/dungeontileset-ii), licensed under **CC0 1.0 Universal (Public Domain)**.
The sprite assets are included in `procedural-dungeon/assets/0x72_dungeon/`.
If sprite files are unavailable, the game falls back to flat geometric shapes; tests and CI work with or without assets.

## Builds and releases

CI (`.github/workflows/ci.yml`) exports **Windows** and **Web** builds using the presets in `procedural-dungeon/export_presets.cfg`; each push uploads them as workflow artifacts.
Pushing a tag that starts with `v` publishes both zips to a GitHub Release:

```
git tag v0.1.0
git push origin v0.1.0
```
