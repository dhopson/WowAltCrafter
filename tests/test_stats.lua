-- Unit tests for WowAltCrafter/Stats.lua. Run from the repo root: lua5.1 tests/test_stats.lua
local t = dofile("tests/harness.lua")
local Stats = t.load("WowAltCrafter/Stats.lua", {}).Stats

t.test("game stat keys are mapped and unknown ones ignored", function()
    local s = Stats.FromGame({
        ITEM_MOD_AGILITY_SHORT = 6,
        ITEM_MOD_STAMINA_SHORT = 2,
        RESISTANCE0_NAME = 45,
        ITEM_MOD_SOMETHING_NEW = 9,
    }, {})
    assert(s.AGI == 6 and s.STA == 2 and s.ARMOR == 45)
    assert(s.ITEM_MOD_SOMETHING_NEW == nil)
end)

t.test("Forever's healing-and-damage equip line gives both", function()
    local s = Stats.FromGame({}, {
        "Equip: Increases healing done by up to 9 and damage done by up to 3 for all magical spells and effects.",
    })
    assert(s.HEAL == 9 and s.SP == 3, ("HEAL %s SP %s"):format(tostring(s.HEAL), tostring(s.SP)))
end)

t.test("school damage is its own stat", function()
    local s = Stats.FromGame(nil, { "Equip: Increases damage done by Shadow spells and effects by up to 17." })
    assert(s.SHADOW == 17 and s.SP == nil)
end)

t.test("ranged attack power isn't read as attack power", function()
    local s = Stats.FromGame(nil, { "Equip: +12 ranged Attack Power." })
    assert(s.RAP == 12 and s.AP == nil)
end)

t.test("spell crit isn't read as melee crit", function()
    local s = Stats.FromGame(nil, { "Equip: Improves your chance to get a critical strike with spells by 1%." })
    assert(s.SPELLCRIT == 1 and s.CRIT == nil)
end)

t.test("an equip line the stat list already counted isn't added twice", function()
    local s = Stats.FromGame({ ITEM_MOD_SPELL_POWER_SHORT = 3 }, {
        "Equip: Increases damage and healing done by magical spells and effects by up to 3.",
    })
    assert(s.SP == 3)
end)

t.test("non-equip lines are ignored", function()
    local s = Stats.FromGame({}, { "Dark Leather Tunic", "+6 Agility", "Use: Restores 5 mana per 5 sec." })
    assert(next(s) == nil)
end)

t.finish()
