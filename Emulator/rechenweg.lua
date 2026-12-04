-- Rechenweg zur Explosionsmethode (E-Modus, Seite 3), wie von Hand:
-- An jedem Knotenstueck gilt Summe H = 0 und Summe V = 0, ein unbelastetes Stabstueck gibt H und V
-- unveraendert weiter. Also immer eine Gleichung mit genau einer offenen Kraft suchen und die Kraefte so
-- durch das System ziehen. Geht es nicht weiter, kommt eine Kraftsumme oder eine Momentensumme an einem
-- Teilsystem oder am Gesamtsystem dazu.
--
-- Schnittmomente kommen nicht vor: Teilsysteme werden nur an Momentengelenken abgegrenzt, Momentensummen
-- dienen nur dazu, Kraefte zu bestimmen. Den Momentenverlauf liefert danach Q.
--
-- Teilsysteme lassen sich wie im LGS-Loesungsweg (lgsWeg) zusammenfassen. Die Reihenfolge der Momentensummen
-- wird gesucht: so wenige wie moeglich, unter gleich vielen die, die der Handrechnung am naechsten kommen.
--
-- Die Auswahl laeuft mit Zahlen (die Faktoren vor den Unbekannten haengen nur von der Geometrie ab), die Texte
-- entstehen danach exakt mit dem CAS (sqrt(2), Brueche, Symbole). Option dezimal: nur Zahlen mit zwei Stellen.
-- Jeder Wert wird gegen die FEM geprueft.
--
-- Zwei Ebenen wie im E-Modus: Knotenstuecke rechnen mit H und V von Seite 3, Teilsysteme mit den Gelenkkraeften
-- von Seite 2 (Freischnitt, dieselben Namen und positiven Richtungen wie dort und im LGS-Export). Ein
-- Uebergang verbindet beide: Kraft vom Knotenstueck auf das Stabstueck = Gelenkkraft auf den Stab, dazu Lager
-- und Last des Knotens, wenn sie wie auf Seite 2 an diesem Stab haengen.
--
-- Benutzt die Funktionen des geladenen Programms. Vorzeichen:
--   H, V eines Stabstuecks: Kraft auf das Knotenstueck am Anfang des Stuecks, nach rechts bzw. nach oben
--   Lager: X_h in Lagerrichtung (ungedreht nach rechts), X_v nach oben, M_X gegen den Uhrzeigersinn; hat ein
--          Lager nur eine Kraft, heisst sie wie das Lager (B)
--   Gelenkkraefte G_{x,1}, G_{y,1} (an N- und Q-Gelenken G_{n,1}, G_{q,1}): wie auf Seite 2
--   Pendelstab: auch hier H und V bzw. G_x und G_y, verknuepft ueber die Verbindungslinie seiner Gelenke
--   Momentensummen gegen den Uhrzeigersinn positiv
local R = {}

local MAX_GRUPPEN = 64
local MAX_ZUSTAENDE = 4000

-- ---------------------------------------------------------------- Zahlen und Texte
local function kurzZahl(v)
    if math.abs(v) < 5e-10 then return '0' end
    local s = string.format('%.2f', v):gsub('0+$', ''):gsub('%.$', '')
    if s == '-0' then return '0' end
    return s
end

local function casText(expr)
    local res = math.eval('string(exact(expand((' .. expr .. '))))')
    if type(res) ~= 'string' then return expr end
    if res:sub(1, 1) == '"' then res = res:sub(2, -2) end
    res = res:gsub(string.char(226, 136, 146), '-')
    return lgsWeg.schoen(res)
end

-- Taugt der exakte Text fuer die Anzeige? Sonst steht die Dezimalzahl (Lastfunktionen, krumme Werte).
local function nett(s)
    if type(s) ~= 'string' or s == '' then return false end
    if symbolischer_modus then return true end
    if s:find('%.') or s:find('%d%d%d%d%d') then return false end
    if s:gsub('sqrt', ''):find('%a') then return false end
    return true
end

