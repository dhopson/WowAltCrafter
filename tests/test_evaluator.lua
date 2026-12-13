-- Unit tests for WowAltCrafter/Evaluator.lua. Run from the repo root: lua5.1 tests/test_evaluator.lua
local t = dofile("tests/harness.lua")
local ns = t.load("WowAltCrafter/Data.lua", {})
t.load("WowAltCrafter/Evaluator.lua", ns)
local Evaluator = ns.Evaluator

local LEATHER, CLOTH, MISC = 2, 1, 0

-- Item descriptions as Items.Describe would build them; the link is just the name here.
local ITEMS = {}
local function item(name, equipLoc, minLevel, subclassID, stats, extra)
    local d = {
        id = #ITEMS + 1,
        link = name,
        name = name,
        equipLoc = equipLoc,
        minLevel = minLevel,
        classID = 4,
        subclassID = subclassID,
        stats = stats,
    }
    for k, v in pairs(extra or {}) do
        d[k] = v
    end
    ITEMS[name] = d
    return d
end

-- Alice's gear and the expected Leatherworking upgrades.
item("Footman Tunic", "INVTYPE_CHEST", 10, LEATHER, { AGI = 1, STA = 2, ARMOR = 60 })
item("Embossed Leather Pants", "INVTYPE_LEGS", 10, LEATHER, { STA = 2, SP = 3, ARMOR = 50 })
item("Embossed Leather Boots", "INVTYPE_FEET", 10, LEATHER, { STA = 2, SP = 2, ARMOR = 40 })
local tunic = item("Dark Leather Tunic", "INVTYPE_CHEST", 15, LEATHER, { AGI = 6, ARMOR = 65 })
local pants = item("Dark Leather Pants", "INVTYPE_LEGS", 18, LEATHER, { AGI = 8, ARMOR = 55 })
item("Fine Leather Boots", "INVTYPE_FEET", 13, LEATHER, { AGI = 3, STA = 2, ARMOR = 42 })
local shoulders = item("Dark Leather Shoulders", "INVTYPE_SHOULDER", 23, LEATHER, { AGI = 7, ARMOR = 50 })
item("Red Linen Robe", "INVTYPE_ROBE", 10, CLOTH, { INT = 2, ARMOR = 20 })
local bopBoots = item("Dark Leather Boots", "INVTYPE_FEET", 13, LEATHER, { AGI = 9 }, { bop = true })
item("Linen Bag", "INVTYPE_BAG", 0, 0, {}, { classID = 1 })

local function describe(link)
    return ITEMS[link]
end

local function alice()
    return {
        classFile = "HUNTER",
        class = "Hunter",
        level = 17,
        proficiencies = { ["4:1"] = true, ["4:2"] = true, ["2:2"] = true },
        gear = { [5] = "Footman Tunic", [7] = "Embossed Leather Pants", [8] = "Embossed Leather Boots" },
    }
end

local OPTS = { weights = ns.Data.CLASS_WEIGHTS.HUNTER, lookahead = 3 }

t.test("a better item in the same slot is an upgrade", function()
    local up = Evaluator.Compare(tunic, alice(), describe, OPTS)
    assert(up and up.slot == 5 and up.gain > 0 and up.current.name == "Footman Tunic")
    assert(up.wearableAt == nil)
end)

t.test("an item a few levels away is flagged with its level", function()
    local up = Evaluator.Compare(pants, alice(), describe, OPTS)
    assert(up and up.wearableAt == 18)
end)

t.test("an item beyond the look-ahead is left out", function()
    assert(Evaluator.Compare(shoulders, alice(), describe, OPTS) == nil)
end)

t.test("an empty slot takes anything the character values", function()
    local up = Evaluator.Compare(item("Hat", "INVTYPE_HEAD", 5, LEATHER, { STA = 1 }), alice(), describe, OPTS)
    assert(up and up.current == nil and up.slot == 1)
end)

t.test("armor the character can't wear is left out", function()
    local alt = alice()
    alt.proficiencies["4:2"] = nil
    assert(Evaluator.Compare(tunic, alt, describe, OPTS) == nil)
end)

