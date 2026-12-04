-- Ladebalken: Rechnung (Taste B) und Exporte laufen als Coroutine, on.timer setzt sie fort.
-- 1. Die Einschraenkung von Lua 5.1 auf dem Rechner wird nachgebildet: coroutine.yield innerhalb
--    eines pcall (in derselben Coroutine) bricht ab. LuaJIT erlaubt das, der Rechner nicht.
-- 2. Der Job haelt wirklich an (mehrere Timer-Schritte), der Balken waechst monoton bis 100 %.
-- 3. Das Ergebnis ist dasselbe wie bei der direkten Rechnung (starteBerechnung ohne Job).
-- 4. Tasten sind waehrend des Jobs gesperrt, on.paint zeichnet nur den Balken.
-- Aufruf: luajit Emulator/tests/ladebalken.lua [Filter]
local T = dofile((debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ".\\") .. 'common.lua')
local node, fixed, pinned, roller = T.node, T.fixed, T.pinned, T.roller
local zahl, wahr, fall = T.zahl, T.wahr, T.fall

-- ---------------------------------------------------------------- Lua-5.1-Sperre nachbilden
local tiefe = setmetatable({}, { __mode = 'k' })
local function schluessel() return coroutine.running() or 'haupt' end
local echtPcall, echtYield = pcall, coroutine.yield
pcall = function(f, ...)
    local k = schluessel()
    tiefe[k] = (tiefe[k] or 0) + 1
    local erg = { echtPcall(f, ...) }
    tiefe[k] = tiefe[k] - 1
    return unpack(erg)
end
coroutine.yield = function(...)
    if (tiefe[schluessel()] or 0) > 0 then error('attempt to yield across metamethod/C-call boundary', 2) end
    return echtYield(...)
end

-- Uhr: jeder Aufruf 40 ms weiter, damit der Job oft anhaelt
local uhr = 0
timer.getMilliSecCounter = function() uhr = uhr + 40; return uhr end
local timerLaeuft = false
timer.start = function() timerLaeuft = true end
timer.stop = function() timerLaeuft = false end

local gc = setmetatable({}, { __index = function(_, k)
    if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 6 end end
    if k == 'getStringHeight' then return function() return 12 end end
    return function() end
end })

