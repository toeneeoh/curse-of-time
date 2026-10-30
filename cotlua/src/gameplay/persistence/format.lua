-- Stable length-delimited feature sections. IDs and release numbers are append-only.
OnInit.global("SaveFormat", function(Require)
    Require('Variables')
    SaveFormat = {MAGIC = 0x434F5431, PROFILE = 1, CHARACTER = 2, migrations = {},
        releases = {[1] = '1.36'}, EMPTY_FILE = 'COTN EMPTY 1'}
    local schemas = {[1] = function() return PROFILE_SAVE_VERSION end,
        [2] = function() return CHARACTER_SAVE_VERSION end}
    local required = {[1] = {1, 2, 3}, [2] = {1, 2, 3, 4, 5, 6}}
    function SaveFormat.integer(value, minimum, maximum)
        return type(value) == 'number' and value % 1 == 0 and value >= minimum and value <= maximum
    end
    function SaveFormat.releaseName(release)
        return SaveFormat.releases[release] or (release == SAVE_RELEASE and SAVE_RELEASE_NAME)
            or ('release #' .. tostring(release))
    end
    function SaveFormat.section(id, values) return {id = id, version = 1, required = 1, values = values} end
    function SaveFormat.write(kind, sections, metadata)
        metadata = metadata or {}
        local result = {SaveFormat.MAGIC, schemas[kind](), kind, SAVE_RELEASE,
            metadata.created_release or SAVE_RELEASE, SAVE_CHANNEL, #sections}
        for _, section in ipairs(sections) do
            result[#result + 1] = section.id
            result[#result + 1] = section.version
            result[#result + 1] = section.required
            result[#result + 1] = #section.values
            for _, value in ipairs(section.values) do result[#result + 1] = value end
        end
        return result
    end
    function SaveFormat.registerMigration(kind, from, convert)
        assert(schemas[kind] and from >= 1 and type(convert) == 'function')
        SaveFormat.migrations[kind] = SaveFormat.migrations[kind] or {}
        assert(not SaveFormat.migrations[kind][from], 'Duplicate save migration')
        SaveFormat.migrations[kind][from] = convert
    end
    function SaveFormat.read(data, kind)
        local integer = SaveFormat.integer
        if type(data) ~= 'table' or #data < 7 or #data > 8000 then
            return nil, 'Save record is truncated or exceeds its size limit.'
        end
        for i = 1, #data do
            if not integer(data[i], 0, 0xFFFFFFFF) then return nil, 'Invalid number in save record.' end
        end
        if data[1] ~= SaveFormat.MAGIC then return nil, 'Unsupported beta save format.' end
        if data[3] ~= kind then return nil, 'Wrong save file type.' end
        local current = schemas[kind]()
        if data[2] > current or data[4] > SAVE_RELEASE then
            return nil, 'This save is from a newer map release. Use that release or a later one.'
        end
        if data[2] < 1 or data[4] < 1 or data[5] < 1 or data[5] > data[4] then
            return nil, 'Invalid save version history.'
        end
        if data[6] ~= SAVE_CHANNEL then return nil, 'Beta and public-release saves cannot be mixed.' end
        if data[7] > 64 then return nil, 'Too many save sections.' end
        local record = {schema = data[2], saved_release = data[4], created_release = data[5], sections = {}, extras = {}}
        local index = 8
        for _ = 1, data[7] do
            local id, version, flag, count = data[index], data[index+1], data[index+2], data[index+3]
            if not count or id < 1 or version < 1 or flag > 1 or count > 8000
                or record.sections[id] or index + 3 + count > #data then
                return nil, 'Duplicate, truncated or invalid save section.'
            end
            local values = {}
            for n = 1, count do values[n] = data[index + 3 + n] end
            record.sections[id] = {id = id, version = version, required = flag, values = values}
            index = index + 4 + count
        end
        if index ~= #data + 1 then return nil, 'Unexpected trailing save data.' end
        record.outdated = record.schema < current or record.saved_release < SAVE_RELEASE
        while record.schema < current do
            local migrate = (SaveFormat.migrations[kind] or {})[record.schema]
            if not migrate then return nil, 'No migration is available for this release. Keep the original file.' end
            local next_schema, saved, created = record.schema + 1, record.saved_release, record.created_release
            local ok, converted = pcall(migrate, record)
            if not ok or type(converted) ~= 'table' or converted.schema ~= next_schema
                or converted.saved_release ~= saved or converted.created_release ~= created then
                return nil, 'Save migration failed. The original file has not been changed.'
            end
            record = converted
            record.outdated = true
        end
        if type(record.sections) ~= 'table' then return nil, 'Migration produced invalid sections.' end
        local section_count = 0
        for id, section in pairs(record.sections) do
            section_count = section_count + 1
            if section_count > 64 or not integer(id, 1, 0xFFFFFFFF) or type(section) ~= 'table'
                or section.id ~= id or not integer(section.version, 1, 0xFFFFFFFF)
                or not integer(section.required, 0, 1) or type(section.values) ~= 'table'
                or #section.values > 8000 then return nil, 'Migration produced invalid sections.' end
            for _, value in ipairs(section.values) do
                if not integer(value, 0, 0xFFFFFFFF) then return nil, 'Migration produced an invalid field.' end
            end
        end
        record.extras = {}
        local known = {}
        for _, id in ipairs(required[kind]) do
            known[id] = true
            if not record.sections[id] then return nil, 'A required save section is missing.' end
            if record.sections[id].version ~= 1 then return nil, 'Unsupported save section version.' end
        end
        for id, section in pairs(record.sections) do
            if not known[id] then
                if section.required == 1 then return nil, 'An unsupported required feature is saved in this file.' end
                record.extras[#record.extras + 1] = section
            end
        end
        table.sort(record.extras, function(a, b) return a.id < b.id end)
        return record
    end
    function SaveFormat.file(code) return 'COTN SAVE 1\n' .. code end
    function SaveFormat.code(contents)
        if contents == nil or contents == SaveFormat.EMPTY_FILE then return '!missing' end
        if type(contents) ~= 'string' or #contents > 51000 then return '!oversized' end
        local code = contents:match('^COTN SAVE 1\n([^\r\n]+)\n?$')
        if not code then return '!format' end
        return code
    end
    function SaveFormat.fileError(code)
        local errors = {['!missing'] = 'The save file is missing.', ['!read'] = 'The save file could not be read.',
            ['!oversized'] = 'The save file exceeds the supported size.', ['!format'] = 'The save file is empty, damaged, or from a beta version.'}
        return errors[code]
    end
end)
