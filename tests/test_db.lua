-- Unit tests for WowAltCrafter/Db.lua. Run from the repo root: lua5.1 tests/test_db.lua
local t = dofile("tests/harness.lua")
local Db = t.load("WowAltCrafter/Db.lua", {}).Db

t.test("missing database gets defaults", function()
    local db = Db.Prepare(nil)
    assert(db.version == Db.VERSION)
    assert(type(db.characters) == "table" and next(db.characters) == nil)
    assert(type(db.recipes) == "table" and next(db.recipes) == nil)
    assert(type(db.trainers) == "table" and next(db.trainers) == nil)
    assert(db.settings.lookahead == 3)
end)

t.test("non-table saved value is replaced", function()
    local db = Db.Prepare("garbage")
    assert(type(db.characters) == "table")
end)

t.test("existing values are kept and missing ones filled", function()
    local saved = { version = Db.VERSION, characters = { a = { level = 5 } }, settings = { lookahead = 7 } }
    local db = Db.Prepare(saved)
    assert(db == saved, "upgrades in place")
    assert(db.characters.a.level == 5)
    assert(db.settings.lookahead == 7)
end)

t.test("nested defaults are filled into an existing table", function()
    local db = Db.Prepare({ version = Db.VERSION, settings = {} })
    assert(db.settings.lookahead == 3)
end)

t.test("defaults are copied, not shared between databases", function()
    local one = Db.Prepare(nil)
    local two = Db.Prepare(nil)
    one.characters.x = true
    assert(two.characters.x == nil)
end)

t.finish()
