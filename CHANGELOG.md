# Changelog

Release steps: run `python -m pytest`, bump `version` in `pyproject.toml`, move the Unreleased notes
under a new version heading, commit (`... (X.Y.Z)`), tag with `git tag -a vX.Y.Z -m "vX.Y.Z"`, then
deploy with `tools/wh3.py deploy` once the game is closed.

## [Unreleased]

### Added
- MIT license and a README for building from source.

## [0.1.1] - 2026-12-12

### Added
- Launcher thumbnail: an open tome inside a replay arrow.
- The mod's MCT page shows its version ("Current Version").
- Units, lords and heroes of other factions (allies, enemies) can be replayed too; lords and heroes
  use their own culture's lore.

### Fixed
- The replay button now appears in the top-right of the unit information panel, next to the round
  header button. Before, it was hidden, and then sat under the panel's bottom-left corner.
- Replaying from an allied recruitment card showed the lore of the last unit you'd selected in your
  army (e.g. Varghulfs for a Gyrocopters card). It now replays the unit the panel is showing.
- Hero cards in an army (e.g. a Lahmian Vampire) now replay the hero's lore instead of saying there's
  no entry.
- The button no longer wanders off when you click between units: it's placed next to the panel's
  round header button every time the panel is redrawn.

## [0.1.0] - 2026-12-12

### Added
- A book button in the unit information panel, next to the pin toggle. It replays the Lore mod's
  lore event for the unit, lord or hero shown in the panel, as many times as you like. It's greyed
  out, with a tooltip saying why, when the Lore mod has no entry for that unit or isn't enabled.
