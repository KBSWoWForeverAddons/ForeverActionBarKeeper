# Forever Action Bar Keeper

Remembers the last action bar layout used with each dual-spec group in World of Warcraft: Forever. Each character gets its own layouts. Switching between Restoration and Feral brings back the corresponding bars automatically.

## Install

Download `ForeverActionBarKeeper.zip` from [Releases](https://github.com/KBSWoWForeverAddons/ForeverActionBarKeeper/releases) and extract it into your Forever client's `Interface/AddOns` folder. The resulting path should end in `Interface/AddOns/ForeverActionBarKeeper/ForeverActionBarKeeper.toc`. Reload the UI if you already have the game open.

## Set up your two specs

Click the minimap button or type `/fabk` to open the panel in front of your other windows. Drag its title to move it, click an exposed part to bring it forward, and press Escape to close it. Drag the minimap button to move it around the minimap while out of combat.

If you use Forever Minimap Button, run `/fmb include ForeverActionBarKeeperMinimapButton` out of combat to collect the icon.

1. Open your first spec and arrange its bars. Edits save automatically. Use **Save Current Bars** to recapture the whole layout.
2. Switch specs and arrange the second layout. If Blizzard left your old buttons in place on this first visit, arrange the new spec's buttons the way you want them.
3. Switch back. The addon waits for Blizzard's action-bar updates to settle, then restores the last layout used with that spec.

Switch specs in the game's Talents window. Each spec has one saved layout per character. Caster, Cat, Prowl, Bear and other form pages are tracked by their physical slots. Shifting or changing pages keeps the same layout.

**Restore Saved Bars** queues a restore for the active layout. It runs when combat ends, normal action bars are back, and the cursor is empty. **Save Current Bars** is available once the addon finishes any queued work and the bars are safe to read.

## Profiles and event bindings

Capture the current bars under a profile name, then select that profile to apply or update it. Named profiles belong to the character and can be used on either spec. While a named profile is active, use an explicit save to keep bar edits. **Use Spec Bars** returns to the current spec's automatically tracked layout.

Bind a saved profile to entering Spec 1, entering Spec 2, entering a named zone, or leaving combat. Zone names match the full zone name regardless of capitalization. A spec change drops pending work for the spec you left. The leave-combat binding runs when no restore or first capture is already queued. Each binding uses the same safety checks as a manual restore.

| Command | What it does |
| --- | --- |
| `/fabk` | Opens or closes the panel. |
| `/fabk status` | Shows the active dual-spec group and whether a restore is pending or skipped any slots. |
| `/fabk save` | Captures readable managed slots for the active layout. |
| `/fabk restore` | Reapplies the active saved layout. |

Spells, items, uniquely named macros, spell flyouts, mounts in the current journal view and equipment sets can be restored when the game makes them available. If an action can't be picked up or the slot contains an unsupported action, the addon keeps the existing button when restoring. Arrange that slot manually if needed.

## Test in Forever

On a Druid, put distinct buttons on the two specs' caster, Cat and Bear bars, and leave a slot empty on one spec. Switch both directions and shift forms in each spec. Drag a button to a new slot, switch away and back, then reload the UI. To test combat deferral, enter combat, type `/fabk restore` and check that the queued request runs after combat.

The repository includes a mocked Lua 5.1 regression suite. Run `lua tests/keeper.lua` from the repository root.
