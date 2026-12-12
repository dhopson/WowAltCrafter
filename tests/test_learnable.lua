-- Unit tests for WowAltCrafter/Learnable.lua. Run from the repo root: lua5.1 tests/test_learnable.lua
local t = dofile("tests/harness.lua")
local ns = t.load("WowAltCrafter/Data.lua", {})
t.load("WowAltCrafter/Evaluator.lua", ns)
t.load("WowAltCrafter/Learnable.lua", ns)
local Learnable = ns.Learnable

local LEATHER = 2
local ITEMS = {
    [10] = { name = "Fine Leather Belt", equipLoc = "INVTYPE_WAIST", minLevel = 10, stats = { AGI = 1, ARMOR = 20 } },
    [11] = { name = "Dark Leather Belt", equipLoc = "INVTYPE_WAIST", minLevel = 20, stats = { AGI = 4, STA = 4 } },
    [12] = { name = "Cured Light Hide", stats = {} },
    [13] = { name = "Murloc Scale Belt", equipLoc = "INVTYPE_WAIST", minLevel = 13, stats = { AGI = 3, ARMOR = 25 } },
    [14] = { name = "Okay Belt", equipLoc = "INVTYPE_WAIST", minLevel = 10, stats = { AGI = 2, ARMOR = 22 } },
    [15] = { name = "Dropped Belt", equipLoc = "INVTYPE_WAIST", minLevel = 10, stats = { AGI = 9 } },
}
for id, item in pairs(ITEMS) do
    item.id, item.link, item.classID, item.subclassID = id, id, 4, LEATHER
end
local function describe(link)
    return ITEMS[link]
end

-- RecipeData's shape: professions[skillLine].recipes[spellID].
local RECIPE_DATA = {
    professions = {
        [165] = {
            name = "Leatherworking",
            recipes = {
                [101] = {
                    item = 13,
                    patterns = {
                        {
                            item = 900,
                            skill = 65,
                            sources = { "vendor" },
                            vendors = { { "Blixrez Goodstitch", "Stranglethorn Vale" } },
                        },
                    },
                },
                [102] = { item = 15, patterns = { { item = 901, skill = 70, sources = { "drop" }, vendors = {} } } },
                [103] = { item = 11, patterns = { { item = 902, skill = 100, sources = { "vendor" }, vendors = {} } } },
            },
        },
    },
}

local TRAINER = {
    recipes = {
        [10] = { name = "Fine Leather Belt", skill = 80, cost = 300 },
        [11] = { name = "Dark Leather Belt", skill = 100, cost = 360 },
        [12] = { name = "Cured Light Hide", skill = 35, cost = 100 },
    },
}

local function alice(level)
    return {
        classFile = "HUNTER",
        level = level or 20,
        proficiencies = { ["4:2"] = true },
        gear = {},
    }
end

local function args(extra)
    local a = {
        profession = "Leatherworking",
        learned = { [5000] = { itemID = 10 } },
        trainer = TRAINER,
        recipeData = RECIPE_DATA,
        characters = { Alice = alice() },
        crafterKey = "Carol",
        describe = describe,
        lookahead = 3,
        craftable = {},
    }
    for k, v in pairs(extra or {}) do
        a[k] = v
    end
    return a
end

t.test("trainer recipes not yet learned are listed, learned ones are not", function()
    local recipes = Learnable.Recipes(args())
    assert(recipes[11] and recipes[11].source == "trainer" and recipes[11].skill == 100 and recipes[11].cost == 360)
    assert(recipes[12] and not recipes[10])
end)

t.test("vendor patterns are off unless asked for, and drops never appear", function()
    assert(Learnable.Recipes(args())[13] == nil)
    local recipes = Learnable.Recipes(args({ vendors = true }))
    assert(recipes[13].source == "vendor" and recipes[13].skill == 65)
    assert(recipes[13].vendors[1][1] == "Blixrez Goodstitch")
    assert(recipes[15] == nil, "drop-only pattern listed")
end)

t.test("a trainer recipe wins over a vendor pattern for the same item", function()
    assert(Learnable.Recipes(args({ vendors = true }))[11].source == "trainer")
end)

t.test("without a trainer scan, only vendor patterns can appear", function()
    local recipes = Learnable.Recipes(args({ trainer = false, vendors = true }))
    assert(recipes[13] and recipes[11].source == "vendor")
end)

t.test("Carol's learn-next shows Dark Leather Belt for Alice at 20", function()
    local list = Learnable.Suggestions(args())
    assert(#list == 1, #list)
    local s = list[1]
    assert(s.character == "Alice" and s.item.name == "Dark Leather Belt")
    assert(s.learn.source == "trainer" and s.learn.skill == 100)
end)

t.test("a recipe is left out when a known one already makes something as good", function()
    local craftable = { { character = "Alice", slot = 6, gain = 1000 } }
    assert(#Learnable.Suggestions(args({ craftable = craftable })) == 0)
end)

t.test("a recipe is kept when it beats what the crafter can already make", function()
    local craftable = { { character = "Alice", slot = 6, gain = 1 } }
    assert(#Learnable.Suggestions(args({ craftable = craftable })) == 1)
end)

t.test("only professions in RecipeData count as gear professions", function()
    assert(Learnable.IsGearProfession(RECIPE_DATA, "Leatherworking"))
    assert(not Learnable.IsGearProfession(RECIPE_DATA, "Cooking"))
end)

local FAVOR = {
    items = {
        Leatherworking = {
            [16] = { favor = 30, skill = 60 },
            [13] = { favor = 60, reputation = "Friendly", skill = 65 },
        },
    },
}
ITEMS[16] = {
    id = 16,
    link = 16,
    name = "Trapper's Leather Belt",
    equipLoc = "INVTYPE_WAIST",
    minLevel = 12,
    classID = 4,
    subclassID = LEATHER,
    bop = true,
    stats = { AGI = 20 },
}

t.test("Merchant's Favor patterns are listed only when turned on, with price and standing", function()
    assert(Learnable.Recipes(args({ merchantFavor = FAVOR }))[16] == nil)
    local recipes = Learnable.Recipes(args({ merchantFavor = FAVOR, favor = true }))
    assert(recipes[16].source == "favor" and recipes[16].favor == 30 and recipes[16].reputation == nil)
    assert(recipes[13].source == "favor" and recipes[13].reputation == "Friendly")
end)

t.test("a Favor pattern is never listed as a gold vendor pattern", function()
    local recipes = Learnable.Recipes(args({ merchantFavor = FAVOR, vendors = true }))
    assert(recipes[13] == nil, "Favor pattern listed as a vendor pattern")
end)

t.test("Favor items are bind on pickup, so they are only suggested for the crafter", function()
    local characters = { Alice = alice(), Carol = alice() }
    characters.Carol.classFile = "DRUID"
    local list = Learnable.Suggestions(args({ merchantFavor = FAVOR, favor = true, characters = characters }))
    local forItem = {}
    for _, s in ipairs(list) do
        if s.item.id == 16 then
            forItem[#forItem + 1] = s.character
        end
    end
    assert(#forItem == 1 and forItem[1] == "Carol", table.concat(forItem, ","))
end)

t.finish()
