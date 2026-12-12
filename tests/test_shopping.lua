-- Unit tests for WowAltCrafter/Shopping.lua. Run from the repo root: lua5.1 tests/test_shopping.lua
local t = dofile("tests/harness.lua")
local Shopping = t.load("WowAltCrafter/Shopping.lua", {}).Shopping

local BOLT, THREAD, LEATHER = 2997, 2320, 2318
local HAVE = { [THREAD] = 6, [LEATHER] = 1 }
local function countOf(id)
    return HAVE[id]
end
local function cloth(id)
    return id == BOLT
end
local function nothing()
    return false
end

-- Dora's rows: boots (3 bolts, 2 thread) and gloves (2 bolts, 5 thread, 4 leather).
local ROWS = {
    { reagents = { { itemID = BOLT, count = 3 }, { itemID = THREAD, count = 2 } } },
    { reagents = { { itemID = BOLT, count = 2 }, { itemID = THREAD, count = 5 }, { itemID = LEATHER, count = 4 } } },
}

local function byID(list)
    local out = {}
    for _, entry in ipairs(list) do
        out[entry.itemID] = entry
    end
    return out
end

t.test("reagents are summed across every row", function()
    local list = byID(Shopping.Totals(ROWS, countOf, nothing))
    assert(list[BOLT].need == 5 and list[THREAD].need == 7 and list[LEATHER].need == 4)
end)

t.test("missing is what's needed beyond what's on hand", function()
    local list, short = Shopping.Totals(ROWS, countOf, nothing)
    local e = byID(list)
    assert(e[THREAD].have == 6 and e[THREAD].missing == 1)
    assert(e[LEATHER].missing == 3 and e[BOLT].missing == 5)
    assert(short == 3)
    -- Most missing first.
    assert(list[1].itemID == BOLT and list[2].itemID == LEATHER and list[3].itemID == THREAD)
end)

t.test("assumed reagents (cloth) are never short and sort last", function()
    local list, short = Shopping.Totals(ROWS, countOf, cloth)
    local e = byID(list)
    assert(e[BOLT].assumed and e[BOLT].missing == 0 and e[BOLT].need == 5)
    assert(short == 2)
    assert(list[#list].itemID == BOLT)
end)

t.test("rows without known reagents add nothing", function()
    local list, short = Shopping.Totals({ {}, { reagents = {} } }, countOf, nothing)
    assert(#list == 0 and short == 0)
end)

t.test("crafted rows need no mats", function()
    local rows = { { crafted = true, reagents = ROWS[1].reagents }, ROWS[2] }
    local e = byID((Shopping.Totals(rows, countOf, nothing)))
    assert(e[BOLT].need == 2 and e[THREAD].need == 5)
end)

t.test("each crafted copy on hand covers one row, in order", function()
    local boots = { id = 4313 }
    local rows = { { item = boots }, { item = boots }, { item = { id = 4310 } } }
    Shopping.MarkCrafted(rows, function(id)
        return id == 4313 and 1 or 0
    end)
    assert(rows[1].crafted and not rows[2].crafted and not rows[3].crafted)
end)

t.test("worn copies aren't on hand", function()
    local CLOAK, RING = 2316, 1156
    local worn = { [11] = RING, [12] = RING, [15] = CLOAK }
    local function unworn(id, count)
        return Shopping.Unworn(id, count, { 1, 11, 12, 15 }, function(slot)
            return worn[slot]
        end)
    end
    assert(unworn(CLOAK, 1) == 0, "the only copy is worn")
    assert(unworn(CLOAK, 2) == 1, "a second copy is in the bags")
    assert(unworn(RING, 3) == 1, "both ring slots count")
    assert(unworn(4310, 2) == 2, "nothing worn")
end)

t.finish()
