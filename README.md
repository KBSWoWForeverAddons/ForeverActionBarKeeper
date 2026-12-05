# Forever Action Bar Keeper

Remembers the last action bar layout used with each dual-spec group in World of Warcraft: Forever. Each character gets its own layouts. Switching between Restoration and Feral brings back the corresponding bars automatically.

## Install

Download `ForeverActionBarKeeper.zip` from [Releases](https://github.com/KBSWoWForeverAddons/ForeverActionBarKeeper/releases) and extract it into your Forever client's `Interface/AddOns` folder. The resulting path should end in `Interface/AddOns/ForeverActionBarKeeper/ForeverActionBarKeeper.toc`. Reload the UI if you already have the game open.

## Set up your two specs

1. Open your first spec and arrange its bars. Edits save automatically. Use `/fabk save` if you want to capture the whole layout immediately.
2. Switch specs and arrange the second layout. If Blizzard left your old buttons in place on this first visit, arrange the new spec's buttons the way you want them.
3. Switch back. The addon waits for Blizzard's action-bar updates to settle, then restores the last layout used with that spec.

Caster, Cat, Prowl, Bear and other form pages are tracked by their physical slots. Shifting or changing pages doesn't select a different saved layout. Restore waits for combat, temporary bars and any cursor drag to end.

| Command | What it does |
| --- | --- |
| `/fabk status` | Shows the active dual-spec group and whether a restore is pending or skipped any slots. |
| `/fabk save` | Captures every managed slot for the current spec. |
| `/fabk restore` | Reapplies the current spec's saved layout. |

Spells, items, uniquely named macros, spell flyouts, mounts in the current journal view and equipment sets can be restored when the game makes them available. If an action can't be picked up or the slot contains an unsupported action, the addon keeps the existing button when restoring. Arrange that slot manually if needed.

## Test in Forever

On a Druid, put distinct buttons on the two specs' caster, Cat and Bear bars, and leave a slot empty on one spec. Switch both directions and shift forms in each spec. Drag a button to a new slot, switch away and back, then reload the UI. To test combat deferral, enter combat, type `/fabk restore` and check that the queued request runs after combat.

The repository includes a mocked Lua 5.1 regression suite. Run `lua tests/keeper.lua` from the repository root.
