-- SHA-256 / HMAC-SHA-256. Algorithm: RFC 6234; test vectors: RFC 4231.
-- Offline clients contain the key, so this detects damage, not a hostile client.
OnInit.global("SaveIntegrity", function()
    SaveIntegrity = {}
    local K = {
        0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
        0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
        0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
        0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
        0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
        0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
        0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
        0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
    }
    local function rotate(v, n) return ((v >> n) | (v << (32 - n))) & 0xFFFFFFFF end
    local function digest(message)
        local length = #message
        message = message .. '\128' .. string.rep('\0', (55 - length) % 64)
            .. string.pack('>I8', length * 8)
        local h = {0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19}
        local w = {}
        for offset = 1, #message, 64 do
            for i = 1, 16 do w[i] = string.unpack('>I4', message, offset + (i - 1) * 4) end
            for i = 17, 64 do
                local x, y = w[i - 15], w[i - 2]
                local s0 = rotate(x, 7) ~ rotate(x, 18) ~ (x >> 3)
                local s1 = rotate(y, 17) ~ rotate(y, 19) ~ (y >> 10)
                w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xFFFFFFFF
            end
            local a,b,c,d,e,f,g,j = table.unpack(h)
            for i = 1, 64 do
                local s1 = rotate(e, 6) ~ rotate(e, 11) ~ rotate(e, 25)
                local ch = (e & f) ~ ((~e) & g)
                local t1 = (j + s1 + ch + K[i] + w[i]) & 0xFFFFFFFF
                local s0 = rotate(a, 2) ~ rotate(a, 13) ~ rotate(a, 22)
                local maj = (a & b) ~ (a & c) ~ (b & c)
                j,g,f,e,d,c,b,a = g,f,e,(d + t1) & 0xFFFFFFFF,c,b,a,(t1 + s0 + maj) & 0xFFFFFFFF
            end
            local v = {a,b,c,d,e,f,g,j}
            for i = 1, 8 do h[i] = (h[i] + v[i]) & 0xFFFFFFFF end
        end
        return string.pack('>I4I4I4I4I4I4I4I4', table.unpack(h))
    end
    local function hex(bytes)
        return (bytes:gsub('.', function(c) return string.format('%02x', c:byte()) end))
    end
    function SaveIntegrity.sha256(message) return hex(digest(message)) end
    function SaveIntegrity.hmac(key, message)
        if #key > 64 then key = digest(key) end
        key = key .. string.rep('\0', 64 - #key)
        local inner, outer = {}, {}
        for i = 1, 64 do
            inner[i], outer[i] = string.char(key:byte(i) ~ 0x36), string.char(key:byte(i) ~ 0x5c)
        end
        return hex(digest(table.concat(outer) .. digest(table.concat(inner) .. message)))
    end
end)
