-- Minimal test runner shared by the tests/test_*.lua files.
-- Usage: local t = dofile("tests/harness.lua"); t.test("name", fn); t.finish()
local harness = { failures = 0 }

--- Load an addon file the way WoW does: called with the addon name and a shared namespace.
function harness.load(path, ns)
    assert(loadfile(path))("WowAltCrafter", ns)
    return ns
end

function harness.test(name, fn)
    local ok, err = pcall(fn)
    print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or (": " .. tostring(err))))
    if not ok then
        harness.failures = harness.failures + 1
    end
end

--- Print the summary and exit non-zero if anything failed.
function harness.finish()
    if harness.failures > 0 then
        print(harness.failures .. " test(s) failed")
        os.exit(1)
    end
    print("all tests passed")
end

return harness
