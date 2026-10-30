-- First public-release codec. No beta decoder and no gameplay RNG use.
OnInit.global("CodeGen", function(Require)
    Require('SaveIntegrity')
    Require('SaveFormat')
    local alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'
    local reverse = {}
    for i = 1, #alphabet do reverse[alphabet:sub(i, i)] = i - 1 end
    local LIMIT = 50000
    local KEY = 'CoTN/public-save/integrity/1/2026' -- Client-side integrity, not a secret.
    local function base64(bytes)
        local out, buffer, bits = {}, 0, 0
        for i = 1, #bytes do
            buffer, bits = (buffer << 8) | bytes:byte(i), bits + 8
            while bits >= 6 do
                bits = bits - 6
                local value = (buffer >> bits) & 63
                out[#out + 1] = alphabet:sub(value + 1, value + 1)
            end
            buffer = buffer & ((1 << bits) - 1)
        end
        if bits > 0 then
            local value = buffer << (6 - bits)
            out[#out + 1] = alphabet:sub(value + 1, value + 1)
        end
        return table.concat(out)
    end
    local function unbase64(str)
        if #str % 4 == 1 then return nil end
        local out, buffer, bits = {}, 0, 0
        for i = 1, #str do
            local value = reverse[str:sub(i, i)]
            if not value then return nil end
            buffer, bits = (buffer << 6) | value, bits + 6
            if bits >= 8 then
                bits = bits - 8
                out[#out + 1] = string.char((buffer >> bits) & 255)
            end
            buffer = buffer & ((1 << bits) - 1)
        end
        if buffer ~= 0 then return nil end
        return table.concat(out)
    end
    function Compile(pid, data)
        assert(type(data) == 'table' and #data <= 8000, 'Save record is too large')
        local bytes = {}
        for i = 1, #data do
            local value = data[i]
            assert(SaveFormat.word(value), 'Invalid save value at ' .. i .. ': ' .. tostring(value))
            value = math.tointeger(value) & 0xFFFFFFFF
            repeat
                local byte = value & 127
                value = value >> 7
                bytes[#bytes + 1] = string.char(byte | (value > 0 and 128 or 0))
            until value == 0
        end
        local owner = SaveIntegrity.sha256(GetPlayerName(Player(pid - 1)))
        local body = 'COT1:' .. owner .. ':' .. base64(table.concat(bytes))
        local code = body .. ':' .. SaveIntegrity.hmac(KEY, body)
        assert(#code <= LIMIT, 'Save record exceeds the transfer limit')
        return code
    end
    function Decompile(code, player)
        if type(code) ~= 'string' or #code > LIMIT then
            return nil, 'Save file exceeds the supported size.'
        end
        if code:sub(1, 5) ~= 'COT1:' then
            return nil, 'This is not a public-release save. Beta saves cannot be loaded.'
        end
        local owner, payload, signature = code:match('^COT1:(%x+):([%w_-]*):(%x+)$')
        if not owner or #owner ~= 64 or #signature ~= 64 then
            return nil, 'Save file is incomplete or has an invalid format.'
        end
        local body = code:sub(1, -66)
        if SaveIntegrity.hmac(KEY, body) ~= signature then
            return nil, 'Save integrity check failed. The file is damaged or has been edited.'
        end
        if owner ~= SaveIntegrity.sha256(GetPlayerName(player)) then
            return nil, 'This save belongs to a different player name.'
        end
        local bytes = unbase64(payload)
        if not bytes then return nil, 'Save payload contains invalid encoding.' end
        local result, index = {}, 1
        while index <= #bytes do
            if #result >= 8000 then return nil, 'Save contains too many values.' end
            local value, shift, byte = 0, 0, 0
            repeat
                byte = bytes:byte(index)
                if not byte or shift > 28 or (shift == 28 and byte > 15) then
                    return nil, 'Save contains a truncated or overflowing value.'
                end
                value, index = value | ((byte & 127) << shift), index + 1
                shift = shift + 7
            until byte < 128
            if shift > 7 and byte == 0 then return nil, 'Save contains a noncanonical value.' end
            result[#result + 1] = value
        end
        return result
    end
    -- Diagnostics only; manifests use complete SHA-256 digests.
    function StringChecksum(str) return tonumber(SaveIntegrity.sha256(str):sub(1, 8), 16) end
end, Debug and Debug.getLine())
