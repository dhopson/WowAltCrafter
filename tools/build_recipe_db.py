"""Build WowAltCrafter/RecipeData.lua: every gear-making profession recipe in WoW Forever.

Data sources:
- wago.tools DB2 exports for the exact client build: which recipes exist, the item each makes,
  the pattern items that teach them and the skill each pattern needs.
- Wowhead's per-item XML (``/forever/item=<id>&xml``): where each pattern comes from (vendor,
  drop, quest) and which vendors sell it. These requests are throttled and cached on disk,
  because Wowhead blocks clients that ask too fast; an interrupted run resumes from the cache.

Trainer skill levels are not in the client data; the addon reads them from the trainer window.

Usage: uv run tools/build_recipe_db.py [--build 1.60.1.71309] [--skip-wowhead]
"""

from __future__ import annotations

import argparse
import csv
import io
import json
import re
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path

DEFAULT_BUILD = "1.60.1.71309"
REPO = Path(__file__).resolve().parent.parent
CACHE = REPO / "tools" / ".cache"
OUTPUT = REPO / "WowAltCrafter" / "RecipeData.lua"

# Profession skill lines that make wearable gear. Enchanting makes no items; Alchemy, Cooking
# and First Aid make consumables.
PROFESSIONS = {164: "Blacksmithing", 165: "Leatherworking", 197: "Tailoring", 202: "Engineering"}

DB2_TABLES = ("SkillLineAbility", "SpellEffect", "Item", "ItemSparse", "ItemEffect", "ItemXItemEffect", "AreaTable")
SPELL_EFFECT_CREATE_ITEM = 24
ITEM_EFFECT_TRIGGER_LEARN = 6  # ItemEffect.TriggerType for "use: learn this recipe"
CLASSIC_EXPANSION = 0  # Forever's content; later expansions' recipes are present but unused

# Wowhead's item "source" codes we name; anything else becomes "other".
WOWHEAD_VENDOR = 5
WOWHEAD_SOURCES = {2: "drop", 4: "quest", WOWHEAD_VENDOR: "vendor"}
WOWHEAD_DELAY_SECONDS = 2.0
USER_AGENT = "WowAltCrafter-recipe-builder (personal use)"


@dataclass
class Pattern:
    item: int
    skill: int
    sources: list[str] = field(default_factory=list)
    vendors: list[tuple[str, str]] = field(default_factory=list)


@dataclass
class Recipe:
    spell: int
    profession: int
    item: int
    yellow: int
    grey: int
    patterns: list[Pattern] = field(default_factory=list)


def read_csv(text: str) -> list[dict[str, str]]:
    """Parse a wago.tools CSV export."""
    csv.field_size_limit(sys.maxsize)
    return list(csv.DictReader(io.StringIO(text)))


def join_recipes(tables: dict[str, list[dict[str, str]]]) -> list[Recipe]:
    """Join the DB2 tables into gear-making recipes with their pattern items."""
    abilities = {int(row["Spell"]): row for row in tables["SkillLineAbility"] if int(row["SkillLine"]) in PROFESSIONS}
    creates = {
        int(row["SpellID"]): int(row["EffectItemType"])
        for row in tables["SpellEffect"]
        if int(row["Effect"]) == SPELL_EFFECT_CREATE_ITEM and int(row["SpellID"]) in abilities
    }
    inventory_type = {int(row["ID"]): int(row["InventoryType"]) for row in tables["Item"]}
    sparse = {int(row["ID"]): row for row in tables["ItemSparse"]}

    recipes: dict[int, Recipe] = {}
    for spell, item in creates.items():
        item_row = sparse.get(item)
        wearable = inventory_type.get(item, 0) != 0
        if not (wearable and item_row and int(item_row["ExpansionID"]) == CLASSIC_EXPANSION):
            continue
        ability = abilities[spell]
        recipes[spell] = Recipe(
            spell=spell,
            profession=int(ability["SkillLine"]),
            item=item,
            yellow=int(ability["TrivialSkillLineRankLow"]),
            grey=int(ability["TrivialSkillLineRankHigh"]),
        )

    learn_effects = {
        int(row["ID"]): int(row["SpellID"])
        for row in tables["ItemEffect"]
        if int(row["TriggerType"]) == ITEM_EFFECT_TRIGGER_LEARN
    }
    for row in tables["ItemXItemEffect"]:
        recipe = recipes.get(learn_effects.get(int(row["ItemEffectID"]), -1))
        pattern_row = sparse.get(int(row["ItemID"]))
        if recipe and pattern_row:
            recipe.patterns.append(Pattern(item=int(row["ItemID"]), skill=int(pattern_row["RequiredSkillRank"])))
    for recipe in recipes.values():
        recipe.patterns.sort(key=lambda p: p.item)
    return sorted(recipes.values(), key=lambda r: (r.profession, r.spell))


def parse_wowhead_sources(xml: str, zones: dict[int, str]) -> tuple[list[str], list[tuple[str, str]]]:
    """Source names and (vendor, zone) pairs from a Wowhead item XML document."""
    match = re.search(r"<json><!\[CDATA\[(.*?)\]\]></json>", xml, re.DOTALL)
    if not match:
        return [], []
    data = json.loads("{" + match.group(1) + "}")
    codes = data.get("source", [])
    sources = sorted({WOWHEAD_SOURCES.get(code, "other") for code in codes})
    # "sourcemore" runs parallel to "source"; Wowhead names a vendor there when one sells it.
    vendors = []
    more = data.get("sourcemore", [])
    if WOWHEAD_VENDOR in codes and codes.index(WOWHEAD_VENDOR) < len(more):
        entry = more[codes.index(WOWHEAD_VENDOR)]
        if entry.get("n"):
            vendors.append((entry["n"], zones.get(entry.get("z", 0), "")))
    return sources, vendors


