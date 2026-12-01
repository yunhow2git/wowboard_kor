local _, M = ...
M.Tiles = { names = {}, labels = {} }
local T = M.Tiles
for suit, prefix in ipairs({ "Man", "Pin", "Sou" }) do
    for rank = 1, 9 do
        local kind = (suit - 1) * 9 + rank
        T.names[kind] = prefix .. rank
        T.labels[kind] = rank .. ({ "만", "통", "삭" })[suit]
    end
end
for i, name in ipairs({ "Ton", "Nan", "Shaa", "Pei", "Haku", "Hatsu", "Chun" }) do
    T.names[27 + i] = name
    T.labels[27 + i] = ({ "동", "남", "서", "북", "백", "발", "중" })[i]
end

function T.newWall()
    local wall = {}
    for kind = 1, 34 do
        for copy = 1, 4 do
            wall[#wall + 1] = {
                id = (kind - 1) * 4 + copy,
                kind = kind,
                red = copy == 1 and (kind == 5 or kind == 14 or kind == 23),
            }
        end
    end
    return wall
end

function T.asset(tile)
    if not tile then return "Back" end
    return T.names[tile.kind] .. (tile.red and "-Dora" or "")
end

function T.label(tile)
    return T.labels[tile.kind] .. (tile.red and " · 적도라" or "")
end

function T.sort(hand)
    table.sort(hand, function(a, b) return a.id < b.id end)
end

function T.copy(tile)
    return { id = tile.id, kind = tile.kind, red = tile.red }
end