t.test("rings need no proficiency and replace the weaker ring", function()
    local alt = alice()
    item("Good Ring", "INVTYPE_FINGER", 10, MISC, { AGI = 5 })
    item("Weak Ring", "INVTYPE_FINGER", 10, MISC, { AGI = 1 })
    alt.gear[11], alt.gear[12] = "Good Ring", "Weak Ring"
    local up = Evaluator.Compare(item("New Ring", "INVTYPE_FINGER", 10, MISC, { AGI = 3 }), alt, describe, OPTS)
    assert(up and up.slot == 12 and up.current.name == "Weak Ring")
end)

t.test("bind-on-pickup items only count for the crafter", function()
    assert(Evaluator.Compare(bopBoots, alice(), describe, OPTS) == nil)
    local own = { weights = OPTS.weights, lookahead = 3, isCrafter = true }
    assert(Evaluator.Compare(bopBoots, alice(), describe, own))
end)

t.test("a two-hander is compared with main and off hand together", function()
    local alt = alice()
    alt.proficiencies["2:10"] = true
    item("Club", "INVTYPE_WEAPONMAINHAND", 5, 4, { DPS = 5 }, { classID = 2 })
    item("Shield", "INVTYPE_SHIELD", 5, 6, { STA = 10 }, { classID = 4 })
    alt.gear[16], alt.gear[17] = "Club", "Shield"
    local staff = item("Staff", "INVTYPE_2HWEAPON", 10, 10, { DPS = 6 }, { classID = 2 })
    -- Hunter: melee DPS 0.5 → staff 3 vs club 2.5 + shield 4 = 6.5.
    assert(Evaluator.Compare(staff, alt, describe, OPTS) == nil)
end)

t.test("an off-hand isn't suggested while a two-hander is equipped", function()
    local alt = alice()
    alt.proficiencies["4:6"] = true
    item("Big Staff", "INVTYPE_2HWEAPON", 5, 10, { DPS = 1 }, { classID = 2 })
    alt.gear[16] = "Big Staff"
    assert(Evaluator.Compare(item("Orb", "INVTYPE_HOLDABLE", 5, MISC, { AGI = 5 }), alt, describe, OPTS) == nil)
end)

t.test("an equipped item that isn't loaded yet reports pending", function()
    local alt = alice()
    alt.gear[5] = "Not Loaded Yet"
    local up, pending = Evaluator.Compare(tunic, alt, describe, OPTS)
    assert(up == nil and pending == true)
end)

t.test("weapon DPS counts as ranged in the ranged slot", function()
    local w = ns.Data.CLASS_WEIGHTS.HUNTER
    assert(Evaluator.Score({ DPS = 10 }, w, 18) == 10 * w.RANGED_DPS)
    assert(Evaluator.Score({ DPS = 10 }, w, 16) == 10 * w.MELEE_DPS)
end)

t.test("a per-character override replaces the class weights", function()
    local alt = alice()
    assert(Evaluator.WeightsFor("Alice", alt, { Alice = { STA = 1 } }).STA == 1)
    assert(Evaluator.WeightsFor("Other", alt, { Alice = { STA = 1 } }) == ns.Data.CLASS_WEIGHTS.HUNTER)
end)

t.test("diff lists valued changes, most important first", function()
    local w = ns.Data.CLASS_WEIGHTS.HUNTER
    local diff = Evaluator.Diff(tunic.stats, ITEMS["Footman Tunic"].stats, w, 5)
    assert(Evaluator.FormatDiff(diff, 2) == "+5 Agi -2 Sta", Evaluator.FormatDiff(diff, 2))
    -- Spell power is worth nothing to a hunter, so it isn't listed.
    local pantsDiff = Evaluator.FormatDiff(Evaluator.Diff(pants.stats, ITEMS["Embossed Leather Pants"].stats, w, 7))
    assert(not pantsDiff:find("SP"), pantsDiff)
end)

