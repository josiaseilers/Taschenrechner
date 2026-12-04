-- Rechenweg zur Explosionsmethode (Emulator/rechenweg.lua):
-- 1. Rahmen aus den Altklausuren mit den Handwerten: Lagerkraefte aus dem Weg stimmen, jede Kraft stimmt mit der
--    FEM, alle Knotengleichungen gehen auf, kein Schnittmoment als Unbekannte.
-- 2. Anzahl der Momentensummen wie von Hand (hoechstens eine je Scheibe).
-- 3. Statisch unbestimmt: genau so viele Werte aus der FEM wie der Grad, symbolisch: Terme statt Zahlen.
-- 4. Exakte Werte (sqrt(2), Brueche) in Gleichungen und Ergebnissen, Dezimal nur auf Wunsch.
-- 5. Pendelstab nur mit H und V, Freischnitt der Teilsysteme.
-- 6. Teilsysteme rechnen wie auf Seite 2: an Gelenken stehen nur Gelenkkraefte G (dieselben Namen und positiven
--    Richtungen wie dort), Lager und Lasten am Stab, an dem Seite 2 sie zeichnet; H und V nur an Knotenstuecken.
--    Hat ein Lager nur eine Kraft, heisst sie wie das Lager.
-- 7. Kopfrechnungen: Laengsstab (Querkraft null), symmetrische Querlast (je Ende die Haelfte).
--    Pendelstaebe nur fuer zwei Dinge: Querkomponente waagerechter bzw. senkrechter Staebe von Anfang an null,
--    und am schraegen Stab V aus H (bzw. umgekehrt) auf Seite 3. An Teilsystemen sind G_x und G_y immer zwei
--    eigene Unbekannte (keine versteckte Momentensumme des Pendelstabs). Verweis immer mit dem Teilsystem (TS ...).
-- 8. Rueckrechnung auf N und Q je Stab mit cos und sin: stimmt an jedem Stabende mit der FEM.
-- 9. Fachwerk: Lagerkraefte zuerst am Gesamtsystem, Knoten K, Rueckrechnung nur auf N mit der Wurzel (Zug/Druck).
-- Aufruf: luajit Emulator/tests/rechenweg.lua [Filter]
local T = dofile((debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ".\\") .. 'common.lua')
local fall, wahr, zahl = T.fall, T.wahr, T.zahl
local rw = dofile(T.dir .. '..\\rechenweg.lua')

-- Knoten mit y nach oben wie in den Klausuren
local function N(x, y, f)
    local k = T.node(x, -y)
    for a, b in pairs(f or {}) do k[a] = b end
    return k
end
local function B(a, b, f) return T.bar(a, b, f) end

-- Seite 2 zeichnen und die Namen mit ihren Richtungen sammeln (Bildschirm: y nach unten)
local gc2 = setmetatable({}, { __index = function(_, k)
    if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 6 end end
    if k == 'getStringHeight' then return function() return 12 end end
    return function() end
end })
local function seite2()
    E2_PROTOKOLL = {}
    ansichtsModus = 'E'; explosionPage = 2
    pcall(on.paint, gc2)
    local p = E2_PROTOKOLL or {}
    E2_PROTOKOLL = nil; ansichtsModus = 'System'; explosionPage = 1
    local namen = {}
    for _, e in ipairs(p) do
        if e.name then
            namen[e.name] = namen[e.name] or {}
            table.insert(namen[e.name], e)
        end
    end
    return namen
end

local function lagerWert(weg, j, komp)
    for _, v in ipairs(weg.m.vars) do
        if v.art == 'lager' and v.teil.idx == j and v.komp == komp then return v.wert, v end
    end
end

