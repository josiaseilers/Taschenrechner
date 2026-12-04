-- LGS-Export (ggw_a, ggw_b, ggw_x) passend zur Explosionszeichnung, Seite 2.
-- 1. Jede Unbekannte des LGS steht auf Seite 2 mit demselben Namen und derselben positiven
--    Richtung (bzw. demselben Drehsinn), und jeder Name auf Seite 2 ist eine Unbekannte des LGS.
-- 2. Die Loesung des LGS trifft die Werte der FEM-Rechnung (Seite 1): Lagerkraefte R_xi, R_eta, R_m,
--    Gelenkkraefte = Stabendkraft minus der am Stab angetragenen Knotenlasten und Lager.
-- Aufruf: luajit Emulator/tests/lgs_seite2.lua [Filter]
local T = dofile((debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ".\\") .. 'common.lua')
local node, fixed, pinned, roller = T.node, T.fixed, T.pinned, T.roller
local zahl, wahr, fall = T.zahl, T.wahr, T.fall

local gc = setmetatable({}, { __index = function(_, k)
    if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 6 end end
    if k == 'getStringHeight' then return function() return 12 end end
    return function() end
end })

-- Seite 2 zeichnen und protokollieren
local function seite2()
    E2_PROTOKOLL = {}
    ansichtsModus = 'E'; explosionPage = 2
    local ok, err = pcall(on.paint, gc)
    if not ok then T.pruef(false, 'on.paint Absturz: ' .. tostring(err):gsub('\n.*', '')) end
    local p = E2_PROTOKOLL
    E2_PROTOKOLL = nil; ansichtsModus = 'System'; explosionPage = 1
    return p or {}
end

-- Text aus dem LGS als Zahl (Brueche, Wurzeln; Symbole mit ihren Platzhalterwerten)
local function zahlVon(t)
    local v = tonumber(t)
    if v then return v end
    local r = T.ev(t)
    return type(r) == 'number' and r or nil
end

local function loeseLGS(MA, Mb)
    local M = lgs_modell
    MA, Mb = MA or M.A, Mb or M.b
    local n, m = #M.x, #MA
    if n ~= m then return nil, 'nicht quadratisch: ' .. m .. ' Gleichungen, ' .. n .. ' Unbekannte' end
    local A = {}
    for r = 1, n do
        A[r] = {}
        for c = 1, n do
            A[r][c] = zahlVon(MA[r][c]); if not A[r][c] then return nil, 'Eintrag ' .. tostring(MA[r][c]) end
        end
        A[r][n + 1] = zahlVon(Mb[r][1]); if not A[r][n + 1] then return nil, 'rechte Seite ' .. tostring(Mb[r][1]) end
    end
    for k = 1, n do
        local p, best = k, math.abs(A[k][k])
        for i = k + 1, n do if math.abs(A[i][k]) > best then p, best = i, math.abs(A[i][k]) end end
        if best < 1e-12 then return nil, 'singulaer' end
        A[k], A[p] = A[p], A[k]
        for i = k + 1, n do
            local f = A[i][k] / A[k][k]
            for j = k, n + 1 do A[i][j] = A[i][j] - f * A[k][j] end
        end
    end
    local x = {}
    for i = n, 1, -1 do
        local s = A[i][n + 1]
        for j = i + 1, n do s = s - A[i][j] * x[j] end
        x[i] = s / A[i][i]
    end
    return x
end

-- Sollwert einer Unbekannten aus der FEM-Rechnung
local function soll(q)
    local K, S = getKnoten(), getStaebe()
    if q.komp == 'S' then return -S[q.stab].s_local[1] end
    local k = K[q.knoten]
    if not q.stab then
        if q.komp == 'h' then return k.R_xi elseif q.komp == 'v' then return k.R_eta else return k.R_m end
    end
    local s = S[q.stab]
    local k1, k2 = K[s.k1], K[s.k2]
    local L = math.sqrt((k2.x - k1.x) ^ 2 + (k2.y - k1.y) ^ 2)
    local ux, uy = (k2.x - k1.x) / L, (k2.y - k1.y) / L
    -- Bogen: s_local liegt in Richtung der Tangente am jeweiligen Stabende (erstes bzw. letztes Teilstueck)
    local g = bogenGeometrie(s, 2)
    if g then ux, uy = select(3, bogenPunkt(g, (s.k1 == q.knoten) and 0 or g.alpha)) end
    local N, V, M
    if s.k1 == q.knoten then N, V, M = s.s_local[1], s.s_local[2], s.s_local[3]
    else N, V, M = s.s_local[4], s.s_local[5], s.s_local[6] end
    local Fx, Fy = N * ux - V * uy, N * uy + V * ux
    if lastStabKnoten(q.knoten) == q.stab then
        local r = math.rad(-(k.last_w or 0))
        local fx = (k.last_x or 0) * math.cos(r) - (k.last_y or 0) * math.sin(r)
        local fy = (k.last_x or 0) * math.sin(r) + (k.last_y or 0) * math.cos(r)
        local lager = k.lager_x or k.lager_y or k.lager_m or k.cx > 0 or k.cy > 0 or k.cm > 0
        Fx = Fx - fx - (lager and k.Rx_glob or 0)
        Fy = Fy - fy - (lager and k.Ry_glob or 0)
        M = M - (k.last_m or 0) - (lager and k.Rm_glob or 0)
    end
    local d = gelenkRichtung(q.knoten, q.stab)
    if q.komp == 'x' then return Fx * d elseif q.komp == 'y' then return Fy * d
    elseif q.komp == 'n' then return (Fx * ux + Fy * uy) * d
    elseif q.komp == 'q' then return (-Fx * uy + Fy * ux) * d
    else return M * d end
end

local function istUnbekannteName(n)
    return n:match('^[A-Z]_[hv]$') or n:match('^M_[A-Z]$') or n:match('^G[xynqm]_') or n:match('^S_%d')
end