-- Armor training: mail for hunters/shamans and plate for warriors/paladins at 40.
local MAIL, PLATE = 3, 4

local function paladin(level, extra)
    local c = {
        classFile = "PALADIN",
        level = level,
        proficiencies = { ["4:1"] = true, ["4:2"] = true, ["4:3"] = true },
        gear = {},
    }
    for k, v in pairs(extra or {}) do
        c.proficiencies[k] = v
    end
    return c
end

local function optsFor(character)
    return { weights = Evaluator.WeightsFor("x", character), lookahead = 3 }
end

t.test("mail wearers don't trade their armor for a few stats (a paladin's gloves)", function()
    item("Silvered Bronze Gauntlets", "INVTYPE_HAND", 20, MAIL, { STR = 2, STA = 1, ARMOR = 110 })
    local leather = item("Toughened Leather Gloves", "INVTYPE_HAND", 22, LEATHER, { AGI = 6, STR = 2, ARMOR = 53 })
    local alt = paladin(25)
    alt.gear[10] = "Silvered Bronze Gauntlets"
    assert(Evaluator.Compare(leather, alt, describe, optsFor(alt)) == nil)
end)

t.test("mail and plate wearers weight armor more, others keep their class weight", function()
    assert(Evaluator.WeightsFor("x", paladin(25)).ARMOR == ns.Data.HEAVY_ARMOR_WEIGHT[MAIL])
    assert(Evaluator.WeightsFor("x", paladin(40, { ["4:4"] = true })).ARMOR == ns.Data.HEAVY_ARMOR_WEIGHT[PLATE])
    assert(Evaluator.WeightsFor("x", alice()).ARMOR == ns.Data.CLASS_WEIGHTS.HUNTER.ARMOR)
    -- The class table itself is never changed.
    assert(ns.Data.CLASS_WEIGHTS.PALADIN.ARMOR == 0.02)
end)

t.test("a hunter's armor weight rises once mail is reached at 40", function()
    local hunter = alice()
    hunter.level = 40
    assert(Evaluator.WeightsFor("x", hunter).ARMOR == ns.Data.HEAVY_ARMOR_WEIGHT[MAIL])
end)

t.test("plate is suggested a few levels before 40, flagged at 40", function()
    local plate = item("Plate Bracers", "INVTYPE_WRIST", 35, PLATE, { STR = 5, ARMOR = 150 })
    local alt = paladin(38)
    local up = Evaluator.Compare(plate, alt, describe, optsFor(alt))
    assert(up and up.wearableAt == 40, up and tostring(up.wearableAt))
    assert(Evaluator.Compare(plate, paladin(30), describe, optsFor(paladin(30))) == nil)
end)

t.test("a hunter gets mail only from 40", function()
    local mail = item("Mail Belt", "INVTYPE_WAIST", 30, MAIL, { AGI = 6, ARMOR = 120 })
    local young = alice()
    young.level = 30
    assert(Evaluator.Compare(mail, young, describe, OPTS) == nil)
    local older = alice()
    older.level = 37
    local up = Evaluator.Compare(mail, older, describe, OPTS)
    assert(up and up.wearableAt == 40)
end)

t.test("classes that never learn mail never get it", function()
    local mail = item("Mail Cap", "INVTYPE_HEAD", 10, MAIL, { INT = 9, ARMOR = 120 })
    local priest = { classFile = "PRIEST", level = 60, proficiencies = { ["4:1"] = true }, gear = {} }
    assert(Evaluator.Compare(mail, priest, describe, optsFor(priest)) == nil)
end)

t.test("SameFaction keeps only alts on the crafter's side", function()
    local characters = {
        Ally = { faction = "Alliance" },
        Hordie = { faction = "Horde" },
        Unknown = {},
    }
    local alliance = Evaluator.SameFaction(characters, "Alliance")
    assert(alliance.Ally and alliance.Unknown and not alliance.Hordie)
    local horde = Evaluator.SameFaction(characters, "Horde")
    assert(horde.Hordie and horde.Unknown and not horde.Ally)
end)