-- Rechnen, Weg erstellen, gemeinsame Pruefungen
local function weg(label, K, S, soll, maxMoment, opts)
    if not T.rechne(K, S, opts) then return nil end
    local w = rw.erstelle(nil, opts)
    if T.verbose then T.write(rw.alsText(w)) end
    wahr(label .. ': alle Kraefte stimmen mit der FEM', #w.abweichungen == 0,
        #w.abweichungen > 0 and (w.abweichungen[1].name .. ' = ' .. tostring(w.abweichungen[1].wert) .. ', FEM ' .. tostring(w.abweichungen[1].soll)) or nil)
    zahl(label .. ': Knotengleichungen gehen auf', w.restMax, 0, 1e-6)
    wahr(label .. ': statisch bestimmt, nichts aus der FEM', not w.unbestimmt or (opts and opts.unbestimmt))
    for _, v in ipairs(w.m.vars) do
        if v.art ~= 'lager' and v.istMoment then wahr(label .. ': kein Schnittmoment', false, v.name) end
        if v.art == 'stueck' then wahr(label .. ': nur H und V', v.komp == 'H' or v.komp == 'V') end
    end
    for _, s in ipairs(soll or {}) do
        zahl(label .. ': ' .. s[4], (lagerWert(w, s[1], s[2])), s[3], s.tol or 2e-3)
    end
    -- Pendelstab: keine eigene Kraft S, nur H und V; bei Gelenkkraeften nur ohne Lager oder Last am Stabende
    for _, v in ipairs(w.m.vars) do
        if v.art == 'pendel' then wahr(label .. ': Pendelstab mit H und V', v.name:sub(1, 1) == 'H' or v.name:sub(1, 1) == 'V', v.name) end
        if v.art == 'gelenk' then
            wahr(label .. ': ' .. v.name .. ' ist eine einzelne Komponente', v.komp == 'x' or v.komp == 'y' or v.komp == 'n' or v.komp == 'q', v.komp)
        end
        if v.art == 'pendel' then
            wahr(label .. ': Pendelstab ' .. v.name .. ' mit Teilsystem', v.ts ~= nil)
        end
    end
    -- Teilsysteme wie auf Seite 2: keine Schnittkraft von Seite 3 am Teilsystem
    for _, kp in ipairs(w.m.koerper) do
        for _, f in ipairs(kp.kraefte) do
            if f.v and (f.v.art == 'stueck' or f.v.art == 'pendel') then
                wahr(label .. ': ' .. kp.name .. ' nur mit Groessen von Seite 2', false, f.v.name)
            end
        end
    end
    -- Gelenkkraefte heissen wie auf Seite 2 und zeigen am eigenen Stab in dieselbe positive Richtung
    local namen2 = seite2()
    for _, g in ipairs(w.m.saetze) do
        for _, c in ipairs(g.komps) do
            local a, b = c.name:match('^G_{(%a),(.+)}$')
            local n2 = a and ('G' .. a .. '_' .. b) or c.name
            local liste = namen2[n2]
            local passt = false
            for _, e in ipairs(liste or {}) do
                local l = math.sqrt(c.rx * c.rx + c.ry * c.ry)
                if math.abs(e.dx - c.rx / l) < 1e-6 and math.abs(e.dy + c.ry / l) < 1e-6 then passt = true end
            end
            wahr(label .. ': ' .. c.name .. ' wie auf Seite 2', liste ~= nil and passt, liste and 'Richtung' or 'fehlt auf Seite 2')
        end
    end
    -- Lager mit nur einer Kraft heisst wie das Lager, sonst wie auf Seite 2
    for _, v in ipairs(w.m.vars) do
        if v.art == 'lager' then
            if #v.teil.vars == 1 and not v.teil.mVar then
                wahr(label .. ': Lager mit einer Kraft heisst ' .. v.teil.name, v.name == v.teil.name, v.name)
            else
                wahr(label .. ': ' .. v.name .. ' wie auf Seite 2', namen2[v.name] ~= nil)
            end
        end
    end
    -- Freischnitte der Summen laufen durch
    for i, s in ipairs(w.schritte) do
        if s.koerper then
            local okF, fs = pcall(rw.freischnitt, w, i)
            wahr(label .. ': Freischnitt Schritt ' .. i, okF and fs and #fs.segmente > 0, not okF and fs or nil)
        end
    end
    local st = rw.statistik(w)
    if maxMoment then
        wahr(label .. ': hoechstens ' .. maxMoment .. ' Momentensummen', (st.moment or 0) <= maxMoment, st.moment or 0)
    end
    wahr(label .. ': kein Block noetig', not st.block or (opts and opts.block), st.block)
    -- Text und LaTeX laufen durch, jede angezeigte Gleichung geht mit den Ergebnissen auf
    rw.anzeigeFehler = {}
    local ok1, e1 = pcall(rw.alsText, w)
    wahr(label .. ': Text', ok1, not ok1 and e1 or nil)
    local ok2, e2 = pcall(rw.alsTex, w)
    wahr(label .. ': LaTeX', ok2, not ok2 and e2 or nil)
    wahr(label .. ': angezeigte Gleichungen gehen auf', #rw.anzeigeFehler == 0, rw.anzeigeFehler[1])
    -- N und Q an jedem Stabende gegen die FEM
    local okN, nq = pcall(rw.schnittgroessen, w)
    wahr(label .. ': Rueckrechnung N und Q laeuft', okN, not okN and nq or nil)
    if okN then
        wahr(label .. ': N und Q stimmen mit der FEM', #(w.nqAbweichungen or {}) == 0, (w.nqAbweichungen or {})[1])
        local okT, fehlerT = true, nil
        for _, e in ipairs(nq) do
            local o2, f2 = pcall(rw.schnittTex, w, e)
            if not o2 then okT, fehlerT = false, f2 end
        end
        wahr(label .. ': N und Q als LaTeX', okT, fehlerT)
    end
    return w
end

fall('WiSe24 A4', function()
    T.abschnitt('WiSe 24/25 A4: Gelenk mit Lager, Streckenlast, zwei Momentensummen wie von Hand')
    local K = { N(0, 0, { lager_y = true }), N(0, 2), N(2, 3, { gelenk = true, lager_x = true }), N(2, 5), N(5, 5),
                N(5, 2, { last_x = 4, last_x_str = '4' }), N(5, 0, { lager_x = true, lager_y = true }) }
    local S = { B(1, 2, { gx = 8, gx_str = '8' }), B(2, 3), B(3, 4), B(4, 5), B(5, 6), B(6, 7) }
    local w = weg('WiSe24A4', K, S, { { 1, 'v', 16, 'A_v' }, { 3, 'h', -34.667, 'B_h' }, { 7, 'h', 14.667, 'C_h' }, { 7, 'v', -16, 'C_v' } }, 2)
    if not w then return end
    local st = rw.statistik(w)
    zahl('WiSe24A4: genau zwei Momentensummen', st.moment or 0, 2, 0)
    -- Wie von Hand: erst um das Gelenk am linken Teil, dann am Gesamtsystem um C
    local momente = {}
    for _, s in ipairs(w.schritte) do if s.regel == 'moment' then momente[#momente + 1] = s end end
    wahr('erste Summe um B am Teilsystem', momente[1] and momente[1].punkt.name == 'B' and not momente[1].koerper.ganz)
    wahr('zweite Summe um C am Gesamtsystem', momente[2] and momente[2].punkt.name == 'C' and momente[2].koerper.ganz)
end)

fall('T1 SoSe20 A4', function()
    T.abschnitt('SoSe 20 A4: Kragarm, Gelenk, schraeger Stab, Einspannung')
    local K = { N(0, 2, { last_y = 10, last_y_str = '10' }), N(1, 2, { lager_y = true }), N(3, 2, { gelenk = true }),
                N(4, 1, { last_x = -1, last_x_str = '-1', last_y = 1, last_y_str = '1' }), N(5, 0), T.fixed(N(8, 0)) }
    local S = { B(1, 2), B(2, 3, { q = 1.5, q_str = '1.5' }), B(3, 4), B(4, 5), B(5, 6) }
    weg('T1', K, S, { { 2, 'v', 16.5, 'A_v' }, { 6, 'h', 1, 'B_h' }, { 6, 'v', -2.5, 'B_v' }, { 6, 'm', 12.5, 'M_B' } }, 2)
end)

fall('T2 SoSe24 A5', function()
    T.abschnitt('SoSe 24 A5: Gelenk, Nullstab (Zahlen)')
    local K = { T.pinned(N(0, 0)), N(0, 4), N(0, 8, { last_x = 2, last_x_str = '2' }), N(2, 4), N(2, 6, { gelenk = true }), N(2, 8),
                N(6, 8, { lager_x = true }), N(6, 0, { lager_y = true }) }
    local S = { B(1, 2), B(2, 3), B(2, 4), B(4, 5), B(5, 6), B(6, 7, { q = 1, q_str = '1' }), B(4, 8) }
    weg('T2', K, S, { { 1, 'h', 2, 'A_h' }, { 1, 'v', 4, 'A_v' }, { 8, 'v', 0, 'B_v' }, { 7, 'h', -4, 'C_h' } }, 2)
end)

fall('T3 WiSe23 A5', function()
    T.abschnitt('WiSe 23/24 A5: Dreieckslast, Einzelmoment')
    local K = { T.pinned(N(0, 6)), N(4, 6), N(8, 6, { last_m = 1, last_m_str = '1' }), N(4, 4), N(6, 4, { gelenk = true }),
                N(8, 4, { last_x = 2, last_x_str = '2' }), T.roller(N(4, 0)), T.roller(N(8, 0)) }
    local S = { B(1, 2), B(2, 3), B(2, 4), B(4, 7), B(4, 5), B(5, 6, { q_A = 1, q_A_str = '1' }), B(6, 8) }
    weg('T3', K, S, { { 1, 'h', -2, 'A_h' }, { 1, 'v', 11 / 12, 'A_v' }, { 7, 'v', -0.25, 'B_v' }, { 8, 'v', 1 / 3, 'C_v' } }, 2)
end)

fall('T4 SoSe23 A6', function()
    T.abschnitt('SoSe 23 A6: Streckenlast auf Schraegstab, Gelenk mit drei Staeben')
    local K = { N(0, 4, { lager_y = true }), N(0.5, 4, { last_y = 5, last_y_str = '5' }), N(1, 4, { gelenk = true }),
                N(1, 3, { last_x = 4, last_x_str = '4' }), N(1, 2), N(3, 2), T.pinned(N(1, 0)), T.roller(N(3, 0)) }
    local S = { B(1, 2), B(2, 3), B(3, 4), B(4, 5, { gelenk_B = true }), B(3, 6, { gy = 10, gy_str = '10', gelenk_B = true }), B(5, 6), B(5, 7), B(6, 8) }
    local w = weg('T4', K, S, { { 1, 'v', 2.5, 'A_v' }, { 7, 'h', -4, 'B_h' }, { 7, 'v', 10.642, 'B_v' }, { 8, 'v', 20.142, 'C_v' } }, 2)
    if w then
        -- wie von Hand: 2,5 + 2,5 und 2 + 2 ohne Gleichung
        local kopf = rw.statistik(w).kopf or 0
        wahr('T4: symmetrische Lasten im Kopf', kopf >= 2, kopf)
        local text = rw.alsText(w)
        wahr('T4: Kragteil A bis G1 je 5/2', text:find('V_1 = -5/2', 1, true) ~= nil)
    end
end)

fall('T5 SoSe23 A5', function()
    T.abschnitt('SoSe 23 A5: Einspannung, Stab gelenkig am Knick, projizierte Last')
    local K = { T.fixed(N(0, 6)), N(4, 3), N(8, 3, { gelenk = true }), N(8, 6), N(6, 6, { last_y = 2, last_y_str = '2' }),
                N(10, 6, { lager_x = true }), N(0, 0, { lager_y = true }) }
    local S = { B(1, 2), B(2, 3), B(7, 2, { gy = 10, gy_str = '10', gy_proj = true, gelenk_B = true }), B(3, 4), B(5, 4), B(4, 6) }
    local w = weg('T5', K, S, { { 1, 'h', -4 / 3, 'A_h' }, { 1, 'v', 22, 'A_v' }, { 1, 'm', 92, 'M_A' }, { 7, 'v', 20, 'B_v' }, { 6, 'h', 4 / 3, 'C_h' } }, 3)
    if w then
        -- Einspannmoment zuletzt, wie von Hand
        local _, vm = lagerWert(w, 1, 'm')
        wahr('T5: Einspannmoment steht am Ende', vm and vm.gesetzt == #w.schritte)
    end
end)

fall('T6 SoSe21 A4', function()
    T.abschnitt('SoSe 21 A4: Pendelstab 3:4, Trapezlast, schraege Kraft, Kragarm')
    local r = math.sqrt(0.5)
    local K = { T.pinned(N(0, 0)), N(2, 3, { last_x = -r, last_x_str = '-0.70710678', last_y = r, last_y_str = '0.70710678' }), N(4, 3), N(8, 3), T.pinned(N(8, 0)) }
    local S = { B(1, 3, { gelenk_B = true }), B(2, 3), B(3, 4, { q_A = 2, q_B = 1, q_A_str = '2', q_B_str = '1' }), B(4, 5) }
    local w = weg('T6', K, S, { { 1, 'h', 3.283, 'A_h' }, { 1, 'v', 2.462, 'A_v' }, { 5, 'h', -2.576, 'B_h' }, { 5, 'v', 4.245, 'B_v' } }, 2)
    if w then
        local p
        for _, v in ipairs(w.m.vars) do if v.art == 'pendel' then p = v end end
        wahr('T6: A-G ist Pendelstab', p ~= nil)
        if p then zahl('T6: Pendelkraft auf der Stabachse', math.abs(p.ey / p.ex), 0.75, 1e-9) end
    end
end)

fall('T7 SoSe22 A3', function()
    T.abschnitt('SoSe 22 A3: Raute, gedrehtes Lager, Axiallast, nach oben wirkende Last')
    local K = { N(0, 2, { gelenk = true, lager_y = true, winkel = -45 }), N(2, 4, { gelenk = true }), N(4, 2, { gelenk = true }), N(2, 0, { gelenk = true, lager_x = true, lager_y = true }),
                N(3.5, 2.5, { last_x = -3, last_x_str = '-3', last_y = 5, last_y_str = '5' }) }
    local r2 = math.sqrt(2)
    local S = { B(1, 2, { gy = -r2, gy_str = '-1.41421356' }), B(1, 4), B(4, 3), B(3, 5), B(5, 2), B(4, 2, { n = -4, n_str = '-4' }) }
    local w = weg('T7', K, S, { { 4, 'h', 4, 'A_h' }, { 4, 'v', 18, 'A_v' }, { 1, 'v', -r2, 'B_v' } }, 2)
    if w then
        -- Stab IX (senkrecht, nur Laengslast): H ist von Anfang an null
        local h = w.start and w.start[1]
        local hs = 0
        for _, n in ipairs(h and h.namen or {}) do if n:sub(1, 1) == 'H' then hs = hs + 1 end end
        wahr('T7: Laengsstab senkrecht, H von Anfang an null', h and h.regel == 'Nur Längslast' and h.lage == 'senkrecht' and hs == 2,
            h and (h.regel .. ' ' .. h.lage) or 'kein Hinweis')
        -- auch die Gelenkkraefte am Laengsstab: G_x ist null, wo kein Lager daran haengt
        local gs = 0
        for _, n in ipairs(h and h.namen or {}) do if n:sub(1, 3) == 'G_{' then gs = gs + 1 end end
        wahr('T7: Gelenkkraefte am Laengsstab ohne waagerechten Anteil', gs >= 1, gs)
        for _, v in ipairs(w.m.vars) do
            if v.stab == '6' then wahr('T7: Stab 6 nur senkrechte Kraft', (v.art == 'pendel' or v.art == 'gelenk') and v.ex == 0) end
        end
        -- Rautenlager B mit nur einer Kraft: heisst B
        local text = rw.alsText(w)
        wahr('T7: gedrehtes Loslager heisst A', text:find('=> A = -sqrt(2)', 1, true) ~= nil)
    end
end)

fall('T8 WiSe24 A5', function()
    T.abschnitt('WiSe 24/25 A5: geschlossener Rahmen, Einspannung, Dreieckslast, Pendelstab')
    local K = { T.pinned(N(0, 0)), N(2, 2, { gelenk = true }), N(2, 3, { last_x = 12, last_x_str = '12' }), N(2, 4), N(5, 4, { gelenk = true }), N(8, 4, { gelenk = true }),
                N(8, 2), T.fixed(N(8, 0)) }
    local S = { B(1, 2), B(2, 3), B(3, 4), B(4, 5), B(5, 6, { q_B = 6, q_B_str = '6' }), B(6, 7), B(2, 7), B(7, 8, { gelenk_A = true }) }
    weg('T8', K, S, { { 1, 'h', -0.5, 'A_h' }, { 1, 'v', -0.5, 'A_v' }, { 8, 'h', -11.5, 'B_h' }, { 8, 'v', 9.5, 'B_v' }, { 8, 'm', 23, 'M_B' } }, 5)
end)

fall('exakt', function()
    T.abschnitt('Exakte Ausdruecke: sqrt(2) und Brueche, Dezimal nur auf Wunsch')
    local r2 = math.sqrt(2)
    local K = { N(0, 2, { gelenk = true, lager_y = true, winkel = -45 }), N(2, 4, { gelenk = true }), N(4, 2, { gelenk = true }), N(2, 0, { gelenk = true, lager_x = true, lager_y = true }),
                N(3.5, 2.5, { last_x = -3, last_x_str = '-3', last_y = 5, last_y_str = '5' }) }
    local S = { B(1, 2, { gy = -r2, gy_str = '-sqrt(2)' }), B(1, 4), B(4, 3), B(3, 5), B(5, 2), B(4, 2, { n = -4, n_str = '-4' }) }
    if not T.rechne(K, S) then return end
    local w = rw.erstelle()
    local _, v = lagerWert(w, 1, 'v')
    wahr('gedrehtes Lager exakt: -sqrt(2)', v and v.sym and v.sym:gsub('%s+', '') == '-sqrt(2)', v and v.sym)
    local tex = rw.alsTex(w)
    wahr('LaTeX mit Wurzel', tex:find('\\sqrt{2}', 1) ~= nil)
    wahr('keine Dezimalzahl 1,41 im Weg', tex:find('1{,}41', 1, true) == nil)
    local w2 = rw.erstelle(nil, { dezimal = true })
    local tex2 = rw.alsTex(w2)
    wahr('Option dezimal: 1,41 statt Wurzel', tex2:find('1{,}41', 1, true) ~= nil and tex2:find('sqrt', 1, true) == nil)
    -- Bruch
    local K2 = { N(0, 0, { lager_y = true }), N(0, 2), N(2, 3, { gelenk = true, lager_x = true }), N(2, 5), N(5, 5),
                 N(5, 2, { last_x = 4, last_x_str = '4' }), N(5, 0, { lager_x = true, lager_y = true }) }
    local S2 = { B(1, 2, { gx = 8, gx_str = '8' }), B(2, 3), B(3, 4), B(4, 5), B(5, 6), B(6, 7) }
    if not T.rechne(K2, S2) then return end
    local w3 = rw.erstelle()
    local _, bh = lagerWert(w3, 3, 'h')
    wahr('B_h als Bruch: -104/3', bh and bh.sym and bh.sym:gsub('%s+', '') == '-104/3', bh and bh.sym)
end)

fall('Pendel H und V', function()
    T.abschnitt('Pendelstab: Verhaeltnis von H und V steht im Weg')
    local r = math.sqrt(0.5)
    local K = { T.pinned(N(0, 0)), N(2, 3, { last_x = -r, last_y = r }), N(4, 3), N(8, 3), T.pinned(N(8, 0)) }
    local S = { B(1, 3, { gelenk_B = true }), B(2, 3), B(3, 4, { q_A = 2, q_B = 1, q_A_str = '2', q_B_str = '1' }), B(4, 5) }
    if not T.rechne(K, S) then return end
    local w = rw.erstelle()
    local text = rw.alsText(w)
    wahr('Verhaeltnis V_1 = 3/4*H_1 bzw. G_y = 3/4*G_x', text:find('V_1 = 3/4*H_1', 1, true) ~= nil or text:find('G_{y,1} = 3/4*G_{x,1}', 1, true) ~= nil,
        text:match('Pendelstab[^\n]*'))
end)

fall('Anzahl Momentensummen', function()
    T.abschnitt('Zahl der Momentensummen: eine je belasteter Scheibe, Pendelstaebe brauchen keine')
    -- Dreigelenkrahmen: zwei Scheiben, zwei Summen
    local K = { T.pinned(N(0, 0)), N(0, 4, { last_x = 2, last_x_str = '2' }), N(2, 4, { gelenk = true }), N(4, 4, { last_y = 4, last_y_str = '4' }), T.pinned(N(4, 0)) }
    local S = { B(1, 2), B(2, 3), B(3, 4), B(4, 5) }
    local w = weg('Dreigelenkrahmen', K, S, nil, 2)
    if w then zahl('Dreigelenkrahmen: zwei Summen', rw.statistik(w).moment or 0, 2, 0) end
    -- Last nur am Gelenk: beide Scheiben sind (geknickte) Pendelstaebe, eine Summe genuegt
    local K2 = { T.pinned(N(0, 0)), N(0, 4), N(2, 4, { gelenk = true, last_y = 4, last_y_str = '4' }), N(4, 4), T.pinned(N(4, 0)) }
    local S2 = { B(1, 2), B(2, 3), B(3, 4), B(4, 5) }
    local w2 = weg('Dreigelenk, Last am Gelenk', K2, S2, nil, 1)
    if w2 then
        local n = 0
        for _, v in ipairs(w2.m.vars) do if v.art == 'pendel' then n = n + 1 end end
        zahl('zwei Pendelstaebe erkannt', n, 2, 0)
    end
end)

fall('symbolisch', function()
    T.abschnitt('Symbole: Dreigelenkrahmen mit q und F')
    local K = { N(0, 0, { lager_y = true }), N(0, 2), N(2, 3, { gelenk = true, lager_x = true }), N(2, 5), N(5, 5),
                N(5, 2, { last_x = 1, last_x_str = 'F' }), N(5, 0, { lager_x = true, lager_y = true }) }
    local S = { B(1, 2, { gx = 1, gx_str = 'q' }), B(2, 3), B(3, 4), B(4, 5), B(5, 6), B(6, 7) }
    if not T.rechne(K, S) then return end
    wahr('symbolischer Modus', symbolischer_modus)
    local w = rw.erstelle()
    if T.verbose then T.write(rw.alsText(w)) end
    wahr('Symbole: alles stimmt', #w.abweichungen == 0)
    local _, av = lagerWert(w, 1, 'v')
    wahr('A_v als Term', av and av.sym and av.sym:find('q') ~= nil, av and av.sym)
    local _, bh = lagerWert(w, 3, 'h')
    wahr('B_h enthaelt F und q', bh and bh.sym and bh.sym:find('F') ~= nil and bh.sym:find('q') ~= nil, bh and bh.sym)
    local ok, tex = pcall(rw.alsTex, w)
    wahr('LaTeX mit Symbolen', ok and not tex:find('*', 1, true), ok and tex:sub(1, 80) or tex)
end)

fall('T2 symbolisch', function()
    T.abschnitt('SoSe 24 A5 mit Symbolen q0 und l')
    local K = { T.pinned(N(0, 0)), N(0, 4), N(0, 8, { last_x = 2, last_x_str = '2*q0*l' }), N(2, 4), N(2, 6, { gelenk = true }), N(2, 8),
                N(6, 8, { lager_x = true }), N(6, 0, { lager_y = true }) }
    local S = { B(1, 2), B(2, 3), B(2, 4), B(4, 5), B(5, 6), B(6, 7, { q = 1, q_str = 'q0' }), B(4, 8) }
    if not T.rechne(K, S) then return end
    local w = rw.erstelle()
    if T.verbose then T.write(rw.alsText(w)) end
    wahr('T2 symbolisch: alles stimmt', #w.abweichungen == 0)
    local function term(j, komp, soll)
        local _, v = lagerWert(w, j, komp)
        local text = v and v.sym and v.sym:gsub('%s+', '') or '?'
        wahr('T2 symbolisch: ' .. (v and v.name or '?') .. ' = ' .. soll, text == soll, text)
    end
    term(1, 'h', '2*l*q0')
    term(1, 'v', '4*l*q0')
    term(7, 'h', '-4*l*q0')
end)

fall('Pendelstab', function()
    T.abschnitt('Geknickter Pendelstab: Kraft auf der Verbindungslinie der Gelenke')
    -- Balken A-B, oben: geknickter Stab von Gelenk G1 zu Gelenk G2 ohne Last
    local K = { T.pinned(N(0, 0)), N(2, 0), N(4, 0, { last_y = 6, last_y_str = '6' }), N(2, 2), N(6, 2, { gelenk = true }), N(4, 3), T.pinned(N(8, 4)) }
    -- 1-2-3: Balken, 3-4: Stab, 4-5: Gelenk; Pendel: 5 ueber 6 nach 7
    local S = { B(1, 2), B(2, 3), B(2, 4), B(4, 5), B(5, 6), B(6, 7) }
    local w = weg('geknickt', K, S, nil, 3, { block = true })
    if w then
        local p
        for _, v in ipairs(w.m.vars) do if v.art == 'pendel' then p = v end end
        wahr('geknickter Stab als Pendelstab erkannt', p ~= nil)
        if p then zahl('Richtung: Verbindungslinie G-Lager (2 nach rechts, 2 nach oben)', math.abs(p.ey / p.ex), 1, 1e-9) end
    end
end)

fall('Unbestimmt', function()
    T.abschnitt('Statisch unbestimmt: Grad = Anzahl uebernommener Werte')
    -- Beidseitig eingespannter Balken: 3-fach, von Hand 3 Groessen zu wenig
    local K = { T.fixed(N(0, 0)), N(2, 0, { last_y = 4, last_y_str = '4' }), T.fixed(N(4, 0)) }
    local S = { B(1, 2), B(2, 3) }
    local w = weg('eingespannt', K, S, nil, nil, { unbestimmt = true })
    if w then
        zahl('3-fach statisch unbestimmt', w.unbestimmt or 0, 3, 0)
    end
    -- Durchlauftraeger auf drei Lagern: 1-fach
    local K2 = { T.pinned(N(0, 0)), T.roller(N(4, 0)), T.roller(N(8, 0)) }
    local S2 = { B(1, 2, { q = 2, q_str = '2' }), B(2, 3, { q = 2, q_str = '2' }) }
    local w2 = weg('Durchlauftraeger', K2, S2, nil, nil, { unbestimmt = true })
    if w2 then
        zahl('1-fach statisch unbestimmt', w2.unbestimmt or 0, 1, 0)
    end
end)

fall('Bogen', function()
    T.abschnitt('Bogen mit Last')
    local K = { T.pinned(N(0, 0)), T.roller(N(6, 0)) }
    local S = { B(1, 2, { bogen_r = 4, gy = 2, gy_str = '2' }) }
    weg('Bogen', K, S, nil, 2, { block = true })
end)

fall('Fachwerk', function()
    T.abschnitt('Fachwerk: Lagerkraefte zuerst am Gesamtsystem, Knoten K, Rueckrechnung nur auf N mit der Wurzel')
    -- Seite 2 zeigt im Fachwerk den Knotenschnitt mit S, deshalb hier ohne die Namenspruefung von weg()
    fachwerkModus = true
    local K = { T.pinned(N(0, 0)), N(2, 0), T.roller(N(4, 0)), N(1, 2, { last_y = 10, last_y_str = '10' }), N(3, 2, { last_x = 4, last_x_str = '4' }) }
    for _, k in ipairs(K) do k.gelenk = true end
    local S = { B(1, 2), B(2, 3), B(1, 4), B(4, 2), B(2, 5), B(5, 3), B(4, 5) }
    if T.rechne(K, S) then
        local w = rw.erstelle(nil, {})
        wahr('kein Fehler (Fachwerke vorgesehen)', not w.fehler, w.fehler)
        if not w.fehler then
            wahr('alle Kraefte stimmen mit der FEM', #w.abweichungen == 0, w.abweichungen[1] and w.abweichungen[1].name)
            zahl('Knotengleichungen gehen auf', w.restMax, 0, 1e-6)
            -- die ersten Schritte bestimmen nur Lagerkraefte, am Gesamtsystem
            local n = 0
            for _, s in ipairs(w.schritte) do
                local nurLager = #s.neu > 0
                for _, v in ipairs(s.neu) do if v.art ~= 'lager' then nurLager = false end end
                if not nurLager then break end
                wahr('Lagerschritt am Gesamtsystem', s.koerper and s.koerper.ganz, s.regel)
                n = n + 1
            end
            zahl('alle drei Lagerkraefte vor dem ersten Knoten', n, 3)
            wahr('erster Schritt: Momentensumme um ein Lager', w.schritte[1].regel == 'moment' and w.schritte[1].punkt
                and w.schritte[1].punkt.teil and w.schritte[1].punkt.teil.art == 'lager', w.schritte[1].regel)
            local txt = rw.alsText(w)
            wahr('Knotenstuecke heissen Knoten K', txt:find('Knoten K', 1, true) ~= nil and not txt:find('Gelenk G', 1, true), txt:sub(1, 300))
            wahr('Stab statt Pendelstab (TS)', txt:find('Stab 3: V_3', 1, true) ~= nil and not txt:find('Pendelstab', 1, true))
            wahr('Ausgangslage ohne Gelenkkraefte', not txt:find('G_{', 1, true))
            wahr('Rueckrechnung ohne Q', not txt:find('Q = ', 1, true))
            local okT, tex = pcall(rw.alsTex, w)
            wahr('LaTeX laeuft', okT, not okT and tex or nil)
            if okT then wahr('Absatz Rueckrechnung auf N', tex:find('Rückrechnung auf N}', 1, true) ~= nil) end
            local nq = rw.schnittgroessen(w)
            zahl('N gegen die FEM', #(w.nqAbweichungen or {}), 0)
            local wurzel, zug, druck = false, false, false
            for _, e in ipairs(nq) do
                local z = table.concat(rw.schnittTex(w, e).zeilen, ' ')
                if z:find('\\sqrt{H_', 1, true) then wurzel = true end
                if z:find('(Zug)', 1, true) then zug = true end
                if z:find('(Druck)', 1, true) then druck = true end
                local vz = z:match('^N_{%d+} = (%-?)')
                wahr('Stab ' .. e.stab .. ': Vorzeichen wie die FEM', (vz == '-') == (e.enden[1].N < 0), z)
            end
            wahr('schraege Staebe mit der Wurzel, Zug und Druck genannt', wurzel and zug and druck)
        end
    end
    fachwerkModus = false
end)

T.ende('Rechenweg')