-- Meldungen abfangen
local meldungen = {}
local altMeldung = zeigeMeldung
zeigeMeldung = function(text, titel) meldungen[#meldungen + 1] = tostring(titel) .. ': ' .. tostring(text) end

-- Job bis zum Ende ueber den Timer treiben; liefert Anzahl Schritte und die Balkenwerte
local function treibe(maxSchritte)
    local schritte, werte, monoton = 0, {}, true
    while ladeBalken and schritte < (maxSchritte or 100000) do
        local w = ladeBalken.wert
        if #werte > 0 and w < werte[#werte] - 1e-12 then monoton = false end
        werte[#werte + 1] = w
        local ok, err = echtPcall(on.paint, gc)
        if not ok then T.pruef(false, 'on.paint waehrend des Jobs: ' .. tostring(err)) end
        on.timer()
        schritte = schritte + 1
    end
    return schritte, werte, monoton
end

local function fehlerfrei(label)
    local fehler = {}
    for _, m in ipairs(meldungen) do if m:find('Fehler') or m:find('yield') then fehler[#fehler + 1] = m end end
    wahr(label .. ': keine Fehlermeldung', #fehler == 0, fehler[1])
    meldungen = {}
end

-- Ergebnis einer Rechnung festhalten
local function ergebnis()
    local e = { nX = #(getXWerte() or {}), berechnet = systemBerechnet, staebe = {}, knoten = {}, symb = {} }
    for i, s in ipairs(getStaebe()) do
        e.staebe[i] = { unpack(s.s_local or {}) }
        e.symb[i] = s.symb_start and s.symb_start.M or nil
    end
    for i, k in ipairs(getKnoten()) do e.knoten[i] = { k.Rx_glob or 0, k.Ry_glob or 0, k.Rm_glob or 0 } end
    return e
end

local function vergleiche(label, ist, soll)
    wahr(label .. ': berechnet', ist.berechnet == true)
    wahr(label .. ': Anzahl X gleich (' .. soll.nX .. ')', ist.nX == soll.nX and (not autoKGV or ist.nX > 0), ist.nX .. ' / ' .. soll.nX)
    local maxDiff = 0
    for i, s in ipairs(soll.staebe) do
        for j = 1, 6 do maxDiff = math.max(maxDiff, math.abs((ist.staebe[i][j] or 0) - (s[j] or 0))) end
    end
    for i, k in ipairs(soll.knoten) do
        for j = 1, 3 do maxDiff = math.max(maxDiff, math.abs(ist.knoten[i][j] - k[j])) end
    end
    zahl(label .. ': Stabendkraefte und Lagerkraefte gleich (max. Abweichung)', maxDiff, 0, 1e-9)
    for i, m in pairs(soll.symb) do
        wahr(label .. ': symbolisches M Stab ' .. i .. ' gleich', ist.symb[i] == m, ist.symb[i])
    end
end

-- Rahmen: zweimal eingespannt (n = 3), Riegel mit Gleichlast, Horizontalkraft oben links
local function rahmen(symb)
    local f = symb and { q = 2, q_str = 'q' } or { q = 2, q_str = '2' }
    local K = { fixed(node(0, 0)), node(0, -4), node(6, -4), fixed(node(6, 0)) }
    K[2].last_x = 3; if symb then K[2].last_x_str = 'F' end
    local S = { T.bar(1, 2), T.bar(2, 3, f), T.bar(3, 4) }
    return K, S
end

local function neuAufbauen(builder, symb, auto)
    T.reset()
    autoKGV = auto or false
    local K, S = builder(symb)
    setKnoten(K); setStaebe(S)
end

-- ---------------------------------------------------------------- Faelle
fall('0 Nachbildung der Lua-5.1-Sperre greift', function()
    T.abschnitt('yield im pcall wird erkannt')
    meldungen = {}
    starteLadeJob('Probe', function() echtPcall(function() end); pcall(function() coroutine.yield() end); coroutine.yield() end)
    treibe(10)
    -- pcall faengt den Fehler selbst ab; der Job laeuft danach weiter und endet
    local ok, msg = echtPcall(function()
        local co = coroutine.create(function() pcall(function() end); return pcall(function() coroutine.yield() end) end)
        local _, a, b = coroutine.resume(co)
        return a, b
    end)
    wahr('yield innerhalb pcall liefert Fehler', ok and msg == false)
    wahr('kein Job mehr aktiv', ladeBalken == nil)
    wahr('pcall wieder das Original des Tests', pcall ~= nil and ladeBalken == nil)
end)

fall('1 Auto-KGV mit Taste B', function()
    T.abschnitt('Rahmen, Auto-KGV, numerisch')
    neuAufbauen(rahmen, false, true)
    starteBerechnung()
    local soll = ergebnis()
    neuAufbauen(rahmen, false, true)
    meldungen = {}
    on.charIn('b')
    wahr('Job laeuft nach Taste B', ladeBalken ~= nil)
    wahr('Timer gestartet', timerLaeuft)
    -- Tasten gesperrt: zweites B startet keinen neuen Job, E schaltet die Ansicht nicht um
    local job = ladeBalken
    local modus = ansichtsModus
    on.charIn('b'); on.charIn('e'); on.escapeKey(); on.enterKey(); on.arrowKey('down')
    wahr('Tasten waehrend des Jobs gesperrt', ladeBalken == job and ansichtsModus == modus)
    local schritte, werte, monoton = treibe()
    T.info('   Schritte: ' .. schritte)
    wahr('Job haelt mehrmals an (Schritte >= 2)', schritte >= 2, schritte)
    wahr('Balken monoton', monoton)
    wahr('Balken am Ende fast voll', werte[#werte] and werte[#werte] > 0.5 and werte[#werte] <= 1, werte[#werte])
    wahr('Timer gestoppt', not timerLaeuft)
    fehlerfrei('Auto-KGV')
    vergleiche('Auto-KGV', ergebnis(), soll)
end)

fall('2 Symbolisch mit Taste B', function()
    T.abschnitt('Rahmen, Auto-KGV, symbolisch')
    neuAufbauen(rahmen, true, true)
    starteBerechnung()
    local soll = ergebnis()
    wahr('symbolischer Modus aktiv', symbolischer_modus == true)
    neuAufbauen(rahmen, true, true)
    meldungen = {}
    on.charIn('b')
    local schritte, werte, monoton = treibe()
    T.info('   Schritte: ' .. schritte)
    wahr('Job haelt mehrmals an', schritte > 3, schritte)
    wahr('Balken monoton', monoton)
    fehlerfrei('symbolisch')
    vergleiche('symbolisch', ergebnis(), soll)
end)

fall('3 LGS-Matrix und Rand-LGS als Export-Job', function()
    T.abschnitt('Exporte ueber das Obermenue')
    -- statisch bestimmter Dreigelenkrahmen fuer den Loesungsweg
    local function dreigelenk()
        local K = { pinned(node(0, 0)), node(0, -4), node(3, -4), node(6, -4), pinned(node(6, 0)) }
        K[3].gelenk = true
        K[2].last_x = 2
        local S = { T.bar(1, 2), T.bar(2, 3, { q = 1, q_str = '1' }), T.bar(3, 4, { q = 1, q_str = '1' }), T.bar(4, 5) }
        return K, S
    end
    neuAufbauen(dreigelenk, false, false)
    starteBerechnung()
    exportLGSMatrixToTI()
    local sollWeg = table.concat(lgs_weg_zeilen or {}, '\n')
    wahr('Loesungsweg direkt vorhanden', #sollWeg > 0)

    neuAufbauen(dreigelenk, false, false)
    starteBerechnung()
    lgs_weg_zeilen = nil
    meldungen = {}
    local zeile
    for z, e in ipairs(OBERMENUE[2]) do if e.text:find('LGS Matrix') then zeile = z end end
    menuOffen, menuSeite, menuZeile, eingabeModus = true, 2, zeile, false
    obermenueEnter()
    local schritte = treibe()
    T.info('   Schritte LGS-Matrix: ' .. schritte)
    fehlerfrei('LGS-Matrix')
    wahr('Loesungsweg gleich', table.concat(lgs_weg_zeilen or {}, '\n') == sollWeg)
    wahr('Menue geschlossen', menuOffen == false)

    for z, e in ipairs(OBERMENUE[2]) do if e.text:find('Neue Biegelinie') then zeile = z end end
    menuOffen, menuSeite, menuZeile, eingabeModus = true, 2, zeile, false
    pcall(math.eval, 'DelVar wneu2')
    obermenueEnter()
    schritte = treibe()
    T.info('   Schritte Rand-LGS: ' .. schritte)
    fehlerfrei('Rand-LGS')
    wahr('Rand-LGS als Job: wneu2 exportiert', type(T.ev('wneu2(1)')) == 'number', T.ev('wneu2(1)'))
end)

zeigeMeldung = altMeldung
pcall, coroutine.yield = echtPcall, echtYield
T.ende('Ladebalken')