def lua_string(value: str) -> str:
    """A double-quoted Lua string literal."""
    escaped = value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return f'"{escaped}"'


def render_lua(recipes: list[Recipe], build: str, generated: str) -> str:
    """The RecipeData.lua file for the addon."""
    lines = [
        "-- Generated by tools/build_recipe_db.py - do not edit; re-run the script instead.",
        f"-- Source: wago.tools DB2 for WoW Forever {build}, pattern sources from Wowhead.",
        "-- professions[skillLine].recipes[recipeSpellID] = { item, yellow, grey, patterns }",
        "-- pattern = { item, skill, sources = { 'vendor' | 'drop' | 'quest' | 'other' }, vendors }",
        "local _, ns = ...",
        "",
        "ns.RecipeData = {",
        f"    build = {lua_string(build)},",
        f"    generated = {lua_string(generated)},",
        "    professions = {",
    ]
    for profession, name in sorted(PROFESSIONS.items()):
        lines.append(f"        [{profession}] = {{")
        lines.append(f"            name = {lua_string(name)},")
        lines.append("            recipes = {")
        for recipe in (r for r in recipes if r.profession == profession):
            patterns = []
            for pattern in recipe.patterns:
                sources = ", ".join(lua_string(s) for s in pattern.sources)
                vendors = ", ".join(f"{{ {lua_string(n)}, {lua_string(z)} }}" for n, z in pattern.vendors)
                patterns.append(
                    f"{{ item = {pattern.item}, skill = {pattern.skill}, "
                    f"sources = {{ {sources} }}, vendors = {{ {vendors} }} }}"
                )
            lines.append(
                f"                [{recipe.spell}] = {{ item = {recipe.item}, yellow = {recipe.yellow}, "
                f"grey = {recipe.grey}, patterns = {{ {', '.join(patterns)} }} }},"
            )
        lines.append("            },")
        lines.append("        },")
    lines += ["    },", "}", ""]
    return "\n".join(lines)


def fetch(url: str) -> str:
    """GET a URL as text. Only https URLs from this script are fetched."""
    if not url.startswith("https://"):
        raise ValueError(f"refusing non-https URL: {url}")
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})  # noqa: S310 - scheme checked above
    with urllib.request.urlopen(request, timeout=60) as response:  # noqa: S310 - scheme checked above
        return response.read().decode("utf-8")


def load_db2(build: str) -> dict[str, list[dict[str, str]]]:
    """Download (once per build) and parse the DB2 tables."""
    folder = CACHE / "db2" / build
    folder.mkdir(parents=True, exist_ok=True)
    tables = {}
    for table in DB2_TABLES:
        path = folder / f"{table}.csv"
        if not path.exists():
            print(f"downloading {table} for {build}", flush=True)
            path.write_text(fetch(f"https://wago.tools/db2/{table}/csv?build={build}"), encoding="utf-8")
        tables[table] = read_csv(path.read_text(encoding="utf-8"))
    return tables


def wowhead_xml(item: int) -> str | None:
    """A pattern's Wowhead XML, from the cache or fetched politely. None if Wowhead refuses."""
    path = CACHE / "wowhead" / f"{item}.xml"
    if path.exists():
        return path.read_text(encoding="utf-8")
    time.sleep(WOWHEAD_DELAY_SECONDS)
    try:
        xml = fetch(f"https://www.wowhead.com/forever/item={item}&xml")
    except urllib.error.HTTPError as error:
        if error.code in (403, 429):  # throttled: stop and let the next run resume
            return None
        raise
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(xml, encoding="utf-8")
    return xml


def add_sources(recipes: list[Recipe], zones: dict[int, str]) -> bool:
    """Fill in pattern sources from Wowhead. False if Wowhead started refusing requests."""
    patterns = [p for r in recipes for p in r.patterns]
    for done, pattern in enumerate(patterns, start=1):
        xml = wowhead_xml(pattern.item)
        if xml is None:
            print(f"Wowhead is throttling after {done - 1}/{len(patterns)} patterns; re-run later to resume.")
            return False
        pattern.sources, pattern.vendors = parse_wowhead_sources(xml, zones)
        if done % 50 == 0:
            print(f"pattern sources: {done}/{len(patterns)}", flush=True)
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--build", default=DEFAULT_BUILD, help="WoW Forever client build (wago.tools)")
    parser.add_argument("--skip-wowhead", action="store_true", help="don't fetch pattern sources")
    args = parser.parse_args()

    tables = load_db2(args.build)
    recipes = join_recipes(tables)
    zones = {int(row["ID"]): row["AreaName_lang"] for row in tables["AreaTable"]}
    complete = args.skip_wowhead or add_sources(recipes, zones)

    generated = datetime.now(UTC).strftime("%Y-%m-%d")
    OUTPUT.write_text(render_lua(recipes, args.build, generated), encoding="utf-8")
    patterns = sum(len(r.patterns) for r in recipes)
    print(f"wrote {OUTPUT.relative_to(REPO)}: {len(recipes)} recipes, {patterns} patterns")
    return 0 if complete else 2


if __name__ == "__main__":
    sys.exit(main())
