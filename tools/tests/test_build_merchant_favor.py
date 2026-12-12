"""Unit tests for tools/build_merchant_favor.py (no network). Run: python3 -m unittest discover -s tools/tests"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import build_merchant_favor as m
import build_recipe_db as b

CSV = """# comment
# Checked 2026-12-10 against somewhere
profession,name,favor,reputation,skill
Leatherworking,Trapper's Leather Belt,30,,60
Leatherworking,Stalker's Mail Shoulders,60,Friendly,210
Leatherworking,Forceful Thick Armor Kit,60,Friendly,185
Tailoring,Shadow Boots,30,,60
"""

LW, TAILORING = 165, 197


def recipe(profession: int, item: int, pattern_skill: int) -> b.Recipe:
    return b.Recipe(1, profession, item, 0, 0, [b.Pattern(item=item + 1000, skill=pattern_skill)])


RECIPES = [
    recipe(LW, 252429, 60),
    recipe(LW, 252500, 210),
    # Two Tailoring items called Shadow Boots: only the one with a skill-60 pattern is the Favor one.
    recipe(TAILORING, 4000, 150),
    recipe(TAILORING, 253895, 60),
]
NAMES = {
    252429: "Trapper's Leather Belt",
    252500: "Stalker's Mail Shoulders",
    4000: "Shadow Boots",
    253895: "Shadow Boots",
}


class ReadSourceTest(unittest.TestCase):
    def test_reads_date_and_rows(self):
        checked, rows = m.read_source(CSV)
        self.assertEqual(checked, "2026-12-10")
        self.assertEqual(len(rows), 4)
        self.assertEqual((rows[1].favor, rows[1].reputation, rows[1].skill), (60, "Friendly", 210))

    def test_needs_a_checked_date(self):
        with self.assertRaises(ValueError):
            m.read_source("profession,name,favor,reputation,skill\n")


class MatchItemsTest(unittest.TestCase):
    def setUp(self):
        _, rows = m.read_source(CSV)
        self.matched, self.unmatched = m.match_items(rows, RECIPES, NAMES)

    def test_matches_by_profession_and_name(self):
        self.assertEqual(self.matched[252429].favor, 30)
        self.assertEqual(self.matched[252500].reputation, "Friendly")

    def test_same_name_is_resolved_by_pattern_skill(self):
        self.assertIn(253895, self.matched)
        self.assertNotIn(4000, self.matched)

    def test_non_gear_rows_are_reported(self):
        self.assertEqual([r.name for r in self.unmatched], ["Forceful Thick Armor Kit"])


class RenderLuaTest(unittest.TestCase):
    def test_reputation_only_when_needed(self):
        _, rows = m.read_source(CSV)
        matched, _ = m.match_items(rows, RECIPES, NAMES)
        lua = m.render_lua(matched, "2026-12-10")
        self.assertIn('checked = "2026-12-10"', lua)
        self.assertIn("[252429] = { favor = 30, skill = 60 }, -- Trapper's Leather Belt", lua)
        self.assertIn('[252500] = { favor = 60, reputation = "Friendly", skill = 210 }', lua)
        self.assertIn('Leatherworking = "Daniel Stitchsong"', lua)


if __name__ == "__main__":
    unittest.main()
