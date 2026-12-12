"""Unit tests for tools/build_recipe_db.py (no network). Run: uv run python -m unittest discover tools/tests"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import build_recipe_db as b

# A tiny slice of the DB2 tables: Dark Leather Tunic (trainer-less, world-drop pattern),
# Dark Leather Pants (no pattern), a later-expansion recipe and a non-gear recipe.
TABLES = {
    "SkillLineAbility": b.read_csv(
        "SkillLine,Spell,TrivialSkillLineRankLow,TrivialSkillLineRankHigh\n"
        "165,2169,100,125\n"
        "165,7135,115,140\n"
        "165,461653,300,340\n"
        "165,2881,20,40\n"
        "171,9999,1,2\n"
    ),
    "SpellEffect": b.read_csv(
        "SpellID,Effect,EffectItemType\n"
        "2169,24,2317\n"
        "7135,24,5961\n"
        "461653,24,227869\n"
        "2881,24,2318\n"
        "2169,6,0\n"
        "9999,24,2317\n"
    ),
    "Item": b.read_csv("ID,InventoryType\n2317,5\n5961,7\n227869,16\n2318,0\n2409,0\n"),
    "ItemSparse": b.read_csv(
        "ID,ExpansionID,RequiredSkillRank\n2317,0,0\n5961,0,0\n227869,10,0\n2318,0,0\n2409,0,75\n"
    ),
    "ItemEffect": b.read_csv("ID,TriggerType,SpellID\n222173,6,2169\n97341,0,402265\n"),
    "ItemXItemEffect": b.read_csv("ItemEffectID,ItemID\n222173,2409\n97341,2409\n"),
}


class JoinRecipesTest(unittest.TestCase):
    def setUp(self):
        self.recipes = {r.spell: r for r in b.join_recipes(TABLES)}

    def test_keeps_classic_gear_recipes_only(self):
        # 461653 is a later expansion's item, 2881 makes a non-wearable item, 9999 is Alchemy.
        self.assertEqual(set(self.recipes), {2169, 7135})

    def test_recipe_fields(self):
        tunic = self.recipes[2169]
        self.assertEqual((tunic.profession, tunic.item, tunic.yellow, tunic.grey), (165, 2317, 100, 125))

    def test_pattern_linked_through_learn_effect_only(self):
        self.assertEqual([(p.item, p.skill) for p in self.recipes[2169].patterns], [(2409, 75)])
        self.assertEqual(self.recipes[7135].patterns, [])


ZONES = {40: "Westfall"}


class WowheadSourcesTest(unittest.TestCase):
    def xml(self, json_body):
        return f"<wowhead><item><json><![CDATA[{json_body}]]></json></item></wowhead>"

    def test_drop_only(self):
        self.assertEqual(b.parse_wowhead_sources(self.xml('"source":[2]'), ZONES), (["drop"], []))

    def test_vendor_with_name_and_zone(self):
        body = '"source":[2,5],"sourcemore":[{},{"n":"Kriggon Talsone","t":1,"ti":453,"z":40}]'
        self.assertEqual(
            b.parse_wowhead_sources(self.xml(body), ZONES),
            (["drop", "vendor"], [("Kriggon Talsone", "Westfall")]),
        )

    def test_unknown_codes_become_other(self):
        self.assertEqual(b.parse_wowhead_sources(self.xml('"source":[16]'), ZONES)[0], ["other"])

    def test_no_json_means_no_sources(self):
        self.assertEqual(b.parse_wowhead_sources("<wowhead><error/></wowhead>", ZONES), ([], []))


class RenderLuaTest(unittest.TestCase):
    def test_escapes_strings(self):
        self.assertEqual(b.lua_string('Say "hi"\\'), '"Say \\"hi\\"\\\\"')

    def test_renders_recipe_and_pattern(self):
        recipe = b.Recipe(spell=2169, profession=165, item=2317, yellow=100, grey=125)
        recipe.patterns.append(b.Pattern(item=2409, skill=75, sources=["vendor"], vendors=[("Bob", "Elwynn")]))
        text = b.render_lua([recipe], "1.2.3", "2026-12-07")
        self.assertIn(
            "[2169] = { item = 2317, yellow = 100, grey = 125, patterns = { { item = 2409, skill = 75, "
            'sources = { "vendor" }, vendors = { { "Bob", "Elwynn" } } } } },',
            text,
        )
        self.assertIn('build = "1.2.3",', text)


if __name__ == "__main__":
    unittest.main()
