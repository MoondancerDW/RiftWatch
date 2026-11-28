RiftWatch = RiftWatch or {}
local R = RiftWatch

-- Hand-built layouts for the settlement defense.
-- # = mountain, ~ = water, B = residential block, . = open ground.
-- Rows run from the enemy side to the deployment side.
local layouts = {
    { id = "harbor", rows = {
        "~~~...##", "~~....#.", "~S.B....", "..BB..#.",
        "....B.#.", ".B...B..", ".B......", ".......~",
    }},
    { id = "ridge", rows = {
        "##...###", ".#B.I.#.", "....IB..", "..B...B.",
        "#..B....", "#...BB..", ".......#", ".....###",
    }},
    { id = "estuary", rows = {
        "..~~~...", "...~~..#", ".B..~.#.", "..B...B.",
        ".B...B..", "....B..~", "..B....~", ".....~~~",
    }},
    { id = "headland", rows = {
        "~~....##", "~..B...#", "...B..B.", ".##.....",
        ".#...B..", "...B..B.", ".B....B.", "##......",
    }},
    { id = "causeway", rows = {
        "~~~..~~~", "~~....~~", "..B..B..", ".B...#..",
        "...B.#..", ".B.....B", "..B.....", "......##",
    }},
    { id = "foothills", rows = {
        "...#O#..", "....#..B", "..B.....", ".#...BB.",
        ".....#..", "..B..#..", "...B..B.", "##.....~",
    }},
}

local enemies = { "firefly", "hornet", "scorpion", "psion" }
local terrain = {
    ["#"] = "mountain", ["~"] = "water", B = "building", ["."] = "ground",
    I = "ice", F = "forest", O = "chasm", S = "sand",
}

-- For a new profile on Normal the first island has three core species and
-- the Soldier Psion. Four random slots out of each five use the weak list.
-- All four species are weak. The remaining slot falls back to common Vek.
function R.DrawEnemy(bag, livingCounts, randomInt, mission)
    local enemyPool = (mission and mission.enemyKinds) or enemies
    if not bag.left or bag.left == 0 then
        bag.left = 5
        bag.weak = 4
    end
    local weakSlot = randomInt(bag.left) <= bag.weak
    bag.left = bag.left - 1
    if weakSlot then bag.weak = bag.weak - 1 end

    local choices = {}
    for _, kind in ipairs(enemyPool) do
        if weakSlot or kind ~= "psion" then
            local cap = kind == "psion" and 1 or 3
            if (livingCounts[kind] or 0) < cap then choices[#choices + 1] = kind end
        end
    end
    if #choices == 0 then
        for _, kind in ipairs(enemyPool) do if kind ~= "psion" then choices[#choices+1] = kind end end
    end
    return choices[randomInt(#choices)]
end

local eliteKinds = {scorpion=true, firefly=true, hornet=true}

-- The upgrade draw is shared by the starting group and reinforcements.
-- Reserve at most one elite at a time, counting unopened fissures as well.
function R.DrawElite(mission, kind, randomInt, occupied, protected)
    if mission.difficulty~="heroic" or protected or not eliteKinds[kind] then return end
    local bag = mission.enemyBag
    if not bag.eliteRemaining or bag.eliteRemaining==0 then
        bag.eliteRemaining,bag.eliteAt=5,randomInt(5)
    end
    local upgraded = bag.eliteAt==bag.eliteRemaining
    bag.eliteRemaining=bag.eliteRemaining-1
    if upgraded and not occupied then return true end
end

local function populateCell(mission, position, symbol, randomInt, reserved)
    local cell = terrain[symbol]
    -- Grass sector on Normal: forest chance per plain tile is 16%.
    if cell == "ground" and not reserved and randomInt(100) <= 16 then cell = "forest" end
    if cell == "building" then mission.buildings[position] = randomInt(2) end
    mission.terrain[position] = cell
    return cell
end

function R.GenerateMission(seed, scenarioId, difficulty, balanceVersion)
    seed = math.floor(tonumber(seed) or 1) % 2147483647
    local state = seed == 0 and 2147483646 or seed
    local function randomInt(limit)
        state = (state * 48271) % 2147483647
        return 1 + (state % limit)
    end

    scenarioId = scenarioId or "defense"
    local rule = R.ScenarioById[scenarioId]
    local authored = R.ScenarioLayout(scenarioId, seed)
    local layout = authored or layouts[randomInt(#layouts)]
    local mirror = not authored and randomInt(2) == 1
    local reserved = layout.reserved or {}
    local mission = {
        seed = seed, layout = layout.id, scenarioId = scenarioId, turns = rule.turns, terrain = {},
        difficulty = R.Difficulty(difficulty).id,
        balanceVersion = balanceVersion or R.BalanceVersion,
        enemyKinds = layout.enemyKinds, scenarioLayout = authored,
        buildings = {}, deploy = {}, spawnPool = {}, startingEnemies = {}, enemyBag = {},
    }
    local startingCells = {}
    for y = 1, 8 do
        for x = 1, 8 do
            local position = (y - 1) * 8 + x
            local sourceX = mirror and (9 - x) or x
            local cell = populateCell(mission, position, layout.rows[y]:sub(sourceX, sourceX), randomInt, reserved[position])
            local innerColumn = x >= 2 and x <= 7
            local deployZone = innerColumn and y >= 5 and y <= 7
            local enemyZone = innerColumn and y <= 3
            if layout.deployment then deployZone = layout.deployment[position] end
            if layout.enemy then enemyZone = layout.enemy[position] end
            if deployZone and not reserved[position] and cell ~= "building" and cell ~= "mountain" and cell ~= "chasm" then
                mission.deploy[position] = true
            end
            if enemyZone and not reserved[position] and (cell == "ground" or cell == "forest" or cell == "ice" or cell == "sand") then
                startingCells[#startingCells + 1] = position
                mission.spawnPool[#mission.spawnPool + 1] = position
            end
        end
    end
    local counts, hasElite = {}, false
    local newNormal = mission.balanceVersion == 2 and mission.difficulty == "normal"
    local opening = newNormal and rule.normalOpening or rule.openingEnemies or 3
    local leadKinds = newNormal and rule.normalLeadKinds
    for i = 1, opening do
        local kind = (layout.startKinds and layout.startKinds[i]) or R.DrawEnemy(mission.enemyBag, counts, randomInt, mission)
        -- Keep the draw so the opening unit uses the tested cells and bag state.
        if i == 1 and leadKinds then kind = leadKinds[1 + seed % #leadKinds] end
        local pos = table.remove(startingCells, randomInt(#startingCells))
        local elite = R.DrawElite(mission,kind,randomInt,hasElite,scenarioId=="specimen" and i==1)
        mission.startingEnemies[i] = {kind=kind, pos=pos, elite=elite}
        hasElite = hasElite or elite
        counts[kind] = (counts[kind] or 0) + 1
    end
    return mission
end