-- Seiten der Ansicht L (lgs_fw_seiten): Gleichungen fortlaufend nummeriert, ein Ergebnis erst nach seiner
-- Gleichung, jede Gleichung ausgewertet, jede Unbekannte genau einmal bestimmt
local function seitenOk(M)
    local seiten = lgs_fw_seiten
    if not seiten or #seiten == 0 then return false, 'keine Seiten' end
    local nr, wert, benutzt, geschrieben = 1, {}, {}, {}
    for p, s in ipairs(seiten) do
        for _, it in ipairs(s.items) do
            if it.art == 'gl' then
                if it.nr ~= nr then return false, 'Seite ' .. p .. ': Nummer ' .. tostring(it.nr) .. ' statt ' .. nr end
                nr = nr + 1
                geschrieben[it.g] = true
            elseif it.art == 'erg' then
                local e = it.e
                if not geschrieben[e.g] then return false, 'Seite ' .. p .. ': Ergebnis vor seiner Gleichung: ' .. it.text end
                benutzt[e.g] = true
                for _, h in ipairs(e.mit or {}) do benutzt[h] = true end
                if not e.ausdruck then
                    if wert[e.v] then return false, 'doppelt bestimmt: ' .. M.namen_x[e.v] end
                    wert[e.v] = true
                end
            end
        end
    end
    for v = 1, #M.namen_x do if not wert[v] then return false, 'nicht bestimmt: ' .. M.namen_x[v] end end
    for g in pairs(geschrieben) do if not benutzt[g] then return false, 'Gleichung ohne Ergebnis: ' .. tostring(g.name) end end
    return true
end

