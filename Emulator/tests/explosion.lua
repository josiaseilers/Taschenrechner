-- Explosionsmethode (E-Modus, Seite 3): Schnitte an allen Knoten und an den Resultierenden der
-- Streckenlasten, an jedem Schnitt H und V.
-- 1. Jedes Knotenstueck ist im Gleichgewicht: Schnittkraefte der Stuecke + Last + Lagerkraft = 0.
-- 2. Jedes gerade Stabstueck ist unbelastet: die Kraefte an seinen beiden Enden heben sich auf
--    (prueft die Resultierenden gegen die FEM). Ein Bogenstueck: Endkraefte + Bogenlast = 0.
-- 3. Handwerte (Einfeldtraeger, Kragarm, Dreigelenkrahmen).
-- 4. Seite 3 zeichnen ohne Absturz, Seitenwechsel mit E (1 -> 2 -> 3 -> System, auch im Fachwerk).
-- Aufruf: luajit Emulator/tests/explosion.lua [Filter]
local T = dofile((debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ".\\") .. 'common.lua')
local node, fixed, pinned, roller = T.node, T.fixed, T.pinned, T.roller
local zahl, wahr, fall = T.zahl, T.wahr, T.fall

local gc = setmetatable({}, { __index = function(_, k)
    if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 6 end end
    if k == 'getStringHeight' then return function() return 12 end end
    return function() end
end })

local function rechne(K, S)
    T.reset()
    setKnoten(K); setStaebe(S)
    local ok, err = pcall(starteBerechnung)
    if not ok then T.pruef(false, 'starteBerechnung: ' .. tostring(err)) end
    return ok
end

-- Gleichgewicht aller Teile; liefert die Daten
local function gleichgewicht(label)
    local d = explosionsMethodeDaten()
    local tol = 1e-7 * math.max(1, d.maxKraft)
    local maxK, maxS = 0, 0
    for _, t in ipairs(d.teile) do
        local sx, sy = 0, 0
        for _, sn in ipairs(d.schnitte) do if sn.teil == t then sx, sy = sx - sn.fx, sy - sn.fy end end
        if t.last then sx, sy = sx + t.last.fx, sy + t.last.fy end
        for _, r in ipairs(t.lager or {}) do sx, sy = sx + r.fx, sy + r.fy end
        maxK = math.max(maxK, math.abs(sx), math.abs(sy))
    end
    for _, st in ipairs(d.stuecke) do
        local sx, sy = 0, 0
        for _, sn in ipairs(d.schnitte) do if sn.stueck == st then sx, sy = sx + sn.fx, sy + sn.fy end end
        if st.last then sx, sy = sx + st.last.fx, sy + st.last.fy end
        maxS = math.max(maxS, math.abs(sx), math.abs(sy))
    end
    zahl(label .. ': Knotenstuecke im Gleichgewicht', maxK, 0, tol)
    zahl(label .. ': Stabstuecke im Gleichgewicht', maxS, 0, tol)
    return d
end

local function zeichne(label, seite)
    ansichtsModus, explosionPage = 'E', seite or 3
    local ok, err = pcall(on.paint, gc)
    wahr(label .. ': Seite ' .. (seite or 3) .. ' zeichnen ohne Absturz', ok, ok and nil or tostring(err):gsub('\n.*', ''))
    ansichtsModus, explosionPage = 'System', 1
end

-- Schnitt am Knoten j (Knotenindex) mit Richtung (dx, dy) ins Stueck
local function schnittAn(d, j, dx, dy)
    for _, sn in ipairs(d.schnitte) do
        if sn.teil.idx == j and math.abs(sn.dx - dx) < 1e-9 and math.abs(sn.dy - dy) < 1e-9 then return sn end
    end
end

