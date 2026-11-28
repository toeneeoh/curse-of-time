-- Pure seeded topology and chamber geometry. No native handles or global RNG.
OnInit.global("ScarabLayout", function()
    ScarabLayout = {}
    local directions = {{"n", 0, 1, "s"}, {"e", 1, 0, "w"}, {"s", 0, -1, "n"}, {"w", -1, 0, "e"}}
    ScarabLayout.directions = directions
    function ScarabLayout.random(seed)
        local state = math.floor(seed) % 2147483646 + 1
        return function(limit)
            state = state * 48271 % 2147483647
            return state % limit + 1
        end
    end
    function ScarabLayout.generate(seed, count)
        assert(type(seed) == "number" and seed == seed and math.abs(seed) < 2147483647)
        count = count or 32
        assert(count >= 4 and count <= 40 and count % 1 == 0)
        local random, rooms, occupied = ScarabLayout.random(seed), {}, {}
        local function add(x, y)
            local room = {id = #rooms + 1, x = x, y = y, doors = {}, seed = random(2147483646)}
            rooms[room.id], occupied[x .. ":" .. y] = room, room
            return room
        end
        add(0, 0)
        while #rooms < count do
            local candidates = {}
            for _, room in ipairs(rooms) do
                for _, d in ipairs(directions) do
                    local x, y = room.x + d[2], room.y + d[3]
                    if math.abs(x) <= 3 and math.abs(y) <= 3 and not occupied[x .. ":" .. y] then
                        candidates[#candidates + 1] = {room, d, x, y}
                    end
                end
            end
            local edge = candidates[random(#candidates)]
            local room = add(edge[3], edge[4])
            edge[1].doors[edge[2][1]], room.doors[edge[2][4]] = room.id, edge[1].id
        end
        -- A few loops allow alternate exploration/backtracking, not just a maze tree.
        for _, room in ipairs(rooms) do
            for _, d in ipairs(directions) do
                local neighbor = occupied[(room.x + d[2]) .. ":" .. (room.y + d[3])]
                if neighbor and not room.doors[d[1]] and random(4) == 1 then
                    room.doors[d[1]], neighbor.doors[d[4]] = neighbor.id, room.id
                end
            end
        end
        -- A deep, seeded approach to discover; boss/access mechanics remain separate.
        local distances, queue, cursor, deepest = {[1] = 0}, {1}, 1, 0
        while cursor <= #queue do
            local id = queue[cursor]; cursor = cursor + 1
            for _, direction in ipairs(directions) do
                local target = rooms[id].doors[direction[1]]
                if target and distances[target] == nil then
                    distances[target] = distances[id] + 1
                    deepest = math.max(deepest, distances[target])
                    queue[#queue + 1] = target
                end
            end
        end
        local approaches = {}
        for _, room in ipairs(rooms) do
            room.distance = distances[room.id]
            if room.id ~= 1 and room.distance >= math.max(1, deepest - 1) then approaches[#approaches + 1] = room.id end
        end
        return {seed = seed, rooms = rooms, start = 1, approach = approaches[random(#approaches)]}
    end
    ScarabLayout.buffer_half_width, ScarabLayout.buffer_half_height = 1408, 2176
    function ScarabLayout.buffers()
        local step_x, step_y = 2880, 4608
        local gap_x = step_x / 2 - ScarabLayout.buffer_half_width
        local gap_y = step_y / 2 - ScarabLayout.buffer_half_height
        local buffers = {}
        for row = 0, 1 do
            for column = 0, 2 do
                -- Share the gutters and extend coverage beyond the outer rooms.
                -- The east apron stops 96 units short of the boss arena.
                buffers[#buffers + 1] = {x = -27712 + column * step_x, y = 22208 + row * step_y,
                    west = column == 0 and 768 or gap_x, east = column == 2 and 512 or gap_x,
                    south = row == 0 and 768 or gap_y, north = row == 1 and 768 or gap_y}
            end
        end
        return buffers
    end
end, Debug and Debug.getLine())