-- System rechnen, LGS bauen, mit Seite 2 und der FEM vergleichen
local function pruefe(titel, K, S, opts, werte)
    T.abschnitt(titel)
    if not T.rechne(K, S, opts) then return end
    local ok, err = pcall(exportLGSMatrixToTI, true)
    if not ok then T.pruef(false, 'LGS-Export Absturz: ' .. tostring(err)); return end
    local M = lgs_modell
    -- Seite 2
    local prot = seite2()
    local namen = {}
    for _, u in ipairs(M.unbekannte) do
        namen[u.name] = true
        for _, e in ipairs(u.eintraege) do
            if not e.koerper.bolzen then
                local da = false
                for _, p in ipairs(prot) do
                    if p.name == u.name then
                        if e.m ~= 0 and p.m == (e.m > 0 and 1 or -1) then da = true end
                        if e.m == 0 and p.dx and math.abs(p.dx - e.fx) < 1e-6 and math.abs(p.dy - e.fy) < 1e-6 then da = true end
                    end
                end
                wahr(string.format('Seite 2 zeigt %s in LGS-Richtung (%.2f, %.2f, %d)', u.name, e.fx, e.fy, e.m), da)
            end
        end
    end
    local fremd = {}
    for _, p in ipairs(prot) do if istUnbekannteName(p.name) and not namen[p.name] then fremd[#fremd + 1] = p.name end end
    wahr('keine Namen auf Seite 2, die im LGS fehlen', #fremd == 0, table.concat(fremd, ', '))
    -- Loesung gegen FEM
    local namenListe = {}
    for _, xl in ipairs(M.x) do namenListe[#namenListe + 1] = xl[1] end
    T.info('   Unbekannte: ' .. table.concat(namenListe, ', '))
    local zugewiesen = {}
    if werte then for k, v in pairs(werte) do math.eval(k .. ':=' .. v); zugewiesen[#zugewiesen + 1] = k end end
    local x, grund = loeseLGS()
    if #zugewiesen > 0 then math.eval('DelVar ' .. table.concat(zugewiesen, ',')) end
    wahr('LGS quadratisch und loesbar', x ~= nil, grund)
    if not x then
        for _, zeile in ipairs(lgs_equations or {}) do T.write('      ' .. zeile .. '\n') end
        return
    end
    for i, u in ipairs(M.unbekannte) do
        zahl(u.name .. ' = FEM', x[i], soll(u.quelle), 1e-6)
    end
    wahr('Gegenpruefung LGS/FEM ohne Warnung', lgs_fem_warnung == nil, lgs_fem_warnung)
    -- Loesungsweg (lgs_weg): jede Unbekannte bestimmt, Werte = Loesung des LGS, jeder Einzelschritt hat
    -- genau eine neue Unbekannte, jede Gleichung des Weges (auch abgeleitete) erfuellt die Loesung
    local E = lgs_weg_ergebnis
    wahr('Loesungsweg erstellt', E ~= nil and E.werte ~= nil, table.concat(lgs_weg_zeilen or {}, ' | '))
    if E and E.werte then
        if T.verbose then for _, z in ipairs(E.zeilen) do T.write('      ' .. z .. '\n') end end
        if werte then for k, v in pairs(werte) do math.eval(k .. ':=' .. v) end end
        for i, u in ipairs(M.unbekannte) do
            zahl('lgs_weg: ' .. u.name .. ' = Loesung des LGS', zahlVon(E.werte[i] or '?'), x[i], 1e-6)
        end
        local bekannt, einzelOk, restMax = {}, true, 0
        for _, sch in ipairs(E.schritte) do
            for _, g in ipairs(sch.gl) do
                local r = 0
                for v, c in pairs(g.koef) do r = r + c * x[v] end
                for _, t in ipairs(g.teile) do r = r - t.f * (zahlVon(M.b[t.zeile][1]) or 0 / 0) end
                restMax = math.max(restMax, math.abs(r))
            end
            if #sch.gl == 1 then
                local neu = 0
                for _, v in ipairs(sch.gl[1].vars) do if not bekannt[v] then neu = neu + 1 end end
                if neu ~= 1 then einzelOk = false end
            end
            for _, v in ipairs(sch.vars) do bekannt[v] = true end
        end
        wahr('lgs_weg: jeder Einzelschritt hat genau eine neue Unbekannte', einzelOk)
        T.pruef(restMax < 1e-6, string.format('lgs_weg: alle Gleichungen des Weges erfuellt (Rest %.2g)', restMax))
        local okS, grundS = seitenOk(E.M)
        wahr('Seiten (Taste L): Nummern fortlaufend, jede Gleichung ausgewertet, jede Unbekannte genau einmal', okS, grundS)
        if werte then local n = {}; for k in pairs(werte) do n[#n + 1] = k end; math.eval('DelVar ' .. table.concat(n, ',')) end
        -- Option "LGS wie Loesungsweg": ersetztes LGS eindeutig loesbar, gleiche Loesung, Weg nur mit lgs-Nummern
        lgsAusWeg = true
        local okE, errE = pcall(exportLGSMatrixToTI, true)
        lgsAusWeg = false
        wahr('LGS wie Loesungsweg: Export ohne Absturz', okE, errE)
        local L = lgs_modell
        if okE and L.A_aus then
            if werte then for k, v in pairs(werte) do math.eval(k .. ':=' .. v) end end
            local y, grundY = loeseLGS(L.A_aus, L.b_aus)
            wahr('LGS wie Loesungsweg: eindeutig loesbar', y ~= nil, grundY)
            if y then
                local maxD = 0
                for i = 1, #x do maxD = math.max(maxD, math.abs(y[i] - x[i])) end
                T.pruef(maxD < 1e-6, string.format('LGS wie Loesungsweg: dieselbe Loesung (max. Abweichung %.2g)', maxD))
            end
            if werte then local n = {}; for k in pairs(werte) do n[#n + 1] = k end; math.eval('DelVar ' .. table.concat(n, ',')) end
            local zuGross = {}
            for _, z in ipairs(lgs_weg_zeilen or {}) do
                for nr in z:gmatch('%((%d+)%)') do if tonumber(nr) > #L.A_aus then zuGross[#zuGross + 1] = z end end
            end
            wahr('LGS wie Loesungsweg: Weg nennt nur Gleichungen aus lgs', #zuGross == 0, table.concat(zuGross, ' | '))
        elseif okE then
            -- nichts zu ersetzen: der Weg kommt mit den Gleichungen aus lgs aus
            local abgeleitet = false
            for _, sch in ipairs((lgs_weg_ergebnis or {}).schritte or {}) do
                for _, g in ipairs(sch.gl) do if not g.basis then abgeleitet = true end end
            end
            wahr('LGS wie Loesungsweg: nur ohne abgeleitete Gleichungen bleibt lgs gleich', not abgeleitet)
        end
        pcall(exportLGSMatrixToTI, true)   -- wieder der normale Zustand fuer die Aufrufer
    end
    return M
end

-- Loesungsweg eines Systems: Zeilen und Zahl der Bloecke (Schritte mit mehr als einer Gleichung)
local function weg(K, S, opts)
    if not T.rechne(K, S, opts) then return {}, 0 end
    exportLGSMatrixToTI(true)
    local bloecke = 0
    for _, sch in ipairs((lgs_weg_ergebnis or {}).schritte or {}) do if #sch.gl > 1 then bloecke = bloecke + 1 end end
    return lgs_weg_zeilen or {}, bloecke
end

fall('1 Dreigelenkrahmen', function()
    -- N1 (0|0) gelenkig, N4 (4|0) gelenkig und um 30 Grad gedreht, Gelenk N5 im Riegel
    local K = { pinned(node(0, 0)), node(0, -3), node(4, -3), pinned(node(4, 0)), node(2, -3) }
    K[4].winkel = 30
    K[5].gelenk = true
    K[2].last_x, K[2].last_y, K[2].last_w = 2, 1, 40
    K[3].last_m = 1.5
    K[5].last_y = 3
    local S = { T.bar(1, 2, { gx = 0.5, gx_str = '0.5' }), T.bar(2, 5, { q = 1, q_str = '1', q_B = 0.5, q_B_str = '0.5' }),
                T.bar(5, 3, { gy = 0.8, gy_str = '0.8', gy_proj = true, m = 0.3, m_str = '0.3' }), T.bar(3, 4, { n = 0.2, n_str = '0.2' }) }
    pruefe('Dreigelenkrahmen: gedrehtes Lager, schraege Last, Moment, alle Streckenlasten', K, S)
end)

fall('2 Gerbertraeger mit Angelenk', function()
    -- Einspannung links, Gelenk am Ende von Stab 1 (Angelenk), Stab 2 biegesteif am Knoten 2, Rolle rechts
    local K = { fixed(node(0)), node(3), roller(node(5)) }
    K[2].last_x, K[2].last_w = 2, -60     -- schraege Last genau am Gelenkknoten
    local S = { T.bar(1, 2, { q = 1, q_str = '1', gelenk_B = true }), T.bar(2, 3, { q = 2, q_str = '2' }) }
    pruefe('Gerbertraeger: Angelenk, Last am Gelenkknoten', K, S)
    -- Lager nicht an Knoten 1: Buchstaben nach getSuppLetter
    K = { node(-1), fixed(node(0)), node(3), roller(node(5)) }
    K[1].last_y = 1
    S = { T.bar(1, 2), T.bar(2, 3, { q = 1, q_str = '1', gelenk_B = true }), T.bar(3, 4, { q = 2, q_str = '2' }) }
    local M = pruefe('Kragarm vorn: Lager an Knoten 2 und 4 heissen A und B', K, S)
    if M then
        local n = {}
        for _, u in ipairs(M.unbekannte) do n[u.name] = true end
        wahr('Lager heissen A und B', n.A_h and n.A_v and n.M_A and n.B_v)
    end
end)

fall('3 Q- und N-Gelenk', function()
    local K = { fixed(node(0)), node(3), roller(node(6)) }
    local S = { T.bar(1, 2, { q = 1, q_str = '1' }), T.bar(2, 3, { q = 2, q_str = '2', q_gelenk_A = true }) }
    pruefe('Querkraftgelenk am Anfang von Stab 2', K, S)
    K = { fixed(node(0)), node(3), node(6) }
    K[3].lager_x = true
    K[3].last_x = 1
    S = { T.bar(1, 2, { q = 1, q_str = '1' }), T.bar(2, 3, { q = 2, q_str = '2', n_gelenk_A = true }) }
    pruefe('Normalkraftgelenk am Anfang von Stab 2, Lager in Stabrichtung', K, S)
end)

fall('4 Vollgelenk, beide Staebe beginnen dort', function()
    -- Dreigelenkbogen: beide Staebe laufen vom Scheitel weg (Stabanfang am Gelenk)
    local K = { node(2, -2), pinned(node(0, 0)), pinned(node(4, 0)) }
    K[1].gelenk = true
    K[1].last_x, K[1].last_y = 1, 2
    local S = { T.bar(1, 2, { q = 1, q_str = '1' }), T.bar(1, 3, { gy = 1, gy_str = '1' }) }
    pruefe('Dreigelenkbogen, Actio = Reactio am Scheitel', K, S)
end)

fall('5 Gelenk mit drei Staeben', function()
    -- Vollgelenk mit drei Staeben: je Stab eigene Gelenkkraefte plus Gelenkbolzen
    -- Stab 3 senkrecht nach oben, oben waagerecht gehalten (Lager quer zum Stab)
    local K = { node(0, -2), pinned(node(-2, 0)), pinned(node(2, 0)), node(0, -4) }
    K[4].lager_x = true
    K[1].gelenk = true
    K[1].last_x = 1
    local S = { T.bar(1, 2, { q = 1, q_str = '1' }), T.bar(1, 3, { q = 1, q_str = '1' }), T.bar(1, 4, { gx = 0.5, gx_str = '0.5' }) }
    pruefe('Vollgelenk mit drei Staeben (Gelenkbolzen)', K, S)
    -- zwei Gelenkstaebe und ein biegesteifer Rest (Stuetze eingespannt)
    K = { fixed(node(0, 0)), node(0, -3), roller(node(-3, -3)), roller(node(3, -3)) }
    K[2].last_x = 2
    S = { T.bar(1, 2), T.bar(3, 2, { q = 1, q_str = '1', gelenk_B = true }), T.bar(2, 4, { q = 2, q_str = '2', gelenk_A = true }) }
    pruefe('Zwei Angelenke an einer eingespannten Stuetze', K, S)
end)

fall('6 Fachwerk', function()
    local K = { pinned(node(0, 0)), roller(node(4, 0)), node(2, -2), node(2, 0) }
    for _, k in ipairs(K) do k.gelenk = true end
    K[2].winkel = 20
    K[3].last_x, K[3].last_w = 2, 30
    K[4].last_y = 3
    local S = { T.bar(1, 4), T.bar(4, 2), T.bar(1, 3), T.bar(3, 2), T.bar(3, 4) }
    fachwerkModus = true
    pruefe('Fachwerk: gedrehtes Lager, schraege Knotenlast', K, S)
    fachwerkModus = false
end)

fall('7 Symbolisch', function()
    local K = { pinned(node(0, 0)), node(0, -2), node(4, -2), pinned(node(4, 0)), node(2, -2) }
    K[5].gelenk = true
    K[2].last_x, K[2].last_x_str = 1, 'F'
    local S = { T.bar(1, 2), T.bar(2, 5, { q = 1, q_str = 'q' }), T.bar(5, 3), T.bar(3, 4) }
    for _, s in ipairs(S) do s.EI_str, s.EA_str = 'EI', 'EA' end
    local M = pruefe('Dreigelenkrahmen symbolisch (F, q, l)', K, S, nil, { f = 1, q = 1, l = 1 })
    if M then
        local alles = ''
        for r = 1, #M.A do alles = alles .. table.concat(M.A[r], ' ') .. ' ' .. M.b[r][1] .. ' ' end
        wahr('LGS enthaelt F, q und l', alles:find('f') ~= nil and alles:find('q') ~= nil and alles:find('l') ~= nil, alles:sub(1, 200))
    end
end)

fall('8 Dreigelenkbogen mit Bogenlasten', function()
    -- zwei Viertelkreise R = 2, Scheitelgelenk; Lasten auf den Boegen gehen als Resultierende (Kraft am
    -- Stabanfang plus Moment, verteilt wie in der FEM) in das LGS
    local K = { pinned(node(0, 0)), node(2, -2), pinned(node(4, 0)) }
    K[2].gelenk = true
    K[2].last_x = 1
    local S = { T.bar(1, 2, { bogen_r = 2, gy = 1.5, gy_str = '1.5', q = 1, q_str = '1', m = 0.5, m_str = '0.5' }),
                T.bar(2, 3, { bogen_r = 2, gx_str = 'x', gy = 2, gy_str = '2', gy_proj = true, n_A = 1, n_B = -1 }) }
    pruefe('Dreigelenkbogen: q, n-Trapez, p_X(x), p_Y (auch projiziert), m auf den Boegen', K, S)
end)

-- Lagerkraefte zuerst: Zeile "Alle Auflagerkraefte bestimmt." vorhanden, davor keine Gelenk- oder Stabkraft
local function lagerZuerst(name, z)
    local marke
    for i, t in ipairs(z) do if t == 'Alle Auflagerkraefte bestimmt.' then marke = i end end
    wahr(name .. ': Zeile "Alle Auflagerkraefte bestimmt."', marke ~= nil, table.concat(z, ' | '))
    if not marke then return end
    local frueh = {}
    for i = 1, marke - 1 do
        local v = z[i]:match('^%(%d+%)[^:]*: ([%w_]+) =')
        if v and (v:match('^G[xynqm]_') or v:match('^S_%d')) then frueh[#frueh + 1] = z[i] end
    end
    wahr(name .. ': davor nur Lagerkraefte', #frueh == 0, table.concat(frueh, ' | '))
end

fall('9 Loesungsweg', function()
    T.abschnitt('lgs_weg: Reihenfolge wie von Hand, Bloecke nur wo noetig, Gleichungen nummeriert')
    -- Dreigelenkrahmen, Lager gleich hoch: erst Gesamtsystem um A, dann alles einzeln
    local function rahmen(hB, qRechts)
        local K = { pinned(node(0, 0)), node(0, -3), node(3, -3), node(6, -3), pinned(node(6, hB)) }
        K[3].gelenk = true
        K[2].last_x = 5
        local rechts = qRechts and { q = qRechts, q_str = tostring(qRechts) } or nil
        return K, { T.bar(1, 2), T.bar(2, 3, { q = 2, q_str = '2' }), T.bar(3, 4, rechts), T.bar(4, 5) }
    end
    local z, bl = weg(rahmen(0))
    wahr('gleich hoch: erster Schritt Gesamtsystem um P1 mit nur B_v', (z[1] or ''):find('ΣM P1 Ges', 1, true) ~= nil
        and (z[1] or ''):find('B_v', 1, true) ~= nil and not (z[1] or ''):find('B_h', 1, true), z[1])
    zahl('gleich hoch: keine Bloecke', bl, 0)
    lagerZuerst('gleich hoch', z)
    -- verschieden hoch, rechte Haelfte belastet: kein Pendelstab, also ein 2er-Block
    z, bl = weg(rahmen(-1, 1))
    zahl('verschieden hoch, rechts belastet: genau ein 2er-Block', bl, 1)
    local mit = false
    for _, t in ipairs(z) do if t:find(' mit (', 1, true) then mit = true end end
    wahr('2er-Block: eine Gleichung aufgeloest, "mit (n)" eingesetzt', mit, table.concat(z, ' | '))
    -- gleich grosse Bloecke: der mit den Lagerkraeften (Momente am Ges um A und an TS 2 um G)
    local blockLager = false
    for _, t in ipairs(z) do if t:find(' mit (', 1, true) and t:find(': B_', 1, true) then blockLager = true end end
    wahr('2er-Block liefert die Lagerkraefte B_h, B_v', blockLager, table.concat(z, ' | '))
    lagerZuerst('verschieden hoch, rechts belastet', z)
    -- verschieden hoch, rechte Haelfte unbelastet: Pendelstab G-B, Momente um einen Punkt auf seiner Achse
    z, bl = weg(rahmen(-1))
    zahl('verschieden hoch, Pendelstab: keine Bloecke', bl, 0)
    wahr('Pendelstab: erster Schritt um einen Punkt auf der Pendelachse', (z[1] or ''):find('Pendel TS 2', 1, true) ~= nil, z[1])
    wahr('Pendelstab: erste Gleichung ohne B_h und B_v', not (z[1] or ''):find('B_', 1, true), z[1])
    -- Gerbertraeger: nur Einzelschritte, Gleichungen nummeriert
    local K = { pinned(node(0, 0)), roller(node(4, 0)), node(6, 0), roller(node(10, 0)) }
    K[3].gelenk = true
    local S = { T.bar(1, 2, { q = 2, q_str = '2' }), T.bar(2, 3), T.bar(3, 4, { q = 1, q_str = '1' }) }
    z, bl = weg(K, S)
    zahl('Gerbertraeger: keine Bloecke', bl, 0)
    -- seitenweise: erst das Teilsystem rechts vom Gelenk ganz (C, Gx, Gy), dann die Lager mit drei Gleichungen
    wahr('Gerbertraeger: erster Schritt liefert die Lagerkraft C', (z[2] or ''):find(': C_v =', 1, true) ~= nil, table.concat(z, ' | '))
    wahr('Gerbertraeger: jeder Schritt nennt seine Gleichung', (z[1] or ''):match('^%(%d+%)') ~= nil, z[1])
    -- Fachwerk: Lagerkraefte aus dem Gesamtsystem, dann Knoten
    fachwerkModus = true
    K = { pinned(node(0, 0)), node(2, 0), roller(node(4, 0)), node(1, -2), node(3, -2) }
    for _, k in ipairs(K) do k.gelenk = true end
    K[4].last_y = 10; K[5].last_x = 4
    S = { T.bar(1, 2), T.bar(2, 3), T.bar(1, 4), T.bar(4, 2), T.bar(2, 5), T.bar(5, 3), T.bar(4, 5) }
    z, bl = weg(K, S)
    fachwerkModus = false
    wahr('Fachwerk: zuerst das Gesamtsystem (Ges)', (z[1] or ''):find(' Ges', 1, true) ~= nil, z[1])
    zahl('Fachwerk: keine Bloecke', bl, 0)
    lagerZuerst('Fachwerk', z)
    local ritter = false
    for _, t in ipairs(z) do if t:find('K%d+%+K') then ritter = true end end
    wahr('Fachwerk: kein Ritterschnitt (keine Knotengruppen)', not ritter, table.concat(z, ' | '))
    -- Export ins CAS: lgs nummeriert, lgs_weg als Liste
    weg(rahmen(0))
    exportLGSMatrixToTI()
    local lgs, lw = tostring(T.evs('lgs')), tostring(T.evs('lgs_weg'))
    wahr('lgs: Gleichungen nummeriert', lgs:find('(1) ', 1, true) ~= nil and lgs:find('(2) ', 1, true) ~= nil, lgs:sub(1, 120))
    wahr('lgs_weg im CAS', lw:find('B_v', 1, true) ~= nil or lw:find('b_v', 1, true) ~= nil, lw:sub(1, 120))
end)

fall('10 Pendelstab: Dreigelenkrahmen verschieden hoch, auch symbolisch', function()
    local function rahmen()
        local K = { pinned(node(0, 0)), node(0, -3), node(3, -3), node(6, -3), pinned(node(6, -1)) }
        K[3].gelenk = true
        K[2].last_x = 5
        return K
    end
    pruefe('Pendelstab rechts (geknickt, unbelastet), Zahlen', rahmen(),
        { T.bar(1, 2), T.bar(2, 3, { q = 2, q_str = '2' }), T.bar(3, 4), T.bar(4, 5) })
    local K = rahmen()
    K[2].last_x_str = 'F'
    local S = { T.bar(1, 2), T.bar(2, 3, { q = 1, q_str = 'q' }), T.bar(3, 4), T.bar(4, 5) }
    for _, s in ipairs(S) do s.EI_str, s.EA_str = 'EI', 'EA' end
    pruefe('Pendelstab rechts, symbolisch (F, q, l)', K, S, nil, { f = 1, q = 1, l = 1 })
    local erst = (lgs_weg_zeilen or {})[1] or ''
    wahr('symbolisch: erste Gleichung um den Punkt auf der Pendelachse', erst:find('Pendel TS 2', 1, true) ~= nil, erst)
    wahr('symbolisch: Hebelarme mit l', erst:find('l', 1, true) ~= nil, erst)
end)

fall('11 Gegenpruefung LGS gegen FEM', function()
    T.abschnitt('Warnung, wenn die Loesung des LGS nicht zur FEM passt')
    local K = { pinned(node(0, 0)), node(0, -3), node(3, -3), node(6, -3), pinned(node(6, 0)) }
    K[3].gelenk = true
    K[2].last_x = 5
    local S = { T.bar(1, 2), T.bar(2, 3, { q = 2, q_str = '2' }), T.bar(3, 4), T.bar(4, 5) }
    if not T.rechne(K, S) then return end
    exportLGSMatrixToTI(true)
    wahr('passendes System: keine Warnung', lgs_fem_warnung == nil, lgs_fem_warnung)
    -- FEM-Ergebnis verfaelschen (wie ein Fehler im LGS-Aufbau): die Warnung nennt die Groesse
    local k1 = getKnoten()[1]
    k1.R_eta = k1.R_eta + 1
    exportLGSMatrixToTI(true)
    wahr('verfaelscht: Warnung nennt A_v', (lgs_fem_warnung or ''):find('A_v', 1, true) ~= nil, lgs_fem_warnung)
    local L = 0
    for _ in (lgs_fem_warnung or ''):gmatch('FEM') do L = L + 1 end
    wahr('verfaelscht: nur A_v betroffen', L == 2 and not (lgs_fem_warnung or ''):find('B_v', 1, true), lgs_fem_warnung)
    exportLGSMatrixToTI()
    wahr('Export-Meldung enthaelt die Warnung', (meldungText or ''):find('Achtung', 1, true) ~= nil, meldungText)
    k1.R_eta = k1.R_eta - 1
    -- nicht berechnet: keine Pruefung
    systemBerechnet = false
    exportLGSMatrixToTI(true)
    wahr('nicht berechnet: keine Warnung', lgs_fem_warnung == nil, lgs_fem_warnung)
end)

fall('12 Drei Teilsysteme: kompakte Namen, Punkte nur aus aeusseren Kraeften', function()
    -- TS 1: A-K2-G1, TS 2: G1-K4 (Rolle)-G2, TS 3: G2-K6-B (unbelastet, Pendelstab)
    local K = { pinned(node(0, 0)), node(0, -3), node(2, -3), roller(node(4, -3)), node(6, -3), node(8, -3), pinned(node(8, -1)) }
    K[3].gelenk, K[5].gelenk = true, true
    K[2].last_x = 5
    local S = { T.bar(1, 2), T.bar(2, 3), T.bar(3, 4, { q = 2, q_str = '2' }), T.bar(4, 5), T.bar(5, 6), T.bar(6, 7) }
    -- Kandidaten mitschneiden
    local alt, namen = lgsWeg.kandidaten, {}
    lgsWeg.kandidaten = function(...)
        local r = alt(...)
        for _, g in ipairs(r) do if g.name then namen[#namen + 1] = g.name end end
        return r
    end
    local M = pruefe('Drei Teilsysteme mit Pendelstab', K, S)
    lgsWeg.kandidaten = alt
    local kompakt, lang, innen = false, false, {}
    for _, n in ipairs(namen) do
        if n:find('TS 1+2', 1, true) then kompakt = true end
        if n:find('TS 1+TS', 1, true) then lang = true end
        -- Gruppe TS 1+2: Gx_1/Gy_1 sind innen und duerfen keinen Schnittpunkt benennen
        if n:find(' TS 1+2$') and n:find('S%([^)]*G[xy]_1[,)]') then innen[#innen + 1] = n end
    end
    wahr('Gruppenname kompakt (TS 1+2)', kompakt and not lang)
    -- Grenze fuer Zusammenfassungen (Obermenue Seite 3, Max. Teilgruppen)
    local function gruppenMit(grenze)
        lgsMaxGruppen = grenze
        local liste, menge = {}, {}
        lgsWeg.kandidaten = function(...)
            local r = alt(...)
            for _, g in ipairs(r) do
                local gr = g.name and g.name:match('(TS %d+%+[%d%+]+)')
                if gr and not menge[gr] then menge[gr] = true; liste[#liste + 1] = gr end
            end
            return r
        end
        exportLGSMatrixToTI(true)
        lgsWeg.kandidaten = alt
        lgsMaxGruppen = 30
        table.sort(liste)
        return liste
    end
    local g0, g1, g9 = gruppenMit(0), gruppenMit(1), gruppenMit(9)
    zahl('Max. Teilgruppen 0: keine Zusammenfassung', #g0, 0)
    wahr('Max. Teilgruppen 1: genau TS 1+2', #g1 == 1 and g1[1] == 'TS 1+2', table.concat(g1, ', '))
    wahr('Max. Teilgruppen 9: alle zusammenhaengenden (TS 1+2, TS 2+3)', #g9 == 2, table.concat(g9, ', '))
    wahr('mit Grenze 0 trotzdem ein Loesungsweg', (function() lgsMaxGruppen = 0; exportLGSMatrixToTI(true); lgsMaxGruppen = 30
        return lgs_weg_ergebnis ~= nil end)())
    wahr('TS 1+2: keine Schnittpunkte aus inneren Gelenkkraeften', #innen == 0, table.concat(innen, ' | '))
end)

fall('13 N- und Q-Gelenk am Bogenende', function()
    -- Viertelkreis A-B mit N- bzw. Q-Gelenk am Ende B, gerader Stab B-C: die Gelenkgroessen zeigen in
    -- Richtung der Tangente am Bogen (wie in der FEM), LGS und FEM stimmen ueberein
    for _, art in ipairs({ 'n_gelenk_B', 'q_gelenk_B' }) do
        local K = { pinned(node(0, 0)), node(2, -2), pinned(node(4, -2)) }
        K[2].last_y = 1
        local opt = { bogen_r = 2 }
        opt[art] = true
        pruefe('Bogen mit ' .. art .. ', gerader Stab mit q', K, { T.bar(1, 2, opt), T.bar(2, 3, { q = 1, q_str = '1' }) })
    end
    -- gerader Traeger: Last am Knoten eines Q-Gelenks gehoert zum biegesteifen Rest (wie in der FEM)
    local K = { fixed(node(0, 0)), node(2, 0), roller(node(4, 0)) }
    K[2].last_y = 1
    pruefe('Q-Gelenk am Stabende, Last am Gelenkknoten', K, { T.bar(1, 2, { q_gelenk_B = true }), T.bar(2, 3, { q = 1, q_str = '1' }) })
end)

fall('10 Knotenweg im Fachwerk (Ansicht L)', function()
    T.abschnitt('Fachwerk: Lager aus Momentensummen am Gesamtsystem, dann Knoten fuer Knoten, Seiten mit Bildern')
    local gcL = setmetatable({}, { __index = function(_, k)
        if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 5 end end
        if k == 'getStringHeight' then return function() return 12 end end
        return function() end
    end })
    local function knotenFw(K) for _, k in ipairs(K) do k.gelenk = true end; return K end
    fachwerkModus = true
    local K = knotenFw({ pinned(node(0, 0)), node(2, 0), roller(node(4, 0)), node(1, -2), node(3, -2) })
    K[4].last_y = 10; K[5].last_x = 4
    local S = { T.bar(1, 2), T.bar(2, 3), T.bar(1, 4), T.bar(4, 2), T.bar(2, 5), T.bar(5, 3), T.bar(4, 5) }
    local z, bl = weg(K, S)
    zahl('Dreiecksfachwerk: keine Bloecke', bl, 0)
    -- erst, was eine Kraftsumme am Gesamtsystem allein liefert (hier A_h aus Summe H), dann die Momentensumme um ein Lager
    wahr('erste Gleichung: Summe H am Gesamtsystem', (z[1] or ''):find('→ Ges', 1, true) ~= nil, z[1])
    local mDa = false
    for i = 2, 4 do
        if (z[i] or ''):find('ΣM P1 Ges', 1, true) or (z[i] or ''):find('ΣM P3 Ges', 1, true) then mDa = true end
    end
    wahr('danach Momentensumme am Gesamtsystem um ein Lager', mDa, table.concat(z, ' | ', 1, math.min(#z, 5)))
    local seiten = lgs_fw_seiten or {}
    zahl('Seiten: Gesamtsystem und vier Knoten', #seiten, 5)
    wahr('Seite 1 ist das Gesamtsystem', seiten[1] and #seiten[1].gruppen == 1 and #seiten[1].gruppen[1] == 5, seiten[1] and seiten[1].key)
    -- jeder Knoten hoechstens auf einer Seite (am selben Knoten weiter)
    local gesehen, doppelt = {}, nil
    for i = 2, #seiten do
        local k = seiten[i].key
        if gesehen[k] then doppelt = k end
        gesehen[k] = true
    end
    wahr('jeder Knoten auf genau einer Seite', doppelt == nil, doppelt)
    -- jede Seite hat Gleichungen und Ergebnisse, die Nummern laufen ueber alle Seiten durch
    local ok, naechste = true, 1
    for _, s in ipairs(seiten) do
        local gl, erg = 0, 0
        for _, it in ipairs(s.items) do
            if it.art == 'gl' then
                gl = gl + 1
                if it.nr ~= naechste then ok = false end
                naechste = naechste + 1
            elseif it.art == 'erg' then erg = erg + 1 end
        end
        if gl == 0 or erg == 0 then ok = false end
    end
    wahr('Seiten mit Gleichungen und Ergebnissen, Nummern fortlaufend', ok)
    -- Ansicht L: zeichnen ohne Absturz, Blaettern mit links/rechts
    ansichtsModus = 'L'; lgsSeite = 1; lgs_scroll_y = 0
    for i = 1, #seiten do
        lgsSeite = i
        local okP, err = pcall(on.paint, gcL)
        wahr('Ansicht L, Seite ' .. i .. ' zeichnen', okP, tostring(err))
    end
    lgsSeite = 1
    on.arrowKey('right'); on.arrowKey('right')
    zahl('rechts blaettert weiter', lgsSeite, 3)
    on.arrowKey('left')
    zahl('links blaettert zurueck', lgsSeite, 2)
    ansichtsModus = 'System'
    -- Raute: an jedem Lagerknoten zwei schraege Staebe, also ein 2er-Block am Knoten
    K = knotenFw({ pinned(node(0, 0)), node(2, -1), roller(node(4, 0)), node(2, 1) })
    K[2].last_y = 6
    S = { T.bar(1, 2), T.bar(2, 3), T.bar(1, 4), T.bar(4, 3), T.bar(2, 4) }
    z, bl = weg(K, S)
    zahl('Raute: genau ein 2er-Block', bl, 1)
    local quer = false
    for _, t in ipairs(z) do if t:find('quer zu', 1, true) then quer = true end end
    wahr('ohne Option keine Kraftsumme quer zu einem Stab', not quer, table.concat(z, ' | '))
    local blockEinKnoten = false
    for _, sch in ipairs(lgs_weg_ergebnis.schritte) do
        if #sch.gl == 2 then blockEinKnoten = table.concat(sch.gl[1].gruppe, ',') == table.concat(sch.gl[2].gruppe, ',') end
    end
    wahr('2er-Block aus den Gleichungen eines Knotens', blockEinKnoten)
    lgsFwQuer = true
    z, bl = weg(K, S)
    lgsFwQuer = false
    zahl('Raute mit Option: keine Bloecke', bl, 0)
    quer = false
    for _, t in ipairs(z) do if t:find('quer zu', 1, true) then quer = true end end
    wahr('mit Option: Kraftsumme quer zu einem Stab', quer, table.concat(z, ' | '))
    fachwerkModus = false
end)

fall('14 Teilsystemweg im Rahmen (Ansicht L)', function()
    T.abschnitt('Rahmen: je Teilsystem eine Seite, drei Gleichungen, spaeter ausgewertete Gleichungen mit Verweis')
    local gcL = setmetatable({}, { __index = function(_, k)
        if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 5 end end
        if k == 'getStringHeight' then return function() return 12 end end
        return function() end
    end })
    local function arten(s)
        local n = {}
        for _, it in ipairs(s.items) do n[it.art] = (n[it.art] or 0) + 1 end
        return n
    end
    local function rahmen(hB, qRechts)
        local K = { pinned(node(0, 0)), node(0, -3), node(3, -3), node(6, -3), pinned(node(6, hB)) }
        K[3].gelenk = true
        K[2].last_x = 5
        local rechts = qRechts and { q = qRechts, q_str = tostring(qRechts) } or nil
        return K, { T.bar(1, 2), T.bar(2, 3, { q = 2, q_str = '2' }), T.bar(3, 4, rechts), T.bar(4, 5) }
    end
    -- Dreigelenkrahmen, Lager gleich hoch: Gesamtsystem (B_v, A_v, Summe H spaeter), dann TS 1 (A_h, B_h aus
    -- der Summe H von Seite 1, Gx, Gy)
    local z = weg(rahmen(0))
    local seiten = lgs_fw_seiten or {}
    local M = lgs_weg_ergebnis and lgs_weg_ergebnis.M
    zahl('gleich hoch: zwei Seiten', #seiten, 2)
    if #seiten == 2 and M then
        wahr('Seite 1 ist das Gesamtsystem', lgsWeg.gruppenName(M, seiten[1].gruppe) == 'Gesamtsystem', seiten[1].key)
        zahl('Seite 1: drei Gleichungen', arten(seiten[1]).gl or 0, 3)
        zahl('Seite 2: drei Gleichungen', arten(seiten[2]).gl or 0, 3)
        zahl('Seite 1: Hinweis auf die spaetere Auswertung', arten(seiten[1]).spaeter or 0, 1)
        local verweis
        for _, it in ipairs(seiten[2].items) do if it.art == 'verweis' then verweis = it.text end end
        wahr('Seite 2: Verweis auf die Gleichung von Seite 1', verweis ~= nil and verweis:find('von Seite 1', 1, true) ~= nil, verweis)
        -- Lager zuerst: auf Seite 2 steht "Alle Auflagerkraefte bestimmt." vor der ersten Gelenkkraft
        local info, gelenk
        for i, it in ipairs(seiten[2].items) do
            if it.art == 'info' then info = info or i end
            if it.art == 'erg' and M.namen_x[it.e.v]:match('^G') then gelenk = gelenk or i end
        end
        wahr('Seite 2: Lagerkraefte vor den Gelenkkraeften', info and gelenk and info < gelenk, tostring(info) .. ' ' .. tostring(gelenk))
    end
    lagerZuerst('gleich hoch (Seiten)', z)
    -- Ansicht L: alle Seiten zeichnen, blaettern
    ansichtsModus = 'L'; lgs_scroll_y = 0
    for i = 1, #seiten do
        lgsSeite = i
        local okP, err = pcall(on.paint, gcL)
        wahr('Ansicht L, Seite ' .. i .. ' zeichnen', okP, tostring(err))
    end
    lgsSeite = 1
    on.arrowKey('right')
    zahl('rechts blaettert weiter', lgsSeite, 2)
    on.arrowKey('right')
    zahl('nicht ueber die letzte Seite hinaus', lgsSeite, 2)
    on.arrowKey('left')
    zahl('links blaettert zurueck', lgsSeite, 1)
    ansichtsModus = 'System'
    -- verschieden hoch, rechts belastet: der 2er-Block nutzt eine Gleichung der frueheren Seite (mit Verweis)
    weg(rahmen(-1, 1))
    seiten = lgs_fw_seiten or {}
    local blockVerweis = false
    for p, s in ipairs(seiten) do
        local v
        for _, it in ipairs(s.items) do
            if it.art == 'verweis' then v = it end
            if it.art == 'erg' and v and #(it.e.mit or {}) > 0 then blockVerweis = p > 1 end
        end
    end
    wahr('2er-Block mit einer Gleichung von einer frueheren Seite', blockVerweis)
    -- Gerbertraeger: TS 2 ganz (C, Gx, Gy), dann die Lager; jede Seite drei Gleichungen, alles sofort ausgewertet
    local K = { pinned(node(0, 0)), roller(node(4, 0)), node(6, 0), roller(node(10, 0)) }
    K[3].gelenk = true
    weg(K, { T.bar(1, 2, { q = 2, q_str = '2' }), T.bar(2, 3), T.bar(3, 4, { q = 1, q_str = '1' }) })
    seiten = lgs_fw_seiten or {}
    zahl('Gerbertraeger: zwei Seiten', #seiten, 2)
    local direkt = true
    for _, s in ipairs(seiten) do
        local a = arten(s)
        if (a.gl or 0) ~= 3 or a.verweis or a.spaeter then direkt = false end
    end
    wahr('Gerbertraeger: je Seite drei Gleichungen, alle sofort ausgewertet', direkt)
end)

T.ende('LGS zu Seite 2')
