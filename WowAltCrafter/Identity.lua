-- Builds the key a character is saved under. Pure, so tests can load it outside the game.
local _, ns = ...

local Identity = {}
ns.Identity = Identity

--- The key for a character from UnitName("player")'s two values.
--- Forever has regional unique names: the second value is then a surname, and "Name Surname"
--- is unique across the whole region, so no realm is needed. That matters because Forever's
--- GetRealmName() returns "" (seen 2026-12-07). Without unique names, the realm is appended
--- when known.
function Identity.Key(name, second, uniqueNames, realm, separator)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    if uniqueNames then
        if type(second) == "string" and second ~= "" then
            return name .. (separator or " ") .. second
        end
        return name
    end
    if type(realm) == "string" and realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end
