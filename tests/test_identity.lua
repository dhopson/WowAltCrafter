-- Unit tests for WowAltCrafter/Identity.lua. Run from the repo root: lua5.1 tests/test_identity.lua
local t = dofile("tests/harness.lua")
local Key = t.load("WowAltCrafter/Identity.lua", {}).Identity.Key

t.test("Forever: name and surname, empty realm (as seen in game)", function()
    assert(Key("Alice", "Example", true, "", " ") == "Alice Example")
end)

t.test("Forever: realm is ignored when names are unique", function()
    assert(Key("Alice", "Example", true, "Some Realm", " ") == "Alice Example")
end)

t.test("unique names without a surname use the name", function()
    assert(Key("Alice", nil, true, "") == "Alice")
end)

t.test("default separator is a space", function()
    assert(Key("Alice", "Example", true, "") == "Alice Example")
end)

t.test("realm-based clients append the realm", function()
    assert(Key("Alice", nil, false, "Realm") == "Alice-Realm")
end)

t.test("missing name gives no key", function()
    assert(Key(nil, "Example", true, "") == nil)
    assert(Key("", "Example", true, "") == nil)
end)

t.finish()
