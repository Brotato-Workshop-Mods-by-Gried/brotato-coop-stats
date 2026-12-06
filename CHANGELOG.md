# Changelog

## [1.0.1] - 2026-12-06 – Fix: Game 1.2.0.5 / 1.2.0.6 support

### Fixed
- **Curse / Evolution switches (game 1.2.0.5):** the Curse, Cursed + evolved
  and Evolution sections follow the new Item Sets switches, not only the DLCs.
  The game saves the switches with the run, so a continued run keeps its
  sections (or stays without them) even if the setting changed in the menu
  since. Before, a section was also shown with its system turned off.
- **Enemy HP / Enemy damage in endless:** the curse factor only counts when
  Curse is on for the run, as in the game since 1.2.0.5.
- Material value tooltip: the "cursed / evolved enemies" line only shows when
  one of the two systems is on.

### Changed
- Manifest: `compatible_game_version` includes 1.2.0.5 and 1.2.0.6.

## [1.0.0] - 2026-11-28 – First release

- Co-op Stats page in every player's stats carousel in co-op (shop, level-up
  screen, end of run) and a tab button with the Community Support icon in the
  co-op pause menu (through Tab Manager 1.0.2 or newer).
- Sections: enemies, materials, consumables (standard enemy), curse (Abyssal
  Terrors), cursed + evolved (both DLCs), evolution (Primal Dread). DLC sections
  only when the DLC is active for the run.
- Tooltips on every row: formula, formula with numbers, per-player parts.
  Shown on gamepad focus (d-pad / left stick) or mouse hover; (Y) / (Triangle)
  hides / shows them.
- Controller: rows are linked up / down; d-pad down enters the page at the
  first row and leaves it after the last row; R1 / L1 on the last carousel page
  keeps the focus on the row; on the end-of-run screen the first row gets the
  focus when the page opens.
- Cursed / meca / mutant Baby Alien icons use the game's enemy outline.
- The page fits the panel: long texts wrap, values keep clear of the scroll bar.
- End of run: values for the wave the run ended in; between waves for the next wave.
