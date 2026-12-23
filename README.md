# PomCursor

Shows your important cooldowns right next to your mouse cursor.

Made for Prayer of Mending, works for any spell of any class. A grey icon counts
down the last seconds, then lights up when the spell is ready.

**Game version:** World of Warcraft: Forever 1.60.1

## Features

- Track any number of spells. Pick them from your spellbook, or enter a name or ID.
- Priests start with Prayer of Mending already tracked.
- Adjust size, position, spacing, and when icons appear and hide.
- Optionally show icons only in combat.
- Spells you unlearn are hidden, and return when you learn them again.
- English, German, Spanish, French, Portuguese, Russian, Korean, Simplified and
  Traditional Chinese. Change the language on the settings page.

## Installation

Extract the zip into the `Interface/AddOns` folder of your game, so that you have
`Interface/AddOns/PomCursor/PomCursor.toc`. Then restart the game.

## Usage

Open **Options > AddOns > PomCursor**, or type `/pom`. The game does not allow
opening settings from a command during combat.

- **Add from spellbook** lists your learned spells that have a cooldown.
- If a cooldown cannot be read, or is wrong, add the spell by name with the seconds.
- **Test** plays the countdown for all tracked spells.

Tracked spells and layout are saved per character, the language for all characters.

## Known limits

- Only your own spells are tracked, not pet abilities or items.
- After a `/reload` in combat, a running cooldown may show as ready until combat ends
  and your spells are checked again, because the game hides cooldown times in combat.

## Translations

All texts are in [Locales.lua](Locales.lua). Corrections and new languages are welcome.

## Development

This repository is the addon folder itself. Clone it into `Interface/AddOns` as
`PomCursor`, and type `/reload` in game after changing a Lua file. Restart the game
after changing the `.toc` file.

- `PomCursor.lua`: tracking, icons and the settings page
- `Locales.lua`: all texts

When reporting a bug, please include your game version, class, the spell, and any
Lua error text (`/console scriptErrors 1` shows errors).

## License

MIT, see [LICENSE](LICENSE).

See the [changelog](CHANGELOG.md) for what is new.
