# WowAltCrafter

A personal WoW: Forever addon. Every character you log in saves a snapshot of its level, gear,
professions and armor/weapon proficiencies; opening a profession window saves its recipes, and
opening a profession trainer saves what it teaches. The goal is a **"craft gear for"**
list on a crafting character: Bind-on-Equip items it can make that would be upgrades for an alt
of the same faction (gear can't be mailed across factions).

Deliberately single-purpose: no alt dashboard, bag tracking or BiS planner — just the list.

![The "craft gear for" panel beside the Tailoring window, listing upgrades for three alts](docs/panel.png)

Status: phases 3–4 — the "craft gear for" panel. Opening a gear profession's window
(Blacksmithing, Leatherworking, Tailoring, Engineering; not Cooking, Mining...) docks the panel beside
it, listing the best upgrade per alt and slot (Bind-on-Pickup items only for the crafter itself,
items up to 3 levels above the alt flagged "at N"). Hover a row for the item and the alt's current
one; click it to select the recipe. Stat weights are rough per-class defaults (`Data.lua`); to
change one character's, set `WowAltCrafterDB.weights["Name Surname"] = { INT = 1, ... }` in the
SavedVariables file while logged out.

Each character's header shows whether the crafter has the mats to make everything listed for it
("mats ok" or "N short"); hover it for the totals per reagent, counting bags and bank. Cloth and bolts
count as on hand by default (`/wac cloth` toggles); thread, leather, dyes and the rest don't.
Once an item is made and in the crafter's bags or bank, its row is greyed out and stamped CRAFTED
(one copy per row) and drops out of the mats totals. Gear the crafter is wearing doesn't count.

Phase 4 — **Learn next**, under the craftable rows: recipes this crafter hasn't learned whose item
would beat both the alt's gear and anything the crafter can already make for that slot. Trainer
recipes come from a trainer visit (any character, once per profession; the panel says when one is
missing), with the skill needed in green or red. Merchant's Favor patterns (Azeroth Commerce
Authority) are listed too, with Favor price and standing; their items are Bind on Pickup, so they
only show for the crafter itself (`/wac favor` turns them off). Gold vendor patterns are off by
default; `/wac vendors` adds them, with vendor and zone in the tooltip. Drop and quest patterns are
never listed.

## Install (development)

```
scripts/install-addon.sh "/path/to/World of Warcraft/_forever_"
```

Pass your `_forever_` game folder, or set `WOW_FOREVER_DIR` to it and leave the argument out. The
addon is a symlink, so `/reload` in game picks up edits.

## Commands

| Command | What it does |
|---|---|
| `/wac` or `/wac show` | show/hide the panel (beside the profession window, or on its own for all scanned professions) |
| `/wac favor` | list Merchant's Favor patterns under Learn next (toggle; on by default) |
| `/wac cloth` | count cloth as on hand in the mats totals (toggle; on by default) |
| `/wac vendors` | also list vendor patterns under Learn next (toggle; off by default) |
| `/wac help` | list commands |
| `/wac snap` | snapshot this character now (also happens automatically) |
| `/wac scan` | save the open profession's recipes now (also happens automatically) |
| `/wac trainer` | save the open profession trainer's recipes now (also automatic; shared by all characters) |
| `/wac list` | show saved characters and scanned professions |
| `/wac item <link>` | show the stats the addon reads from an item (shift-click it into the command) |
| `/wac api` | record which game API functions this client has (for development) |

Saved data lands in
`WTF/Account/<account>/SavedVariables/WowAltCrafter.lua` when you `/reload` or log out.

## Development

Needs `lua5.1`, `luacheck` and `stylua` (`sudo pacman -S luacheck stylua`). From the repo root:

```
for t in tests/test_*.lua; do lua5.1 "$t"; done   # unit tests
luacheck .                  # lint with .luacheckrc
stylua --check .            # formatting
```

### Recipe database

`WowAltCrafter/RecipeData.lua` is generated; don't edit it by hand. After a Forever patch:

```
python3 tools/build_recipe_db.py --build <client build>   # e.g. 1.60.1.71309
python3 -m unittest discover -s tools/tests               # builder tests
uvx ruff check . && uvx ruff format --check .             # Python lint/format
```

Merchant's Favor prices aren't in the game data. They live in `tools/data/merchant_favor.csv`
(hand-maintained, with sources and the date checked). After editing it:

```
python3 tools/build_merchant_favor.py    # writes WowAltCrafter/MerchantFavorData.lua
```

The first run downloads the client tables from wago.tools and fetches each pattern's source
from Wowhead about every 2 seconds (roughly 35 minutes); later runs reuse `tools/.cache/`.

## License

The code is under the [MIT License](LICENSE). That doesn't cover World of Warcraft game data and
artwork (including the recipe data and the screenshot), which belong to Blizzard Entertainment, or
pattern source details from Wowhead. This is an unofficial fan project, not affiliated with or
endorsed by Blizzard Entertainment.
