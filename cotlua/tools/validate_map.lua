-- The installed LuaLS launcher can run a script as a plain Lua interpreter.
-- Parse the full script and every preload without executing Warcraft game code.
local filename = assert(arg[1], 'Expected the bundled Lua filename')
local languageServer = assert(arg[2], 'Expected the LuaLS directory'):gsub('\\', '/')
package.path = languageServer .. '/script/?.lua;' ..
    languageServer .. '/script/?/init.lua;' .. package.path
local compile = require 'parser.compile'
local function validate(source, name)
    local state = compile(source, 'Lua', 'Lua 5.3')
    for _, diagnostic in ipairs(state.errs) do
        if diagnostic.level == 'Error' then
            error(name .. ': ' .. diagnostic.type .. ' at offset ' .. diagnostic.start)
        end
    end
end
local stream = assert(io.open(filename, 'rb'))
local code = stream:read('*a')
stream:close()
validate(code, filename)

local marker = assert(code:find('-- BEGIN MAP ENTRYPOINTS\n', 1, true),
    'Missing map entrypoint marker')
local registrations = code:sub(1, marker - 1) .. '\nreturn P\n'
local environment = setmetatable({}, { __index = _G })
local modules = assert(load(registrations, '@map-preloads', 't', environment))()
local count = 0
for name, source in pairs(modules) do
    validate(source, name)
    count = count + 1
end
assert(count > 0, 'No embedded modules validated')
print('Validated ' .. count .. ' Lua modules and the outer bundle.')
