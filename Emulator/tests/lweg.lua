-- Taste L bei statisch unbestimmten Systemen (Obermenue Seite 4 "L Loesungsweg"):
-- 1. Biegelinie: Seite mit System, Ansatz, Rand- und Uebergangsbedingungen, Loesungsweg, Ergebnis.
--    Die Funktionen im Ergebnis muessen die FEM treffen.
-- 2. KGV: je Stab eine Seite mit den Anteilen aus der Koppeltafel. Die Summen muessen die
--    FEM-Klaffungen treffen (keine rote Abweichung), die Ueberlagerung das Originalsystem.
-- 3. ESC bricht den Job ab, das System ist danach unveraendert.
-- 4. Formelsatz: Integralzeichen, Striche, Doppelindex, Hochzahl (2).
-- Aufruf: luajit Emulator/tests/lweg.lua [Filter]
local T = dofile((debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ".\\") .. 'common.lua')
local node, fixed, pinned, roller, ev = T.node, T.fixed, T.pinned, T.roller, T.ev
local fall, wahr, zahl = T.fall, T.wahr, T.zahl

local gc = setmetatable({}, { __index = function(_, k)
    if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 6 end end
    if k == 'getStringHeight' then return function() return 12 end end
    return function() end
end })

local meldungen = {}
zeigeMeldung = function(text, titel)
    meldungText, meldungTitel = tostring(text), titel
    meldungen[#meldungen + 1] = tostring(titel) .. ': ' .. tostring(text)
end

-- Job ueber den Timer zu Ende treiben
local function treibe()
    local n = 0
    while ladeBalken and n < 100000 do on.timer(); n = n + 1 end
    return n
end

-- Taste L im Modus m; liefert die Seiten oder nil
local function tasteL(m)
    lUnbestModus = m
    stWeg.seiten, stWeg.schluessel, stWeg.zeige = nil, nil, false
    meldungen, meldungText = {}, nil
    menuOffen, eingabeModus = false, false
    on.charIn('l')
    treibe()
    if not stWeg.zeige then
        T.pruef(false, 'kein Loesungsweg: ' .. tostring(meldungen[#meldungen] or meldungText))
        return nil
    end
    local ok, err = pcall(on.paint, gc)
    wahr('on.paint zeichnet den Weg', ok, err)
    -- alle Seiten zeichnen (Formelsatz aller Eintraege)
    for s = 1, #stWeg.seiten do
        stWeg.seite = s
        local ok2, err2 = pcall(stWeg.zeichne, gc)
        if not ok2 then T.pruef(false, 'Seite ' .. s .. ': ' .. tostring(err2)) end
    end
    stWeg.seite = 1
    return stWeg.seiten
end

local function texte(seite, art)
    local t = {}
    for _, it in ipairs(seite.items) do
        if not art or it.art == art then
            t[#t + 1] = (it.kopf and (it.kopf .. ' ') or '') .. tostring(it.text) .. (it.rechts and (' => ' .. it.rechts) or '')
        end
    end
    return t
end
local function finde(liste, muster)
    for _, t in ipairs(liste) do if t:find(muster, 1, true) then return t end end
    return nil
end
local function zeige(liste) for _, t in ipairs(liste) do T.info('   ' .. t) end end

-- Ausdruck in x an der Stelle x0 (CAS)
local function bei(expr, x0) return ev('(' .. expr:subx('(' .. x0 .. ')') .. ')') end

-- Formel in jedem gl-Eintrag lesbar (sonst stuende sie als Text da)
local function formelnLesbar(seiten)
    local schlecht = {}
    for _, s in ipairs(seiten) do
        for _, it in ipairs(s.items) do
            if it.art == 'gl' or it.art == 'verlauf' then
                if not formelSatz.lies(it.text) then schlecht[#schlecht + 1] = it.text end
                if it.rechts and not formelSatz.lies(it.rechts) then schlecht[#schlecht + 1] = it.rechts end
                if it.rechts and not formelSatz.pfeil(gc, it.kopf, it.text, it.rechts, 200) then schlecht[#schlecht + 1] = 'Pfeil: ' .. it.text end
            end
        end
    end
    wahr('alle Formeln lesbar (' .. #schlecht .. ' nicht)', #schlecht == 0, schlecht[1])
end

-- Einfeldtraeger eingespannt / Rolle mit Gleichlast: einfach statisch unbestimmt
local function einspannRolle()
    local K = { fixed(node(0, 0)), roller(node(4, 0)) }
    local S = { T.bar(1, 2, { EI = 1, EA = 100, q = 2, q_str = '2' }) }
    return K, S
end
-- Zweifeldtraeger mit Gleichlast
local function zweifeld()
    local K = { pinned(node(0, 0)), roller(node(4, 0)), roller(node(8, 0)) }
    local S = { T.bar(1, 2, { EI = 1, EA = 100, q = 1, q_str = '1' }), T.bar(2, 3, { EI = 1, EA = 100, q = 1, q_str = '1' }) }
    return K, S
end

fall('1 Biegelinie Einspannung/Rolle', function()
    T.abschnitt('Biegelinie: Rand-LGS als Loesungsweg, M gegen FEM')
    local K, S = einspannRolle()
    if not T.rechne(K, S) then return end
    local seiten = tasteL(1)
    if not seiten then return end
    wahr('eine Seite', #seiten == 1, #seiten)
    local alle = texte(seiten[1])
    zeige(alle)
    wahr('Bild oben', seiten[1].items[1].art == 'bild')
    wahr('Ansatz EI*w_1(x)', finde(alle, 'EI*w_1(x)=') ~= nil)
    wahr('Titel Randbedingungen', finde(texte(seiten[1], 'titel'), 'Randbedingungen') ~= nil)
    wahr('keine Uebergangsbedingungen (ein Stab)', finde(texte(seiten[1], 'titel'), 'Uebergangsbedingungen') == nil)
    wahr('Bedingung w_1(0)=0 gesetzt', finde(alle, 'w_1(0)=0') ~= nil)
    wahr('Loesungsweg vorhanden', finde(texte(seiten[1], 'titel'), 'Loesungsweg') ~= nil)
    formelnLesbar(seiten)
    local m = finde(alle, 'M_1(x)=')
    wahr('M_1(x) im Ergebnis', m ~= nil)
    if m then
        local expr = m:match('M_1%(x%)=(.*)$')
        local s = getStaebe()[1]
        zahl('M_1(0) = FEM', bei(expr, 0), -s.s_local[3], 1e-8)
        zahl('M_1(4) = FEM', bei(expr, 4), s.s_local[6], 1e-8)
    end
    wahr('Meldung von vorher bleibt (keine Exportbox)', meldungText == nil, meldungText)
end)

fall('2 Biegelinie Zweifeldtraeger', function()
    T.abschnitt('Biegelinie: Uebergangsbedingungen am Mittelauflager')
    local K, S = zweifeld()
    if not T.rechne(K, S) then return end
    local seiten = tasteL(1)
    if not seiten then return end
    local alle = texte(seiten[1])
    zeige(alle)
    wahr('Titel Uebergangsbedingungen', finde(texte(seiten[1], 'titel'), 'Uebergangsbedingungen') ~= nil)
    wahr('Uebergang am Knoten 2', finde(alle, ') K2:') ~= nil)
    formelnLesbar(seiten)
    wahr('kein Verweis auf simult', finde(alle, 'simult') == nil, finde(alle, 'simult'))
    wahr('Block durch Einsetzen', finde(alle, 'durch Einsetzen') ~= nil or finde(alle, 'einsetzen') ~= nil)
    wahr('aufgeloest mit eingesetzter Gleichung', finde(alle, ' mit (') ~= nil)
    wahr('zurueckeingesetzt', finde(alle, 'in (') ~= nil)
    local pfeil = finde(alle, ' => ')
    wahr('Gleichung mit einer Unbekannten: Gleichung => Ergebnis', pfeil ~= nil, pfeil)
    -- Pfeil rechts daneben bei viel Platz, darunter bei wenig
    for _, it in ipairs(seiten[1].items) do
        if it.rechts then
            local breit = formelSatz.pfeil(gc, it.kopf, it.text, it.rechts, 2000)
            local schmal = formelSatz.pfeil(gc, it.kopf, it.text, it.rechts, 60)
            wahr('Pfeil daneben bei viel Platz', breit and #breit.zeilen == 1, breit and #breit.zeilen)
            wahr('Pfeil darunter bei wenig Platz', schmal and #schmal.zeilen >= 2, schmal and #schmal.zeilen)
            break
        end
    end
    local m = finde(alle, 'M_1(x)=')
    if m then
        local s = getStaebe()[1]
        zahl('Stuetzmoment M_1(4) = FEM', bei(m:match('M_1%(x%)=(.*)$'), 4), s.s_local[6], 1e-8)
        zahl('Stuetzmoment = -q*l^2/8', bei(m:match('M_1%(x%)=(.*)$'), 4), -2, 1e-8)
    end
end)

local function kgvPruefen(name, K, S, opts, nSeiten)
    if not T.rechne(K, S, opts) then return end
    local vorher = {}
    for i, k in ipairs(getKnoten()) do vorher[i] = tostring(k.lager_x) .. tostring(k.lager_y) .. tostring(k.lager_m) end
    local seiten = tasteL(2)
    if not seiten then return end
    if nSeiten then wahr(name .. ': Seitenzahl', #seiten == nSeiten, #seiten) end
    local letzte = texte(seiten[#seiten])
    zeige(letzte)
    wahr(name .. ': Kontrolle mit der FEM stimmt', finde(letzte, 'Kontrolle: stimmt') ~= nil, finde(letzte, 'Abweichung'))
    wahr(name .. ': keine Abweichung der delta-Zahlen', finde(letzte, 'Abweichung') == nil)
    local koppel = false
    for s = 2, #seiten - 1 do
        -- integral(...)=Formel mit Werten (Produkt)=Ergebnis
        for _, t in ipairs(texte(seiten[s], 'gl')) do
            if t:find('integral(', 1, true) and t:match('%)=[^=]*%*[^=]*=[^=]+$') then koppel = true end
        end
    end
    wahr(name .. ': Koppeltafel mit eingesetzten Werten', koppel)
    formelnLesbar(seiten)
    local gleich = true
    for i, k in ipairs(getKnoten()) do
        if vorher[i] ~= tostring(k.lager_x) .. tostring(k.lager_y) .. tostring(k.lager_m) then gleich = false end
    end
    wahr(name .. ': Lager nach dem Weg unveraendert', gleich)
    wahr(name .. ': X_Werte zurueckgesetzt', #getXWerte() == 0, #getXWerte())
    -- Seite 1: System und Hauptsystem (Bindungen nur fuer das Bild geloest)
    local bilder = {}
    for _, it in ipairs(seiten[1].items) do if it.art == 'bild' then bilder[#bilder + 1] = it end end
    wahr(name .. ': Seite 1 mit zwei Bildern', #bilder == 2, #bilder)
    local h = bilder[2] and bilder[2].haupt
    wahr(name .. ': zweites Bild ist das Hauptsystem', h and #h > 0)
    if h and #h > 0 then
        local x = h[1]
        local function gesetzt()
            if x.knoten then return getKnoten()[x.knoten][x.typ] end
            local st = getStaebe()[x.stab]
            if x.typ == 'pendel_n' then return st.is_cut and true or false end
            return st[x.typ] and true or false
        end
        local vorherH, waehrend = gesetzt(), nil
        local spion = setmetatable({}, { __index = function(_, k)
            if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 6 end end
            if k == 'getStringHeight' then return function() return 12 end end
            return function() if waehrend == nil then waehrend = gesetzt() end end
        end })
        stWeg.zeichneSystem(spion, 0, 0, 300, 120, bilder[2].marken, h)
        wahr(name .. ': Bindung ' .. x.typ .. ' im Bild geloest', waehrend ~= nil and waehrend ~= vorherH, tostring(vorherH) .. '/' .. tostring(waehrend))
        wahr(name .. ': Bindung nach dem Bild wieder da', gesetzt() == vorherH)
    end
    return seiten
end

fall('3 KGV Zweifeldtraeger', function()
    T.abschnitt('KGV: Zweifeldtraeger, Koppeltafel gegen FEM')
    local K, S = zweifeld()
    local seiten = kgvPruefen('Zweifeld', K, S, nil, 4)
    if seiten then
        zeige(texte(seiten[2]))
        local x = finde(texte(seiten[#seiten]), 'X_1=')
        wahr('X_1 angegeben', x ~= nil, x)
    end
end)

fall('4 KGV Rahmen', function()
    T.abschnitt('KGV: eingespannter Rahmen mit Horizontallast (3-fach unbestimmt)')
    local K = { fixed(node(0, 4)), node(0, 0), node(4, 0), fixed(node(4, 4)) }
    K[2].last_x = 1
    local S = { T.bar(1, 2, { EI = 2, EA = 1000 }), T.bar(2, 3, { EI = 1, EA = 1000, q = 1, q_str = '1' }), T.bar(3, 4, { EI = 2, EA = 1000 }) }
    kgvPruefen('Rahmen', K, S)
end)

fall('5 KGV Fachwerk mit Pendelstab', function()
    T.abschnitt('KGV: Fachwerkfeld mit zwei Diagonalen (Pendelstab geloest)')
    local K = { pinned(node(0, 0)), roller(node(2, 0)), node(0, 2), node(2, 2) }
    for _, k in ipairs(K) do k.gelenk = true end
    K[4].last_y = 1
    local S = {}
    for i, p in ipairs({ { 1, 2 }, { 1, 3 }, { 2, 4 }, { 3, 4 }, { 1, 4 }, { 2, 3 } }) do S[i] = T.bar(p[1], p[2], { EA = 1e4, EI = 1 }) end
    kgvPruefen('Fachwerk', K, S)
end)

fall('6 Abbruch mit ESC', function()
    T.abschnitt('ESC bricht ab, System unveraendert')
    local K, S = zweifeld()
    if not T.rechne(K, S) then return end
    local uhr = 0
    local alt = timer.getMilliSecCounter
    timer.getMilliSecCounter = function() uhr = uhr + 60; return uhr end
    local vorS = {}
    for i, s in ipairs(getStaebe()) do vorS[i] = { unpack(s.s_local) } end
    lUnbestModus = 2
    stWeg.seiten, stWeg.schluessel, stWeg.zeige = nil, nil, false
    meldungen, meldungText = {}, nil
    on.charIn('l')
    wahr('Job laeuft nach dem ersten Abschnitt noch', ladeBalken ~= nil)
    if ladeBalken then
        wahr('Job ist abbrechbar', ladeBalken.abbrechbar == true)
        on.escapeKey()
        wahr('Abbruch vorgemerkt', ladeBalken.abbruch == true)
        pcall(on.paint, gc)
        on.timer()
        wahr('Job beendet', ladeBalken == nil)
    end
    timer.getMilliSecCounter = alt
    wahr('kein Weg angezeigt', not stWeg.zeige)
    wahr('Meldung Abbruch', meldungText and meldungText:find('abgebrochen') ~= nil, meldungText)
    for i, s in ipairs(getStaebe()) do
        for j = 1, 6 do zahl('Stab ' .. i .. ' s_local[' .. j .. '] wie vorher', s.s_local[j], vorS[i][j], 1e-9) end
    end
    local k = getKnoten()
    wahr('Lager wie vorher', k[1].lager_x and k[1].lager_y and k[2].lager_y and k[3].lager_y and not k[2].lager_x)
    wahr('X_Werte leer', #getXWerte() == 0)
end)

fall('7 GGW bleibt Standard', function()
    T.abschnitt('Modus GGW: kein Weg, LGS wie bisher')
    local K, S = zweifeld()
    if not T.rechne(K, S) then return end
    lUnbestModus = 0
    on.charIn('l')
    wahr('kein Job', ladeBalken == nil)
    wahr('kein Weg', not stWeg.zeige)
    lUnbestModus = 0
end)

fall('8 Formelsatz', function()
    T.abschnitt('Formelsatz: Integral, Striche, Doppelindex, (2)')
    for _, t in ipairs({ "integral(M_1*M_0,x,0,4)=4/6*(2*3+1)", "EI*w''_1(0)=0", "c_1_2=3/2", "EI*δ_12^(2)=5",
                          "δ_ik=integral(M_i*M_k/EI,x)+integral(N_i*N_k/EA,x)" }) do
        local f = formelSatz.block(gc, "(1)", t, 200)
        wahr('gesetzt: ' .. t, f ~= nil)
        if f then
            local ok, err = pcall(formelSatz.zeichne, gc, f, 0, 0)
            wahr('gezeichnet: ' .. t, ok, err)
        end
    end
    T.wahr('Name aus randbed umgesetzt', stWeg.formelName("EIw1''(x1=4)=-EIw2''(x2=0)") == "EI*w''_1(4)=-EI*w''_2(0)",
        stWeg.formelName("EIw1''(x1=4)=-EIw2''(x2=0)"))
end)

fall('9 Obermenue und Speichern', function()
    T.abschnitt('Obermenue Seite 4, Zeile 9, on.save')
    local z = OBERMENUE[4][9]
    wahr('Zeile vorhanden', z and z.text:find('Loesungsweg') ~= nil)
    lUnbestModus = 0
    z.aktion(); wahr('GGW -> Biegelinie', lUnbestModus == 1 and z.wert() == 'Biegelinie')
    z.aktion(); wahr('Biegelinie -> KGV', lUnbestModus == 2 and z.wert() == 'KGV')
    local t = on.save()
    z.aktion(); wahr('KGV -> GGW', lUnbestModus == 0)
    on.restore(t); wahr('on.restore stellt KGV her', lUnbestModus == 2)
    lUnbestModus = 0
end)

fall('10 Biegelinie auch statisch bestimmt', function()
    T.abschnitt('Biegelinie bei statisch bestimmten Systemen, KGV dort nicht')
    -- Einfeldtraeger Festlager/Rolle, q = 2, l = 4: max M = q*l^2/8 = 4
    local K = { pinned(node(0, 0)), roller(node(4, 0)) }
    local S = { T.bar(1, 2, { EI = 1, EA = 100, q = 2, q_str = '2' }) }
    if not T.rechne(K, S) then return end
    lUnbestModus = 0; on.charIn('l')   -- baut das LGS der Ansicht L
    wahr('System ist statisch bestimmt', not stWeg.unbestimmt())
    local seiten = tasteL(1)
    if seiten then
        local alle = texte(seiten[1])
        zeige(alle)
        wahr('Randbedingungen vorhanden', finde(texte(seiten[1], 'titel'), 'Randbedingungen') ~= nil)
        formelnLesbar(seiten)
        local m = finde(alle, 'M_1(x)=')
        wahr('M_1(x) im Ergebnis', m ~= nil)
        if m then
            local expr = m:match('M_1%(x%)=(.*)$')
            zahl('M_1(0) = 0', bei(expr, 0), 0, 1e-8)
            zahl('M_1(2) = q*l^2/8', bei(expr, 2), 4, 1e-8)
        end
    end
    -- Kragarm mit Einzellast am Ende ueber zwei Staebe (Uebergangsbedingungen)
    local K2 = { fixed(node(0, 0)), node(2, 0), node(4, 0) }
    K2[3].last_y = 1
    local S2 = { T.bar(1, 2, { EI = 1, EA = 100 }), T.bar(2, 3, { EI = 1, EA = 100 }) }
    if T.rechne(K2, S2) then
        local seiten2 = tasteL(1)
        if seiten2 then
            local alle = texte(seiten2[1])
            wahr('Uebergangsbedingungen am Kragarm', finde(texte(seiten2[1], 'titel'), 'Uebergangsbedingungen') ~= nil)
            local m = finde(alle, 'M_1(x)=')
            if m then
                local s = getStaebe()[1]
                zahl('Einspannmoment = FEM', bei(m:match('M_1%(x%)=(.*)$'), 0), -s.s_local[3], 1e-8)
            end
        end
    end
    -- KGV bleibt bei statisch bestimmten Systemen beim GGW-LGS
    if T.rechne(K, S) then
        lUnbestModus = 2
        stWeg.seiten, stWeg.zeige = nil, false
        on.charIn('l')
        wahr('KGV: kein Job', ladeBalken == nil)
        wahr('KGV: kein Weg', not stWeg.zeige)
    end
    lUnbestModus = 0
end)

fall('11 Biegelinie symbolisch', function()
    T.abschnitt('Biegelinie symbolisch: Bloecke durch Einsetzen mit Buchstaben')
    local function sbar(a, b) return T.bar(a, b, { EI = 1, EA = 1, EI_str = 'EI', EA_str = 'EA', q = 1, q_str = 'q' }) end
    local K = { pinned(node(0, 0)), roller(node(1, 0)), roller(node(2, 0)) }
    if not T.rechne(K, { sbar(1, 2), sbar(2, 3) }) then return end
    wahr('symbolischer Modus', symbolischer_modus == true)
    local seiten = tasteL(1)
    if not seiten then return end
    local alle = texte(seiten[1])
    zeige(alle)
    formelnLesbar(seiten)
    wahr('kein Verweis auf simult', finde(alle, 'simult') == nil)
    wahr('Block durch Einsetzen', finde(alle, ' mit (') ~= nil)
    local m = finde(alle, 'M_1(x)=')
    if m then
        math.eval('l:=2'); math.eval('q:=3')
        local v = bei(m:match('M_1%(x%)=(.*)$'), 'l')
        math.eval('DelVar l,q')
        zahl('Stuetzmoment = -q*l^2/8 (q=3, l=2)', v, -1.5, 1e-8)
    else
        wahr('M_1(x) im Ergebnis', false)
    end
end)

T.ende('Taste L bei statisch unbestimmten Systemen')
