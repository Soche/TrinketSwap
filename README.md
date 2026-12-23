# Trinket Swap

A World of Warcraft addon that puts on riding gear when you mount up and your Argent Dawn trinket when you're in the Plaguelands, then puts your normal gear back.

Built for **WoW Forever** (interface `16001`).

## What it does

| When | It wears | Slots you can set |
| --- | --- | --- |
| You're mounted | Carrot on a Stick | both trinkets, gloves, boots |
| You're in Western or Eastern Plaguelands, Scholomance or Stratholme | Argent Dawn Commission | both trinkets |

Both items go in the bottom trinket slot unless you change it. If both apply and share a slot, the riding item wins until you dismount. Items you don't have with you are skipped.

If you equip something else yourself, the addon leaves it on and treats it as your normal gear from then on.

## Usage

Open the settings from the minimap button, the addon compartment or `/tswap`. Drag an item onto a slot to set it, right-click to clear it.

| Command | What it does |
| --- | --- |
| `/tswap` | Open the settings window |
| `/tswap on`, `off`, `toggle` | Turn swapping on or off |
| `/tswap status` | Show what's active and your remembered normal gear |
| `/tswap minimap` | Show or hide the minimap button |

## Known limits

- The game doesn't allow changing trinkets, gloves or boots in combat. If you're knocked off your mount, your normal gear goes back on when the fight ends.
- Trinkets with an on-use effect may go on a short cooldown when they're equipped.
- Naxxramas doesn't count as a Plaguelands dungeon, so you keep your normal trinkets there.

## Installation

Copy this folder to `World of Warcraft/_forever_/Interface/AddOns/TrinketSwap` and restart the game.

## Tests

`lua5.1 tests/run.lua` runs the swap logic against a small fake game client.

## License

MIT