fall('1 Einfeldtraeger mit Gleichlast', function()
    T.abschnitt('Einfeldtraeger L = 4, q = 2')
    if not rechne({ pinned(node(0, 0)), roller(node(4, 0)) }, { T.bar(1, 2, { q = 2, q_str = '2' }) }) then return end
    local d = gleichgewicht('Einfeld')
    local nRes = 0
    for _, t in ipairs(d.teile) do if t.art == 'resultierende' then nRes = nRes + 1; zahl('Resultierende bei x = 2', t.x, 2, 1e-9); zahl('R = 8 nach unten', t.last.fy, 8, 1e-9) end end
    wahr('ein Schnitt an der Resultierenden', nRes == 1)
    wahr('zwei Stabstuecke', #d.stuecke == 2)
    local sa = schnittAn(d, 1, 1, 0)
    zahl('A: V auf das Stabstueck = 4 nach oben', sa and sa.fy, -4, 1e-9)
    zahl('A: H = 0', sa and sa.fx, 0, 1e-9)
    local a = d.teile[1]
    wahr('Lager A heisst A', a.name == 'A', a.name)
    zeichne('Einfeld')
end)

fall('2 Kragarm mit Kraft und Moment', function()
    T.abschnitt('Kragarm L = 3, F = 5 schraeg, M am Ende')
    local K = { fixed(node(0, 0)), node(3, 0) }
    K[2].last_y, K[2].last_x, K[2].last_m = 5, 2, 1
    if not rechne(K, { T.bar(1, 2) }) then return end
    local d = gleichgewicht('Kragarm')
    local sa = schnittAn(d, 1, 1, 0)
    zahl('Einspannung: H auf den Stab', sa and sa.fx, -2, 1e-9)
    zahl('Einspannung: V auf den Stab', sa and sa.fy, -5, 1e-9)
    local e = d.teile[1]
    wahr('Einspannmoment vorhanden', e.lagerMoment ~= nil)
    wahr('Ende nicht frei (Last)', not d.teile[2].frei)
    zeichne('Kragarm')
end)

fall('3 Dreigelenkrahmen mit Trapez- und Laengslast', function()
    T.abschnitt('Dreigelenkrahmen')
    local K = { pinned(node(0, 0)), node(0, -4), node(3, -4), node(6, -4), pinned(node(6, 0)) }
    K[3].gelenk = true
    K[2].last_x = 3
    local S = { T.bar(1, 2, { q_A = 1, q_B = 3, n = 1, q_A_str = '1', q_B_str = '3', n_str = '1' }), T.bar(2, 3, { q = 2, q_str = '2' }), T.bar(3, 4, { gy = 1, gy_str = '1' }), T.bar(4, 5) }
    if not rechne(K, S) then return end
    local d = gleichgewicht('Dreigelenk')
    local g
    for _, t in ipairs(d.teile) do if t.idx == 3 then g = t end end
    wahr('Gelenkknoten als Gelenk', g and g.art == 'gelenk')
    -- Stuetze links: Trapez q und Laengslast n haben verschiedene Resultierendenorte
    local n1 = 0
    for _, t in ipairs(d.teile) do if t.art == 'resultierende' and t.stab == 1 then n1 = n1 + 1 end end
    wahr('Stab 1: zwei Resultierende (q und n)', n1 == 2, n1)
    zeichne('Dreigelenk')
end)

fall('4 Bogen mit Radial- und Tangentiallast', function()
    T.abschnitt('Bogen')
    local K = { pinned(node(0, 0)), pinned(node(4, 0)) }
    local S = { T.bar(1, 2, { bogen_r = 3, q = 1, q_str = '1', n = 0.5, n_str = '0.5' }) }
    if not rechne(K, S) then return end
    gleichgewicht('Bogen')
    zeichne('Bogen')
end)

fall('5 Seitenwechsel mit E', function()
    T.abschnitt('Seitenwechsel')
    rechne({ pinned(node(0, 0)), roller(node(4, 0)) }, { T.bar(1, 2, { q = 2, q_str = '2' }) })
    ansichtsModus, explosionPage = 'System', 1
    local folge = {}
    for _ = 1, 4 do on.charIn('e'); folge[#folge + 1] = ansichtsModus .. explosionPage end
    wahr('E1 -> E2 -> E3 -> System', table.concat(folge, ' ') == 'E1 E2 E3 System1', table.concat(folge, ' '))
    fachwerkModus = true
    folge = {}
    for _ = 1, 4 do on.charIn('e'); folge[#folge + 1] = ansichtsModus .. explosionPage end
    wahr('Fachwerk: E1 -> E2 -> E3 -> System', table.concat(folge, ' ') == 'E1 E2 E3 System1', table.concat(folge, ' '))
    fachwerkModus = false
    zeichne('ohne Rechnung', 3)
end)

T.ende('Explosionsmethode')
