# Co-op Stats (GriEd-CoopStats)

Adds a **Co-op Stats** page to every player's stats carousel in co-op (shop,
level-up screen, end of run) and a tab button with the Community Support icon
in the co-op pause menu (needs Tab Manager 1.0.2 or newer). It shows how the team's stats
combine into the numbers the game actually uses. Nothing is shown in solo.

- Game 1.2.0.4, 1.2.0.5 / 1.2.0.6, ModLoader 6.3.0
- Requires **Tab Manager** (`GriEd-TabManager`); the page is registered there
  with `SCOPE_COOP_PAGE`, title `Co-op Stats`.
- Everything the mod adds is prefixed `cs_` / `CS_`.

## What the page shows

First line: `players · wave · danger`. Between waves the values are for the
**next** wave.

| Section | Rows |
|---|---|
| Enemies | Enemy count, Enemy HP, Enemy damage, Trees, Map size |
| Materials | Material value, Material drops, Extra fruit / kill |
| Consumables · standard enemy only | Consumable / kill, Crate share, Crate / kill |
| Curse (Abyssal Terrors) | Team Curse bar, Cursed enemies, Cursed HP / damage / speed / materials, Curse in endless (endless only) |
| Cursed + evolved (both DLCs) | Spawn chance, Materials |
| Evolution (Primal Dread) | Team Evolution bar, Evolved enemies, Evolved elites (zones with meca / mutant elites), Meca : Mutant, Meca / Mutant boost, Boss evolved, Evolution fruit, Mutation flask, Meca parts |

DLC sections only show when that DLC is active for the run. Since game
1.2.0.5, Curse and Evolution can also be turned off on their own in Item Sets:
a section then only shows when its switch is on for the run. The game saves
the switches with the run, so a continued run keeps its own setting even if it
was changed in the menu since. With Curse off, endless Enemy HP / damage leave
out the curse factor (as the game does).

Each row has a tooltip: the formula, the formula with the run's numbers, and
each player's part (where players' stats feed the row). It shows when
- a gamepad player moves onto a row with the d-pad / left stick (rows are
  focusable like the game's stats; the row gets the player-colored frame), or
- the mouse hovers a row.

(Y) / (Triangle) (the game's `ui_info`, which also hides the item popups in
the co-op shop) hides the tooltip; pressing it again shows it. Kept per
player until the game is closed.

## Files

| File | What |
|---|---|
| `mod_main.gd` | registers the page with Tab Manager, refreshes it when stats change |
| `coop_stats.gd` | computes every row from the live run (game functions, constants, resources) |
| `coop_stats_view.gd` | draws the rows, bars and tooltips |
| `coop_stats_row.gd` | one row (focusable); shows the tooltip on focus / hover |
| `coop_stats_tooltip.gd` | the page's tooltip: position, (Y) toggle |

## Notes

- Only real game data: values come from the game's functions and constants
  (`CoopService`, `RunData`, `Utils`, `ItemService`, `TeamEvolution`, the curse /
  evolution scene behaviors, `dlc_2_data`). Formulas the game only has inline
  (`main.gd`, `entity_service.gd`, `entity_spawner.gd`) are mirrored with the
  same inputs; each function names its source.
- No save data.