t.test("SameFaction keeps everyone when the crafter's faction is unknown", function()
    local characters = { Ally = { faction = "Alliance" }, Hordie = { faction = "Horde" } }
    assert(Evaluator.SameFaction(characters, nil) == characters)
end)

-- The suggestion list for Carol (leatherworker) with Alice as the alt.
local function suggestions(characters, recipes)
    return Evaluator.Suggestions({
        recipes = recipes,
        characters = characters,
        crafterKey = "Carol",
        describe = describe,
        lookahead = 3,
    })
end

t.test("Alice gets the tunic, boots and pants", function()
    local list, pending = suggestions({ Alice = alice() }, {
        [1] = { link = "Dark Leather Tunic" },
        [2] = { link = "Fine Leather Boots" },
        [3] = { link = "Dark Leather Pants" },
        [4] = { link = "Dark Leather Shoulders" },
        [5] = { link = "Red Linen Robe" },
        [6] = { link = "Dark Leather Boots" },
        [7] = { link = "Linen Bag" },
    })
    assert(not pending)
    local names = {}
    for _, s in ipairs(list) do
        names[#names + 1] = s.item.name
        assert(s.character == "Alice")
    end
    table.sort(names)
    assert(
        table.concat(names, ", ") == "Dark Leather Pants, Dark Leather Tunic, Fine Leather Boots",
        table.concat(names, ", ")
    )
    -- Biggest gain first.
    for i = 2, #list do
        assert(list[i - 1].gain >= list[i].gain)
    end
end)

t.test("only the best item per slot is kept, plus a better one coming soon", function()
    item("Okay Boots", "INVTYPE_FEET", 10, LEATHER, { AGI = 2, STA = 2, ARMOR = 41 })
    item("Great Boots", "INVTYPE_FEET", 19, LEATHER, { AGI = 10, ARMOR = 50 })
    item("Meh Later Boots", "INVTYPE_FEET", 19, LEATHER, { AGI = 1, STA = 3, ARMOR = 40 })
    local list = suggestions({ Alice = alice() }, {
        [1] = { link = "Fine Leather Boots" },
        [2] = { link = "Okay Boots" },
        [3] = { link = "Great Boots" },
        [4] = { link = "Meh Later Boots" },
    })
    local names = {}
    for _, s in ipairs(list) do
        names[#names + 1] = s.item.name
    end
    table.sort(names)
    assert(table.concat(names, ", ") == "Fine Leather Boots, Great Boots", table.concat(names, ", "))
end)

t.test("an unloaded recipe item makes the list pending", function()
    local list, pending = suggestions({ Alice = alice() }, { [1] = { link = "Unknown" } })
    assert(#list == 0 and pending)
end)

t.test("a priest gets cloth upgrades from a tailor, not leather", function()
    item("Snow Boots", "INVTYPE_FEET", 5, CLOTH, { ARMOR = 10 })
    local woolBoots = item("Woolen Boots", "INVTYPE_FEET", 11, CLOTH, { INT = 2, SPI = 2, ARMOR = 18 })
    local priest = {
        classFile = "PRIEST",
        level = 10,
        proficiencies = { ["4:1"] = true },
        gear = { [8] = "Snow Boots" },
    }
    local list = suggestions({ Dora = priest }, {
        [1] = { link = "Woolen Boots" },
        [2] = { link = "Fine Leather Boots" },
    })
    assert(#list == 1 and list[1].item == woolBoots and list[1].wearableAt == 11)
end)

t.test("craftable count is limited by the scarcest reagent", function()
    local have = { [1] = 7, [2] = 1 }
    local function countOf(id)
        return have[id]
    end
    assert(Evaluator.Craftable({ { itemID = 1, count = 2 }, { itemID = 2, count = 1 } }, countOf) == 1)
    assert(Evaluator.Craftable({ { itemID = 1, count = 2 }, { itemID = 3, count = 1 } }, countOf) == 0)
    assert(Evaluator.Craftable({}, countOf) == nil)
end)

t.finish()