-- ---------------------------------------------------------------- Modell
-- Baut Unbekannte, Knotengleichungen und Koerper auf. Ergebnis: Tabelle m
local function modell(d, opts)
    local K, St = getKnoten(), getStaebe()
    assignTeilsysteme()
    d = d or explosionsMethodeDaten()
    local m = { d = d, K = K, St = St, vars = {}, gleichungen = {}, koerper = {}, sym = not (opts and opts.dezimal), symbolisch = symbolischer_modus and true or false }
    local enden, schnitteVon = {}, {}
    for _, sn in ipairs(d.schnitte) do
        enden[sn.stueck] = enden[sn.stueck] or {}
        table.insert(enden[sn.stueck], sn)
        schnitteVon[sn.teil] = schnitteVon[sn.teil] or {}
        table.insert(schnitteVon[sn.teil], sn)
    end
    m.enden, m.schnitteVon = enden, schnitteVon
    local function scheibe(stab) return glob_ts_scheibe[stab] end
    m.scheibe = scheibe

    local function neueVar(v)
        m.vars[#m.vars + 1] = v
        v.id = #m.vars
        return v
    end

    -- Namen der Stuecke: Stabnummer, bei mehreren Stuecken mit Buchstabe (2a, 2b)
    local anzahl, lauf = {}, {}
    for _, st in ipairs(d.stuecke) do anzahl[st.stab] = (anzahl[st.stab] or 0) + 1 end
    for _, st in ipairs(d.stuecke) do
        lauf[st.stab] = (lauf[st.stab] or 0) + 1
        st.kurz = (anzahl[st.stab] > 1) and (st.stab .. string.char(96 + lauf[st.stab])) or tostring(st.stab)
    end
    -- Namen der Knotenstuecke
    local nRes = 0
    for _, t in ipairs(d.teile) do
        if t.art == 'lager' then t.kurz = t.name
        elseif t.art == 'gelenk' then t.kurz = fachwerkModus and ('K' .. t.idx) or ('G' .. getHingeNumber(t.idx))
        elseif t.art == 'resultierende' then nRes = nRes + 1; t.kurz = 'R' .. nRes
        else t.kurz = 'K' .. t.idx end
    end

    -- Lagerunbekannte
    for _, t in ipairs(d.teile) do
        if t.art == 'lager' then
            local k = K[t.idx]
            t.vars = {}
            local l1, l2 = t.lager[1], t.lager[2]
            if l1.haelt then
                local r = l1.fx * l1.ax + l1.fy * l1.ay
                t.vars[#t.vars + 1] = neueVar({ art = 'lager', komp = 'h', name = t.name .. '_h', teil = t, cx = l1.ax, cy = -l1.ay, soll = r })
            end
            if l2.haelt then
                local r = l2.fx * l2.ax + l2.fy * l2.ay
                t.vars[#t.vars + 1] = neueVar({ art = 'lager', komp = 'v', name = t.name .. '_v', teil = t, cx = -l2.ax, cy = l2.ay, soll = -r })
            end
            if k.lager_m or (k.cm or 0) > 0 then
                t.mVar = neueVar({ art = 'lager', komp = 'm', name = 'M_' .. t.name, teil = t, soll = t.lagerMoment or 0, istMoment = true })
            end
            -- nur eine Lagerkraft (Loslager, auch gedreht): sie heisst wie das Lager
            if #t.vars == 1 and not t.mVar then t.vars[1].name = t.name end
        end
    end

    -- Pendelstaebe: Scheibe ohne Last, Kette von genau zwei Gelenkanschluessen, auch geknickt. Die Kraft liegt
    -- auf der Verbindungslinie der Gelenke, H und V stehen also in festem Verhaeltnis. Intern genuegt dafuer eine
    -- Unbekannte p mit H = p * ex und V = p * ey (ex = 1, ey = Steigung; senkrechte Linie: ex = 0, ey = 1).
    local function richtung(dx, dy)
        if math.abs(dx) < 1e-9 then return 0, 1 end
        if math.abs(dy) < 1e-9 then return 1, 0 end
        return 1, dy / dx
    end
    local function index(nr) nr = tostring(nr); return (#nr > 1) and ('{' .. nr .. '}') or nr end
    local function amGelenk(sn)
        return K[sn.teil.idx] and (K[sn.teil.idx].gelenk or sn.gelenk == 'M')
    end
    -- Ende eines Stabes ohne Moment: Gelenk, oder gelenkiges Lager, an dem nur dieser Stab haengt
    local function gelenkigesEnde(sn)
        if amGelenk(sn) then return true end
        local t = sn.teil
        return t.art == 'lager' and not t.mVar and #schnitteVon[t] == 1
    end
    local stueckeVon, belastet = {}, {}
    for _, st in ipairs(d.stuecke) do
        local sc = scheibe(st.stab)
        stueckeVon[sc] = stueckeVon[sc] or {}
        table.insert(stueckeVon[sc], st)
        if st.last then belastet[sc] = true end
    end
    for _, t in ipairs(d.teile) do
        if t.art == 'resultierende' then belastet[scheibe(t.stab)] = true end
    end
    for i in pairs(d.stabMoment) do belastet[scheibe(i)] = true end
    -- Scheiben in fester Reihenfolge (pairs waere bei jedem Lauf anders: Namen und Vorzeichen der Pendelstaebe)
    local scheibenFolge = {}
    for sc in pairs(stueckeVon) do scheibenFolge[#scheibenFolge + 1] = sc end
    table.sort(scheibenFolge)

    -- Scheibe aus einem geraden Stab oder mehreren Staeben auf einer Linie (Knoten dazwischen nur mit Last, ohne
    -- Lager, Gelenk oder weiteren Stab). Liefert Enden, Richtung (y unten), Lasten im Inneren oder nil
    local function geradeKette(liste)
        local jeTeil, staebe = {}, {}
        for _, st in ipairs(liste) do
            if st.punkte or st.last or d.stabMoment[st.stab] then return nil end
            staebe[st.stab] = true
            for _, sn in ipairs(enden[st] or {}) do
                jeTeil[sn.teil] = jeTeil[sn.teil] or {}
                table.insert(jeTeil[sn.teil], sn)
            end
        end
        local endSchnitte, innen = {}, {}
        for tt, sns in pairs(jeTeil) do
            if tt.art == 'resultierende' then innen[#innen + 1] = tt
            elseif #sns == 1 then endSchnitte[#endSchnitte + 1] = sns[1]
            elseif #sns == 2 and #schnitteVon[tt] == 2 and tt.art ~= 'lager' and not tt.moment and not amGelenk(sns[1]) and not amGelenk(sns[2]) then
                innen[#innen + 1] = tt
            else return nil end
        end
        if #endSchnitte ~= 2 then return nil end
        local snA, snB = endSchnitte[1], endSchnitte[2]
        if snA.teil.idx > snB.teil.idx then snA, snB = snB, snA end
        local A, Bt = snA.teil, snB.teil
        local L = math.sqrt((Bt.x - A.x) ^ 2 + (Bt.y - A.y) ^ 2)
        if L < 1e-12 then return nil end
        local ux, uy = (Bt.x - A.x) / L, (Bt.y - A.y) / L
        for tt in pairs(jeTeil) do
            if math.abs((tt.x - A.x) * uy - (tt.y - A.y) * ux) > 1e-7 * L then return nil end
        end
        local lasten = {}
        for _, tt in ipairs(innen) do if tt.last then lasten[#lasten + 1] = tt end end
        table.sort(lasten, function(a, b) return (a.x - A.x) * ux + (a.y - A.y) * uy < (b.x - A.x) * ux + (b.y - A.y) * uy end)
        local nummern = {}
        for s in pairs(staebe) do nummern[#nummern + 1] = s end
        table.sort(nummern)
        return { stab = nummern[1], name = table.concat(nummern, ' und '), k1 = { x = A.x, y = A.y }, L = L, ux = ux, uy = uy,
                 snA = snA, snB = snB, lasten = lasten }
    end

    -- Kopfrechnung: Stab mit Gelenken an beiden Enden, der nur in Laengsrichtung belastet ist. Er hat keine
    -- Querkraft, jedes Stueck traegt nur eine Kraft in Stabrichtung (waagerecht bzw. senkrecht: die andere
    -- Komponente ist von Anfang an null).
    for _, sc in ipairs(scheibenFolge) do
        local liste = stueckeVon[sc]
        local e = geradeKette(liste)
        if e and #e.lasten > 0 and gelenkigesEnde(e.snA) and gelenkigesEnde(e.snB) then
            local laengs = true
            for _, tt in ipairs(e.lasten) do
                if math.abs(tt.last.fx * e.uy - tt.last.fy * e.ux) > 1e-9 * math.max(1, tt.last.wert) then laengs = false end
            end
            if laengs then
                local ex, ey = richtung(e.ux, -e.uy)
                for _, st in ipairs(liste) do
                    local nr = index(st.kurz)
                    local v = neueVar({ art = 'pendel', komp = 's', name = (ex ~= 0) and ('H_' .. nr) or ('V_' .. nr),
                                        nameH = 'H_' .. nr, nameV = 'V_' .. nr, ex = ex, ey = ey, stab = e.name, ts = sc,
                                        regelName = 'Nur Längslast' })
                    st.pendel = { var = v, f = 1, ex = ex, ey = ey }
                    local sa = enden[st][1]
                    v.soll = (ex ~= 0) and (-sa.fx / ex) or (sa.fy / ey)
                end
            end
        end
    end

    for _, sc in ipairs(scheibenFolge) do
        local liste = stueckeVon[sc]
        if not belastet[sc] then
            local enden2, tauglich = {}, true
            local jeTeil = {}
            for _, st in ipairs(liste) do
                for _, sn in ipairs(enden[st] or {}) do
                    if sn.gelenk == 'N' or sn.gelenk == 'Q' then tauglich = false end
                    jeTeil[sn.teil] = jeTeil[sn.teil] or {}
                    table.insert(jeTeil[sn.teil], sn)
                end
            end
            for t, sns in pairs(jeTeil) do
                if #sns == 1 and gelenkigesEnde(sns[1]) then enden2[#enden2 + 1] = { t = t, sn = sns[1] }
                elseif #sns == 2 and not amGelenk(sns[1]) and not amGelenk(sns[2]) and not t.last and not t.moment and t.art ~= 'lager'
                    and #(schnitteVon[t]) == 2 then
                    -- Knick im Inneren der Kette
                else tauglich = false end
            end
            if tauglich and #enden2 == 2 then
                table.sort(enden2, function(x, y) return (x.t.idx or 0) < (y.t.idx or 0) end)
                local a, b = enden2[1], enden2[2]
                local dx, dy = b.t.x - a.t.x, -(b.t.y - a.t.y)
                if math.sqrt(dx * dx + dy * dy) > 1e-12 then
                    local ex, ey = richtung(dx, dy)
                    local nr = index(a.sn.stueck.kurz)
                    local v = neueVar({ art = 'pendel', komp = 's', name = (ex ~= 0) and ('H_' .. nr) or ('V_' .. nr),
                                        nameH = 'H_' .. nr, nameV = 'V_' .. nr, ex = ex, ey = ey, stab = a.sn.stueck.stab, ts = sc,
                                        regelName = fachwerkModus and ('Stab ' .. a.sn.stueck.stab) or 'Pendelstab' })
                    -- Kette von a nach b ablaufen: am hinteren Knotenstueck wirkt +p*(ex, ey)
                    local sn, t = a.sn, a.t
                    local schritte = 0
                    while sn and schritte <= #liste do
                        schritte = schritte + 1
                        local st = sn.stueck
                        local e = enden[st]
                        st.pendel = { var = v, f = (e[1] == sn) and 1 or -1, ex = ex, ey = ey }
                        local weiter = (e[1] == sn) and e[2] or e[1]
                        t = weiter.teil
                        sn = nil
                        for _, n in ipairs(jeTeil[t] or {}) do if n ~= weiter then sn = n end end
                    end
                    local st1 = a.sn.stueck
                    local sa = enden[st1][1]
                    local f = st1.pendel.f
                    v.soll = (ex ~= 0) and (-sa.fx * f / ex) or (sa.fy * f / ey)
                end
            end
        end
    end

    -- N- und Q-Gelenk am unbelasteten Stueck: nur eine Kraftrichtung, also ebenfalls festes Verhaeltnis
    for _, st in ipairs(d.stuecke) do
        if not st.pendel and not st.last then
            for _, sn in ipairs(enden[st] or {}) do
                if sn.gelenk == 'Q' or sn.gelenk == 'N' then
                    local tx, ty = sn.dx, -sn.dy
                    local rx, ry = tx, ty
                    if sn.gelenk == 'N' then rx, ry = -ty, tx end
                    local ex, ey = richtung(rx, ry)
                    local nr = index(st.kurz)
                    local v = neueVar({ art = 'pendel', komp = 's', name = (ex ~= 0) and ('H_' .. nr) or ('V_' .. nr),
                                        nameH = 'H_' .. nr, nameV = 'V_' .. nr, ex = ex, ey = ey, stab = st.stab, gelenkart = sn.gelenk,
                                        ts = scheibe(st.stab), regelName = sn.gelenk .. '-Gelenk' })
                    st.pendel = { var = v, f = 1, ex = ex, ey = ey }
                    local sa = enden[st][1]
                    v.soll = (ex ~= 0) and (-sa.fx / ex) or (sa.fy / ey)
                    break
                end
            end
        end
    end

    -- Stabstuecke: H und V
    for _, st in ipairs(d.stuecke) do
        if not st.pendel and enden[st] then
            local sa = enden[st][1]
            local nr = st.kurz
            local kl = (#nr > 1) and ('{' .. nr .. '}') or nr
            st.H = neueVar({ art = 'stueck', komp = 'H', name = 'H_' .. kl, stueck = st, soll = -sa.fx })
            st.V = neueVar({ art = 'stueck', komp = 'V', name = 'V_' .. kl, stueck = st, soll = sa.fy })
        end
    end

    -- Symbolische Texte der Lasten
    local function lastTexte(t)
        if not m.sym then return nil, nil end
        if t.art == 'resultierende' then
            local s = St[t.stab]
            local k1, k2 = K[s.k1], K[s.k2]
            local L = math.sqrt((k2.x - k1.x) ^ 2 + (k2.y - k1.y) ^ 2)
            local tx, ty = {}, {}
            for _, a in ipairs(t.last.arten or {}) do
                local rs
                if a.art == 'q' or a.art == 'n' then
                    rs = processDistLoad_PvV(L, L, s[a.art .. '_str'], s[a.art .. '_A_str'], s[a.art .. '_B_str'], nil, nil, 0, 0, 'q')
                else
                    local Leff = s[a.art .. '_proj'] and ((a.art == 'gx') and math.abs(k2.y - k1.y) or math.abs(k2.x - k1.x)) or L
                    rs = processDistLoad_PvV(L, Leff, s[a.art .. '_str'], nil, nil, nil, nil, 0, 0, 'g')
                end
                rs = rs or pvvLaenge(a.R, 0)
                if math.abs(a.cx) > 1e-12 then tx[#tx + 1] = pvvLaenge(a.cx, 0) .. '*(' .. rs .. ')' end
                if math.abs(a.cy) > 1e-12 then ty[#ty + 1] = pvvLaenge(-a.cy, 0) .. '*(' .. rs .. ')' end
            end
            return (#tx > 0) and casText(table.concat(tx, '+')) or nil, (#ty > 0) and casText(table.concat(ty, '+')) or nil
        end
        local k = K[t.idx]
        local function txt(z, s)
            if math.abs(z or 0) < 1e-12 then return nil end
            -- Zahl als Text: ueber den Wert (0.7071 wird sqrt(2)/2), sonst der eingegebene Ausdruck
            if not s or s == '' or tonumber(s) then return pvvLaenge(z, 0) end
            return '(' .. s .. ')'
        end
        local sx, sy = txt(k.last_x, k.last_x_str), txt(k.last_y, k.last_y_str)
        local w = k.last_w or 0
        if w == 0 then return sx and casText(sx) or nil, sy and casText('-' .. sy) or nil end
        local r = math.rad(-w)
        local c, s = pvvLaenge(math.cos(r), 0), pvvLaenge(math.sin(r), 0)
        local fx, fy = {}, {}
        if sx then fx[#fx + 1] = c .. '*' .. sx; fy[#fy + 1] = '-' .. s .. '*' .. sx end
        if sy then fx[#fx + 1] = '-' .. s .. '*' .. sy; fy[#fy + 1] = '-' .. c .. '*' .. sy end
        return casText(table.concat(fx, '+')), casText(table.concat(fy, '+'))
    end
    local function momentText(t)
        if not m.sym then return nil end
        local k = K[t.idx]
        return (k.last_m_str and k.last_m_str ~= '' and not tonumber(k.last_m_str)) and ('(' .. k.last_m_str .. ')') or nil
    end

    -- Kraftkomponenten am Schnitt sn. f = 1: Kraft auf das Knotenstueck, f = -1: Kraft auf das Stabstueck
    local function schnittKraft(sn, f)
        local st = sn.stueck
        local istA = enden[st][1] == sn
        local s = (istA and 1 or -1) * f
        local out = {}
        if st.pendel then
            local p = st.pendel
            out[1] = { v = p.var, cx = s * p.f * p.ex, cy = s * p.f * p.ey }
        else
            out[1] = { v = st.H, cx = s, cy = 0 }
            out[2] = { v = st.V, cx = 0, cy = s }
            if not istA and st.last then
                out[3] = { w = st.last.fx, cx = f, cy = 0, name = 'R_x' }
                out[4] = { w = -st.last.fy, cx = 0, cy = f, name = 'R_y' }
            end
        end
        return out
    end
    m.schnittKraft = schnittKraft

    -- Eingepraegte Last und Lagerkraefte an einem Knotenstueck als Kraftkomponenten
    local function teilKraefte(t)
        local out = {}
        if t.last then
            local sx, sy = lastTexte(t)
            t.symX, t.symY = sx, sy
            if math.abs(t.last.fx) > 1e-12 then out[#out + 1] = { w = t.last.fx, cx = 1, cy = 0, sym = sx, last = true } end
            if math.abs(t.last.fy) > 1e-12 then out[#out + 1] = { w = -t.last.fy, cx = 0, cy = 1, sym = sy, last = true } end
        end
        for _, v in ipairs(t.vars or {}) do out[#out + 1] = { v = v, cx = v.cx, cy = v.cy } end
        return out
    end
    m.teilKraefte = teilKraefte

    local function term(c, k, potenz)
        return { c = c, v = k.v, w = k.w, sym = k.sym, name = k.name, pot = potenz or 0 }
    end
    m.term = term

    -- Gelenkkraefte wie auf Seite 2: an jedem Knoten, an dem mindestens zwei Teilsysteme zusammenkommen, dieselben
    -- Groessen wie dort und im LGS-Export (Gx/Gy, an N- und Q-Gelenken Gn/Gq), positiv in der Richtung von Seite 2
    -- (gelenkRichtung). Ein Satz gehoert zu einem Stab (Eigentuemer): bei zwei Teilsystemen zum ersten Stab mit
    -- Gelenk, sonst jeder Stab mit Gelenk seinen eigenen (Anhang s und Nummer des Teilsystems). Auf der Gegenseite
    -- (anderer Stab, biegesteifer Rest oder Bolzen) wirkt er umgekehrt. Lager und Lasten des Knotens haengen wie
    -- auf Seite 2 am Stab lastStabKnoten.
    m.saetze, m.uebergaenge, m.saetzeAn = {}, {}, {}
    local function freigabe(kn, j)
        local s = St[j]
        local amA = (s.k1 == kn)
        local rm = K[kn].gelenk or (amA and s.gelenk_A) or ((not amA) and s.gelenk_B)
        local rn = (amA and s.n_gelenk_A) or ((not amA) and s.n_gelenk_B)
        local rq = (amA and s.q_gelenk_A) or ((not amA) and s.q_gelenk_B)
        return rm and true or false, rn and true or false, rq and true or false
    end
    local function schnittAn(t, j)
        for _, sn in ipairs(schnitteVon[t] or {}) do if sn.stueck.stab == j then return sn end end
    end
    -- Terme { c, v } bzw. { c, w, sym } in x oder y (y oben): Kraft vom Knotenstueck auf das Stabstueck am Schnitt
    local function formSchnitt(sn, achse)
        local l = {}
        for _, c in ipairs(schnittKraft(sn, -1)) do
            local f = (achse == 'x') and c.cx or c.cy
            if math.abs(f) > 1e-12 then l[#l + 1] = { c = f, v = c.v, w = c.w, sym = c.sym } end
        end
        return l
    end
    -- Lager und Last des Knotenstuecks
    local function formKnoten(t, achse)
        local l = {}
        for _, c in ipairs(teilKraefte(t)) do
            local f = (achse == 'x') and c.cx or c.cy
            if math.abs(f) > 1e-12 then l[#l + 1] = { c = f, v = c.v, w = c.w, sym = c.sym } end
        end
        return l
    end
    m.formKnoten = formKnoten
    for _, t in ipairs(d.teile) do
        local kn = t.idx
        if t.art ~= 'resultierende' and K[kn] then
            local info = gelenkKnoten(kn)
            if info.numTS > 1 then
                local nr = getHingeNumber(kn)
                local rest = (#info.R > 0) and scheibe(info.R[1]) or nil
                local lsStab = lastStabKnoten(kn)
                local hatLast = #formKnoten(t, 'x') + #formKnoten(t, 'y') > 0
                local liste = {}
                local function satz(j, suffix, partner)
                    local sn = schnittAn(t, j)
                    if not sn then return end
                    local rm, rn, rq = freigabe(kn, j)
                    local g = { teil = t, knoten = kn, nr = nr, stab = j, d = gelenkRichtung(kn, j, info), sn = sn, scheibe = scheibe(j),
                                partner = partner, ls = (lsStab == j), mitMoment = not rm, komps = {} }
                    local kennung = nr .. suffix
                    local function gname(a) return 'G_{' .. a .. ',' .. kennung .. '}' end
                    local pe = sn.stueck.pendel
                    if rm and not rn and not rq then
                        -- Seite 2: am Stabanfang (d = -1) G_x nach links und G_y nach oben, am Stabende umgekehrt; die
                        -- Kraft auf den Stab ist also (d * G_x, -d * G_y) mit y nach oben. Auch am Pendelstab sind G_x und
                        -- G_y zwei eigene Unbekannte: Das Verhaeltnis der beiden steckt in der Momentensumme des Pendelstabs
                        -- selbst, deshalb steht es nur auf Seite 3 (V = k * H). Nur die Querkomponente eines waagerechten
                        -- bzw. senkrechten Pendelstabs ist von Anfang an null, wenn kein Lager und keine Last daran haengt.
                        local gx = neueVar({ art = 'gelenk', komp = 'x', name = gname('x'), satz = g })
                        local gy = neueVar({ art = 'gelenk', komp = 'y', name = gname('y'), satz = g })
                        g.komps[1] = { achse = 'x', v = gx, rx = g.d, ry = 0, name = gx.name }
                        g.komps[2] = { achse = 'y', v = gy, rx = 0, ry = -g.d, name = gy.name }
                        if pe and not (g.ls and hatLast) then
                            local null = (math.abs(pe.ex) < 1e-12 and gx) or (math.abs(pe.ey) < 1e-12 and gy) or nil
                            if null then null.nullStart = { regelName = pe.var.regelName, stab = pe.var.stab, ts = pe.var.ts } end
                        end
                    elseif g.ls and hatLast then
                        -- Lager und Last an einem Stab mit N- oder Q-Gelenk passen nicht in dessen Komponenten: Teilsysteme,
                        -- die hier enden, rechnen nicht mit (Knoten und Gesamtsystem schon)
                        g.unpassend = true
                    else
                        -- N- bzw. Q-Gelenk: Laengs- und Querkomponente, Stabrichtung vom Anfang zum Ende (y oben)
                        local tx, ty = sn.dx, -sn.dy
                        if St[j].k1 ~= kn then tx, ty = -tx, -ty end
                        if not rn then
                            local v = neueVar({ art = 'gelenk', komp = 'n', name = gname('n'), satz = g })
                            g.komps[#g.komps + 1] = { achse = 'n', v = v, rx = g.d * tx, ry = g.d * ty, name = v.name }
                        end
                        if not rq then
                            local v = neueVar({ art = 'gelenk', komp = 'q', name = gname('q'), satz = g })
                            g.komps[#g.komps + 1] = { achse = 'q', v = v, rx = g.d * ty, ry = -g.d * tx, name = v.name }
                        end
                    end
                    liste[#liste + 1] = g
                    m.saetze[#m.saetze + 1] = g
                end
                if info.numTS == 2 then
                    local partner = rest and { art = 'rest', scheibe = rest } or { art = 'stab', stab = info.H[2], scheibe = scheibe(info.H[2]) }
                    satz(info.r1, '', partner)
                else
                    local alle = {}
                    for _, j in ipairs(info.H) do alle[#alle + 1] = scheibe(j) end
                    for _, j in ipairs(info.H) do
                        satz(j, 's' .. (scheibe(j) or j), rest and { art = 'rest', scheibe = rest } or { art = 'bolzen', alle = alle })
                    end
                end
                m.saetzeAn[t] = liste
            end
        end
    end

    -- Uebergang Seite 2 -> Seite 3 (je Richtung eine Gleichung):
    --   Kraft des Gelenks auf den Stab + Lager und Last (wenn am Stab) - Kraft vom Knotenstueck auf das Stabstueck = 0
    -- Bei zwei Teilsystemen ohne biegesteifen Rest gilt dasselbe auf der Gegenseite mit umgekehrter Gelenkkraft. Zur
    -- Anzeige stehen die Groessen so da, wie sie heissen: G_x, H_2, A_h ...
    local function kraftForm(g, achse, vz)
        local l, anz = {}, {}
        for _, c in ipairs(g.komps) do
            local r = vz * ((achse == 'x') and c.rx or c.ry)
            if math.abs(r) > 1e-12 then
                l[#l + 1] = { c = r, v = c.v }
                anz[#anz + 1] = { k = r, komp = c }
            end
        end
        return l, anz
    end
    -- Anzeige der Schnittkraft: H und V des Stuecks bzw. des Pendelstabs (beim Pendelstab dessen Komponente)
    local function schnittAnzeige(sn, achse, vz)
        local anz = {}
        for _, tm in ipairs(formSchnitt(sn, achse)) do
            if tm.v and tm.v.art == 'pendel' then
                local e = (achse == 'x') and tm.v.ex or tm.v.ey
                anz[#anz + 1] = { k = vz * tm.c / e, pk = tm.v, achse = achse }
            elseif tm.v then anz[#anz + 1] = { k = vz * tm.c, v = tm.v }
            else anz[#anz + 1] = { k = vz * tm.c, w = tm.w, sym = tm.sym } end
        end
        return anz
    end
    local function knotenAnzeige(t, achse)
        local anz = {}
        for _, tm in ipairs(formKnoten(t, achse)) do
            if tm.v then anz[#anz + 1] = { k = tm.c, v = tm.v } else anz[#anz + 1] = { k = tm.c, w = tm.w, sym = tm.sym } end
        end
        return anz
    end
    local function uebergang(g, seite, achse, terme, anzeige)
        m.uebergaenge[#m.uebergaenge + 1] = { art = 'uebergang', satz = g, seite = seite, achse = achse, terme = terme, teil = g.teil, anzeige = anzeige }
    end
    for _, g in ipairs(m.saetze) do if not g.unpassend then
        local function seiteDazu(seite, sn, ls, vz)
            for _, a in ipairs({ 'x', 'y' }) do
                local l, ka = kraftForm(g, a, vz)
                local z = {}
                for _, x in ipairs(ka) do z[#z + 1] = x end
                for _, tm in ipairs(formSchnitt(sn, a)) do l[#l + 1] = { c = -tm.c, v = tm.v, w = tm.w, sym = tm.sym } end
                for _, x in ipairs(schnittAnzeige(sn, a, -1)) do z[#z + 1] = x end
                if ls then
                    for _, tm in ipairs(formKnoten(g.teil, a)) do l[#l + 1] = tm end
                    for _, x in ipairs(knotenAnzeige(g.teil, a)) do z[#z + 1] = x end
                end
                local mitVar = false
                for _, tm in ipairs(l) do if tm.v then mitVar = true end end
                if mitVar then uebergang(g, seite, a, l, { z }) end
            end
        end
        seiteDazu('eigen', g.sn, g.ls, 1)
        if g.partner.art == 'stab' then
            local sn2 = schnittAn(g.teil, g.partner.stab)
            if sn2 then seiteDazu('partner', sn2, lastStabKnoten(g.knoten) == g.partner.stab, -1) end
        end
    end end

    -- Sollwerte der Gelenkkraefte aus der FEM: Kraft vom Knotenstueck auf den Stab minus Lager und Last (wenn am Stab)
    local function sollVon(l)
        local s = 0
        for _, tm in ipairs(l) do s = s + tm.c * (tm.v and tm.v.soll or tm.w or 0) end
        return s
    end
    for _, g in ipairs(m.saetze) do
        if not g.unpassend then
            local kr = {}
            for _, a in ipairs({ 'x', 'y' }) do
                kr[a] = sollVon(formSchnitt(g.sn, a)) - (g.ls and sollVon(formKnoten(g.teil, a)) or 0)
            end
            for _, c in ipairs(g.komps) do
                c.v.soll = (kr.x * c.rx + kr.y * c.ry) / (c.rx * c.rx + c.ry * c.ry)
            end
        end
    end

    -- Knotengleichungen
    for _, t in ipairs(d.teile) do
        local kr = {}
        for _, sn in ipairs(schnitteVon[t] or {}) do
            for _, c in ipairs(schnittKraft(sn, 1)) do kr[#kr + 1] = c end
        end
        for _, c in ipairs(teilKraefte(t)) do kr[#kr + 1] = c end
        for _, achse in ipairs({ 'H', 'V' }) do
            local terme = {}
            for _, c in ipairs(kr) do
                local f = (achse == 'H') and c.cx or c.cy
                if math.abs(f) > 1e-12 then terme[#terme + 1] = term(f, c) end
            end
            if #terme > 0 then
                m.gleichungen[#m.gleichungen + 1] = { art = 'knoten', teil = t, achse = achse, terme = terme }
            end
        end
    end

    -- Kopfrechnung: gerader Stab mit Gelenken an beiden Enden und symmetrischer Querlast: an jedem Ende nimmt er
    -- die Haelfte auf (wie die Lager eines Einfeldtraegers). Gleichung je Ende: Querkomponente der Kraft auf das
    -- Stabstueck plus halbe Querlast = 0 (Querrichtung n = Stabrichtung um 90 Grad gedreht, y oben)
    m.kopfGl = {}
    for _, sc in ipairs(scheibenFolge) do
        local liste = stueckeVon[sc]
        local e = geradeKette(liste)
        local frei = e and #e.lasten > 0 and gelenkigesEnde(e.snA) and gelenkigesEnde(e.snB)
        if frei then for _, st in ipairs(liste) do if st.pendel then frei = false end end end
        if frei then
            local nx, ny = e.uy, e.ux
            local lasten, summe, texte = {}, 0, {}
            for _, t in ipairs(e.lasten) do
                local pos = (t.x - e.k1.x) * e.ux + (t.y - e.k1.y) * e.uy
                local qk = t.last.fx * nx - t.last.fy * ny
                lasten[#lasten + 1] = { s = pos, q = qk }
                summe = summe + qk
                if m.sym then
                    local sx, sy = lastTexte(t)
                    if sx and math.abs(nx) > 1e-12 then texte[#texte + 1] = pvvLaenge(nx, 0) .. '*(' .. sx .. ')' end
                    if sy and math.abs(ny) > 1e-12 then texte[#texte + 1] = pvvLaenge(ny, 0) .. '*(' .. sy .. ')' end
                end
            end
            local symmetrisch = #lasten > 0 and math.abs(summe) > 1e-12
            for _, a in ipairs(lasten) do
                local paar = false
                for _, b in ipairs(lasten) do
                    if math.abs(b.s - (e.L - a.s)) < 1e-7 * e.L and math.abs(b.q - a.q) < 1e-9 * math.max(1, math.abs(a.q)) then paar = true end
                end
                if not paar then symmetrisch = false end
            end
            if symmetrisch then
                local halb = (m.sym and #texte > 0) and casText('(' .. table.concat(texte, '+') .. ')/2') or nil
                for _, sn in ipairs({ e.snA, e.snB }) do
                    local terme = {}
                    for _, c in ipairs(schnittKraft(sn, -1)) do
                        local f = c.cx * nx + c.cy * ny
                        if math.abs(f) > 1e-12 then terme[#terme + 1] = term(f, c) end
                    end
                    terme[#terme + 1] = { c = 1, w = summe / 2, sym = halb, pot = 0 }
                    m.kopfGl[#m.kopfGl + 1] = { art = 'kopf', stab = e.name, ts = sc, achse = 'Q', terme = terme, teil = sn.teil }
                end
            end
        end
    end

    -- Koerper: Scheiben an Momentengelenken abgegrenzt
    local scheiben, nachbar = {}, {}
    for sc in pairs(stueckeVon) do scheiben[#scheiben + 1] = sc; nachbar[sc] = {} end
    table.sort(scheiben)
    for _, sns in pairs(schnitteVon) do
        for a = 1, #sns do
            for b = a + 1, #sns do
                local s1, s2 = scheibe(sns[a].stueck.stab), scheibe(sns[b].stueck.stab)
                if s1 ~= s2 then nachbar[s1][s2] = true; nachbar[s2][s1] = true end
            end
        end
    end

    -- Gegenseite eines Satzes im Koerper? Ein Bolzen zaehlt dazu, wenn alle Staebe mit Gelenk dort drin sind
    local function partnerDrin(g, menge)
        local p = g.partner
        if p.art == 'bolzen' then
            for _, s in ipairs(p.alle) do if not menge[s] then return false end end
            return true
        end
        return menge[p.scheibe] and true or false
    end

    -- Koerper wie auf Seite 2: an einem Gelenk, an dem er endet, greifen die Gelenkkraefte an (G auf der eigenen
    -- Seite positiv, auf der Gegenseite umgekehrt), Lager und Last des Knotens nur, wenn ihr Stab (lastStabKnoten)
    -- dazugehoert. kraefte: angeschriebene Groessen mit Richtung (cx, cy) je Einheit.
    local function koerperBauen(menge)
        local kp = { menge = menge, kraefte = {}, momente = {}, ok = true, aggr = {} }
        local function kraft(x, y, c)
            kp.kraefte[#kp.kraefte + 1] = { x = x, y = y, cx = c.cx, cy = c.cy, v = c.v, w = c.w, sym = c.sym, name = c.name,
                                            zx = c.zx or x, zy = c.zy or y, last = c.last }
        end
        for _, t in ipairs(d.teile) do
            local x, y = t.x, -t.y
            if t.art == 'resultierende' then
                if menge[scheibe(t.stab)] then for _, c in ipairs(teilKraefte(t)) do kraft(x, y, c) end end
            else
                local ein, aus = 0, 0
                for _, sn in ipairs(schnitteVon[t] or {}) do
                    if menge[scheibe(sn.stueck.stab)] then ein = ein + 1 else aus = aus + 1 end
                end
                local function knotenDazu()
                    for _, c in ipairs(teilKraefte(t)) do kraft(x, y, c) end
                    if t.moment then kp.momente[#kp.momente + 1] = { w = t.moment, sym = momentText(t), name = 'M', x = x, y = y } end
                end
                if aus == 0 and ein > 0 then
                    knotenDazu()
                    if t.mVar then kp.momente[#kp.momente + 1] = { v = t.mVar, x = x, y = y } end
                elseif ein > 0 then
                    local saetze = m.saetzeAn[t]
                    if not saetze then kp.gesperrt = true
                    else
                        for _, g in ipairs(saetze) do
                            local net = (menge[g.scheibe] and 1 or 0) - (partnerDrin(g, menge) and 1 or 0)
                            if net ~= 0 then
                                if g.unpassend then kp.gesperrt = true end
                                -- Gelenk ohne Momentenfreigabe: dort stuende ein Schnittmoment, keine Momentensumme
                                if g.mitMoment then kp.ok = false end
                                for _, c in ipairs(g.komps) do
                                    kraft(x, y, { v = c.v, cx = net * c.rx, cy = net * c.ry, name = c.name })
                                end
                            end
                        end
                        local info = gelenkKnoten(t.idx)
                        if menge[scheibe(lastStabKnoten(t.idx))] then knotenDazu() end
                        if t.mVar then
                            local wo = (#info.R > 0) and scheibe(info.R[1]) or scheibe(lastStabKnoten(t.idx))
                            if menge[wo] then kp.momente[#kp.momente + 1] = { v = t.mVar, x = x, y = y } end
                        end
                    end
                end
            end
        end
        for _, st in ipairs(d.stuecke) do
            if menge[scheibe(st.stab)] and st.last then
                local k1 = st.last.k1
                -- Bogen: Kraft am Stabanfang plus Moment rechnet richtig, gezeichnet wird sie auf dem Bogen
                kraft(k1.x, -k1.y, { w = st.last.fx, cx = 1, cy = 0, name = 'R_x', zx = st.last.x, zy = -st.last.y, last = true })
                kraft(k1.x, -k1.y, { w = -st.last.fy, cx = 0, cy = 1, name = 'R_y', zx = st.last.x, zy = -st.last.y, last = true })
                if math.abs(st.last.M1 or 0) > 1e-12 then kp.momente[#kp.momente + 1] = { w = st.last.M1, name = 'M' } end
            end
        end
        for i, mo in pairs(d.stabMoment) do
            if menge[scheibe(i)] then kp.momente[#kp.momente + 1] = { w = mo, name = 'M' } end
        end
        -- Faktoren je Unbekannte: Summen fuer schnelles Zaehlen
        for _, f in ipairs(kp.kraefte) do
            if f.v then
                local a = kp.aggr[f.v] or { sx = 0, sy = 0, m0 = 0 }
                kp.aggr[f.v] = a
                a.sx, a.sy = a.sx + f.cx, a.sy + f.cy
                a.m0 = a.m0 + f.x * f.cy - f.y * f.cx
            end
        end
        for _, mo in ipairs(kp.momente) do
            if mo.v then
                local a = kp.aggr[mo.v] or { sx = 0, sy = 0, m0 = 0 }
                kp.aggr[mo.v] = a
                a.m0 = a.m0 + 1
            end
        end
        return kp
    end

    local gesehen = {}
    local function merke(liste)
        table.sort(liste)
        local key = table.concat(liste, ',')
        if gesehen[key] then return nil end
        gesehen[key] = true
        local menge = {}
        for _, s in ipairs(liste) do menge[s] = true end
        local kp = koerperBauen(menge)
        kp.scheiben = liste
        kp.ganz = (#liste == #scheiben)
        kp.einzeln = (#liste == 1)
        if kp.ganz then kp.name = 'Gesamtsystem'
        else kp.name = 'TS ' .. table.concat(liste, '+') end
        m.koerper[#m.koerper + 1] = kp
        return kp
    end
    merke({ unpack(scheiben) })
    for _, s in ipairs(scheiben) do merke({ s }) end
    -- Zusammenfassungen benachbarter Scheiben, kleine zuerst
    local offen, kopf = {}, 1
    for _, s in ipairs(scheiben) do offen[#offen + 1] = { s } end
    while kopf <= #offen and #m.koerper < MAX_GRUPPEN do
        local g = offen[kopf]; kopf = kopf + 1
        local drin = {}
        for _, s in ipairs(g) do drin[s] = true end
        for _, s in ipairs(g) do
            local nb = {}
            for j in pairs(nachbar[s]) do nb[#nb + 1] = j end
            table.sort(nb)
            for _, j in ipairs(nb) do
                if not drin[j] and #m.koerper < MAX_GRUPPEN then
                    local neu = { unpack(g) }
                    neu[#neu + 1] = j
                    if merke(neu) then offen[#offen + 1] = neu end
                end
            end
        end
    end

    -- Bezugspunkte: Knoten und Schnittpunkte der Wirkungslinien von Lagerkraeften und Pendelstaeben
    m.punkte = {}
    local minx, maxx, miny, maxy = math.huge, -math.huge, math.huge, -math.huge
    local function vorhanden(x, y)
        for _, p in ipairs(m.punkte) do
            if math.abs(p.x - x) < 1e-7 and math.abs(p.y - y) < 1e-7 then return p end
        end
    end
    for _, t in ipairs(d.teile) do
        if t.art ~= 'resultierende' then
            local x, y = t.x, -t.y
            minx, maxx, miny, maxy = math.min(minx, x), math.max(maxx, x), math.min(miny, y), math.max(maxy, y)
            if not vorhanden(x, y) then
                local gel = K[t.idx] and K[t.idx].gelenk
                for _, sn in ipairs(schnitteVon[t] or {}) do if sn.gelenk == 'M' then gel = true end end
                m.punkte[#m.punkte + 1] = { x = x, y = y, name = t.kurz, teil = t, istGelenk = gel and true or false }
            end
        end
    end
    local spann = math.max(maxx - minx, maxy - miny, 1e-9)
    local linien = {}
    for _, v in ipairs(m.vars) do
        if v.art == 'lager' and not v.istMoment then
            linien[#linien + 1] = { x = v.teil.x, y = -v.teil.y, dx = v.cx, dy = v.cy, name = v.name }
        end
    end
    for a = 1, #linien do
        for b = a + 1, #linien do
            local l1, l2 = linien[a], linien[b]
            local det = l1.dx * l2.dy - l1.dy * l2.dx
            if math.abs(det) > 1e-9 then
                local t = ((l2.x - l1.x) * l2.dy - (l2.y - l1.y) * l2.dx) / det
                local x, y = l1.x + t * l1.dx, l1.y + t * l1.dy
                if x > minx - spann and x < maxx + spann and y > miny - spann and y < maxy + spann and not vorhanden(x, y) then
                    m.punkte[#m.punkte + 1] = { x = x, y = y, name = 'S(' .. l1.name .. ',' .. l2.name .. ')', schnitt = true }
                end
            end
        end
    end
    return m
end

-- ---------------------------------------------------------------- Gleichungen zaehlen und loesen
-- Offene Groessen einer Gleichung
local function offeneVars(terme)
    local summe, liste = {}, {}
    for _, tm in ipairs(terme) do
        if tm.v and tm.v.wert == nil then
            if not summe[tm.v] then summe[tm.v] = 0; liste[#liste + 1] = tm.v end
            summe[tm.v] = summe[tm.v] + tm.c
        end
    end
    local o = {}
    for _, v in ipairs(liste) do
        if math.abs(summe[v]) > 1e-9 then o[#o + 1] = v end
    end
    return o, summe
end

local function zahlWert(tm) return tm.v and tm.v.wert or tm.w end

-- Text "Faktor * Wert" fuer das CAS (nur symbolischer Modus)
local function symTerm(tm)
    local val
    if tm.v then val = tm.v.sym else val = tm.sym or pvvLaenge(tm.w, 0) end
    if not val or val == '0' then return nil end
    return pvvLaenge(tm.c, tm.pot or 0) .. '*(' .. val .. ')'
end

-- Eine offene Kraft aus der Gleichung bestimmen
local function loese(m, terme, v)
    local koef, rest = 0, 0
    local teile = {}
    -- offene Groessen ausser v duerfen nur vorkommen, wenn sie sich aufheben
    local netto = {}
    for _, tm in ipairs(terme) do
        if tm.v and tm.v ~= v and tm.v.wert == nil then netto[tm.v] = (netto[tm.v] or 0) + tm.c end
    end
    for w, c in pairs(netto) do
        if math.abs(c) > 1e-9 then error('Rechenweg: ' .. tostring(w.name) .. ' ist noch offen beim Bestimmen von ' .. tostring(v.name)) end
    end
    for _, tm in ipairs(terme) do
        if tm.v == v then koef = koef + tm.c
        elseif tm.v and tm.v.wert == nil then
            -- hebt sich weg
        else
            rest = rest + tm.c * zahlWert(tm)
            if m.sym then
                local s = symTerm(tm)
                if s then teile[#teile + 1] = s end
            end
        end
    end
    v.wert = -rest / koef
    if m.sym then
        local pot = 0
        for _, tm in ipairs(terme) do if tm.v == v then pot = tm.pot or 0 end end
        if #teile == 0 then v.sym = '0'
        else v.sym = casText('-(' .. table.concat(teile, '+') .. ')/' .. pvvLaenge(koef, pot)) end
    end
end

-- Terme einer Kraftsumme bzw. Momentensumme eines Koerpers
local function koerperKraftTerme(m, kp, achse)
    local terme = {}
    for _, f in ipairs(kp.kraefte) do
        local c = (achse == 'H') and f.cx or f.cy
        if math.abs(c) > 1e-12 then terme[#terme + 1] = m.term(c, f) end
    end
    return terme
end

local function koerperMomentTerme(m, kp, P)
    local terme = {}
    for _, f in ipairs(kp.kraefte) do
        local hx, hy = f.x - P.x, f.y - P.y
        local c = hx * f.cy - hy * f.cx
        if math.abs(c) > 1e-9 then
            local tm = m.term(c, f, 1)
            tm.hebel = math.abs(c)
            terme[#terme + 1] = tm
        end
    end
    for _, mo in ipairs(kp.momente) do
        local tm = m.term(1, mo, 0)
        tm.moment = true
        terme[#terme + 1] = tm
    end
    return terme
end

-- ---------------------------------------------------------------- Suche
function R.erstelle(daten, opts)
    zahlenFormat = 1
    local m = modell(daten, opts)
    local d = m.d
    local weg = { schritte = {}, m = m }
    if #d.stuecke == 0 then weg.fehler = 'System nicht berechnet'; weg.abweichungen = {}; return weg end
    local offen = #m.vars

    local function fest(v) offen = offen - 1; v.gesetzt = #weg.schritte + 1 end

    local letzte = {}          -- in den letzten Schritten bestimmte Unbekannte (fuer die Reihenfolge)
    local function schritt(s)
        weg.schritte[#weg.schritte + 1] = s
        letzte = {}
        for _, v in ipairs(s.neu or {}) do letzte[v] = true end
        for _, v in ipairs(s.neu3 or {}) do letzte[v] = true end
    end

    -- Gelenkkraefte aus Seite 3 ableiten (ohne eigenen Schritt): Uebergang mit genau einer offenen Gelenkkraft.
    -- Die Herleitung steht dort, wo die Kraft zum ersten Mal in einer Gleichung am Teilsystem vorkommt.
    local function ableiten()
        local weiter = true
        while weiter do
            weiter = false
            for _, tr in ipairs(m.uebergaenge) do
                local o = offeneVars(tr.terme)
                if #o == 1 and o[1].art == 'gelenk' then
                    local v = o[1]
                    loese(m, tr.terme, v)
                    offen = offen - 1
                    v.gesetzt = #weg.schritte
                    v.herleitung = tr
                    weiter = true
                end
            end
        end
    end
    local function istStueck(v) return v.art == 'stueck' or v.art == 'pendel' end
    -- Schritt s am Teilsystem eintragen und die neuen Gelenkkraefte gleich danach auf Seite 3 uebertragen: je
    -- Gelenk ein eigener kurzer Schritt (H und V der Stuecke daraus), so bleiben beide Ebenen getrennt
    local function aufSeite3(s)
        schritt(s)
        local nr = #weg.schritte
        local jeTeil, reihe = {}, {}
        local weiter = true
        while weiter do
            weiter = false
            for _, tr in ipairs(m.uebergaenge) do
                local o = offeneVars(tr.terme)
                if #o == 1 and istStueck(o[1]) then
                    local mitNeu = false
                    for _, tm in ipairs(tr.terme) do
                        if tm.v and tm.v.art == 'gelenk' and (tm.v.gesetzt == nr or (jeTeil[tr.teil] and tm.v.gesetzt == nr + 1)) then mitNeu = true end
                    end
                    if mitNeu then
                        local v = o[1]
                        loese(m, tr.terme, v)
                        v.gesetzt = nil
                        if not jeTeil[tr.teil] then
                            jeTeil[tr.teil] = { regel = 'uebergang', teil = tr.teil, gl = {}, neu = {}, uebergang = {} }
                            reihe[#reihe + 1] = jeTeil[tr.teil]
                        end
                        local u = jeTeil[tr.teil]
                        u.uebergang[#u.uebergang + 1] = { tr = tr, var = v }
                        u.neu[#u.neu + 1] = v
                        weiter = true
                    end
                end
            end
        end
        for _, u in ipairs(reihe) do
            for _, v in ipairs(u.neu) do fest(v) end
            schritt(u)
        end
    end
    -- Gelenkkraefte, die aus Seite 3 kommen und in den Gleichungen dieses Schritts zum ersten Mal stehen
    local function herleitungen(s)
        local liste, gesehen = {}, {}
        for _, gl in ipairs(s.gl) do
            for _, tm in ipairs(gl.terme) do
                local v = tm.v
                if v and v.art == 'gelenk' and v.herleitung and not v.herleitungSchritt and not gesehen[v] then
                    gesehen[v] = true
                    v.herleitungSchritt = #weg.schritte + 1
                    liste[#liste + 1] = v
                end
            end
        end
        if #liste > 0 then s.herleitung = liste end
    end
    -- Uebergang als eigener Schritt (wenn er erst spaeter moeglich wird, z. B. weil ein Lager fehlte)
    local function uebergangSchritt()
        for _, tr in ipairs(m.uebergaenge) do
            local o = offeneVars(tr.terme)
            if #o == 1 and istStueck(o[1]) then
                local s = { regel = 'uebergang', teil = tr.teil, gl = {}, neu = {}, uebergang = {} }
                local weiter = true
                while weiter do
                    weiter = false
                    for _, tr2 in ipairs(m.uebergaenge) do
                        if tr2.teil == tr.teil then
                            local o2 = offeneVars(tr2.terme)
                            if #o2 == 1 and istStueck(o2[1]) then
                                loese(m, tr2.terme, o2[1])
                                fest(o2[1])
                                s.uebergang[#s.uebergang + 1] = { tr = tr2, var = o2[1] }
                                s.neu[#s.neu + 1] = o2[1]
                                weiter = true
                            end
                        end
                    end
                end
                schritt(s)
                return true
            end
        end
        return false
    end

    -- 1) Knotengleichung mit genau einer offenen Kraft; bevorzugt am Weg bleiben (Knoten, an dem gerade eine
    -- Kraft bestimmt wurde), dann Lager und freie Enden
    local function knotenSchritt()
        local beste, rang = nil, math.huge
        for _, gl in ipairs(m.gleichungen) do
            local o = offeneVars(gl.terme)
            if #o == 1 then
                local r = 3
                for _, tm in ipairs(gl.terme) do if tm.v and letzte[tm.v] then r = 1 end end
                if r == 3 and (gl.teil.art == 'lager' or gl.teil.frei) then r = 2 end
                if r < rang then beste, rang = gl, r end
            end
        end
        if not beste then return false end
        -- alle loesbaren Gleichungen dieses Knotens in einem Schritt
        local t = beste.teil
        local s = { regel = 'knoten', teil = t, gl = {}, neu = {} }
        for _, gl in ipairs(m.gleichungen) do
            if gl.teil == t then
                local o = offeneVars(gl.terme)
                if #o == 1 then
                    local v = o[1]
                    local kopie = { achse = gl.achse, terme = gl.terme, var = v }
                    loese(m, gl.terme, v)
                    fest(v)
                    s.gl[#s.gl + 1] = kopie
                    s.neu[#s.neu + 1] = v
                end
            end
        end
        schritt(s)
        return true
    end

    -- 2) Kraftsumme an einem Koerper (nurLager: nur am Gesamtsystem fuer eine Lagerkraft)
    local function kraftSchritt(nurLager)
        local beste, bestRang
        for i, kp in ipairs(m.koerper) do
            if not kp.gesperrt and (not nurLager or kp.ganz) then
                for _, achse in ipairs({ 'H', 'V' }) do
                    local ax = (achse == 'H') and 'sx' or 'sy'
                    local n, v = 0, nil
                    for w, a in pairs(kp.aggr) do
                        if w.wert == nil and math.abs(a[ax]) > 1e-9 then n = n + 1; v = w end
                    end
                    if n == 1 and (not nurLager or v.art == 'lager') then
                        local r = (kp.ganz and 0 or (kp.einzeln and 1 or 2)) * 10 + (v.art == 'lager' and 0 or 1)
                        if not beste or r < bestRang then beste, bestRang = { kp = kp, achse = achse, v = v }, r end
                    end
                end
            end
        end
        if not beste then return false end
        local terme = koerperKraftTerme(m, beste.kp, beste.achse)
        local s = { regel = 'kraft', koerper = beste.kp, gl = { { achse = beste.achse, terme = terme, var = beste.v } }, neu = { beste.v } }
        herleitungen(s)
        loese(m, terme, beste.v)
        fest(beste.v)
        aufSeite3(s)
        return true
    end

    -- 3) Momentensummen. Die Suche laeuft nur mit der Frage, welche Groessen bekannt sind: Nach jeder Momentensumme
    -- ziehen sich Knoten- und Kraftsummen von selbst weiter (huelle). Breitensuche ueber diese Zustaende findet die
    -- kleinste Zahl von Momentensummen. Einspannmomente stehen nur in Momentensummen und kommen zuletzt dran.
    local kraftIds, freieGl, momentKand = {}, {}, {}
    do
        for _, v in ipairs(m.vars) do if not v.istMoment then kraftIds[#kraftIds + 1] = v.id end end
        local function ids(terme)
            local _, summe = {}, {}
            for _, tm in ipairs(terme) do if tm.v then summe[tm.v] = (summe[tm.v] or 0) + tm.c end end
            local l = {}
            for v, c in pairs(summe) do if math.abs(c) > 1e-9 then l[#l + 1] = v.id end end
            return l
        end
        -- freieGl: { ids, ziele = erlaubte Ergebnisse }
        for _, gl in ipairs(m.gleichungen) do freieGl[#freieGl + 1] = { ids = ids(gl.terme) } end
        for _, gl in ipairs(m.kopfGl) do freieGl[#freieGl + 1] = { ids = ids(gl.terme) } end
        for _, tr in ipairs(m.uebergaenge) do
            -- ein Uebergang bestimmt Gelenkkraefte bzw. H und V, nie ein Lager (das kommt aus dem Knoten)
            local ziele = {}
            for _, tm in ipairs(tr.terme) do if tm.v and tm.v.art ~= 'lager' then ziele[tm.v.id] = true end end
            freieGl[#freieGl + 1] = { ids = ids(tr.terme), ziele = ziele }
        end
        for _, kp in ipairs(m.koerper) do
            if not kp.gesperrt then
                for _, achse in ipairs({ 'sx', 'sy' }) do
                    local l = {}
                    for v, a in pairs(kp.aggr) do if math.abs(a[achse]) > 1e-9 then l[#l + 1] = v.id end end
                    if #l > 0 then freieGl[#freieGl + 1] = { ids = l } end
                end
            end
        end
        local gesehen = {}
        for _, kp in ipairs(m.koerper) do
            if kp.ok and not kp.gesperrt then
                for _, P in ipairs(m.punkte) do
                    local l, mitM = {}, false
                    for v, a in pairs(kp.aggr) do
                        if math.abs(a.m0 - P.x * a.sy + P.y * a.sx) > 1e-9 then
                            l[#l + 1] = v.id
                            if v.istMoment then mitM = true end
                        end
                    end
                    if #l > 0 and not mitM then
                        table.sort(l)
                        local key = table.concat(l, ',')
                        local rang = (P.schnitt and 10000000 or 0) + (kp.ganz and 0 or (kp.einzeln and 100000 or 200000 + 10000 * #kp.scheiben))
                        local alt = gesehen[key]
                        if alt then alt.rang = math.min(alt.rang, rang)
                        else
                            local c = { ids = l, rang = rang }
                            gesehen[key] = c
                            momentKand[#momentKand + 1] = c
                        end
                    end
                end
            end
        end
    end

    local function huelle(bek)
        local weiter = true
        while weiter do
            weiter = false
            for _, g in ipairs(freieGl) do
                local anz, frei = 0, nil
                for _, id in ipairs(g.ids) do
                    if not bek[id] then
                        anz = anz + 1; frei = id
                        if anz > 1 then break end
                    end
                end
                if anz == 1 and (not g.ziele or g.ziele[frei]) then bek[frei] = true; weiter = true end
            end
        end
    end
    local function schluessel(bek)
        local z = {}
        for i, id in ipairs(kraftIds) do z[i] = bek[id] and '1' or '0' end
        return table.concat(z)
    end

    -- Liefert die Groesse, die als naechste per Momentensumme bestimmt werden soll
    local function plane()
        local start = {}
        for _, v in ipairs(m.vars) do if v.wert ~= nil then start[v.id] = true end end
        local schlange, kopf = { { bek = start, n = 0 } }, 1
        local gesehen = { [schluessel(start)] = true }
        local bester
        local istLager = {}
        for _, v in ipairs(m.vars) do istLager[v.id] = (v.art == 'lager') end
        while kopf <= #schlange and #schlange < MAX_ZUSTAENDE do
            local z = schlange[kopf]; kopf = kopf + 1
            local beste, liste = {}, {}
            for _, c in ipairs(momentKand) do
                local anz, frei = 0, nil
                for _, id in ipairs(c.ids) do
                    if not z.bek[id] then
                        anz = anz + 1; frei = id
                        if anz > 1 then break end
                    end
                end
                if anz == 1 then
                    local rg = c.rang + (istLager[frei] and 0 or 1000000)
                    if not beste[frei] then liste[#liste + 1] = frei end
                    if not beste[frei] or rg < beste[frei] then beste[frei] = rg end
                end
            end
            table.sort(liste, function(a, b)
                if beste[a] ~= beste[b] then return beste[a] < beste[b] end
                return a < b
            end)
            for _, id in ipairs(liste) do
                local neu = {}
                for k, w in pairs(z.bek) do neu[k] = w end
                neu[id] = true
                huelle(neu)
                local key = schluessel(neu)
                if not gesehen[key] then
                    gesehen[key] = true
                    local zahl = 0
                    for _, w in ipairs(kraftIds) do if neu[w] then zahl = zahl + 1 end end
                    local eintrag = { bek = neu, n = z.n + 1, erster = z.erster or id, zahl = zahl }
                    if zahl == #kraftIds then return eintrag.erster end
                    schlange[#schlange + 1] = eintrag
                    if not bester or zahl > bester.zahl then bester = eintrag end
                end
            end
        end
        return bester and bester.erster or nil
    end

    -- Beste Momentensumme fuer die Groesse v (oder, ohne v, fuer ein Einspannmoment)
    local function momentSumme(nurVar, nurMoment)
        local beste, bestRang
        for _, kp in ipairs(m.koerper) do
            if kp.ok and not kp.gesperrt then
                for _, P in ipairs(m.punkte) do
                    local n, v = 0, nil
                    for w, a in pairs(kp.aggr) do
                        if w.wert == nil and math.abs(a.m0 - P.x * a.sy + P.y * a.sx) > 1e-9 then
                            n = n + 1; v = w
                            if n > 1 then break end
                        end
                    end
                    if n == 1 and ((nurVar and v == nurVar) or (nurMoment and v.istMoment)) then
                        -- wie in den Handloesungen: das Gesamtsystem vor dem kleinsten Teilsystem; Gesamtsystem um ein
                        -- Lager, Teilsystem um ein Gelenk; wenige Terme, und bei Gleichstand der Punkt, durch den die
                        -- meisten Lagerkraefte gehen
                        local terme = 0
                        for _, f in ipairs(kp.kraefte) do
                            local c = (f.x - P.x) * f.cy - (f.y - P.y) * f.cx
                            if math.abs(c) > 1e-9 and (f.v == nil or f.v.wert == nil or math.abs(f.v.wert) > 1e-9) then terme = terme + 1 end
                        end
                        local gut
                        if kp.ganz then gut = P.teil and P.teil.art == 'lager'
                        else gut = P.istGelenk end
                        local nLager = P.teil and P.teil.vars and #P.teil.vars or 0
                        local r = (P.schnitt and 10000000 or 0)
                            + (kp.ganz and 0 or (kp.einzeln and 100000 or 200000 + 10000 * #kp.scheiben)) + (gut and 0 or 5000)
                            + terme * 10 - nLager
                        if not beste or r < bestRang then beste, bestRang = { kp = kp, P = P, v = v }, r end
                    end
                end
            end
        end
        return beste
    end

    local function momentEintragen(b)
        local terme = koerperMomentTerme(m, b.kp, b.P)
        -- gehen alle bekannten Kraefte durch den Punkt, ist das Ergebnis null: das sieht man ohne Rechnung
        local leer = true
        for _, tm in ipairs(terme) do
            if tm.v ~= b.v then
                local w = zahlWert(tm)
                if w and math.abs(w) > 1e-9 then leer = false end
            end
        end
        local s = { regel = leer and 'kopf' or 'moment', art = leer and 'durchP' or nil, koerper = b.kp, punkt = b.P,
                    gl = { { achse = 'M', terme = terme, var = b.v } }, neu = { b.v } }
        -- Bezugspunkt ausserhalb des Teilsystems (oder Schnittpunkt von Wirkungslinien): dazuschreiben, welche offenen
        -- Kraefte durch ihn gehen, sie fallen heraus
        local aussen = true
        if b.P.teil and not b.P.schnitt then
            for _, sn in ipairs(m.schnitteVon[b.P.teil] or {}) do
                if b.kp.menge[m.scheibe(sn.stueck.stab)] then aussen = false end
            end
        end
        if aussen then
            local namen, gesehen = {}, {}
            for _, f in ipairs(b.kp.kraefte) do
                local v = f.v
                if v and v.wert == nil and v ~= b.v and not v.istMoment then
                    local c = (f.x - b.P.x) * f.cy - (f.y - b.P.y) * f.cx
                    local name = f.name or v.name
                    if math.abs(c) < 1e-9 and not gesehen[name] then gesehen[name] = true; namen[#namen + 1] = name end
                end
            end
            s.aussen = { durch = namen }
        end
        herleitungen(s)
        loese(m, terme, b.v)
        fest(b.v)
        aufSeite3(s)
        return true
    end

    -- Kopfrechnung symmetrische Querlast: beide Enden eines Stabes in einem Schritt
    local function kopfSchritt()
        for _, gl in ipairs(m.kopfGl) do
            if #offeneVars(gl.terme) == 1 then
                local s = { regel = 'kopf', art = 'symmetrisch', stab = gl.stab, ts = gl.ts, gl = {}, neu = {} }
                for _, g2 in ipairs(m.kopfGl) do
                    if g2.stab == gl.stab then
                        local o = offeneVars(g2.terme)
                        if #o == 1 then
                            loese(m, g2.terme, o[1])
                            fest(o[1])
                            s.gl[#s.gl + 1] = { achse = 'Q', terme = g2.terme, var = o[1], teil = g2.teil }
                            s.neu[#s.neu + 1] = o[1]
                        end
                    end
                end
                schritt(s)
                return true
            end
        end
        return false
    end

    local function momentSchritt()
        local id = plane()
        if not id then return false end
        local b = momentSumme(m.vars[id])
        if not b then return false end
        return momentEintragen(b)
    end

    local function einspannSchritt()
        for _, v in ipairs(m.vars) do if v.wert == nil and not v.istMoment then return false end end
        local b = momentSumme(nil, true)
        if not b then return false end
        return momentEintragen(b)
    end

    -- Gleichungssystem in den offenen Kraeften vars loesen: Zahlenmatrix invertieren, im symbolischen Modus die
    -- rechten Seiten als Text damit multiplizieren. Zeilen von Momentensummen werden durch l geteilt (die
    -- Faktoren haengen nur von der Geometrie ab). Ergebnis: Werte und Texte, nil wenn singulaer
    local function systemLoesen(gl, vars, mitText)
        local n = #vars
        local dummy = symbLDummy or 1
        local A, b, btext = {}, {}, {}
        local mitMoment = false
        for _, v in ipairs(vars) do if v.istMoment then mitMoment = true end end
        for i, g in ipairs(gl) do
            local _, summe = offeneVars(g.terme)
            local istM = (g.achse == 'M') and m.symbolisch
            local f = istM and (1 / dummy) or 1
            A[i] = {}
            for j, v in ipairs(vars) do A[i][j] = (summe[v] or 0) * f end
            local rest, teile = 0, {}
            for _, tm in ipairs(g.terme) do
                if not (tm.v and tm.v.wert == nil) then
                    rest = rest + tm.c * zahlWert(tm)
                    if m.sym and mitText then
                        local s = symTerm(tm)
                        if s then teile[#teile + 1] = s end
                    end
                end
            end
            b[i] = -rest * f
            if m.sym and mitText then
                btext[i] = (#teile == 0) and '0' or ('-(' .. table.concat(teile, '+') .. ')' .. (istM and ('/' .. symbLSym) or ''))
            end
        end
        -- Gauss-Jordan mit Einheitsmatrix
        local E = {}
        for i = 1, n do E[i] = {}; for j = 1, n do E[i][j] = (i == j) and 1 or 0 end end
        for c = 1, n do
            local p, best = nil, 1e-9
            for i = c, n do if math.abs(A[i][c]) > best then p, best = i, math.abs(A[i][c]) end end
            if not p then return nil end
            A[c], A[p] = A[p], A[c]; E[c], E[p] = E[p], E[c]
            local piv = A[c][c]
            for j = 1, n do A[c][j] = A[c][j] / piv; E[c][j] = E[c][j] / piv end
            for i = 1, n do
                if i ~= c then
                    local f = A[i][c]
                    if f ~= 0 then for j = 1, n do A[i][j] = A[i][j] - f * A[c][j]; E[i][j] = E[i][j] - f * E[c][j] end end
                end
            end
        end
        local werte, texte = {}, {}
        for i = 1, n do
            local s, teile = 0, {}
            for j = 1, n do
                s = s + E[i][j] * b[j]
                if m.sym and mitText and math.abs(E[i][j]) > 1e-12 and btext[j] ~= '0' then
                    teile[#teile + 1] = pvvLaenge(E[i][j], 0) .. '*(' .. btext[j] .. ')'
                end
            end
            werte[i] = s
            if m.sym and mitText then
                if mitMoment then texte[i] = pvvLaenge(s, 0)
                else texte[i] = (#teile == 0) and '0' or casText(table.concat(teile, '+')) end
            end
        end
        return werte, texte
    end

    -- Alle Gleichungen als Kandidaten fuer Bloecke (zwei oder drei offene Kraefte)
    local function kandidaten(maxOffen)
        local liste = {}
        local function dazu(gl)
            local o = offeneVars(gl.terme)
            if #o >= 1 and #o <= maxOffen then gl.offen = o; liste[#liste + 1] = gl end
        end
        for _, gl in ipairs(m.gleichungen) do dazu({ art = 'knoten', teil = gl.teil, achse = gl.achse, terme = gl.terme }) end
        for _, tr in ipairs(m.uebergaenge) do dazu({ art = 'uebergang', teil = tr.teil, achse = tr.achse, terme = tr.terme, tr = tr }) end
        for _, kp in ipairs(m.koerper) do
            if not kp.gesperrt then
                for _, achse in ipairs({ 'H', 'V' }) do
                    dazu({ art = 'kraft', koerper = kp, achse = achse, terme = koerperKraftTerme(m, kp, achse) })
                end
                if kp.ok then
                    for _, P in ipairs(m.punkte) do
                        dazu({ art = 'moment', koerper = kp, punkt = P, achse = 'M', terme = koerperMomentTerme(m, kp, P) })
                    end
                end
            end
        end
        return liste
    end

    local function blockEintragen(gl, vars, werte, texte)
        local s = { regel = 'block', gl = {}, neu = {} }
        for _, g in ipairs(gl) do
            s.gl[#s.gl + 1] = { achse = g.achse, terme = g.terme, art = g.art, teil = g.teil, koerper = g.koerper, punkt = g.punkt, tr = g.tr }
        end
        herleitungen(s)
        for i, v in ipairs(vars) do
            v.wert = werte[i]
            v.sym = m.sym and texte[i] or nil
            fest(v)
            s.neu[#s.neu + 1] = v
        end
        aufSeite3(s)
    end

    -- 4) Block aus zwei bzw. drei Gleichungen in denselben offenen Kraeften
    local function blockSchritt(groesse)
        local liste = kandidaten(groesse)
        local gruppen, reihenfolge = {}, {}
        for _, gl in ipairs(liste) do
            if #gl.offen == groesse then
                local ids = {}
                for _, v in ipairs(gl.offen) do ids[#ids + 1] = v.id end
                table.sort(ids)
                local key = table.concat(ids, ',')
                if not gruppen[key] then gruppen[key] = { vars = gl.offen, gl = {} }; reihenfolge[#reihenfolge + 1] = key end
                table.insert(gruppen[key].gl, gl)
            end
        end
        local function rangVon(g) return (g.art == 'knoten' or g.art == 'uebergang') and 0 or ((g.art == 'kraft') and 1 or 2) end
        local bester, bestRang
        for _, key in ipairs(reihenfolge) do
            local g = gruppen[key]
            table.sort(g.gl, function(a, b) return rangVon(a) < rangVon(b) end)
            if #g.gl >= groesse then
                local function versuche(start, wahl)
                    if #wahl == groesse then
                        local w, tx = systemLoesen(wahl, g.vars)
                        if w then
                            local r = 0
                            for _, e in ipairs(wahl) do r = r + rangVon(e) end
                            if not bester or r < bestRang then bester = { gl = { unpack(wahl) }, vars = g.vars, w = w, tx = tx }; bestRang = r end
                            return true
                        end
                        return false
                    end
                    for i = start, math.min(#g.gl, start + 12) do
                        wahl[#wahl + 1] = g.gl[i]
                        local ok = versuche(i + 1, wahl)
                        wahl[#wahl] = nil
                        if ok then return true end
                    end
                    return false
                end
                versuche(1, {})
            end
        end
        if not bester then return false end
        local w, tx = systemLoesen(bester.gl, bester.vars, true)
        blockEintragen(bester.gl, bester.vars, w, tx)
        return true
    end

    -- 5) Rest: Rang aller Gleichungen bestimmen. Voller Rang: alles Offene als grosses LGS loesen. Sonst ist das
    -- System statisch unbestimmt: eine freie Groesse aus der FEM (KGV/WGV) uebernehmen, danach geht es weiter.
    -- Die Spalten stehen so, dass moeglichst Lagerkraefte die freien Groessen werden.
    local function restSchritt()
        local vars = {}
        for _, v in ipairs(m.vars) do if v.wert == nil then vars[#vars + 1] = v end end
        if #vars == 0 then return false end
        local function klasse(v)
            if v.art ~= 'lager' then return 1 end
            if v.istMoment then return 2 end
            return (v.komp == 'v') and 3 or 4
        end
        table.sort(vars, function(a, b)
            if klasse(a) ~= klasse(b) then return klasse(a) < klasse(b) end
            return a.id < b.id
        end)
        local spalte = {}
        for j, v in ipairs(vars) do spalte[v] = j end
        local zeilen = {}
        for _, gl in ipairs(m.gleichungen) do
            if #offeneVars(gl.terme) > 0 then zeilen[#zeilen + 1] = { art = 'knoten', teil = gl.teil, achse = gl.achse, terme = gl.terme } end
        end
        for _, tr in ipairs(m.uebergaenge) do
            if #offeneVars(tr.terme) > 0 then zeilen[#zeilen + 1] = { art = 'uebergang', teil = tr.teil, achse = tr.achse, terme = tr.terme, tr = tr } end
        end
        for _, kp in ipairs(m.koerper) do
            if kp.ok and not kp.gesperrt and (kp.einzeln or kp.ganz) then
                local P = m.punkte[1]
                local terme = koerperMomentTerme(m, kp, P)
                if #offeneVars(terme) > 0 then zeilen[#zeilen + 1] = { art = 'moment', koerper = kp, punkt = P, achse = 'M', terme = terme } end
            end
        end
        local M = {}
        for i, g in ipairs(zeilen) do
            local _, summe = offeneVars(g.terme)
            M[i] = { nr = i }
            for j = 1, #vars do M[i][j] = summe[vars[j]] or 0 end
        end
        local rang, frei, pivotZeilen = 0, {}, {}
        for j = 1, #vars do
            local p, best = nil, 1e-8
            for i = rang + 1, #M do if math.abs(M[i][j]) > best then p, best = i, math.abs(M[i][j]) end end
            if p then
                rang = rang + 1
                M[rang], M[p] = M[p], M[rang]
                pivotZeilen[#pivotZeilen + 1] = M[rang].nr
                for i = rang + 1, #M do
                    local f = M[i][j] / M[rang][j]
                    if f ~= 0 then for c = j, #vars do M[i][c] = M[i][c] - f * M[rang][c] end end
                end
            else
                frei[#frei + 1] = vars[j]
            end
        end
        if #frei == 0 then
            local gl = {}
            for _, nr in ipairs(pivotZeilen) do gl[#gl + 1] = zeilen[nr] end
            local w, tx = systemLoesen(gl, vars, true)
            if w then blockEintragen(gl, vars, w, tx); return true end
        end
        local v = frei[1] or vars[#vars]
        v.wert = v.soll
        if m.sym then
            local k = v.teil and m.K[v.teil.idx]
            local q = k and ((v.komp == 'h' and k.symb_R_xi) or (v.komp == 'v' and k.symb_R_eta) or (v.komp == 'm' and k.symb_R_m))
            if q then
                local z = lgsWeg.zahl(q)
                if z and math.abs(z - v.soll) > 1e-6 * math.max(1, math.abs(v.soll)) then q = '-(' .. q .. ')' end
                v.sym = casText(q)
            else
                v.sym = kurzZahl(v.soll)
            end
        end
        fest(v)
        weg.unbestimmt = (weg.unbestimmt or 0) + 1
        local s = { regel = 'fem', neu = { v }, gl = {} }
        aufSeite3(s)
        return true
    end

    -- Fachwerk wie von Hand: zuerst die Lagerkraefte am Gesamtsystem (Momentensummen um die Lager, sonst Kraftsummen),
    -- soweit das mit je einer Gleichung geht; danach Knoten fuer Knoten
    local function lagerSchritt()
        if not fachwerkModus then return false end
        local offenLager = false
        for _, v in ipairs(m.vars) do if v.art == 'lager' and v.wert == nil then offenLager = true end end
        if not offenLager then return false end
        for _, v in ipairs(m.vars) do
            if v.art == 'lager' and v.wert == nil and not v.istMoment then
                local b = momentSumme(v)
                if b and b.kp.ganz and b.P.teil and b.P.teil.art == 'lager' and not b.P.schnitt then return momentEintragen(b) end
            end
        end
        return kraftSchritt(true)
    end

    local sicherung = 0
    while offen > 0 and sicherung < 2000 do
        sicherung = sicherung + 1
        ableiten()
        if offen <= 0 then break end
        local ok = lagerSchritt() or knotenSchritt() or uebergangSchritt() or kopfSchritt() or kraftSchritt() or momentSchritt() or einspannSchritt()
            or blockSchritt(2) or blockSchritt(3) or restSchritt()
        if not ok then break end
    end
    ableiten()

    -- Ausgangslage: Komponenten, die es nicht gibt (waagerechte bzw. senkrechte Pendel- und Laengsstaebe)
    weg.start = {}
    do
        local jeStab, reihe = {}, {}
        for _, v in ipairs(m.vars) do
            if v.art == 'pendel' and (math.abs(v.ex) < 1e-9 or math.abs(v.ey) < 1e-9) then
                local key = v.regelName .. '|' .. v.stab
                if not jeStab[key] then
                    jeStab[key] = { regel = v.regelName, stab = v.stab, ts = v.ts, senkrecht = math.abs(v.ex) < 1e-9, namen = {} }
                    reihe[#reihe + 1] = key
                end
                table.insert(jeStab[key].namen, (math.abs(v.ex) < 1e-9) and v.nameH or v.nameV)
            end
        end
        for _, v in ipairs(m.vars) do
            local ns = v.nullStart
            if ns and v.wert == 0 then
                local key = ns.regelName .. '|' .. ns.stab
                if jeStab[key] and not fachwerkModus then table.insert(jeStab[key].namen, v.name) end
                v.herleitungSchritt = 0                -- steht schon in der Ausgangslage
            end
        end
        for _, key in ipairs(reihe) do
            local e = jeStab[key]
            weg.start[#weg.start + 1] = { regel = e.regel, stab = e.stab, ts = e.ts, lage = e.senkrecht and 'senkrecht' or 'waagerecht', namen = e.namen }
        end
    end

    -- Pruefung gegen die FEM. Lastfunktionen: die Resultierende kommt aus 11 Stuetzwerten, darum groessere Toleranz
    local maxK = math.max(1, d.maxKraft)
    local tol = 1e-6
    for _, s in ipairs(m.St) do
        for _, f in ipairs({ 'q_pts', 'n_pts', 'gx_pts', 'gy_pts' }) do if s[f] and #s[f] == 11 then tol = 2e-3 end end
    end
    weg.abweichungen = {}
    for _, v in ipairs(m.vars) do
        if v.wert == nil or math.abs(v.wert - v.soll) > tol * maxK then
            weg.abweichungen[#weg.abweichungen + 1] = v
        end
    end
    if m.sym and not weg.unbestimmt then
        for _, v in ipairs(m.vars) do
            local z = v.sym and lgsWeg.zahl(v.sym)
            if z and math.abs(z - v.wert) > 1e-5 * maxK then v.symAbw = true; weg.abweichungen[#weg.abweichungen + 1] = v end
        end
    end
    -- Probe: alle Knotengleichungen und Uebergaenge
    weg.restMax = 0
    for _, liste in ipairs({ m.gleichungen, m.uebergaenge }) do
        for _, gl in ipairs(liste) do
            local s = 0
            for _, tm in ipairs(gl.terme) do s = s + tm.c * (zahlWert(tm) or 0) end
            weg.restMax = math.max(weg.restMax, math.abs(s))
        end
    end
    return weg
end

-- Anzahl Schritte je Regel (fuer Tests und Ueberblick)
function R.statistik(weg)
    local n = {}
    for _, s in ipairs(weg.schritte) do n[s.regel] = (n[s.regel] or 0) + 1 end
    return n
end

-- ---------------------------------------------------------------- Ausgabe als Text (ASCII)
-- Formatierung: Text (ASCII) oder LaTeX
local function texZahl(v)
    return (kurzZahl(v):gsub('%.', '{,}'))
end

-- CAS-Text als LaTeX: 2*F/3 - 4*l*q, sqrt(2)*F, q0
local function texSym(s)
    s = tostring(s):gsub('%s+', '')
    s = s:gsub('sqrt%(([^()]*)%)', '\\sqrt{%1}')
    s = s:gsub('(%a)(%d+)', '%1_{%2}')
    -- Summanden auf Klammerebene 0
    local teile, tiefe, von = {}, 0, 1
    for i = 1, #s do
        local c = s:sub(i, i)
        if c == '(' or c == '{' then tiefe = tiefe + 1
        elseif c == ')' or c == '}' then tiefe = tiefe - 1
        elseif (c == '+' or c == '-') and tiefe == 0 and i > 1 then
            teile[#teile + 1] = s:sub(von, i - 1)
            von = i
        end
    end
    teile[#teile + 1] = s:sub(von)
    local out = {}
    for _, tl in ipairs(teile) do
        local vz, rest = tl:match('^([%+%-]?)(.*)$')
        -- Bruch auf Klammerebene 0
        local tiefe2, pos = 0, nil
        for i = 1, #rest do
            local c = rest:sub(i, i)
            if c == '(' or c == '{' then tiefe2 = tiefe2 + 1
            elseif c == ')' or c == '}' then tiefe2 = tiefe2 - 1
            elseif c == '/' and tiefe2 == 0 then pos = i; break end
        end
        if pos then
            local z, n = rest:sub(1, pos - 1), rest:sub(pos + 1)
            n = n:gsub('^%((.*)%)$', '%1')
            rest = '\\frac{' .. z:gsub('%*', '\\,') .. '}{' .. n:gsub('%*', '\\,') .. '}'
        else
            rest = rest:gsub('%*', '\\,')
        end
        out[#out + 1] = vz .. rest
    end
    return (table.concat(out, ' '):gsub('([%+%-]) ', '%1'))
end

local function istSumme(s)
    local tiefe = 0
    for i = 2, #s do
        local c = s:sub(i, i)
        if c == '(' then tiefe = tiefe + 1 elseif c == ')' then tiefe = tiefe - 1
        elseif (c == '+' or c == '-') and tiefe == 0 then return true end
    end
    return false
end

-- Gleichung als Text: bekannte Kraefte mit tatsaechlichem Vorzeichen, die offene als Name.
-- offen: Menge der in diesem Schritt noch offenen Unbekannten
-- Selbstkontrolle: jede angezeigte Gleichung muss mit den Ergebnissen aufgehen (Vorzeichen und Namen so, wie sie
-- dastehen). Abweichungen landen hier, die Tests pruefen, dass die Liste leer bleibt.
R.anzeigeFehler = {}

local function gleichungText(m, gl, offen, tex)
    local probe, umfang = 0, 0
    local zahl = tex and texZahl or kurzZahl
    local symF = tex and texSym or function(s) return s end
    local mal = tex and ' \\cdot ' or '*'
    local function faktorText(ab, pot)
        if m.sym then
            local s = pvvLaenge(ab, pot):gsub('^%(', ''):gsub('%)$', '')
            if m.symbolisch and pot == 1 then
                local wert = ab / (symbLDummy or 1)
                if math.abs(wert - 1) < 1e-9 then return symF(symbLSym) end
                if s:match('^%-?%d+%.%d%d%d%d') then s = kurzZahl(wert) .. '*' .. symbLSym end
                return symF(s)
            end
            if nett(s) then return symF(s) end
        end
        return zahl(ab)
    end
    local out = {}
    for _, tm in ipairs(gl.terme) do
        local offenHier = tm.v and offen[tm.v]
        local vz = (tm.c >= 0) and 1 or -1
        local text
        if offenHier then
            local name = tm.v.name
            local c = tm.c
            local wertName = tm.v.wert or 0
            if tm.v.art == 'pendel' and not tm.hebel and not tm.moment then
                if gl.achse == 'H' then name = tm.v.nameH; c = c / tm.v.ex; wertName = wertName * tm.v.ex
                elseif gl.achse == 'V' then name = tm.v.nameV; c = c / tm.v.ey; wertName = wertName * tm.v.ey end
                vz = (c >= 0) and 1 or -1
            elseif tm.v.art == 'pendel' then
                wertName = wertName * ((math.abs(tm.v.ex) > 1e-12) and tm.v.ex or tm.v.ey)
            end
            local ab = math.abs(c)
            -- Beitrag so, wie er dasteht: Vorzeichen mal Hebel bzw. Faktor mal Wert der angeschriebenen Groesse
            local beitrag = vz * (tm.hebel or ab) * wertName
            probe = probe + beitrag
            umfang = umfang + math.abs(beitrag)
            if tm.hebel then text = name .. mal .. faktorText(tm.hebel, 1)
            elseif math.abs(ab - 1) > 1e-9 then text = faktorText(ab, 0) .. (tex and '\\,' or '*') .. name
            else text = name end
        else
            -- Wert in der Richtung des Terms: Pendelstab-Komponente bzw. Kraftsumme mit Faktor
            local grund = zahlWert(tm)
            local f = 1
            if not tm.hebel and not tm.moment and math.abs(math.abs(tm.c) - 1) > 1e-9 then f = math.abs(tm.c) end
            local zw = grund * f
            local vz0 = vz
            local beitrag = vz0 * zw * (tm.hebel or 1)
            probe = probe + beitrag
            umfang = umfang + math.abs(beitrag)
            local zs
            if m.sym then
                zs = tm.v and tm.v.sym or tm.sym or pvvLaenge(tm.w, 0)
                if math.abs(f - 1) > 1e-12 then zs = casText(pvvLaenge(f, 0) .. '*(' .. zs .. ')')
                elseif not tm.v and not tm.sym then zs = casText(zs) end
            end
            local leer
            if m.symbolisch and zs then leer = (zs == '0') else leer = math.abs(zw) < 1e-9 end
            if not leer then
                if m.sym and zs and nett(zs) then
                    if zs:sub(1, 1) == '-' and not istSumme(zs) then vz = -vz; zs = zs:sub(2) end
                    text = symF(zs)
                    if istSumme(zs) then text = '(' .. text .. ')' end
                else
                    if zw < 0 then vz = -vz end
                    text = zahl(math.abs(zw))
                end
                if tm.hebel then text = text .. mal .. faktorText(tm.hebel, 1) end
            end
        end
        if text then out[#out + 1] = (vz < 0 and '- ' or '+ ') .. text end
    end
    local s = table.concat(out, ' ')
    s = s:gsub('^%+ ', ''):gsub('^%- ', '-')
    if s == '' then s = '0' end
    -- nur pruefen, wenn alle Werte feststehen (am Ende des Weges)
    local fertig = true
    for _, tm in ipairs(gl.terme) do if tm.v and tm.v.wert == nil then fertig = false end end
    if fertig and math.abs(probe) > 1e-6 * math.max(1, umfang) then
        R.anzeigeFehler[#R.anzeigeFehler + 1] = s .. ' (Rest ' .. string.format('%.4g', probe) .. ')'
    end
    return s
end

local function offenAb(m, i)
    local offen = {}
    for _, v in ipairs(m.vars) do if (v.gesetzt or 0) >= i then offen[v] = true end end
    return offen
end

-- Beschriftung an einem Pfeil: lange Summen wie 20/9 + 3*sqrt(2)/4 stehen als Zahl, in den Gleichungen bleiben sie
-- exakt. Im symbolischen Modus gibt es keine Zahl, dort steht immer der Term.
local function kompakt(s)
    if symbolischer_modus then return true end
    return not istSumme(s)
end

local function wertVon(m, w, sym, tex)
    if m.sym and sym and nett(sym) then return tex and texSym(sym) or sym end
    return tex and texZahl(w) or kurzZahl(w)
end

-- Pendelstab auf Seite 3: V = k * H (k aus der Stabneigung, auch 1 oder -1); nil bei allen anderen.
-- Zweites Ergebnis: Zusatz zur Regel, das Teilsystem des Pendelstabs wie im Freischnitt der ersten Folie
local function pendelText(m, v, tex)
    if v.art ~= 'pendel' or math.abs(v.ex) < 1e-9 or math.abs(v.ey) < 1e-9 then return nil end
    local k = v.ey / v.ex
    local s = pvvLaenge(math.abs(k), 0):gsub('^%(', ''):gsub('%)$', '')
    local ks
    if nett(s) then ks = tex and texSym(s) or s else ks = tex and texZahl(math.abs(k)) or kurzZahl(math.abs(k)) end
    local eins = math.abs(math.abs(k) - 1) < 1e-9
    if eins then ks = '' else ks = ks .. (tex and '\\,' or '*') end
    local zusatz = (v.ts and not fachwerkModus) and (' (TS ' .. tostring(v.ts) .. ')') or nil
    return v.nameV .. ' = ' .. ((k < 0) and '-' or '') .. ks .. v.nameH, zusatz
end

local function ergebnisText(m, v, tex)
    if v.art == 'pendel' and math.abs(v.ex) > 1e-9 and math.abs(v.ey) > 1e-9 then
        local sh = m.sym and v.sym and casText(pvvLaenge(v.ex, 0) .. '*(' .. v.sym .. ')') or nil
        local sv = m.sym and v.sym and casText(pvvLaenge(v.ey, 0) .. '*(' .. v.sym .. ')') or nil
        return v.nameH .. ' = ' .. wertVon(m, v.wert * v.ex, sh, tex) .. (tex and ',\\quad ' or ', ') .. v.nameV .. ' = ' .. wertVon(m, v.wert * v.ey, sv, tex)
    end
    return v.name .. ' = ' .. wertVon(m, v.wert, v.sym, tex)
end

-- Uebergang zwischen Seite 2 und Seite 3 als Zeilen "Ziel = Ausdruck = Wert", je Richtung eine. ziel: die
-- bestimmte Groesse (H oder V eines Stuecks, ein Pendelstab, eine Gelenkkraft)
local function uebergangZeilen(m, tr, ziel, tex)
    local function wertVonEintrag(e)
        if e.komp then
            local c = e.komp
            return c.v.wert or 0, c.v.sym, c.name
        elseif e.pk then
            local ea = (e.achse == 'x') and e.pk.ex or e.pk.ey
            local sy = m.sym and e.pk.sym and casText(pvvLaenge(ea, 0) .. '*(' .. e.pk.sym .. ')') or nil
            return (e.pk.wert or 0) * ea, sy, (e.achse == 'x') and e.pk.nameH or e.pk.nameV
        elseif e.v then
            return e.v.wert or 0, e.v.sym, e.v.name
        end
        return e.w or 0, e.sym, nil
    end
    local function istZiel(e)
        return (e.komp and e.komp.v == ziel) or e.pk == ziel or (e.v and e.v == ziel)
    end
    local mal = tex and '\\,' or '*'
    local zeilen = {}
    for _, z in ipairs(tr.anzeige or {}) do
        local zi
        for _, e in ipairs(z) do if istZiel(e) and math.abs(e.k) > 1e-12 then zi = e end end
        if zi then
            local teile = {}
            for _, e in ipairs(z) do
                if e ~= zi and math.abs(e.k) > 1e-12 then
                    local r = -e.k / zi.k
                    local w, sy, name = wertVonEintrag(e)
                    local t
                    if name then
                        t = name
                    else
                        -- Last: als Zahl bzw. Term, nur wenn sie nicht null ist
                        if math.abs(w) > 1e-12 then
                            local s0 = m.sym and (sy or pvvLaenge(w, 0)) or nil
                            if s0 and nett(casText(s0)) then s0 = casText(s0) else s0 = nil end
                            if s0 and s0:sub(1, 1) == '-' and not istSumme(s0) then r = -r; s0 = s0:sub(2) end
                            if not s0 and w < 0 then r = -r end
                            t = s0 and (tex and texSym(s0) or s0) or (tex and texZahl(math.abs(w)) or kurzZahl(math.abs(w)))
                            if s0 and istSumme(s0) then t = '(' .. t .. ')' end
                        end
                    end
                    if t then
                        local ab = math.abs(r)
                        if math.abs(ab - 1) > 1e-9 then
                            local fs = pvvLaenge(ab, 0):gsub('^%(', ''):gsub('%)$', '')
                            fs = (m.sym and nett(fs)) and (tex and texSym(fs) or fs) or (tex and texZahl(ab) or kurzZahl(ab))
                            t = fs .. mal .. t
                        end
                        teile[#teile + 1] = ((r < 0) and '- ' or '+ ') .. t
                    end
                end
            end
            local rechts = table.concat(teile, ' '):gsub('^%+ ', ''):gsub('^%- ', '-')
            if rechts == '' then rechts = '0' end
            local wz, sz, nz = wertVonEintrag(zi)
            zeilen[#zeilen + 1] = nz .. ' = ' .. rechts .. ' = ' .. wertVon(m, wz, sz, tex)
        end
    end
    return zeilen
end

local function kopfText(s)
    if s.regel == 'knoten' then
        local t = s.teil
        if t.frei then return 'Freies Ende ' .. t.kurz end
        if t.art == 'lager' then
            local a, b = t.lager[1], t.lager[2]
            local w = (a.ay == 0 and b.ax == 0)
            if w and a.haelt and not b.haelt then return 'Lager ' .. t.kurz .. ' (hält nur horizontal)' end
            if w and b.haelt and not a.haelt then return 'Lager ' .. t.kurz .. ' (hält nur vertikal)' end
            return 'Lager ' .. t.kurz
        end
        if t.art == 'gelenk' then return (fachwerkModus and 'Knoten ' or 'Gelenk ') .. t.kurz end
        if t.art == 'resultierende' then return 'Resultierende ' .. t.kurz end
        return 'Knoten ' .. t.kurz
    end
    local function am(kp)
        if kp.ganz then return 'am Gesamtsystem' end
        return 'am Teilsystem ' .. kp.name
    end
    if s.regel == 'kraft' then return 'Kräftesumme ' .. am(s.koerper) end
    if s.regel == 'moment' then
        local P = s.punkt
        if P.schnitt then return 'Momentensumme um den Schnittpunkt ' .. P.name .. ' ' .. am(s.koerper) end
        return 'Momentensumme um ' .. P.name .. ' ' .. am(s.koerper)
    end
    if s.regel == 'block' then return #s.neu .. ' Gleichungen, ' .. #s.neu .. ' Unbekannte' end
    if s.regel == 'uebergang' then return 'Übergang an ' .. s.teil.kurz .. ' von Seite 2 auf Seite 3' end
    if s.regel == 'kopf' and s.art == 'symmetrisch' then
        return 'TS ' .. tostring(s.ts) .. ': symmetrische Querlast, Gelenke an beiden Enden, je Ende die Hälfte'
    end
    if s.regel == 'kopf' and s.art == 'durchP' then
        return 'Momentensumme um ' .. s.punkt.name .. ' ' .. am(s.koerper) .. ': alle bekannten Kräfte gehen durch ' .. s.punkt.name
    end
    return 'Statisch unbestimmt: Wert aus KGV/WGV übernommen'
end

local function ortText(s, gl)
    if s.regel ~= 'block' then return '' end
    if gl.art == 'uebergang' then return '' end
    if gl.teil then return ' ' .. gl.teil.kurz end
    if gl.koerper then return ' ' .. gl.koerper.name .. (gl.punkt and (' um ' .. gl.punkt.name) or '') end
    return ''
end

-- Bezeichnung einer Gleichung (Text)
local function vorText(gl)
    if gl.art == 'uebergang' then return 'Übergang ' .. gl.teil.kurz .. ((gl.achse == 'x' or gl.achse == 'y') and (' (' .. gl.achse .. ')') or '') end
    return (gl.achse == 'H' and 'Summe H') or (gl.achse == 'V' and 'Summe V') or (gl.achse == 'Q' and ('Quer am Ende ' .. gl.teil.kurz)) or 'Summe M'
end

-- Zeilen zu den Gelenkkraeften eines Schritts: Herleitung aus Seite 3 (vorher) und Uebertrag auf Seite 3 (nachher)
local function herleitungsZeilen(m, s, tex)
    local z = {}
    for _, v in ipairs(s.herleitung or {}) do
        for _, t in ipairs(uebergangZeilen(m, v.herleitung, v, tex)) do z[#z + 1] = t end
    end
    return z
end
-- Hinweis zum Bezugspunkt ausserhalb des Teilsystems: Text vor und nach den Namen (die Namen in Formelschrift)
local function aussenHinweis(s, tex)
    if not s.aussen or not s.punkt then return nil end
    local P, kp = s.punkt, s.koerper
    local pn = P.schnitt and 'S' or P.name
    local vor = P.schnitt and '' or (pn .. ' liegt nicht an ' .. (kp.ganz and 'diesem System' or kp.name) .. '. ')
    local namen = s.aussen.durch
    if #namen == 0 then
        if vor == '' then return nil end
        return (vor:gsub(' $', ''))
    end
    local n2 = {}
    for k, n in ipairs(namen) do n2[k] = tex and ('$' .. n .. '$') or n end
    local liste
    if #n2 == 1 then liste = n2[1]
    else liste = table.concat(n2, ', ', 1, #n2 - 1) .. ' und ' .. n2[#n2] end
    local verb = (#namen == 1) and 'geht' or 'gehen'
    local schluss = (#namen == 1) and ', sie fällt heraus.' or ', sie fallen heraus.'
    return vor .. 'Durch ' .. pn .. ' ' .. verb .. ' ' .. liste .. schluss
end

local function uebertragsZeilen(m, s, tex)
    local z = {}
    for _, u in ipairs(s.uebergang or {}) do
        for _, t in ipairs(uebergangZeilen(m, u.tr, u.var, tex)) do z[#z + 1] = t end
    end
    return z
end

function R.alsText(weg)
    if weg.fehler then return weg.fehler .. '\n' end
    local m = weg.m
    local o = {}
    for i, s in ipairs(weg.schritte) do
        local offen = offenAb(m, i)
        o[#o + 1] = string.format('%2d. %s', i, kopfText(s))
        local ah = aussenHinweis(s, false)
        if ah then o[#o + 1] = '      ' .. ah end
        for _, t in ipairs(herleitungsZeilen(m, s, false)) do o[#o + 1] = '      von Seite 3: ' .. t end
        for _, gl in ipairs(s.gl) do
            o[#o + 1] = '      ' .. vorText(gl) .. ortText(s, gl) .. ': ' .. gleichungText(m, gl, offen, false) .. ' = 0'
        end
        if s.regel ~= 'uebergang' then
            for _, v in ipairs(s.neu) do
                local pt, zusatz = pendelText(m, v, false)
                if pt then o[#o + 1] = '      ' .. v.regelName .. (zusatz or '') .. ': ' .. pt end
                o[#o + 1] = '      => ' .. ergebnisText(m, v, false)
            end
        end
        for _, t in ipairs(uebertragsZeilen(m, s, false)) do o[#o + 1] = '      ' .. t end
        if s.regel == 'uebergang' then
            for _, v in ipairs(s.neu) do
                local pt, zusatz = pendelText(m, v, false)
                if pt then o[#o + 1] = '      ' .. v.regelName .. (zusatz or '') .. ': ' .. pt .. ' => ' .. ergebnisText(m, v, false) end
            end
        end
    end
    local st = R.statistik(weg)
    for _, h in ipairs(weg.start or {}) do
        if fachwerkModus then table.insert(o, 1, 'Von Anfang an null (' .. h.regel .. ' ' .. h.lage .. '): ' .. table.concat(h.namen, ', '))
        else table.insert(o, 1, 'Von Anfang an null (' .. h.regel .. ', TS ' .. tostring(h.ts) .. ' ' .. h.lage .. '): ' .. table.concat(h.namen, ', ')) end
    end
    o[#o + 1] = string.format('Schritte: %d, davon Momentensummen: %d, Kopfrechnungen: %d, Kraftsummen: %d, Bloecke: %d%s',
        #weg.schritte, st.moment or 0, st.kopf or 0, st.kraft or 0, st.block or 0,
        weg.unbestimmt and (', aus KGV/WGV: ' .. weg.unbestimmt) or '')
    if #weg.abweichungen > 0 then
        local n = {}
        for _, v in ipairs(weg.abweichungen) do n[#n + 1] = v.name .. '=' .. tostring(v.wert) .. ' (FEM ' .. tostring(v.soll) .. ')' end
        o[#o + 1] = 'ACHTUNG, Abweichung gegen die FEM: ' .. table.concat(n, ', ')
    else
        o[#o + 1] = 'Alle Werte stimmen mit der FEM ueberein.'
    end
    -- Rueckrechnung auf N und Q
    local nq = R.schnittgroessen(weg)
    for _, e in ipairs(nq) do
        local teile = {}
        for _, en in ipairs(e.einStueck and { e.enden[1] } or e.enden) do
            teile[#teile + 1] = (e.einStueck and '' or (en.wo .. ': ')) .. 'N = ' .. wertVon(m, en.N, en.Ns, false)
                .. (fachwerkModus and '' or (', Q = ' .. wertVon(m, en.Q, en.Qs, false)))
        end
        o[#o + 1] = 'Stab ' .. e.stab .. ' (' .. e.von .. ' nach ' .. e.nach .. '): ' .. table.concat(teile, '; ')
    end
    for _, a in ipairs(weg.nqAbweichungen or {}) do o[#o + 1] = 'ACHTUNG N/Q: ' .. a end
    return table.concat(o, '\n') .. '\n'
end

-- Schritt i als LaTeX: Ueberschrift (Text) und Formelzeilen (ohne $)
function R.schrittTex(weg, i, getrennt)
    local m = weg.m
    local s = weg.schritte[i]
    local offen = offenAb(m, i)
    local zeilen = {}
    local vorne, hinten = {}, {}
    local hinweisText = aussenHinweis(s, true)
    for _, t in ipairs(herleitungsZeilen(m, s, true)) do vorne[#vorne + 1] = '\\text{von Seite 3:}\\ ' .. t end
    for _, t in ipairs(uebertragsZeilen(m, s, true)) do hinten[#hinten + 1] = t end
    local function fertig(z)
        local neu = {}
        for _, x in ipairs(vorne) do neu[#neu + 1] = x end
        for _, x in ipairs(z) do neu[#neu + 1] = x end
        for _, x in ipairs(hinten) do neu[#neu + 1] = x end
        return { kopf = kopfText(s), zeilen = neu, hinweis = hinweisText }
    end
    if s.regel == 'uebergang' then
        -- schraeger Pendelstab: aus H folgt V (bzw. umgekehrt)
        for _, v in ipairs(s.neu) do
            local pt, zusatz = pendelText(m, v, true)
            if pt then hinten[#hinten + 1] = '\\text{' .. v.regelName .. (zusatz or '') .. ':}\\ ' .. pt .. '\\;\\Rightarrow\\; ' .. ergebnisText(m, v, true) end
        end
        return fertig({})
    end
    for _, gl in ipairs(s.gl) do
        local vor
        if gl.art == 'uebergang' then
            vor = '\\text{Übergang ' .. gl.teil.kurz .. '}'
        elseif gl.achse == 'M' then
            local P = s.punkt or gl.punkt
            local nm = P and (P.schnitt and 'S' or P.name) or ''
            vor = '\\circlearrowleft\\sum M^{(' .. nm .. ')}'
        elseif gl.achse == 'Q' then
            vor = '\\text{Ende ' .. gl.teil.kurz .. '}'
        else
            vor = '\\sum ' .. gl.achse
        end
        local ort = ortText(s, gl)
        if ort ~= '' then ort = '\\ \\text{(' .. ort:sub(2) .. ')}' end
        zeilen[#zeilen + 1] = vor .. ort .. ':\\;' .. gleichungText(m, gl, offen, true) .. ' = 0'
    end
    local erg = {}
    for _, v in ipairs(s.neu) do erg[#erg + 1] = ergebnisText(m, v, true) end
    local e = table.concat(erg, ',\\quad ')
    -- Pendelstab: das Verhaeltnis von H und V (bzw. G_x und G_y) steht als eigene Zeile vor dem Ergebnis
    local hinweise = {}
    for _, v in ipairs(s.neu) do
        local pt, zusatz = pendelText(m, v, true)
        if pt then hinweise[#hinweise + 1] = '\\text{' .. v.regelName .. (zusatz or '') .. ':}\\ ' .. pt end
    end
    if #hinweise > 0 then
        local neu = {}
        for _, z in ipairs(zeilen) do neu[#neu + 1] = z end
        for _, h in ipairs(hinweise) do neu[#neu + 1] = h end
        neu[#neu + 1] = '\\Rightarrow\\; ' .. e
        return fertig(neu)
    end
    if getrennt then
        if s.regel == 'knoten' then
            local neu = {}
            for k, gl in ipairs(s.gl) do
                neu[#neu + 1] = zeilen[k]
                neu[#neu + 1] = '\\Rightarrow\\; ' .. ergebnisText(m, gl.var, true)
            end
            zeilen = neu
        else
            zeilen[#zeilen + 1] = '\\Rightarrow\\; ' .. e
        end
    elseif #s.gl == 1 then
        zeilen[1] = zeilen[1] .. ' \\;\\Rightarrow\\; ' .. e
    else
        -- mehrere Gleichungen: je Gleichung ihr Ergebnis, wenn es eine pro Unbekannter ist (Knoten)
        if s.regel == 'knoten' then
            for k, gl in ipairs(s.gl) do zeilen[k] = zeilen[k] .. ' \\;\\Rightarrow\\; ' .. ergebnisText(m, gl.var, true) end
        else
            zeilen[#zeilen + 1] = '\\Rightarrow\\; ' .. e
        end
    end
    return fertig(zeilen)
end

-- Ausgangslage als LaTeX-Zeilen: Komponenten, die von Anfang an null sind
function R.startTex(weg)
    local z = {}
    for _, h in ipairs(weg.start or {}) do
        if fachwerkModus then z[#z + 1] = h.regel .. ' (' .. h.lage .. '): $' .. table.concat(h.namen, ' = ') .. ' = 0$'
        else z[#z + 1] = h.regel .. ' (TS ' .. tostring(h.ts) .. ', ' .. h.lage .. '): $' .. table.concat(h.namen, ' = ') .. ' = 0$' end
    end
    return z
end

-- Lagerkraefte als Liste { name, text } (LaTeX) fuer die Ergebnisuebersicht
function R.lagerTex(weg)
    local m = weg.m
    local out = {}
    for _, v in ipairs(m.vars) do
        if v.art == 'lager' then
            local w = wertVon(m, v.wert, v.sym, true)
            local einheit = m.symbolisch and '' or (v.istMoment and '\\,\\mathrm{kNm}' or '\\,\\mathrm{kN}')
            out[#out + 1] = { text = v.name .. ' = ' .. w .. einheit, schritt = v.gesetzt or 0 }
        end
    end
    return out
end

-- Beschriftung eines Pfeils von Seite 3 im symbolischen Modus: Betrag in Pfeilrichtung als Term ($...$), nil = Zahl
function R.beschriftung(weg, tag)
    local m = weg.m
    if not m.sym or not tag or (weg.unbestimmt and m.symbolisch) then return nil end
    local function betrag(ausdruck, zahlwert)
        if not ausdruck then return nil end
        local s = casText(((zahlwert < 0) and '-(' or '(') .. ausdruck .. ')')
        if not nett(s) or not kompakt(s) then return nil end
        return '$' .. texSym(s) .. '$'
    end
    if tag.sn then
        local st = tag.sn.stueck
        if st.last then return nil end
        local v, c
        if st.pendel then v = st.pendel.var; c = math.abs((tag.achse == 'H') and st.pendel.ex or st.pendel.ey)
        else v = (tag.achse == 'H') and st.H or st.V; c = 1 end
        if not (v and v.sym) then return nil end
        if math.abs(c) < 1e-12 then return nil end
        return betrag(pvvLaenge(c, 0) .. '*(' .. v.sym .. ')', v.wert * c)
    end
    if tag.lager then
        local teile, z = {}, 0
        for _, v in ipairs(tag.lager.vars or {}) do
            local c = (tag.achse == 'x') and v.cx or v.cy
            if math.abs(c) > 1e-9 then
                if not v.sym then return nil end
                teile[#teile + 1] = pvvLaenge(c, 0) .. '*(' .. v.sym .. ')'
                z = z + c * v.wert
            end
        end
        if #teile == 0 then return nil end
        return betrag(table.concat(teile, '+'), z)
    end
    if tag.last then
        local t = tag.last
        local s = (tag.achse == 'x') and t.symX or t.symY
        local z = (tag.achse == 'x') and t.last.fx or -t.last.fy
        return betrag(s or pvvLaenge(z, 0), z)
    end
    if tag.mVar then
        local v = tag.mVar.mVar
        if not (v and v.sym) then return nil end
        return betrag(v.sym, v.wert)
    end
    return nil
end

-- Freischnitt des Koerpers von Schritt i (Moment- und Kraftsummen): bekannte Kraefte mit Wert in ihrer wahren
-- Richtung, offene mit Namen in positiver Richtung. Koordinaten in Metern, y nach oben. nil ohne Koerper.
function R.freischnitt(weg, i)
    local m, s = weg.m, weg.schritte[i]
    local kp = s and s.koerper
    if not kp then return nil end
    local d = m.d
    local fs = { segmente = {}, pfeile = {}, nullen = {}, momente = {}, knoten = {}, punkte = {}, punkt = s.punkt, name = kp.name,
                 punktName = s.aussen and s.punkt and (s.punkt.schnitt and 'S' or s.punkt.name) or nil }
    local neu = {}
    for _, v in ipairs(s.neu) do neu[v] = true end
    local function farbeVon(v)
        if not v then return 'twrot' end
        if v.art == 'lager' then return 'twlager' end
        return 'twgruen'
    end
    -- eine Kraft in Richtung (cx, cy) je Einheit der angeschriebenen Groesse. wertFn: Wert und Text der Groesse
    -- (bei der Gelenkkraft eines Pendelstabs mit Versatz), bekannt: ob sie in diesem Schritt schon feststeht
    local function pfeil(f, cx, cy, name, w0, s0, bekannt)
        local b = math.sqrt(cx * cx + cy * cy)
        if b < 1e-12 then return end
        local v = f.v
        local e = { x = f.zx, y = f.zy, farbe = farbeVon(v), neu = v and neu[v] or false }
        if not bekannt then
            -- positive Richtung der angeschriebenen Groesse (wie auf Seite 2)
            e.dx, e.dy = cx / b, cy / b
            e.text = '$' .. name .. '$'
        else
            local w = w0 * b
            if math.abs(w) < 1e-9 then
                e.dx, e.dy = cx / b, cy / b
                fs.nullen[#fs.nullen + 1] = e
                return
            end
            local vz = (w0 < 0) and -1 or 1
            e.dx, e.dy = vz * cx / b, vz * cy / b
            local st
            if m.sym then
                st = s0 or pvvLaenge(w0, 0)
                st = casText(((vz < 0) and '-(' or '(') .. pvvLaenge(b, 0) .. '*(' .. st .. '))')
            end
            if st and not kompakt(st) then st = nil end
            e.text = '$' .. wertVon(m, math.abs(w), st, true) .. '$'
        end
        fs.pfeile[#fs.pfeile + 1] = e
    end
    for _, f in ipairs(kp.kraefte) do
        local v = f.v
        if v then
            pfeil(f, f.cx, f.cy, v.name, v.wert or 0, v.sym, (v.gesetzt or 0) < i)
        else
            pfeil(f, f.cx, f.cy, f.name or 'R', f.w, f.sym, true)
        end
    end
    for _, mo in ipairs(kp.momente) do
        if mo.x then
            local v = mo.v
            local bekannt = (not v) or (v.gesetzt or 0) < i
            local e = { x = mo.x, y = mo.y, farbe = v and 'twlager' or 'twrot', neu = v and neu[v] or false }
            if not bekannt then
                e.uz, e.text = false, v.name
            else
                local w = v and v.wert or mo.w
                if math.abs(w) > 1e-9 then
                    e.uz = w < 0
                    local st = m.sym and (v and v.sym or mo.sym or pvvLaenge(w, 0)) or nil
                    if st then st = casText(((w < 0) and '-(' or '(') .. st .. ')') end
                    if st and not kompakt(st) then st = nil end
                    e.text = wertVon(m, math.abs(w), st, true)
                end
            end
            if e.text then fs.momente[#fs.momente + 1] = e end
        end
    end
    -- Stabstuecke und Knoten
    for _, st in ipairs(d.stuecke) do
        if kp.menge[m.scheibe(st.stab)] then
            local q = {}
            if st.punkte then for _, p in ipairs(st.punkte) do q[#q + 1] = { x = p.x, y = -p.y } end
            else q = { { x = st.a.x, y = -st.a.y }, { x = st.b.x, y = -st.b.y } } end
            fs.segmente[#fs.segmente + 1] = q
        end
    end
    for _, t in ipairs(d.teile) do
        if t.art == 'resultierende' then
            if kp.menge[m.scheibe(t.stab)] then fs.punkte[#fs.punkte + 1] = { x = t.x, y = -t.y } end
        else
            local drin, gel, rs = false, m.K[t.idx] and m.K[t.idx].gelenk, {}
            for _, sn in ipairs(m.schnitteVon[t] or {}) do
                if kp.menge[m.scheibe(sn.stueck.stab)] then
                    drin = true
                    rs[#rs + 1] = { dx = sn.dx, dy = -sn.dy }
                    if sn.gelenk == 'M' then gel = true end
                end
            end
            if drin and not t.frei then
                local lager = false
                for _, f in ipairs(kp.kraefte) do if f.v and f.v.art == 'lager' and f.v.teil == t then lager = true end end
                fs.knoten[#fs.knoten + 1] = { x = t.x, y = -t.y, name = t.kurz, gelenk = gel and true or false, lager = lager, stummel = rs }
            end
        end
    end
    return fs
end

-- ---------------------------------------------------------------- Rueckrechnung auf N und Q
-- Je Stab aus H und V an seinen Enden mit cos und sin der Stabneigung (alpha von der x-Achse gegen den
-- Uhrzeigersinn, y oben, vom Stabanfang zum Stabende):
--   N = H cos(alpha) + V sin(alpha),   Q = H sin(alpha) - V cos(alpha)
-- mit H und V des Stabstuecks an diesem Ende (Kraft auf das Knotenstueck am Anfang des Stuecks). Beim geraden
-- Stab gilt das fuer jedes Stueck, also an beiden Enden mit denselben Formeln. Boegen: Tangente am Ende und die
-- Pfeile am Knoten (am Stabende mit umgekehrtem Vorzeichen). N positiv als Zug, Q positiv zur gestrichelten Faser
-- (rechts vom Stabanfang zum Stabende), wie im Programm; jede Zahl wird gegen die FEM geprueft.
function R.schnittgroessen(weg)
    local m = weg.m
    if not m or weg.fehler then return {} end
    local d = m.d
    local liste = {}
    weg.nqAbweichungen = {}
    local groesst = math.max(1, d.maxKraft)
    for i, s in ipairs(m.St) do
        local snA, snB
        for _, sn in ipairs(d.schnitte) do
            if sn.stueck.stab == i and sn.teil.art ~= 'resultierende' then
                if sn.teil.idx == s.k1 and not snA then snA = sn elseif sn.teil.idx == s.k2 then snB = sn end
            end
        end
        if snA and snB and s.k1 ~= s.k2 then
            local k1, k2 = m.K[s.k1], m.K[s.k2]
            local e = { stab = i, snA = snA, snB = snB, von = snA.teil.kurz, nach = snB.teil.kurz, bogen = snA.stueck.punkte ~= nil, enden = {} }
            e.dx, e.dy = k2.x - k1.x, -(k2.y - k1.y)
            e.L = math.sqrt(e.dx * e.dx + e.dy * e.dy)
            e.einStueck = (not e.bogen) and snA.stueck == snB.stueck
            for _, sn in ipairs({ snA, snB }) do
                local amA = (sn == snA)
                local st = sn.stueck
                local tx, ty = sn.dx, -sn.dy
                local cs, sn2 = amA and tx or -tx, amA and ty or -ty
                local H, V, Hs, Vs, Hn, Vn, sigma
                if not e.bogen then
                    sigma = 1
                    if st.pendel then
                        local pv = st.pendel
                        local v = pv.var
                        H, V = pv.f * v.wert * pv.ex, pv.f * v.wert * pv.ey
                        Hn, Vn = v.nameH, v.nameV
                        if m.sym and v.sym then
                            Hs = casText(pvvLaenge(pv.f * pv.ex, 0) .. '*(' .. v.sym .. ')')
                            Vs = casText(pvvLaenge(pv.f * pv.ey, 0) .. '*(' .. v.sym .. ')')
                        end
                    else
                        H, V = st.H.wert, st.V.wert
                        Hn, Vn, Hs, Vs = st.H.name, st.V.name, st.H.sym, st.V.sym
                    end
                else
                    -- Bogen: Pfeile am Knoten
                    sigma = amA and 1 or -1
                    H, V = 0, 0
                    local th, tv = {}, {}
                    for _, c in ipairs(m.schnittKraft(sn, 1)) do
                        local w = c.v and c.v.wert or c.w
                        H, V = H + c.cx * w, V + c.cy * w
                        if m.sym then
                            local sx = c.v and c.v.sym or c.sym or pvvLaenge(c.w, 0)
                            if math.abs(c.cx) > 1e-12 then th[#th + 1] = pvvLaenge(c.cx, 0) .. '*(' .. sx .. ')' end
                            if math.abs(c.cy) > 1e-12 then tv[#tv + 1] = pvvLaenge(c.cy, 0) .. '*(' .. sx .. ')' end
                        end
                    end
                    if m.sym then
                        Hs = (#th > 0) and casText(table.concat(th, '+')) or '0'
                        Vs = (#tv > 0) and casText(table.concat(tv, '+')) or '0'
                    end
                end
                local N = sigma * (H * cs + V * sn2)
                local Q = sigma * (H * sn2 - V * cs)
                local Ns, Qs
                if m.sym and Hs and Vs then
                    local c, si = pvvLaenge(cs, 0), pvvLaenge(sn2, 0)
                    Ns = casText(pvvLaenge(sigma, 0) .. '*((' .. Hs .. ')*' .. c .. '+(' .. Vs .. ')*' .. si .. ')')
                    Qs = casText(pvvLaenge(sigma, 0) .. '*((' .. Hs .. ')*' .. si .. '-(' .. Vs .. ')*' .. c .. ')')
                end
                local ende = { amA = amA, wo = (amA and 'Anfang ' or 'Ende ') .. sn.teil.kurz, stueck = st.kurz, cs = cs, sn = sn2, sigma = sigma,
                               H = H, V = V, Hs = Hs, Vs = Vs, Hn = Hn, Vn = Vn, N = N, Q = Q, Ns = Ns, Qs = Qs }
                -- Gegenpruefung mit der FEM (Bogen: die FEM-Werte gehoeren zum ersten bzw. letzten Teilstab)
                local sl = s.s_local
                if sl and not e.bogen then
                    local sollN, sollQ
                    if amA then sollN, sollQ = -sl[1], -sl[2] else sollN, sollQ = sl[4], sl[5] end
                    if math.abs(sollN - N) > 1e-5 * groesst or math.abs(sollQ - Q) > 1e-5 * groesst then
                        weg.nqAbweichungen[#weg.nqAbweichungen + 1] = string.format('Stab %d %s: N %.6g (FEM %.6g), Q %.6g (FEM %.6g)', i, ende.wo, N, sollN, Q, sollQ)
                    end
                end
                if m.sym and Ns then
                    local zN, zQ = lgsWeg.zahl(Ns), lgsWeg.zahl(Qs)
                    if (zN and math.abs(zN - N) > 1e-5 * groesst) or (zQ and math.abs(zQ - Q) > 1e-5 * groesst) then
                        weg.nqAbweichungen[#weg.nqAbweichungen + 1] = 'Stab ' .. i .. ' ' .. ende.wo .. ': Term passt nicht zur Zahl'
                    end
                end
                e.enden[#e.enden + 1] = ende
            end
            liste[#liste + 1] = e
        end
    end
    return liste
end

-- Laenge bzw. Faktor als LaTeX (exakt, symbolisch als Vielfaches von l)
local function laengeTex(m, x)
    if m.sym then
        local s = pvvLaenge(x, m.symbolisch and 1 or 0):gsub('^%(', ''):gsub('%)$', '')
        if m.symbolisch or nett(s) then return texSym(s) end
    end
    return texZahl(x)
end
local function exaktTex(m, z)
    if m.sym then
        local s = pvvLaenge(z, 0):gsub('^%(', ''):gsub('%)$', '')
        if nett(s) then return texSym(s) end
    end
    return texZahl(z)
end
local function geklammert(m, w, s)
    local t = wertVon(m, w, s, true)
    if t:sub(1, 1) == '-' or istSumme(t) then t = '(' .. t .. ')' end
    return t
end

-- Fachwerkstab: N aus H und V wie von Hand, Betrag ueber die Wurzel, Vorzeichen aus dem Bild (zeigen H und V
-- am Knotenstueck vom Knoten weg, zieht der Stab: Zug). Waagerecht bzw. senkrecht reicht H bzw. V.
local function fachwerkStabTex(m, e)
    local en = e.enden[1]
    local z = {}
    local nN = 'N_{' .. e.stab .. '}'
    local erg = wertVon(m, en.N, en.Ns, true)
    local art
    if math.abs(en.N) < 1e-9 * math.max(1, m.d.maxKraft) then art = 'Nullstab'
    elseif en.N > 0 then art = 'Zug' else art = 'Druck' end
    local vz = (en.N < 0) and '-' or ''
    -- Betrag eines Wertes als LaTeX (symbolisch nur, wenn der Term ein einfaches Produkt ist)
    local function betrag(w, sym)
        local t = wertVon(m, math.abs(w), (sym and not tostring(sym):sub(2):find('[%+%-]')) and (tostring(sym):gsub('^%-', '')) or nil, true)
        if istSumme(t) or t:find('\\frac', 1, true) or t:find('\\sqrt', 1, true) then t = '\\left(' .. t .. '\\right)' end
        return t
    end
    if math.abs(en.sn) < 1e-9 then
        z[#z + 1] = nN .. ' = ' .. vz .. '|' .. en.Hn .. '| = ' .. erg .. '\\quad\\text{(' .. art .. ')}'
    elseif math.abs(en.cs) < 1e-9 then
        z[#z + 1] = nN .. ' = ' .. vz .. '|' .. en.Vn .. '| = ' .. erg .. '\\quad\\text{(' .. art .. ')}'
    else
        z[#z + 1] = nN .. ' = ' .. vz .. '\\sqrt{' .. en.Hn .. '^2 + ' .. en.Vn .. '^2} = ' .. vz .. '\\sqrt{'
            .. betrag(en.H, en.Hs) .. '^2 + ' .. betrag(en.V, en.Vs) .. '^2} = ' .. erg .. '\\quad\\text{(' .. art .. ')}'
    end
    return { kopf = 'Stab ' .. e.stab .. ' von ' .. e.von .. ' nach ' .. e.nach, zeilen = z }
end

-- Ein Stab der Rueckrechnung als LaTeX: Ueberschrift und Formelzeilen (ohne $)
function R.schnittTex(weg, e)
    local m = weg.m
    if fachwerkModus and not e.bogen then return fachwerkStabTex(m, e) end
    local z = {}
    local kopf = 'Stab ' .. e.stab .. ' von ' .. e.von .. ' nach ' .. e.nach
    if not e.bogen then
        z[#z + 1] = '\\Delta x = ' .. laengeTex(m, e.dx) .. ',\\quad \\Delta y = ' .. laengeTex(m, e.dy) .. ',\\quad L = ' .. laengeTex(m, e.L)
        local c, s = e.dx / e.L, e.dy / e.L
        z[#z + 1] = '\\cos\\alpha = \\frac{\\Delta x}{L} = ' .. exaktTex(m, c) .. ',\\quad \\sin\\alpha = \\frac{\\Delta y}{L} = ' .. exaktTex(m, s)
    else
        kopf = kopf .. ' (Bogen: Tangente an den Enden)'
    end
    local enden = e.einStueck and { e.enden[1] } or e.enden
    for _, en in ipairs(enden) do
        -- Anfang bzw. Ende als eigene Zeile, damit die Formeln in eine schmale Spalte passen
        if not e.einStueck then
            z[#z + 1] = '\\textit{' .. en.wo .. ((not e.bogen) and (' (Stück ' .. en.stueck .. ')') or '') .. '}'
        end
        local wo = ''
        local cT, sT = exaktTex(m, en.cs), exaktTex(m, en.sn)
        local Ntext, Qtext
        local erg = function(w, s) return wertVon(m, w, s, true) end
        if not e.bogen then
            local Hn, Vn = en.Hn, en.Vn
            if math.abs(en.sn) < 1e-9 then
                local vzN = (en.cs > 0) and '' or '-'
                local vzQ = (en.cs > 0) and '-' or ''
                Ntext = 'N = ' .. vzN .. Hn .. ' = ' .. erg(en.N, en.Ns)
                Qtext = 'Q = ' .. vzQ .. Vn .. ' = ' .. erg(en.Q, en.Qs)
            elseif math.abs(en.cs) < 1e-9 then
                local vz = (en.sn > 0) and '' or '-'
                Ntext = 'N = ' .. vz .. Vn .. ' = ' .. erg(en.N, en.Ns)
                Qtext = 'Q = ' .. vz .. Hn .. ' = ' .. erg(en.Q, en.Qs)
            else
                Ntext = 'N = ' .. Hn .. '\\cos\\alpha + ' .. Vn .. '\\sin\\alpha = ' .. geklammert(m, en.H, en.Hs) .. ' \\cdot ' .. cT
                    .. ' + ' .. geklammert(m, en.V, en.Vs) .. ' \\cdot ' .. sT .. ' = ' .. erg(en.N, en.Ns)
                Qtext = 'Q = ' .. Hn .. '\\sin\\alpha - ' .. Vn .. '\\cos\\alpha = ' .. geklammert(m, en.H, en.Hs) .. ' \\cdot ' .. sT
                    .. ' - ' .. geklammert(m, en.V, en.Vs) .. ' \\cdot ' .. cT .. ' = ' .. erg(en.Q, en.Qs)
            end
        else
            local vz = (en.sigma < 0) and '-' or ''
            z[#z + 1] = wo .. '\\cos\\alpha = ' .. cT .. ',\\quad \\sin\\alpha = ' .. sT
            wo = ''
            Ntext = 'N = ' .. vz .. '(H\\cos\\alpha + V\\sin\\alpha) = ' .. erg(en.N, en.Ns)
            Qtext = 'Q = ' .. vz .. '(H\\sin\\alpha - V\\cos\\alpha) = ' .. erg(en.Q, en.Qs)
        end
        z[#z + 1] = wo .. Ntext
        z[#z + 1] = Qtext
    end
    local hinweis
    if not e.einStueck and not e.bogen then
        hinweis = 'Dazwischen springen N und Q an Einzellasten, unter Streckenlasten verlaufen sie mit der Last.'
    end
    return { kopf = kopf, zeilen = z, hinweis = hinweis }
end

-- Der ganze Weg als LaTeX-Liste. bild(i): optional, LaTeX-Code eines Freischnitts zu Schritt i
function R.alsTex(weg, bild)
    if weg.fehler then return '% ' .. weg.fehler .. '\n' end
    local o = { '\\begin{enumerate}' }
    for i = 1, #weg.schritte do
        local st = R.schrittTex(weg, i)
        o[#o + 1] = '  \\item \\textbf{' .. st.kopf .. '}\\\\'
        if st.hinweis then o[#o + 1] = '    ' .. st.hinweis .. '\\\\' end
        for k, z in ipairs(st.zeilen) do
            o[#o + 1] = '    $' .. z .. '$' .. ((k < #st.zeilen) and '\\\\' or '')
        end
        local b = bild and bild(i)
        if b then o[#o + 1] = '    \\par\\medskip\\noindent ' .. b .. '\\par\\medskip' end
    end
    o[#o + 1] = '\\end{enumerate}'
    -- Rueckrechnung auf N und Q
    local nq = R.schnittgroessen(weg)
    if #nq > 0 then
        o[#o + 1] = fachwerkModus and ('\\paragraph{Rückrechnung auf N} ' .. R.fachwerkFuss)
            or '\\paragraph{Rückrechnung auf N und Q} N als Zug positiv, Q positiv zur gestrichelten Faser (rechts vom Stabanfang zum Stabende).'
        o[#o + 1] = '\\begin{itemize}'
        for _, e in ipairs(nq) do
            local st = R.schnittTex(weg, e)
            o[#o + 1] = '  \\item \\textbf{' .. st.kopf .. '}\\\\'
            for k, z in ipairs(st.zeilen) do
                local zeile = z:find('^\\textit') and z or ('$' .. z .. '$')
                o[#o + 1] = '    ' .. zeile .. ((k < #st.zeilen or st.hinweis) and '\\\\' or '')
            end
            if st.hinweis then o[#o + 1] = '    ' .. st.hinweis end
        end
        o[#o + 1] = '\\end{itemize}'
    end
    return table.concat(o, '\n')
end

R.kurzZahl = kurzZahl
R.texSym = texSym
R.fachwerkFuss = 'Im Fachwerk gibt es nur Normalkräfte. Der Betrag folgt aus $|N| = \\sqrt{H^2 + V^2}$, das Vorzeichen aus dem Bild: '
    .. 'Zeigen H und V am Knotenstück vom Knoten weg, zieht der Stab am Knoten (Zug, $N > 0$), sonst drückt er (Druck, $N < 0$).'
return R
