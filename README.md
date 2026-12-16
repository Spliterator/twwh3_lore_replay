# Lore Replay

A Total War: Warhammer III mod, a companion to the
[Lore](https://steamcommunity.com/sharedfiles/filedetails/?id=2789857945) mod (not mine), which you need
installed. Lore shows a unit's or hero's lore event only when you first recruit it; this adds a button to
the unit information panel that replays it.

- Works for your own units, allies and enemies, and recruitment cards.
- Checked in-game in single player at 2560x1440. Multiplayer and other resolutions or UI scales haven't
  been tried.

How the mod works is described in [CLAUDE.md](CLAUDE.md).

## Build and install

The mod is built from source on Windows. You need:

- Total War: Warhammer III
- Python 3.13 or later
- [twwh3_tools](https://github.com/KevinDieu/twwh3_tools), the tools my mods share, cloned next to this
  repo

```powershell
git clone https://github.com/KevinDieu/twwh3_tools
git clone https://github.com/KevinDieu/twwh3_lore_replay
cd twwh3_lore_replay
python -m venv .venv
.venv\Scripts\activate
pip install zstandard pillow lupa pytest
$env:TWWH3_DIR = "C:\Program Files (x86)\Steam\steamapps\common\Total War WARHAMMER III"  # your game folder
python tools/wh3.py deploy
```

`deploy` builds `dist/lore_replay.pack` and copies it into the game's `data` folder. Quit the game first,
then enable the mod in the launcher. `deploy --build-only` only builds the pack.

## Development

`python -m pytest` runs the mod's script against a fake game.

## License

[MIT](LICENSE). Total War: Warhammer III and its content belong to their owners; this is an unofficial
fan mod.
