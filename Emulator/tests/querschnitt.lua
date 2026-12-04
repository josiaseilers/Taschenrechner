-- Querschnitt.lua gegen Handrechnung: Querschnittswerte, Anzeige, sigma, Schub, Torsion.
-- Interne Koordinaten: u nach rechts, v nach oben. Standardanzeige (rotation 180): y = -u, z = -v.
-- Aufruf: luajit Emulator/tests/querschnitt.lua [Filter]
local T = dofile((debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ".\\") .. 'qs_common.lua')
local Q, P = T.Q, T.P
local fall, zahl, wahr = T.fall, T.zahl, T.wahr

-- Traegheitsmoment um eine Schwerachse mit Richtung theta (intern, gegen den Uhrzeigersinn ab u)
local function I_achse(r, theta)
    return r.IyS * math.cos(theta) ^ 2 + r.IzS * math.sin(theta) ^ 2 + r.IyzS * math.sin(2 * theta)
end

-- ============================================================ Querschnittswerte
fall('1 Kreisabschnitt', function()
    T.abschnitt('Befund 1: Kreisabschnitt (Segment) R=1, 120 Grad, symmetrisch zur senkrechten Achse')
    local R, a1, a2 = 1, math.rad(30), math.rad(150)
    T.massiv({ type = 'segment', points = { P(0, 0), P(R * math.cos(a1), R * math.sin(a1)), P(R * math.cos(a2), R * math.sin(a2)) } })
    local r = T.rechne()
    -- Referenz: Streifenintegration ueber v von R*cos(60) bis R
    local n, v0 = 200000, R * math.cos(math.rad(60))
    local A, Sv, Ivv, Iuu = 0, 0, 0, 0
    local dv = (R - v0) / n
    for i = 0, n - 1 do
        local v = v0 + (i + 0.5) * dv
        local b = 2 * math.sqrt(R ^ 2 - v ^ 2)
        A, Sv, Ivv, Iuu = A + b * dv, Sv + v * b * dv, Ivv + v ^ 2 * b * dv, Iuu + b ^ 3 / 12 * dv
    end
    local vs = Sv / A
    zahl('A', r.A, A, 1e-6)
    zahl('z-Schwerpunkt (intern v_s)', r.zs, vs, 1e-6)
    zahl('I um waagerechte Schwerachse (IyS)', r.IyS, Ivv - A * vs ^ 2, 1e-5)
    zahl('I um senkrechte Schwerachse (IzS)', r.IzS, Iuu, 1e-5)
    T.reset()
    T.massiv({ type = 'segment', points = { P(0, 0), P(4, 0), P(0, 4) } })
    r = T.rechne()
    zahl('Viertelkreis-Abschnitt R=4: I_1,S = 7.599', r.I1, 7.599, 2e-4)
    zahl('Viertelkreis-Abschnitt R=4: I_2,S = 0.4326', r.I2, 0.4326, 2e-4)
end)

fall('2 Numerische Teilflaechen', function()
    T.abschnitt('Befund 2: numerisch addierte Ueberlappung, 6x2-Rechteck aus zwei Rechtecken')
    T.massiv({ type = 'rect', points = { P(0, 0), P(4, 2) } })
    T.massiv({ type = 'rect', points = { P(2, 0), P(6, 2) }, is_numeric = true })
    local r = T.rechne()
    zahl('A = 12', r.A, 12, 5e-3)
    zahl('IyS = 6*2^3/12 = 4', r.IyS, 4, 1e-2)
    zahl('IzS = 2*6^3/12 = 36', r.IzS, 36, 1e-2)
    zahl('I_1,S = 36', r.I1, 36, 1e-2)
    zahl('I_2,S = 4', r.I2, 4, 1e-2)
end)

fall('3 Halbkreis an Rechteck', function()
    T.abschnitt('Ueberlappungserkennung: Rechteck 4x4 + Halbkreis r=2 an der Kante (Beispiel mit Screenshot)')
    T.massiv({ type = 'rect', points = { P(0, 0), P(4, 4) } })
    local halb = { type = 'sector', points = { P(4, 2), P(4, 0), P(4, 4) } }
    wahr('Kantenberuehrung ist keine Ueberlappung', Q.overlap(halb) == 'none', Q.overlap(halb))
    T.massiv(halb)
    local r = T.rechne()
    zahl('A = 16 + 2 pi', r.A, 16 + 2 * math.pi, 1e-9)
    zahl('u_s = 2.80328', r.ys, 2.803279, 1e-5)
    zahl('IyS = 27.6165', r.IyS, 27.61652, 1e-5)
    zahl('IzS = 59.7041', r.IzS, 59.70407, 1e-5)
    -- echte Ueberlappungen muessen weiter erkannt werden
    wahr('schmaler Streifen (3.3..8) ueberlappt', Q.overlap({ type = 'rect', points = { P(3.3, 0), P(8, 4) } }) == 'partial')
    wahr('Halbkreis 1 mm hineingeschoben ueberlappt', Q.overlap({ type = 'sector', points = { P(3, 2), P(3, 0), P(3, 4) } }) == 'partial')
    wahr('Kreis ganz innen -> Loch', Q.overlap({ type = 'circle', points = { P(2, 2), P(3, 2) } }) == 'inside')
    wahr('Rechteck links daneben -> keine Ueberlappung', Q.overlap({ type = 'rect', points = { P(-4, 0), P(0, 4) } }) == 'none')
end)

fall('10 Widerstandsmoment Halbkreis', function()
    T.abschnitt('Befund 10: Widerstandsmoment Halbkreis R=3 (oben)')
    T.massiv({ type = 'sector', points = { P(0, 0), P(3, 0), P(-3, 0) } })
    local r = T.rechne()
    local R = 3
    local e = R - 4 * R / (3 * math.pi)
    local Iy = (math.pi / 8 - 8 / (9 * math.pi)) * R ^ 4
    zahl('IyS = (pi/8 - 8/(9 pi)) R^4', r.IyS, Iy, 1e-9)
    zahl('W_y = IyS / (R - 4R/(3pi)) = 5.149', r.Wu, Iy / e, 1e-6)
    zahl('W_z = (pi R^4/8)/R', r.Wv, math.pi * R ^ 4 / 8 / R, 1e-6)
end)

fall('12 Hauptachsenwinkel', function()
    T.abschnitt('Befund 12: gleichschenkliges L (I_y = I_z), Hauptachse 1 muss I_1 liefern')
    for _, spiegel in ipairs({ 1, -1 }) do
        T.reset()
        T.massiv({ type = 'rect', points = { P(0, 0), P(spiegel * 1, 10) } })
        T.massiv({ type = 'rect', points = { P(spiegel * 1, 0), P(spiegel * 10, 1) } })
        local r = T.rechne()
        zahl(string.format('Spiegel %d: I um Achse alpha = I_1', spiegel), I_achse(r, r.alpha), r.I1, 1e-9)
        zahl(string.format('Spiegel %d: |alpha| = 45 Grad', spiegel), math.abs(math.deg(r.alpha)), 45, 1e-9)
    end
end)

-- ============================================================ Anzeige / KOS-Drehung
fall('3 KOS-Drehung', function()
    T.abschnitt('Befund 3: Rechteck 40x60 (Anzeige 0..40, 0..60 bei 180 Grad), Ergebnisfeld bei 180/90/270 Grad')
    T.massiv({ type = 'rect', points = { P(0, 0), P(-40, -60) } })
    T.rechne()
    local soll = {
        [180] = { ys = 20, zs = 30, Iy = 2.88e6, Iz = 1.28e6, Iyz = -1.44e6, alpha = 0 },
        [90] = { ys = -30, zs = 20, Iy = 1.28e6, Iz = 2.88e6, Iyz = 1.44e6, alpha = 90 },
        [270] = { ys = 30, zs = -20, Iy = 1.28e6, Iz = 2.88e6, Iyz = 1.44e6, alpha = 90 },
    }
    -- die Zahlen oben gelten fuer den Bezug KOS-Ursprung (Obermenue: FTM-Bezug)
    Q.ftmBezug('kos')
    for _, rot in ipairs({ 180, 90, 270 }) do
        Q.setRotation(rot)
        local t = T.ergebnisfeld()
        local s = soll[rot]
        zahl(rot .. ' Grad: y_s', T.zeileWert(t, 'y_s'), s.ys, 1e-3)
        zahl(rot .. ' Grad: z_s', T.zeileWert(t, 'z_s'), s.zs, 1e-3)
        zahl(rot .. ' Grad: I_y (KOS)', T.zeileWert(t, 'I_y (KOS)'), s.Iy, 1e-3)
        zahl(rot .. ' Grad: I_z (KOS)', T.zeileWert(t, 'I_z (KOS)'), s.Iz, 1e-3)
        zahl(rot .. ' Grad: I_yz (KOS)', T.zeileWert(t, 'I_yz (KOS)'), s.Iyz, 1e-3)
        zahl(rot .. ' Grad: |alpha|', math.abs(T.zeileWert(t, 'alpha') or 999), s.alpha, 1e-3)
    end
    -- Standard ist der Schwerpunkt: I_y,S = 40*60^3/12, I_z,S = 60*40^3/12, I_yz,S = 0
    Q.ftmBezug('schwerpunkt')
    Q.setRotation(180)
    local ts = T.ergebnisfeld()
    zahl('Schwerpunkt: I_y,S', T.zeileWert(ts, 'I_y,S'), 40 * 60 ^ 3 / 12, 1e-6)
    zahl('Schwerpunkt: I_z,S', T.zeileWert(ts, 'I_z,S'), 60 * 40 ^ 3 / 12, 1e-6)
    zahl('Schwerpunkt: I_yz,S', T.zeileWert(ts, 'I_yz,S'), 0, 1e-6)
end)

fall('4 Sigma', function()
    T.abschnitt('Befund 4: Rechteck 40x60 um den Ursprung, My = 1000 Nm (nach Gross: Zug bei z = +30)')
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } })
    T.rechne()
    -- bei 180 Grad: z ueber die Hoehe 60 (I_y = 40*60^3/12); bei 90/270 Grad liegt z ueber der Breite 40
    local soll = { [180] = { I = 40 * 60 ^ 3 / 12, e = 30 }, [90] = { I = 60 * 40 ^ 3 / 12, e = 20 }, [270] = { I = 60 * 40 ^ 3 / 12, e = 20 } }
    for _, rot in ipairs({ 180, 90, 270 }) do
        Q.setRotation(rot)
        local s = Q.sigma(0, 1e6, 0)
        wahr(rot .. ' Grad: sigma berechnet', s ~= nil)
        if s then
            local _, zmax = Q.cfd(s.max_y, s.max_z)
            zahl(rot .. ' Grad: sigma_max = My/I_y * z_max', s.sigma_max, 1e6 / soll[rot].I * soll[rot].e, 1e-6)
            zahl(rot .. ' Grad: sigma_max bei z = +z_max (Anzeige)', zmax, soll[rot].e, 1e-9)
        end
    end
    Q.setRotation(180)
    local s = Q.sigma(0, 0, 1e6)
    local ymax = Q.cfd(s.max_y, s.max_z)
    -- Gross: sigma = -Mz/Iz * y  -> Zug bei y = -20
    zahl('Mz = 1000 Nm: sigma_max bei y = -20 (Anzeige)', ymax, -20, 1e-9)
end)

-- ============================================================ Duennwandig: Schub
local function kasten(t_flansch, t_steg, start)
    -- Kasten 10 x 6, Mittellinie
    local pkte = { P(-5, 3), P(5, 3), P(5, -3), P(-5, -3) }
    local dick = { t_flansch, t_steg, t_flansch, t_steg }
    for i = 0, 3 do
        local k = (i + (start or 0)) % 4 + 1
        T.duenn(pkte[k], pkte[k % 4 + 1], dick[k])
    end
end

-- Resultierende des Schubflusses (Kraft und Moment um den Ursprung) aus den Stuetzstellen
local function resultierende(samples)
    local Fu, Fv, Mo = 0, 0, 0
    for _, s in ipairs(samples or {}) do
        local w = (s.parameter and (s.parameter <= 1e-9 or s.parameter >= 1 - 1e-9)) and 0.5 or 1
        local f = (s.tau_a + s.tau_b) * s.thickness * s.ds * w
        Fu, Fv = Fu + f * s.tangent_u, Fv + f * s.tangent_v
        Mo = Mo + (s.u * s.tangent_v - s.v * s.tangent_u) * f
    end
    return Fu, Fv, Mo
end

-- Vertraeglichkeit der Zelle: Umlaufintegral tau/t ds (im Umlaufsinn) muss null sein
local function umlaufTauDurchT(samples)
    local summe, laenge = 0, 0
    for _, s in ipairs(samples or {}) do
        if s.in_cell then
            local w = (s.parameter <= 1e-9 or s.parameter >= 1 - 1e-9) and 0.5 or 1
            summe = summe + s.tau * (s.cell_sign or 1) * s.ds * w / s.thickness
            laenge = laenge + s.ds * w / s.thickness
        end
    end
    return summe, laenge
end

fall('5 Kasten doppeltsymmetrisch', function()
    T.abschnitt('Befund 5: Kasten 10x6, t=1, doppeltsymmetrisch, einzellig')
    for _, start in ipairs({ 0, 1 }) do
        T.reset(); kasten(1, 1, start); T.rechne()
        local ra = Q.schub(1, 0)
        wahr('Start ' .. start .. ': Q_a berechnet', ra ~= nil, Q.status())
        if ra then zahl('Start ' .. start .. ': Q_a=1: tau_max = 27.5/466.67 = 0.05893', ra.max_tau, 27.5 / (2 * 6 * 25 + 2 * 1000 / 12), 1e-3) end
        local rb = Q.schub(0, 1)
        if rb then zahl('Start ' .. start .. ': Q_b=1: tau_max = 19.5/216 = 0.09028', rb.max_tau, 19.5 / 216, 1e-3) end
        local _, samples = Q.duennSchub(1, 0)
        local Fu, Fv = resultierende(samples)
        zahl('Start ' .. start .. ': Resultierende Q_a: |F_u| = 1', math.abs(Fu), 1, 1e-3)
        zahl('Start ' .. start .. ': Resultierende Q_a: F_v = 0', Fv, 0, 1e-3)
        local m = Q.smp()
        wahr('Start ' .. start .. ': Schubmittelpunkt bekannt', m and m.known)
        if m and m.known then
            zahl('Start ' .. start .. ': Schubmittelpunkt u = 0', m.u, 0, 1e-3)
            zahl('Start ' .. start .. ': Schubmittelpunkt v = 0', m.v, 0, 1e-3)
        end
    end
end)

fall('5b Trapezkasten einfachsymmetrisch', function()
    T.abschnitt('Einzellig, nur zur senkrechten Achse symmetrisch: Q parallel zur Achse per Symmetrie, quer dazu per Vertraeglichkeit')
    T.zug({ -6, 3, 6, 3, 4, -3, -4, -3, -6, 3 }, 1); T.rechne()
    local rb = Q.schub(0, 1)
    wahr('Q_b (parallel zur Symmetrieachse) berechnet', rb ~= nil, Q.status())
    if rb then
        local _, samples = Q.duennSchub(0, 1)
        local Fu, Fv, Mo = resultierende(samples)
        zahl('Resultierende |F_v| = 1', math.abs(Fv), 1, 1e-3)
        zahl('Resultierende F_u = 0', Fu, 0, 1e-3)
        zahl('Resultierende liegt auf der Symmetrieachse (M um u=0 ist 0)', Mo, 0, 1e-3)
    end
    local ra = Q.schub(1, 0)
    wahr('Q_a (quer zur einzigen Symmetrieachse) wird jetzt berechnet', ra ~= nil, Q.status())
    if ra then
        wahr('  q0 kam fuer diese Richtung aus der Vertraeglichkeit',
            ra.zelle_korrigiert and ra.zelle_korrigiert.vertraeglich and ra.zelle_korrigiert.vertraeglich.a == true)
        local _, samples = Q.duennSchub(1, 0)
        local summe, laenge = umlaufTauDurchT(samples)
        zahl('  Umlaufintegral tau/t ds = 0', summe / laenge, 0, 1e-6)
        local Fu, Fv = resultierende(samples)
        zahl('  Resultierende |F_u| = 1', math.abs(Fu), 1, 1e-3)
        zahl('  Resultierende F_v = 0', Fv, 0, 1e-3)
        local m = Q.meldung()
        wahr('  Warnung nennt die fehlende Achse und "trotzdem richtig"', m ~= nil
            and tostring(m.text):find('fehlt die Symmetrieachse', 1, true) ~= nil
            and tostring(m.text):find('trotzdem richtig', 1, true) ~= nil, m and m.text)
    end
end)

fall('6 Offene Profile', function()
    T.abschnitt('Befund 6: unsymmetrische offene Profile mit I_yz-Kopplung')
    -- L-Profil, Schenkel 100, t=2: Schubmittelpunkt in der Ecke
    T.duenn(P(0, 0), P(0, 100), 2); T.duenn(P(0, 0), P(100, 0), 2); T.rechne()
    for _, q in ipairs({ { 1, 0 }, { 0, 1 } }) do
        local _, samples = Q.duennSchub(q[1], q[2])
        local Fu, Fv, Mo = resultierende(samples)
        zahl(string.format('L, Q=(%d,%d): |F| parallel zu Q', q[1], q[2]), math.abs(q[1] == 1 and Fu or Fv), 1, 1e-3)
        zahl(string.format('L, Q=(%d,%d): Querkomponente = 0', q[1], q[2]), q[1] == 1 and Fv or Fu, 0, 1e-3)
        zahl(string.format('L, Q=(%d,%d): Moment um die Ecke = 0', q[1], q[2]), Mo, 0, 1e-2)
    end
    local m = Q.smp()
    wahr('L: Schubmittelpunkt bekannt', m and m.known)
    if m then zahl('L: Schubmittelpunkt u = 0', m.u, 0, 1e-3); zahl('L: Schubmittelpunkt v = 0', m.v, 0, 1e-3) end
    -- Z-Profil (punktsymmetrisch): Schubmittelpunkt = Schwerpunkt
    T.reset()
    T.zug({ -5, 5, 0, 5, 0, -5, 5, -5 }, 1); local r = T.rechne()
    m = Q.smp()
    if m then zahl('Z: Schubmittelpunkt u = u_s', m.u, r.ys, 1e-3); zahl('Z: Schubmittelpunkt v = v_s', m.v, r.zs, 1e-3) end
    local _, samples = Q.duennSchub(1, 0)
    local Fu, Fv = resultierende(samples)
    zahl('Z, Q_a=1: Querkomponente = 0', Fv, 0, 1e-3)
end)

fall('6b C-Profil', function()
    T.abschnitt('C-Profil Steg h=10, Flansche b=5, t=1: e = b^2 h^2 t/(4 I) = 1.875 hinter dem Steg')
    T.duenn(P(5, 0), P(0, 0), 1); T.duenn(P(0, 0), P(0, 10), 1); T.duenn(P(0, 10), P(5, 10), 1); T.rechne()
    local m = Q.smp()
    wahr('Schubmittelpunkt bekannt', m and m.known)
    if m then zahl('Schubmittelpunkt u = -1.875', m.u, -1.875, 1e-3); zahl('Schubmittelpunkt v = 5', m.v, 5, 1e-3) end
end)

fall('6c Geschlossen unsymmetrisch', function()
    T.abschnitt('Unsymmetrische Zelle ueber die Vertraeglichkeit, mehrzellig bleibt abgelehnt')
    T.zug({ 0, 0, 100, 0, 0, 60, 0, 0 }, 2); T.rechne()
    local rd = Q.schub(0, 1000)
    wahr('Dreieck geschlossen: Schub ueber die Vertraeglichkeit berechnet', rd ~= nil, Q.status())
    local m = Q.smp()
    wahr('Dreieck geschlossen: Schubmittelpunkt jetzt bestimmt', m and m.known, m and m.u)
    if rd and m and m.known then
        for _, q in ipairs({ { 1, 0 }, { 0, 1 } }) do
            local _, samples = Q.duennSchub(q[1], q[2])
            local summe, laenge = umlaufTauDurchT(samples)
            zahl(string.format('Dreieck Q=(%d,%d): Umlaufintegral tau/t ds = 0', q[1], q[2]), summe / laenge, 0, 1e-6)
            local Fu, Fv, Mo = resultierende(samples)
            zahl(string.format('Dreieck Q=(%d,%d): |F| = 1', q[1], q[2]), math.sqrt(Fu ^ 2 + Fv ^ 2), 1, 1e-3)
            zahl(string.format('Dreieck Q=(%d,%d): Moment um den Schubmittelpunkt = 0', q[1], q[2]),
                Mo - (m.u * Fv - m.v * Fu), 0, 1e-2)
        end
    end
    T.reset()
    T.zug({ -6, 3, 6, 3, 6, -3, -6, -3, -6, 3 }, 1); T.duenn(P(0, 3), P(0, -3), 1); T.rechne()
    wahr('Zweizeller: Schub abgelehnt', Q.schub(0, 1) == nil, Q.status())
    local It = Q.zellen()
    wahr('Zweizeller: keine Bredt-Torsion', Q.torsion(1000) == nil or not Q.torsion(1000).closed, It)
end)

fall('11 Massiv Schub', function()
    T.abschnitt('Befund 11: Rechteck 4x4 mit aufgesetztem Halbkreis r=2, Q=1000 senkrecht')
    T.massiv({ type = 'sector', points = { P(0, 2), P(2, 2), P(-2, 2) } })
    T.massiv({ type = 'rect', points = { P(-2, -2), P(2, 2) } })
    local r = T.rechne()
    local res = Q.schub(0, 1000)
    wahr('berechnet', res ~= nil, Q.status())
    if res then
        zahl('tau_max = 65.81 (Handrechnung)', res.max_tau, 65.81, 2e-3)
        zahl('tau_max im Schwerpunkt (Schnittweite 6/160)', res.max_v, r.zs, 0.04)
    end
    T.reset()
    T.massiv({ type = 'massiv_linie', points = { P(-20, 0), P(20, 0) }, t = 10 })
    r = T.rechne()
    res = Q.schub(0, 1000)
    if res then zahl('Dicke Linie 40x10: tau_max = 1.5 Q/A = 3.75', res.max_tau, 1.5 * 1000 / 400, 2e-3) end
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(1, 10) } }); T.massiv({ type = 'rect', points = { P(1, 0), P(10, 1) } })
    T.rechne()
    wahr('massives unsymmetrisches L (I_yz != 0): Schub abgelehnt', Q.schub(0, 1000) == nil, Q.status())
    T.reset()
    T.massiv({ type = 'rect', points = { P(-2, -2), P(2, 2) } }); T.duenn(P(-2, 3), P(2, 3), 1); T.rechne()
    wahr('massiv + duennwandig gemischt: Schub abgelehnt', Q.schub(0, 1000) == nil, Q.status())
end)

-- Vertraeglichkeit der Zelle: Integral tau ds ueber den Umlauf (im Umlaufsinn) muss 0 sein
local function umlaufintegral(samples)
    local summe, laenge = 0, 0
    for _, s in ipairs(samples or {}) do
        if s.in_cell then
            local w = (s.parameter <= 1e-9 or s.parameter >= 1 - 1e-9) and 0.5 or 1
            summe = summe + s.tau * (s.cell_sign or 1) * s.ds * w
            laenge = laenge + s.ds * w
        end
    end
    return summe, laenge
end

fall('5c Vertraeglichkeit', function()
    T.abschnitt('Zelle: Symmetrie-Loesung erfuellt die Vertraeglichkeit (Umlaufintegral tau ds = 0)')
    local faelle = {
        { 'Kasten, Q_a', function() kasten(1, 1) end, 1, 0 },
        { 'Kasten, Q_b', function() kasten(1, 1) end, 0, 1 },
        { 'Kasten Gurte t=2, Stege t=1, Q_b', function() kasten(2, 1) end, 0, 1 },
        { 'Trapezkasten, Q_b', function() T.zug({ -6, 3, 6, 3, 4, -3, -4, -3, -6, 3 }, 1) end, 0, 1 },
        { 'Kasten mit ueberstehendem Obergurt (Mischprofil), Q_b', function()
            T.duenn(P(-8, 3), P(8, 3), 1); T.zug({ -5, 3, -5, -3, 5, -3, 5, 3 }, 1) end, 0, 1 },
        { 'Hutprofil geschlossen mit Flanschen unten, Q_b', function()
            T.zug({ -8, -3, -5, -3, -5, 3, 5, 3, 5, -3, 8, -3 }, 1); T.duenn(P(-5, -3), P(5, -3), 1) end, 0, 1 },
    }
    for _, f in ipairs(faelle) do
        T.reset(); f[2](); T.rechne()
        local maximum, samples, _, fehler = Q.duennSchub(f[3], f[4])
        wahr(f[1] .. ': berechnet', maximum ~= nil, fehler)
        if maximum then
            local summe, laenge = umlaufintegral(samples)
            zahl(f[1] .. ': Umlaufintegral tau ds / Umfang = 0', summe / laenge, 0, 1e-4)
            local Fu, Fv, Mo = resultierende(samples)
            zahl(f[1] .. ': |Resultierende| = 1', math.sqrt(Fu ^ 2 + Fv ^ 2), 1, 1e-3)
            zahl(f[1] .. ': Resultierende parallel zu Q', f[3] == 1 and Fv or Fu, 0, 1e-3)
        end
    end
end)

fall('6d I-Profil', function()
    T.abschnitt('I-Profil h=10, b=6, t=1 (offen, doppeltsymmetrisch): tau_max = Q S/(I t) = 42.5/383.3')
    T.duenn(P(-3, 5), P(3, 5), 1); T.duenn(P(-3, -5), P(3, -5), 1); T.duenn(P(0, 5), P(0, -5), 1); T.rechne()
    local res = Q.schub(0, 1)
    if res then zahl('Q_z = 1: tau_max im Steg', res.max_tau, 42.5 / (1000 / 12 + 2 * 6 * 25), 1e-3) end
    local m = Q.smp()
    if m then zahl('Schubmittelpunkt u = 0', m.u, 0, 1e-6); zahl('Schubmittelpunkt v = 0', m.v, 0, 1e-6) end
end)

fall('7b Torsion einfachsymmetrisch', function()
    T.abschnitt('Trapezkasten (Symmetrie nur senkrecht): Kraft auf der Achse ohne Torsion, waagerechte Kraft jetzt bestimmbar')
    T.zug({ -6, 3, 6, 3, 4, -3, -4, -3, -6, 3 }, 1)
    table.insert(Q.K(), { u = 0, v = 1, fa = 0, fb = 1000, fc = 0 })
    T.rechne()
    local m = Q.smp()
    wahr('Schubmittelpunkt: beide Koordinaten bestimmt (v ueber die Vertraeglichkeit)', m and m.known)
    local t = Q.kraftTorsion()
    wahr('senkrechte Kraft auf der Symmetrieachse: keine Torsion', t == nil or math.abs(t.M) < 0.2, t and t.M)
    Q.K()[1].fa, Q.K()[1].fb = 1000, 0
    T.rechne()
    local t2 = Q.kraftTorsion()
    wahr('waagerechte Kraft: Torsion um den Schubmittelpunkt jetzt bestimmbar', t2 ~= nil and t2.closed == true, Q.status())
end)

-- ============================================================ Torsion
fall('7 Torsion aus Kraeften', function()
    T.abschnitt('Befund 7: C-Profil, Kraft 1000 N senkrecht am Steg: MT = F * e = 1875 Nmm')
    T.duenn(P(5, 0), P(0, 0), 1); T.duenn(P(0, 0), P(0, 10), 1); T.duenn(P(0, 10), P(5, 10), 1)
    table.insert(Q.K(), { u = 0, v = 5, fa = 0, fb = 1000, fc = 0 })
    T.rechne()
    local t = Q.kraftTorsion()
    wahr('Torsion aus Kraeften berechnet', t ~= nil)
    if t then zahl('|MT| = 1875 Nmm', math.abs(t.M), 1875, 1e-3) end
    Q.K()[1].u = -1.875
    T.rechne()
    t = Q.kraftTorsion()
    wahr('Kraft im Schubmittelpunkt: keine Torsion (|MT| < 1e-4 * F*e)', t == nil or math.abs(t.M) < 0.2, t and t.M)
end)

fall('8 tau_T', function()
    T.abschnitt('Befund 8: Bredt tau = MT/(2 Am t_min), offen tau = MT/I_T * t_max')
    kasten(0.2, 0.2); T.rechne()
    local t = Q.torsion(1000)
    wahr('Kasten t=0.2: geschlossen', t and t.closed)
    if t then zahl('Kasten t=0.2: tau_T = 1000/(2*60*0.2) = 41.67', t.tau, 1000 / (2 * 60 * 0.2), 1e-6) end
    T.reset(); kasten(1, 0.2); T.rechne()
    t = Q.torsion(1000)
    if t then zahl('Kasten Gurte t=1, Stege t=0.2: tau_T = 41.67', t.tau, 1000 / (2 * 60 * 0.2), 1e-6) end
    T.reset()
    T.duenn(P(0, 0), P(0, 100), 2); T.duenn(P(0, 0), P(50, 0), 1); local r = T.rechne()
    t = Q.torsion(1000)
    local It = (100 * 8 + 50 * 1) / 3
    if t then
        zahl('offenes L: I_T = sum h t^3/3', t.It, It, 1e-9)
        zahl('offenes L: tau_T = MT/I_T * t_max', t.tau, 1000 / It * 2, 1e-9)
    end
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(4, 2) } }); T.rechne()
    wahr('massiver Querschnitt: keine Torsionsrechnung (keine Prandtl-Loesung)', Q.torsion(1000) == nil, Q.status())
end)

fall('9 Zellen', function()
    T.abschnitt('Befund 9: Kasten mit ueberstehendem Obergurt (T-Knoten) ist einzellig geschlossen')
    T.duenn(P(-6, 2), P(6, 2), 1)
    T.zug({ -4, 2, -4, -2, 4, -2, 4, 2 }, 1)
    local r = T.rechne()
    zahl('A_m = 8*4 = 32', r.Am, 32, 1e-9)
    zahl('I_T = 4 Am^2 / (24/t) = 170.67', r.It_closed, 4 * 32 ^ 2 / 24, 1e-9)
    local t = Q.torsion(1000)
    if t then zahl('tau_T = MT/(2 Am t)', t.tau, 1000 / (2 * 32 * 1), 1e-9) end
end)

fall('20 Oberflaeche', function()
    T.abschnitt('Oberflaeche: on.paint mit Schub/Torsion in allen Verlaufsansichten (kein Absturz)')
    local profile = {
        { 'Kasten', function() kasten(1, 0.5) end },
        { 'C-Profil', function() T.duenn(P(5, 0), P(0, 0), 1); T.duenn(P(0, 0), P(0, 10), 1); T.duenn(P(0, 10), P(5, 10), 1) end },
        { 'Mischprofil', function() T.duenn(P(-8, 3), P(8, 3), 1); T.zug({ -5, 3, -5, -3, 5, -3, 5, 3 }, 1) end },
        { 'Massiv', function() T.massiv({ type = 'rect', points = { P(-2, -3), P(2, 3) } }) end },
    }
    for _, pr in ipairs(profile) do
        T.reset(); pr[2](); T.rechne()
        local res = Q.schub(0, 1000)
        local tor = Q.torsion(5000)
        Q.setShear(res); Q.setTorsion(tor)
        if res and tor then Q.update(tor) end
        for _, rot in ipairs({ 180, 90 }) do
            Q.setRotation(rot)
            for mode = 0, 9 do
                Q.setView(mode, mode > 0)
                Q.setFlags(true, mode == 3, mode == 4 and #Q.D() > 0)
                local ok, err = pcall(on.paint, T.gc)
                if not ok then T.pruef(false, pr[1] .. ' rot ' .. rot .. ' Ansicht ' .. mode .. ': ' .. tostring(err)) end
            end
        end
        T.pruef(true, pr[1] .. ': alle Ansichten gezeichnet')
        local texte = T.ergebnisfeld()
        local tauzeile = false
        for _, t in ipairs(texte) do if t:find('tau_T,max') then tauzeile = true end end
        wahr(pr[1] .. ': Ergebnisfeld zeigt Torsion (ausser massiv)', tauzeile == (tor ~= nil))
    end
end)

-- ============================================================ Eingabe
fall('13 Eingabe', function()
    T.abschnitt('Befund 13: Eingaben ohne CAS (Lua 5.1)')
    zahl('math.sqrt(2)', Q.evalInput('math.sqrt(2)'), math.sqrt(2), 1e-12)
    zahl('sqrt(2)', Q.evalInput('sqrt(2)'), math.sqrt(2), 1e-12)
    zahl('2,5 (Dezimalkomma)', Q.evalInput('2,5'), 2.5, 1e-12)
    zahl('3*pi', Q.evalInput('3*pi'), 3 * math.pi, 1e-12)
    wahr('os.exit() wird nicht ausgefuehrt', Q.evalInput('os.exit()') == nil)
end)


fall('Hauptachsen gedreht: Meldungen', function()
    T.abschnitt('Schub bei I_yz ~= 0: Hinweis bzw. Begruendung sichtbar, ESC schliesst')
    local function texteMit(muster)
        T.texte = {}
        Q.paint(T.gc)
        for _, t in ipairs(T.texte) do if t:find(muster, 1, true) then return true end end
        return false
    end
    -- massives L: Schub wird abgelehnt, die Begruendung steht in der Box
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(60, 10) } })
    T.massiv({ type = 'rect', points = { P(0, 10), P(10, 60) } })
    T.rechne()
    local res = Q.schubEingabe(0, 1000)
    local m = Q.meldung()
    T.wahr('massives L: kein Ergebnis', res == nil)
    T.wahr('massives L: Box "Schub nicht berechnet"', m ~= nil and m.titel == 'Schub nicht berechnet' and m.text:find('I_yz', 1, true) ~= nil, m and m.text)
    T.wahr('massives L: Box gezeichnet', texteMit('Schub nicht berechnet:'))
    on.escapeKey()
    T.wahr('ESC schliesst die Box', Q.meldung() == nil and not texteMit('Schub nicht berechnet:'))
    -- duennwandiges Z: Schub wird mit Kopplung gerechnet, Hinweis auf gedrehte Hauptachsen
    T.reset()
    T.zug({ 40, 50, 0, 50, 0, 0, -40, 0 }, 2)
    local r = T.rechne()
    res = Q.schubEingabe(0, 1000)
    m = Q.meldung()
    T.wahr('Z: Ergebnis vorhanden', res ~= nil and res.iyz_kopplung == true)
    T.wahr('Z: Hinweis Hauptachsen nicht parallel', m ~= nil and m.titel == 'Hinweis' and m.text:find('Hauptachsen nicht parallel', 1, true) ~= nil, m and m.text)
    if T.verbose then T.write('   ' .. (m and m.text or '') .. '\n') end
    T.wahr('Z: Hinweis gezeichnet', texteMit('Hinweis:'))
    on.escapeKey()
    T.wahr('Z: ESC schliesst den Hinweis, Schubauswahl bleibt', Q.meldung() == nil)
    local texte = T.ergebnisfeld()
    local orange = false
    for _, t in ipairs(texte) do if t:find('nicht parallel zu den Achsen', 1, true) then orange = true end end
    T.wahr('Ergebnisfeld: "Hauptachsen nicht parallel zu den Achsen"', orange)
    -- symmetrisches I-Profil: kein Hinweis, Ergebnisfeld gruen
    T.reset()
    T.zug({ -30, 50, 30, 50 }, 2); T.zug({ 0, 50, 0, -50 }, 2); T.zug({ -30, -50, 30, -50 }, 2)
    T.rechne()
    res = Q.schubEingabe(0, 1000)
    T.wahr('I-Profil: Ergebnis ohne Hinweis', res ~= nil and Q.meldung() == nil, Q.meldung() and Q.meldung().text)
    texte = T.ergebnisfeld()
    local gruen = false
    for _, t in ipairs(texte) do if t:find('Hauptachsen parallel zu den Achsen', 1, true) then gruen = true end end
    T.wahr('Ergebnisfeld: "Hauptachsen parallel zu den Achsen"', gruen)
    -- Querschnitt aendern loescht eine alte Meldung
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(60, 10) } })
    T.massiv({ type = 'rect', points = { P(0, 10), P(10, 60) } })
    T.rechne()
    Q.schubEingabe(0, 1000)
    T.rechne()
    T.wahr('neue Querschnittsberechnung loescht die Meldung', Q.meldung() == nil)
end)

fall('20 FTM-Bezug im Menue', function()
    T.abschnitt('Obermenue: FTM-Bezug umschalten, Tabelle und Ergebnisfeld folgen')
    -- Rechteck 40x60 mit Ecke im Ursprung: Steiner-Anteil zum KOS ist A*z_s^2 = 2400*30^2
    T.massiv({ type = 'rect', points = { T.P(0, 0), T.P(-40, -60) } })
    T.rechne()
    Q.ftmBezug('schwerpunkt')
    Q.menu(9, 1)
    local eintraege = Q.menuTexte()
    T.wahr('Menueeintrag zeigt den aktuellen Bezug', (eintraege[4] or ''):find('Schwerpunkt', 1, true) ~= nil, eintraege[4])
    T.wahr('Rueckweg ist Zeile 7 (Zeile 5: Rasterpunkte, 6: Bemassung)', (eintraege[7] or ''):find('Zurueck', 1, true) ~= nil, eintraege[7])
    -- Zeile 4 waehlen und mit Enter umschalten
    Q.menu(9, 4)
    on.enterKey()
    T.wahr('Bezug jetzt KOS-Ursprung', Q.ftmBezug() == 'kos', Q.ftmBezug())
    T.wahr('Menuetext folgt', (Q.menuTexte()[4] or ''):find('KOS-Ursprung', 1, true) ~= nil, Q.menuTexte()[4])
    -- Tabelle: Steiner-Anteil bezieht sich jetzt auf den KOS-Ursprung
    T.texte, T.pos = {}, {}
    Q.tabelle(T.gc)
    local hat_kos, hat_wert = false, false
    for _, t in ipairs(T.texte) do
        if t:find('Steiner zu KOS', 1, true) then hat_kos = true end
        if t == string.format('%.2f', 2400 * 30 ^ 2) then hat_wert = true end
    end
    T.wahr('Tabellenkopf nennt den Bezug KOS', hat_kos, table.concat(T.texte, ' | '):sub(1, 120))
    T.wahr('Steiner-Anteil z^2*A = 2400*30^2', hat_wert)
    -- zurueckschalten: Steiner zum Schwerpunkt ist 0
    Q.menu(9, 4); on.enterKey()
    T.wahr('wieder Schwerpunkt', Q.ftmBezug() == 'schwerpunkt', Q.ftmBezug())
    T.texte, T.pos = {}, {}
    Q.tabelle(T.gc)
    local hat_s, null = false, false
    for _, t in ipairs(T.texte) do
        if t:find('Steiner zu S', 1, true) then hat_s = true end
        if t == '0.00' then null = true end
    end
    T.wahr('Tabellenkopf nennt den Schwerpunkt', hat_s)
    T.wahr('Steiner-Anteil ist 0 (ein Element)', null)
    Q.menu(nil)
end)

fall('21 Loeschabfrage', function()
    T.abschnitt('Alles loeschen fragt nach: Esc bricht ab, Enter loescht')
    T.massiv({ type = 'rect', points = { T.P(0, 0), T.P(-40, -60) } })
    T.rechne()
    on.clearKey()
    T.wahr('Frage steht', Q.loeschFrage() == true)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local gefragt = false
    for _, t in ipairs(T.texte) do if t:find('alles loeschen', 1, true) then gefragt = true end end
    T.wahr('Frage wird gezeichnet', gefragt, table.concat(T.texte, ' | '):sub(1, 100))
    on.escapeKey()
    T.wahr('Esc bricht ab', Q.loeschFrage() == false)
    T.wahr('Querschnitt ist noch da', #Q.M() == 1, #Q.M())
    on.clearKey(); on.enterKey()
    T.wahr('Enter loescht', #Q.M() == 0 and #Q.D() == 0)
    T.wahr('keine Frage mehr offen', Q.loeschFrage() == false)
end)

fall('22 Menues links, Auswahlmenue oben', function()
    T.abschnitt('Menue und Schubauswahl stehen links; die Auswahl liegt ueber den Kraeften')
    T.massiv({ type = 'rect', points = { T.P(0, 0), T.P(-40, -60) } })
    T.rechne()
    Q.menu(4, 1)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local menue_x
    for _, e in ipairs(T.pos) do if e.t and e.t:find('Menue (', 1, true) then menue_x = e.x end end
    T.wahr('Menuetitel steht links', menue_x ~= nil and menue_x < 100, tostring(menue_x))
    Q.menu(nil)
    -- Schubauswahl: links und nach den Kraeften gezeichnet
    Q.kraft({ u = -20, v = -30, fa = 1, fb = 0, fc = 0 })
    Q.auswahl('kraft', 1)
    Q.selektor(true)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local sel_i, sel_x, kraft_i
    for i, e in ipairs(T.pos) do
        if e.t == 'Schubspannungsverlauf' then sel_i, sel_x = i, e.x end
        if e.t == 'K1' then kraft_i = i end
    end
    T.wahr('Schubauswahl gezeichnet', sel_i ~= nil)
    T.wahr('Schubauswahl steht links', sel_x ~= nil and sel_x < 100, tostring(sel_x))
    T.wahr('Kraft wird vor der Auswahl gezeichnet', kraft_i ~= nil and sel_i ~= nil and kraft_i < sel_i,
        tostring(kraft_i) .. ' / ' .. tostring(sel_i))
    Q.selektor(false)
    Q.auswahl(nil, nil)
end)

fall('23 Zellsymmetrie trotz anderer Unterteilung', function()
    T.abschnitt('Kasten 40x20: Obergurt in zwei Segmente geteilt, Untergurt in einem')
    -- unten ein Segment, oben zwei, Stege je eins: geometrisch symmetrisch zu beiden Achsen
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.duenn(T.P(40, 0), T.P(40, 20), 2)
    T.duenn(T.P(40, 20), T.P(20, 20), 2)
    T.duenn(T.P(20, 20), T.P(0, 20), 2)
    T.duenn(T.P(0, 20), T.P(0, 0), 2)
    T.rechne()
    local _, _, zellen = Q.zellen()
    T.wahr('eine geschlossene Zelle', zellen == 1, zellen)
    local res = Q.schub(0, 1)
    T.wahr('Schub berechnet', res ~= nil, Q.status())
    if res then
        T.wahr('Symmetrie senkrecht erkannt', res.sym_v == true)
        T.wahr('Symmetrie waagerecht erkannt (Unterteilung egal)', res.sym_h == true)
    end
    local res2 = Q.schub(1, 0)
    T.wahr('auch quer dazu berechenbar', res2 ~= nil, Q.status())
end)

fall('24 Geschlossene Zelle ohne Symmetrie warnt', function()
    T.abschnitt('Dreieckszelle: keine Spiegelsymmetrie, q0 aus der Vertraeglichkeit')
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.duenn(T.P(40, 0), T.P(10, 20), 2)
    T.duenn(T.P(10, 20), T.P(0, 0), 2)
    T.rechne()
    local _, _, zellen = Q.zellen()
    T.wahr('eine geschlossene Zelle', zellen == 1, zellen)
    -- ohne Querkraft laeuft die Rechnung (S-Verlauf), muss aber warnen
    local res = Q.schub(0, 0)
    T.wahr('S-Verlauf berechnet', res ~= nil, Q.status())
    if res then
        T.wahr('keine Symmetrie erkannt', res.sym_v == false and res.sym_h == false)
    end
    local m = Q.meldung()
    T.wahr('Warnung erscheint', m ~= nil and tostring(m.text):find('ohne erkannte Symmetrie', 1, true) ~= nil,
        m and m.text or 'keine Meldung')
    -- mit Querkraft: q0 aus der Vertraeglichkeit, die Warnung bleibt und sagt, dass S und tau stimmen
    local res2 = Q.schub(0, 1)
    T.wahr('Schub ueber die Vertraeglichkeit berechnet', res2 ~= nil, Q.status())
    local m2 = Q.meldung()
    T.wahr('Warnung nennt q0, Symmetrie und "trotzdem richtig"', m2 ~= nil
        and tostring(m2.text):find('Symmetrie', 1, true) ~= nil and tostring(m2.text):find('q0', 1, true) ~= nil
        and tostring(m2.text):find('trotzdem richtig', 1, true) ~= nil, m2 and m2.text)
end)

fall('25 Symmetrische Zelle: S auf den symmetrischen Schnitt bezogen', function()
    T.abschnitt('Kasten 40x20: S muss auf der Symmetrieachse null sein, auch ohne Querkraft')
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.duenn(T.P(40, 0), T.P(40, 20), 2)
    T.duenn(T.P(40, 20), T.P(0, 20), 2)
    T.duenn(T.P(0, 20), T.P(0, 0), 2)
    T.rechne()
    local res = Q.schub(0, 0)
    T.wahr('S-Verlauf berechnet', res ~= nil, Q.status())
    if res then
        -- Schwerpunkt (20,10): auf der senkrechten Achse ist Sy = 0, auf der waagerechten Sz = 0
        local max_sy, max_sz, n_sy, n_sz = 0, 0, 0, 0
        for _, sample in ipairs(res.samples) do
            if sample.in_cell and math.abs(sample.u - 20) < 1e-6 then
                n_sy = n_sy + 1; max_sy = math.max(max_sy, math.abs(sample.Sy))
            end
            if sample.in_cell and math.abs(sample.v - 10) < 1e-6 then
                n_sz = n_sz + 1; max_sz = math.max(max_sz, math.abs(sample.Sz))
            end
        end
        T.wahr('Punkte auf den Symmetrieachsen gefunden', n_sy >= 2 and n_sz >= 2, n_sy .. ' / ' .. n_sz)
        T.zahl('Sy auf der senkrechten Achse = 0', max_sy, 0, 1e-6)
        T.zahl('Sz auf der waagerechten Achse = 0', max_sz, 0, 1e-6)
    end
    local m = Q.meldung()
    T.wahr('keine Warnung bei symmetrischer Zelle', m == nil or tostring(m.text):find('Symmetrie', 1, true) == nil,
        m and m.text or 'keine Meldung')
    -- mit Querkraft laengs der Symmetrieachse: tau bleibt richtig (Probe gegen die Handrechnung folgt
    -- aus den uebrigen Schubtests), hier nur: Rechnung laeuft ohne Warnung
    local res2 = Q.schub(0, 1)
    T.wahr('Schub berechnet', res2 ~= nil, Q.status())
    local m2 = Q.meldung()
    T.wahr('auch mit Querkraft keine Warnung', m2 == nil or tostring(m2.text):find('Symmetrie', 1, true) == nil,
        m2 and m2.text or 'keine Meldung')
end)

fall('26 Startmarken im Schubverlauf', function()
    T.abschnitt('"Start" wo S = 0 ist (freies Ende oder Symmetrieachse), sonst "Schnitt"')
    local function marken()
        T.texte, T.pos = {}, {}
        Q.setView(3, true)
        Q.paint(T.gc)
        Q.setView(0, false)
        local gefunden = {}
        for _, t in ipairs(T.texte) do
            if t:find('Start', 1, true) or t:find('Schnitt', 1, true) then gefunden[#gefunden + 1] = t end
        end
        return table.concat(gefunden, ' | ')
    end
    -- offenes Profil: S beginnt am freien Ende bei null
    T.zug({ 0, 0, 40, 0, 40, 20 }, 2)
    T.rechne()
    Q.schub(0, 1)
    local m = marken()
    T.wahr('offenes Profil: Start', m:find('Start', 1, true) ~= nil and m:find('Schnitt', 1, true) == nil, m)
    -- symmetrischer Kasten mit Ast auf der Symmetrieachse: Start am Ast, Schnitt an der Zelle
    T.reset()
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.duenn(T.P(40, 0), T.P(40, 20), 2)
    T.duenn(T.P(40, 20), T.P(20, 20), 2)
    T.duenn(T.P(20, 20), T.P(0, 20), 2)
    T.duenn(T.P(0, 20), T.P(0, 0), 2)
    T.duenn(T.P(20, 20), T.P(20, 35), 2)
    T.rechne()
    local res = Q.schub(0, 1)
    T.wahr('Schub berechnet', res ~= nil, Q.status())
    if res then
        T.wahr('S der Zelle korrigiert', res.zelle_korrigiert ~= nil and res.zelle_korrigiert.b == true)
        -- alle gespiegelten Punkte der Zelle muessen sich aufheben (S antisymmetrisch)
        local ys = Q.R().ys
        local paare, fehler = 0, 0
        for _, a in ipairs(res.samples) do
            if a.in_cell and a.u < ys - 1e-6 then
                for _, b in ipairs(res.samples) do
                    if b.in_cell and math.abs(b.u - (2 * ys - a.u)) < 1e-9 and math.abs(b.v - a.v) < 1e-9 then
                        paare = paare + 1
                        if math.abs(a.Sy * a.cell_sign + b.Sy * b.cell_sign) > 1e-6 * math.max(1, math.abs(a.Sy)) then
                            fehler = fehler + 1
                        end
                        break
                    end
                end
            end
        end
        T.wahr('gespiegelte Punkte gefunden', paare > 50, paare)
        T.wahr('S in der Zelle antisymmetrisch', fehler == 0, fehler .. ' von ' .. paare)
    end
    local m2 = marken()
    T.wahr('Kasten mit Ast: Start am freien Ende', m2:find('Start |', 1, true) ~= nil or m2:find('| Start', 1, true) ~= nil, m2)
    T.wahr('Zellschnitt liegt auf der Symmetrieachse', m2:find('Start (Symmetrieachse)', 1, true) ~= nil, m2)
    T.wahr('kein "q0 offen" bei erkannter Symmetrie', m2:find('q0 offen', 1, true) == nil, m2)
    -- unsymmetrische Zelle: Schnitt mit Hinweis
    T.reset()
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.duenn(T.P(40, 0), T.P(10, 20), 2)
    T.duenn(T.P(10, 20), T.P(0, 0), 2)
    T.rechne()
    Q.schub(0, 0)
    local m3 = marken()
    T.wahr('unsymmetrische Zelle: Schnitt (q0 aus Vertraeglichkeit)', m3:find('Verträglichkeit', 1, true) ~= nil, m3)
    T.wahr('kein "Start" ohne freies Ende', m3:find('Start', 1, true) == nil, m3)
end)

fall('27 Zellschnitt auf der Symmetrieachse', function()
    T.abschnitt('Kasten 40x20: die Laufvariable beginnt auf der Symmetrieachse, dort ist S = 0')
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.duenn(T.P(40, 0), T.P(40, 20), 2)
    T.duenn(T.P(40, 20), T.P(0, 20), 2)
    T.duenn(T.P(0, 20), T.P(0, 0), 2)
    T.rechne()
    local res = Q.schub(0, 1)
    T.wahr('Schub berechnet', res ~= nil, Q.status())
    if not res then return end
    T.wahr('Schnitt auf der Achse gemeldet', res.schnitt_auf_achse == true, tostring(res.schnitt_auf_achse))
    local start
    for _, pfad in ipairs(res.paths or {}) do
        if pfad.start_kind == 'cut_sym' then start = pfad.items[1] and pfad.items[1].p1 end
    end
    T.wahr('Zellpfad startet als cut_sym', start ~= nil)
    if start then
        T.zahl('Startpunkt liegt auf u = y_s', start.u, Q.R().ys, 1e-9)
        local sy
        for _, sample in ipairs(res.samples) do
            if math.abs(sample.u - start.u) < 1e-9 and math.abs(sample.v - start.v) < 1e-9 then sy = sample.Sy end
        end
        T.zahl('S am Start ist null', sy or 999, 0, 1e-9)
    end
    -- Zelle, die von der senkrechten Schwerpunktachse nicht geschnitten wird: der Schnitt liegt auf der
    -- waagerechten Achse, q0 fuer Q_b kommt aus der Vertraeglichkeit
    T.reset()
    -- kleiner Kasten links, schwerer Gurt rechts zieht den Schwerpunkt aus der Zelle heraus
    T.duenn(T.P(0, 0), T.P(4, 0), 1)
    T.duenn(T.P(4, 0), T.P(4, 4), 1)
    T.duenn(T.P(4, 4), T.P(0, 4), 1)
    T.duenn(T.P(0, 4), T.P(0, 0), 1)
    T.duenn(T.P(4, 2), T.P(60, 2), 20)
    T.rechne()
    local res2 = Q.schub(0, 1)
    T.wahr('Schub berechnet (q0 aus der Vertraeglichkeit)', res2 ~= nil, Q.status())
    if res2 then
        T.wahr('nur waagerechte Symmetrie', res2.sym_h == true and res2.sym_v == false,
            tostring(res2.sym_v) .. '/' .. tostring(res2.sym_h))
        T.wahr('Schnitt liegt auf der waagerechten Achse', res2.schnitt_auf_achse == true, tostring(res2.schnitt_auf_achse))
        local m = Q.meldung()
        T.wahr('Warnung nennt die fehlende Achse und "trotzdem richtig"', m ~= nil
            and tostring(m.text):find('fehlt die Symmetrieachse', 1, true) ~= nil
            and tostring(m.text):find('trotzdem richtig', 1, true) ~= nil, m and m.text or 'keine Meldung')
    end
end)

fall('28 Menue per Hover', function()
    T.abschnitt('Enter oeffnet das Elementmenue schon beim Hovern, ohne vorherigen Klick')
    T.massiv({ type = 'rect', points = { T.P(0, 0), T.P(-40, -60) } })
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.rechne()
    -- nichts ausgewaehlt, nichts unter dem Zeiger: Enter oeffnet kein Elementmenue
    Q.auswahl(nil, nil); Q.hover(nil, nil)
    on.enterKey()
    local offen = Q.menuStatus()
    T.wahr('ohne Hover und Auswahl kein Menue', offen == false, tostring(offen))
    -- nur hovern: Enter oeffnet das Menue des Elements unter dem Zeiger
    Q.hover('massiv', 1)
    on.enterKey()
    local o2, seite, _, typ, idx = Q.menuStatus()
    T.wahr('Hover oeffnet das Menue', o2 == true and seite == 3, tostring(o2) .. '/' .. tostring(seite))
    T.wahr('richtiges Element uebernommen', typ == 'massiv' and idx == 1, tostring(typ) .. ' ' .. tostring(idx))
    on.escapeKey()
    -- Hover gewinnt gegen eine alte Auswahl
    Q.auswahl('massiv', 1); Q.hover('duenn', 1)
    on.enterKey()
    local _, _, _, typ2, idx2 = Q.menuStatus()
    T.wahr('Hover hat Vorrang vor der Auswahl', typ2 == 'duenn' and idx2 == 1, tostring(typ2) .. ' ' .. tostring(idx2))
    on.escapeKey()
    -- ohne Hover bleibt die angeklickte Auswahl
    Q.auswahl('massiv', 1); Q.hover(nil, nil)
    on.enterKey()
    local o3, _, _, typ3 = Q.menuStatus()
    T.wahr('Auswahl ohne Hover oeffnet weiterhin', o3 == true and typ3 == 'massiv', tostring(o3) .. ' ' .. tostring(typ3))
    on.escapeKey()
    Q.auswahl(nil, nil)
end)

fall('29 Warnung bei Verlauf ohne Symmetrieachse', function()
    T.abschnitt('Zelle nur senkrecht symmetrisch: S und tau der anderen Richtung sind unbestimmt')
    -- Kasten mit senkrechtem Ast auf der Achse: sym_v bleibt, sym_h faellt weg
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.duenn(T.P(40, 0), T.P(40, 20), 2)
    T.duenn(T.P(40, 20), T.P(20, 20), 2)
    T.duenn(T.P(20, 20), T.P(0, 20), 2)
    T.duenn(T.P(0, 20), T.P(0, 0), 2)
    T.duenn(T.P(20, 20), T.P(20, 35), 2)
    T.rechne()
    local res = Q.schub(0, 1)
    T.wahr('Schub berechnet', res ~= nil, Q.status())
    if not res then return end
    T.wahr('nur senkrechte Symmetrie', res.sym_v == true and res.sym_h == false,
        tostring(res.sym_v) .. '/' .. tostring(res.sym_h))
    local function ansicht(ziffer)
        Q.meldungWeg()
        Q.selektor(true)
        on.charIn(ziffer)
        local m = Q.meldung()
        return m and tostring(m.text) or ''
    end
    -- 3 = S_a und 6 = tau_b gehoeren zur senkrechten Achse: vorhanden, keine Warnung
    T.wahr('Ansicht 3 ohne Warnung', ansicht('3') == '', ansicht('3'))
    T.wahr('Ansicht 6 ohne Warnung', ansicht('6') == '', ansicht('6'))
    -- 4 = S_b und 5 = tau_a brauchen die waagerechte Achse: Warnung
    local w4 = ansicht('4')
    T.wahr('Ansicht 4 warnt', w4:find('Symmetrie zur', 1, true) ~= nil, w4:sub(1, 60))
    T.wahr('Warnung nennt die Groesse S', w4:sub(1, 2) == 'Sz' or w4:sub(1, 2) == 'Sy', w4:sub(1, 10))
    local w5 = ansicht('5')
    T.wahr('Ansicht 5 warnt', w5:find('Symmetrie zur', 1, true) ~= nil, w5:sub(1, 60))
    T.wahr('Warnung nennt tau', w5:find('tau_', 1, true) ~= nil, w5:sub(1, 10))
    -- vollsymmetrischer Kasten: keine Warnung in beiden Richtungen
    T.reset()
    T.duenn(T.P(0, 0), T.P(40, 0), 2)
    T.duenn(T.P(40, 0), T.P(40, 20), 2)
    T.duenn(T.P(40, 20), T.P(0, 20), 2)
    T.duenn(T.P(0, 20), T.P(0, 0), 2)
    T.rechne()
    Q.schub(0, 1)
    local function ansicht2(ziffer)
        Q.meldungWeg()
        Q.selektor(true)
        on.charIn(ziffer)
        local m = Q.meldung()
        return m and tostring(m.text) or ''
    end
    T.wahr('symmetrischer Kasten: Ansicht 4 ohne Warnung', ansicht2('4') == '', ansicht2('4'))
    T.wahr('symmetrischer Kasten: Ansicht 5 ohne Warnung', ansicht2('5') == '', ansicht2('5'))
    -- offenes Profil: nie eine Warnung
    T.reset()
    T.zug({ 0, 0, 40, 0, 40, 20 }, 2)
    T.rechne()
    Q.schub(0, 1)
    T.wahr('offenes Profil: keine Warnung', ansicht2('4') == '', ansicht2('4'))
end)

fall('30 Vertraeglichkeit gegen Symmetrie', function()
    T.abschnitt('Symmetrischer Kasten: die Vertraeglichkeit liefert dieselben S und tau wie die Spiegelung')
    kasten(2, 1); T.rechne()
    local _, sym = Q.duennSchub(1, 0.5)
    Q.immerVertraeglich(true)
    local _, ver = Q.duennSchub(1, 0.5)
    Q.immerVertraeglich(false)
    wahr('beide Rechnungen liefern Stuetzstellen', sym ~= nil and ver ~= nil and #sym == #ver, sym and #sym)
    if sym and ver and #sym == #ver then
        local dS, dT, skala = 0, 0, 1e-9
        for i = 1, #sym do
            dS = math.max(dS, math.abs(sym[i].Sz - ver[i].Sz), math.abs(sym[i].Sy - ver[i].Sy))
            dT = math.max(dT, math.abs(sym[i].tau - ver[i].tau))
            skala = math.max(skala, math.abs(sym[i].Sz), math.abs(sym[i].Sy))
        end
        zahl('max |Delta S| / max |S| = 0', dS / skala, 0, 1e-9)
        zahl('max |Delta tau| = 0', dT, 0, 1e-9)
    end
end)

fall('31 Verlaufszeichnung', function()
    T.abschnitt('Zeichnen: eine Polylinie je Abschnitt, pixelweise ausgeduennt, Werte aus allen Stuetzstellen')
    T.duenn(P(0, 0), P(40, 0), 2); T.duenn(P(40, 0), P(40, 20), 2)
    T.duenn(P(40, 20), P(0, 20), 2); T.duenn(P(0, 20), P(0, 0), 2)
    T.rechne()
    local res = Q.schub(0, 1)
    wahr('Schub berechnet', res ~= nil, Q.status())
    if not res then return end
    Q.setView(7, true)
    on.charIn('h')          -- einpassen: 40 Einheiten auf ~260 px, Stuetzstellen dichter als 1,5 px
    T.texte, T.pos = {}, {}; T.zaehlerReset()
    Q.paint(T.gc)
    local n = #res.samples
    wahr('viele Stuetzstellen gerechnet', n > 500, n)
    wahr('eine Polylinie je Abschnitt', T.zaehler.polylinien >= 4 and T.zaehler.polylinien <= 12, T.zaehler.polylinien)
    wahr('gezeichnete Punkte deutlich weniger als Stuetzstellen', T.zaehler.polypunkte <= n * 0.6,
        T.zaehler.polypunkte .. ' von ' .. n)
    -- der beschriftete Extremwert kommt aus allen Stuetzstellen
    local v1, v2 = Q.fmt(res.max_tau), Q.fmt(-res.max_tau)
    local gefunden = false
    for _, t in ipairs(T.texte) do
        if t == v1 or t == v2 or t == 'max ' .. v1 or t == 'min ' .. v2 then gefunden = true end
    end
    wahr('tau_max steht als Beschriftung im Bild', gefunden, v1 .. ' / ' .. v2)
    -- Mausbewegung ueber dem Verlauf loest kein Neuzeichnen je Bewegung mehr aus
    local inv, alt = 0, platform.window.invalidate
    platform.window.invalidate = function() inv = inv + 1 end
    for i = 0, 20 do
        local x, y = Q.toScreen(5 + i * 1.5, 0)
        on.mouseMove(x, y)
    end
    platform.window.invalidate = alt
    wahr('Mausbewegung entlang der Wand zeichnet hoechstens einmal neu', inv <= 1, inv)
    Q.setView(0, false)
end)

fall('32 Verwoelbung', function()
    T.abschnitt('Verwoelbung: Quadrat woelbt nicht, Rechteck nach Eckformel, C-Profil nach Lehrbuch')
    local function wertBei(samples, u, v)
        for _, s in ipairs(samples) do
            if math.abs(s.u - u) < 1e-6 and math.abs(s.v - v) < 1e-6 then return s.ux end
        end
    end
    -- Quadratrohr 10x10, t=1: I_T = 4*100^2/40 = 1000, keine Verwoelbung
    T.zug({ -5, 5, 5, 5, 5, -5, -5, -5, -5, 5 }, 1); T.rechne()
    local q, fehler = Q.verwoelbung(1000, 1)
    wahr('Quadrat: berechnet', q ~= nil, fehler)
    if q then
        zahl('Quadrat: I_T = 1000', q.It, 1000, 1e-9)
        zahl('Quadrat: u_x = 0 ueberall', q.max_abs, 0, 1e-9)
        zahl('Quadrat: Umlauf schliesst', q.schluss, 0, 1e-9)
        wahr('Quadrat: geschlossen', q.closed == true)
    end
    -- Rechteckrohr 10x6, t=1: I_T = 4*60^2/32 = 450, Ecke |u| = theta*b*h*|b-h|/(4(b+h)) = 3.75 theta
    T.reset(); kasten(1, 1); T.rechne()
    local rr, f2 = Q.verwoelbung(1000, 1)
    wahr('Rechteck: berechnet', rr ~= nil, f2)
    if rr then
        zahl('Rechteck: I_T = 450', rr.It, 450, 1e-9)
        local theta = 1000 / (1 * 450)
        zahl('Rechteck: theta = MT/(G I_T)', rr.theta, theta, 1e-9)
        local soll = theta * 10 * 6 * 4 / (4 * 16)
        zahl('Rechteck: |u| in der Ecke (5,3)', math.abs(wertBei(rr.samples, 5, 3) or 0), soll, 1e-9)
        zahl('Rechteck: |u| in der Ecke (-5,-3)', math.abs(wertBei(rr.samples, -5, -3) or 0), soll, 1e-9)
        wahr('Rechteck: Nachbarecken mit entgegengesetztem Vorzeichen',
            (wertBei(rr.samples, 5, 3) or 0) * (wertBei(rr.samples, -5, 3) or 0) < 0)
        zahl('Rechteck: u = 0 auf der Symmetrieachse (0,3)', wertBei(rr.samples, 0, 3) or 999, 0, 1e-9)
        zahl('Rechteck: u_max = Eckwert', rr.max_abs, soll, 1e-9)
        zahl('Rechteck: Umlauf schliesst', rr.schluss, 0, 1e-9)
        local summe, laenge = 0, 0
        for _, sm in ipairs(rr.samples) do
            local w = (sm.parameter <= 1e-9 or sm.parameter >= 1 - 1e-9) and 0.5 or 1
            summe = summe + sm.ux * sm.thickness * sm.ds * w; laenge = laenge + sm.thickness * sm.ds * w
        end
        zahl('Rechteck: mittlere Verwoelbung = 0', summe / laenge / soll, 0, 1e-6)
    end
    -- C-Profil (offen): Steg h=10, Flansche b=5, t=1, e = 1.875 -> omega_M = (h/2)(b-e) = 15.625 an der Flanschspitze,
    -- e*h/2 = 9.375 am Stegende, null in Stegmitte (antisymmetrisch)
    T.reset()
    T.duenn(P(5, 0), P(0, 0), 1); T.duenn(P(0, 0), P(0, 10), 1); T.duenn(P(0, 10), P(5, 10), 1)
    local r = T.rechne()
    local cc, f3 = Q.verwoelbung(1000, 1)
    wahr('C-Profil: berechnet (offen)', cc ~= nil and cc.closed == false, f3)
    if cc then
        local theta = 1000 / (1 * r.It)
        zahl('C: I_T offen', cc.It, r.It, 1e-12)
        zahl('C: |u| an der Flanschspitze = theta*15.625', math.abs(wertBei(cc.samples, 5, 0) or 0), theta * 15.625, 1e-6)
        zahl('C: |u| am Stegende = theta*9.375', math.abs(wertBei(cc.samples, 0, 0) or 0), theta * 9.375, 1e-6)
        zahl('C: u = 0 in Stegmitte', wertBei(cc.samples, 0, 5) or 999, 0, 1e-6)
        wahr('C: Flanschspitze und Stegende mit entgegengesetztem Vorzeichen',
            (wertBei(cc.samples, 5, 0) or 0) * (wertBei(cc.samples, 0, 0) or 0) < 0)
        zahl('C: antisymmetrisch (Spitze oben = -Spitze unten)',
            (wertBei(cc.samples, 5, 10) or 0) + (wertBei(cc.samples, 5, 0) or 0), 0, 1e-6)
    end
end)

fall('33 Verwoelbung: Menue, Dialog, Esc', function()
    T.abschnitt('[b] -> 7. Verwoelbung: eigener Modus, MT gilt nur dort, Esc schliesst')
    kasten(1, 1); T.rechne()
    Q.menu(5, 1)
    local items = Q.menuTexte()
    wahr('Menuepunkt 7 heisst Verwoelbung', items[7] ~= nil and items[7]:find('Verw', 1, true) ~= nil, items[7])
    wahr('Menue hat 9 Punkte (8 = Gedrehtes System)', #items == 9, #items)
    on.charIn('7')
    wahr('Dialog offen (Schritt 1: MT)', Q.woelb().step == 1, Q.woelb().step)
    on.charIn('1'); on.charIn('2'); on.backspaceKey()
    wahr('Backspace loescht im Dialog ein Zeichen', Q.inputText() == '1', Q.inputText())
    wahr('  ohne Loeschabfrage', Q.loeschFrage() == false)
    on.escapeKey()
    wahr('Esc schliesst den Dialog', Q.woelb().step == 0)
    wahr('vorher keine Torsion', Q.torsionResults() == nil)
    local res = Q.woelbEingabe(1000, 81000)
    wahr('Verwoelbung berechnet', res ~= nil, Q.status())
    if res then
        zahl('MT intern in Nmm (Eingabe 1000 Nm)', res.M, 1000 * 1000, 1e-9)
        zahl('G uebernommen', res.G, 81000, 1e-9)
        wahr('Ansicht sichtbar', Q.woelb().visible == true)
    end
    wahr('MT nicht an die Torsion der Schubspannung uebergeben', Q.torsionResults() == nil)
    T.texte, T.pos = {}, {}; T.zaehlerReset()
    Q.paint(T.gc)
    local mt = false
    for _, t in ipairs(T.texte) do if t:find('MT = ', 1, true) then mt = true end end
    wahr('Momentpfeil beschriftet', mt)
    wahr('Verlauf als Polylinien gezeichnet', T.zaehler.polylinien >= 4, T.zaehler.polylinien)
    local ef = T.ergebnisfeld()
    local hat = false
    for _, t in ipairs(ef) do if t:find('Verwoelbung', 1, true) then hat = true end end
    wahr('Ergebnisfeld hat den Block Verwoelbung', hat)
    on.escapeKey()
    wahr('Esc schliesst die Ansicht', Q.woelb().visible == false and Q.woelb().results == nil)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    mt = false
    for _, t in ipairs(T.texte) do if t:find('MT = ', 1, true) then mt = true end end
    wahr('nach Esc kein Momentpfeil mehr', not mt)
    -- offenes Profil: Warnung statt Fehler
    T.reset()
    T.duenn(P(5, 0), P(0, 0), 1); T.duenn(P(0, 0), P(0, 10), 1); T.duenn(P(0, 10), P(5, 10), 1); T.rechne()
    Q.meldungWeg()
    local ro = Q.woelbEingabe(100, 81000)
    wahr('offen: berechnet', ro ~= nil and ro.closed == false)
    local m = Q.meldung()
    wahr('offen: Warnung "nicht in der Formelsammlung"', m ~= nil
        and tostring(m.text):find('nicht in der Formelsammlung', 1, true) ~= nil, m and m.text)
    on.escapeKey(); on.escapeKey()
    -- massiv: Fehler
    T.reset()
    T.massiv({ type = 'rect', points = { P(-2, -2), P(2, 2) } }); T.rechne()
    Q.meldungWeg()
    local rm = Q.woelbEingabe(100, 81000)
    wahr('massiv: nicht berechnet', rm == nil)
    m = Q.meldung()
    wahr('massiv: Fehlermeldung', m ~= nil and m.fehler == true and tostring(m.text):find('duennwandige', 1, true) ~= nil,
        m and m.text)
end)

fall('34 Fangpunkte', function()
    T.abschnitt('Punkte der Elemente wirken wie zusaetzliche Rasterpunkte (Raster 1)')
    -- Rechteck mit Ecken abseits des Rasters
    T.massiv({ type = 'rect', points = { P(0.3, 0.2), P(2.7, 1.6) } })
    T.duenn(P(4.4, 0.3), P(4.4, 3.6), 1)
    T.rechne()
    local function gleich(u, v, su, sv) return math.abs(u - su) < 1e-12 and math.abs(v - sv) < 1e-12 end
    local u, v = Q.fange(0.35, 0.25)
    wahr('Klick nahe (0.3, 0.2) landet auf der Rechteckecke', gleich(u, v, 0.3, 0.2), u .. ', ' .. v)
    u, v = Q.fange(2.65, 0.25)
    wahr('auch die abgeleitete Ecke (2.7, 0.2) faengt', gleich(u, v, 2.7, 0.2), u .. ', ' .. v)
    u, v = Q.fange(0.3, 1.5)
    wahr('und die Ecke (0.3, 1.6)', gleich(u, v, 0.3, 1.6), u .. ', ' .. v)
    u, v = Q.fange(4.35, 3.5)
    wahr('Endpunkt eines duennwandigen Elements (4.4, 3.6)', gleich(u, v, 4.4, 3.6), u .. ', ' .. v)
    u, v = Q.fange(1.05, 0.95)
    wahr('naeher am Rasterpunkt: Raster gewinnt (1, 1)', gleich(u, v, 1, 1), u .. ', ' .. v)
    -- wie auf dem Rechner: Linienzug waehlen und klicken
    Q.menu(2, 1); on.charIn('1')
    wahr('Linienzug-Modus aktiv', Q.modus() == 'duenn_linie', Q.modus())
    local x, y = Q.toScreen(2.62, 1.55)
    on.mouseUp(x, y)
    local pd = Q.pending()
    wahr('erster Klick liegt exakt auf (2.7, 1.6)', pd[1] and gleich(pd[1].u, pd[1].v, 2.7, 1.6),
        pd[1] and (pd[1].u .. ', ' .. pd[1].v))
    x, y = Q.toScreen(6.1, 1.9)
    on.mouseUp(x, y)
    wahr('zweiter Klick auf dem Raster (6, 2)', pd[2] and gleich(pd[2].u, pd[2].v, 6, 2),
        pd[2] and (pd[2].u .. ', ' .. pd[2].v))
    x, y = Q.toScreen(2.75, 1.5)
    on.mouseUp(x, y)
    wahr('schon geklickte Punkte fangen ebenfalls', pd[3] and gleich(pd[3].u, pd[3].v, 2.7, 1.6),
        pd[3] and (pd[3].u .. ', ' .. pd[3].v))
    on.escapeKey()
end)

fall('35 KOS entlang der Achsen verschieben', function()
    T.abschnitt('Obermenue Seite 2: KOS entlang y bzw. z verschieben, Querschnitt bleibt stehen')
    -- angezeigtes KOS bei rotation 180: y links, z unten; Rechteck 40 x 60 mit Ecke im Ursprung
    T.massiv({ type = 'rect', points = { P(0, 0), P(-40, -60) } })
    local r = T.rechne()
    Q.menu(9, 1)
    local e = Q.menuTexte()
    wahr('Zeile 2: KOS entlang y', (e[2] or ''):find('entlang y', 1, true) ~= nil, e[2])
    wahr('Zeile 3: KOS entlang z', (e[3] or ''):find('entlang z', 1, true) ~= nil, e[3])
    local pkt = Q.M()[1].points[2]
    local y0, z0 = Q.cfd(pkt.u, pkt.v)
    local sx0, sy0 = Q.toScreen(pkt.u, pkt.v)
    local ox0, oy0, sk = Q.ursprung()
    local ys0, zs0 = Q.cfd(r.ys, r.zs)
    -- um +5 entlang y
    Q.menu(9, 2); on.enterKey()
    on.charIn('5'); on.enterKey()
    local y1, z1 = Q.cfd(pkt.u, pkt.v)
    zahl('Punkt: y um 5 kleiner', y1, y0 - 5, 1e-12)
    zahl('Punkt: z unveraendert', z1, z0, 1e-12)
    local sx1, sy1 = Q.toScreen(pkt.u, pkt.v)
    zahl('Querschnitt bleibt auf dem Bildschirm stehen (x)', sx1, sx0, 1e-9)
    zahl('Querschnitt bleibt auf dem Bildschirm stehen (y)', sy1, sy0, 1e-9)
    local ox1, oy1 = Q.ursprung()
    zahl('KOS-Ursprung wandert 5 Einheiten nach links (y zeigt nach links)', ox1, ox0 - 5 * sk, 1e-9)
    local r1 = Q.R()
    local ys1, zs1 = Q.cfd(r1.ys, r1.zs)
    zahl('Schwerpunkt: y_s um 5 kleiner', ys1, ys0 - 5, 1e-12)
    zahl('Schwerpunkt: z_s unveraendert', zs1, zs0, 1e-12)
    -- um -2 entlang z
    Q.menu(9, 3); on.enterKey()
    on.charIn('-'); on.charIn('2'); on.enterKey()
    local y2, z2 = Q.cfd(pkt.u, pkt.v)
    zahl('Punkt: z um 2 groesser', z2, z0 + 2, 1e-12)
    zahl('Punkt: y bleibt', y2, y0 - 5, 1e-12)
    local _, oy2 = Q.ursprung()
    zahl('KOS-Ursprung wandert 2 Einheiten nach oben (z zeigt nach unten)', oy2, oy0 - 2 * sk, 1e-9)
    -- Laengeneinheit: Eingabe in cm
    Q.menu(4, 8); on.enterKey()          -- Laengeneinheit mm -> m
    Q.menu(4, 8); on.enterKey()          -- m -> dm
    Q.menu(4, 8); on.enterKey()          -- dm -> cm
    Q.menu(9, 2); on.enterKey()
    on.charIn('1'); on.enterKey()
    local y3 = Q.cfd(pkt.u, pkt.v)
    zahl('Eingabe 1 cm verschiebt um 10 mm', y3, y0 - 5 - 10, 1e-12)
    Q.menu(4, 8); on.enterKey()          -- cm -> mm
    -- ohne Querschnitt: Hinweis
    T.reset()
    Q.meldungWeg()
    Q.menu(9, 2); on.enterKey(); on.charIn('5'); on.enterKey()
    local m = Q.meldung()
    wahr('leerer Querschnitt: Hinweis', m ~= nil and tostring(m.text):find('Kein Querschnitt', 1, true) ~= nil,
        m and m.text)
end)

fall('36 sigma mit Versatz der Querkraefte', function()
    T.abschnitt('Querkraefte im Abstand Δx: My = -Δx Fz, Mz = Δx Fy, ueberlagert mit den Eingaben')
    -- Rechteck 40 (y) x 60 (z), Schwerpunkt im Ursprung; rotation 180: y nach links, z nach unten
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } })
    local Iy, Iz = 40 * 60 ^ 3 / 12, 60 * 40 ^ 3 / 12
    -- Kraft F_z = +1000 N (nach unten) im Schwerpunkt: intern fb = -1000
    Q.kraft({ u = 0, v = 0, fa = 0, fb = -1000, fc = 0 })
    T.rechne()
    local function schief(N, My, Mz, dx)
        Q.menu(5, 3); on.enterKey()        -- Berechnungsmenue, 3 = sigma_x (Maske N, My, Mz, Δx)
        for _, w in ipairs({ N, My, Mz, dx }) do Q.tippe(w) end
        return Q.sigmaErgebnis()
    end
    Q.menu(5, 3); on.enterKey()
    local f = Q.sigmaFelder()
    wahr('Querkraft vorhanden: Feld Δx wird gefragt', #f == 4 and f[4] == 'x', table.concat(f, ','))
    -- Maske passt auf den Bildschirm, nichts ueberlappt
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local tief, breit, dx_text = 0, 0, false
    local ys = {}
    for _, e in ipairs(T.pos) do
        tief = math.max(tief, e.y + 12); breit = math.max(breit, e.x + #e.t * 6)
        if e.t:find('Δx', 1, true) then dx_text = true end
        if e.x < 60 and e.t:find('[', 1, true) then ys[#ys + 1] = e.y end
    end
    wahr('Maske endet oberhalb des Bildschirmrands', tief <= 212, tief)
    wahr('Maske ragt nicht rechts hinaus', breit <= 318, breit)
    wahr('Feld Δx ist beschriftet', dx_text)
    table.sort(ys)
    local min_abstand = 99
    for i = 2, #ys do min_abstand = math.min(min_abstand, ys[i] - ys[i - 1]) end
    wahr('vier Feldbeschriftungen ohne Ueberlappung', #ys == 4 and min_abstand >= 20, #ys .. ' / ' .. min_abstand)
    on.escapeKey(); on.escapeKey()

    -- nur Querkraft, Δx = 100 mm: My = -100 * 1000 = -1e5 Nmm, Zug oben (z = -30)
    local r1 = schief('0', '0', '0', '100')
    wahr('berechnet', r1 ~= nil)
    if r1 then
        zahl('sigma_max = 1e5 * 30 / I_y', r1.sigma_max, 1e5 * 30 / Iy, 1e-9)
        local _, z = Q.cfd(r1.max_y, r1.max_z)
        zahl('  am oberen Rand z = -30 (Zug oben wie beim Kragarm)', z, -30, 1e-9)
        local My = Q.cfd(r1.quer_Ma_Nmm, r1.quer_Mb_Nmm)
        zahl('  My aus Querkraft = -Δx * Fz = -1e5 Nmm', My, -1e5, 1e-9)
    end
    -- negativer Abstand: gleiches Ergebnis (nur der Betrag zaehlt)
    local r2 = schief('0', '0', '0', '-100')
    if r1 and r2 then zahl('Δx = -100 liefert dasselbe sigma_max', r2.sigma_max, r1.sigma_max, 1e-12) end
    -- Ueberlagerung mit eingegebenem My = -50 Nm: My gesamt = -1.5e5 Nmm
    local r3 = schief('0', '-50', '0', '100')
    if r3 then zahl('ueberlagert: sigma_max = 1.5e5 * 30 / I_y', r3.sigma_max, 1.5e5 * 30 / Iy, 1e-9) end
    -- My = +100 Nm hebt den Querkraftanteil genau auf
    local r0 = schief('0', '100', '0', '100')
    if r0 then zahl('My = +1e5 - 1e5 = 0: sigma = 0', r0.sigma_max, 0, 1e-9) end
    -- My = +200 Nm hebt ihn mehr als auf: Zug jetzt unten
    local r4 = schief('0', '200', '0', '100')
    if r4 then
        zahl('My = +2e5 - 1e5: sigma_max = 1e5 * 30 / I_y', r4.sigma_max, 1e5 * 30 / Iy, 1e-9)
        local _, z = Q.cfd(r4.max_y, r4.max_z)
        zahl('  Zug unten z = +30', z, 30, 1e-9)
    end

    -- zweite Kraft F_y = +500 N (nach links, intern fa = -500): Mz = Δx * Fy = 5e4 Nmm
    Q.kraft({ u = 0, v = 0, fa = -500, fb = 0, fc = 0 })
    T.rechne()
    local r5 = schief('0', '0', '0', '100')
    if r5 then
        local _, Mz = Q.cfd(r5.quer_Ma_Nmm, r5.quer_Mb_Nmm)
        zahl('Mz aus Querkraft = Δx * Fy = 5e4 Nmm', Mz, 5e4, 1e-9)
        zahl('sigma_max = 1e5*30/I_y + 5e4*20/I_z', r5.sigma_max, 1e5 * 30 / Iy + 5e4 * 20 / Iz, 1e-9)
        local y, z = Q.cfd(r5.max_y, r5.max_z)
        wahr('  an der Ecke y = -20, z = -30', math.abs(y + 20) < 1e-9 and math.abs(z + 30) < 1e-9, y .. ', ' .. z)
        -- Tabelle zeigt die Querkraftzeilen
        T.texte, T.pos = {}, {}
        Q.sigmaTabelle(T.gc)
        local hat = false
        for _, t in ipairs(T.texte) do if t:find('aus Querkraeften', 1, true) then hat = true end end
        wahr('Ergebnistabelle zeigt My/Mz aus Querkraeften', hat)
        -- Reihenfolge: Momente, dann Querkraftblock, dann A; keine Zeile "umgerechnet" mehr
        local pos = {}
        for i, t in ipairs(T.texte) do
            for _, m in ipairs({ 'umgerechnet', 'aus Normalkraeften', 'Kraftebene', 'aus Querkraeften', 'A [' }) do
                if not pos[m] and t:find(m, 1, true) then pos[m] = i end
            end
        end
        wahr('keine Zeile "M umgerechnet" mehr', pos['umgerechnet'] == nil)
        wahr('Querkraftblock nach den Normalkraftzeilen und vor A',
            pos['aus Normalkraeften'] and pos['Kraftebene'] and pos['A ['] and pos['aus Normalkraeften'] < pos['Kraftebene']
            and pos['Kraftebene'] < pos['aus Querkraeften'] and pos['aus Querkraeften'] < pos['A ['])
    end

    -- sigma_x-Berechnung oeffnet direkt die eine Maske (kein Untermenue), Kraefte werden addiert
    Q.menu(5, 3); on.enterKey()
    f = Q.sigmaFelder()
    wahr('direkt die Maske N, My, Mz, Δx', #f == 4 and f[1] == 'N' and f[4] == 'x' and Q.sigmaStep() == 1, table.concat(f, ','))
    wahr('Menue geschlossen', not (Q.menuStatus()))
    on.escapeKey(); on.escapeKey()

    -- ohne Querkraefte: kein Δx-Feld
    T.reset()
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } })
    Q.kraft({ u = 10, v = 0, fa = 0, fb = 0, fc = 1000 })
    T.rechne()
    Q.menu(5, 3); on.enterKey()
    f = Q.sigmaFelder()
    wahr('nur Normalkraft: kein Δx-Feld', #f == 3, table.concat(f, ','))
    on.escapeKey(); on.escapeKey()
end)

fall('37 sigma-Tabelle: HAS und Gleichungen', function()
    T.abschnitt('Momente um die Hauptachsen, sigma und neutrale Faser im KOS und im HAS')
    -- Rechteck 40 (y) x 60 (z) im Schwerpunkt, rotation 180: HAS = KOS
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } })
    T.rechne()
    Q.sigma(1000, 1e4, 0)                      -- N = 1000 N, My = 10 Nm
    local zeilen = Q.sigmaZusatz()
    local function zeile(praefix)
        for _, z in ipairs(zeilen) do
            local t = z.voll or z.kopf or z[1]
            if t and t:sub(1, #praefix) == praefix then return z.voll or z[2] or z.kopf end
        end
    end
    wahr('KOS: sigma = N/A + My/I_y z', zeile('KOS: σx') == 'KOS: σx = 0.4167 + 0.01389·z', zeile('KOS: σx'))
    wahr('HAS: sigma = N/A + M_eta/I_eta zeta', zeile('HAS: σx') == 'HAS: σx = 0.4167 + 0.01389·ζ', zeile('HAS: σx'))
    wahr('neutrale Faser im KOS: z = -30', zeile('KOS: z') == 'KOS: z = -30', zeile('KOS: z'))
    wahr('neutrale Faser im HAS: zeta = -30', zeile('HAS: ζ') == 'HAS: ζ = -30', zeile('HAS: ζ'))
    wahr('M_eta = 10 Nm', zeile('M_η') == '10 Nm', zeile('M_η'))
    wahr('M_zeta = 0', zeile('M_ζ') == '0 Nm', zeile('M_ζ'))
    wahr('KOS im Schwerpunkt: keine Zusatzzeile', zeile('     (Schwerpunkt im KOS') == nil)

    -- KOS-Ursprung ausserhalb des Schwerpunkts: Konstante im KOS verschiebt sich, HAS bleibt
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(-40, -60) } })   -- y 0..40, z 0..60, S = (20, 30)
    T.rechne()
    Q.sigma(1000, 1e4, 0)
    zeilen = Q.sigmaZusatz()
    wahr('KOS: sigma = 0.4167 - 0.4167 + 0.01389 z = 0.01389 z', zeile('KOS: σx') == 'KOS: σx = 0.01389·z', zeile('KOS: σx'))
    wahr('neutrale Faser im KOS: z = 0 (Unterkante)', zeile('KOS: z') == 'KOS: z = 0', zeile('KOS: z'))
    wahr('HAS unveraendert', zeile('HAS: σx') == 'HAS: σx = 0.4167 + 0.01389·ζ', zeile('HAS: σx'))
    wahr('Hinweis auf den Schwerpunkt', zeile('     (Schwerpunkt im KOS') ~= nil)

    -- unsymmetrisches L: Gegenprobe mit der Lehrbuchform im HAS, alle vier KOS-Drehungen
    for _, rot in ipairs({ 0, 90, 180, 270 }) do
        T.reset(); Q.setRotation(rot)
        T.massiv({ type = 'rect', points = { P(0, 0), P(1, 10) } })
        T.massiv({ type = 'rect', points = { P(1, 0), P(10, 1) } })
        local r = T.rechne()
        local sr = Q.sigma(500, 1e6, 3e5)
        local k = Q.sigmaKennwerte()
        local vor = rot .. ' Grad: '
        zahl(vor .. 'I_eta = I_1', k.I_eta, r.I1, 1e-9)
        zahl(vor .. 'I_zeta = I_2', k.I_zeta, r.I2, 1e-9)
        zahl(vor .. 'Koeffizient von zeta = M_eta / I_eta', k.c_zeta, k.M_eta / k.I_eta, 1e-9)
        zahl(vor .. 'Koeffizient von eta = -M_zeta / I_zeta', k.c_eta, -k.M_zeta / k.I_zeta, 1e-9)
        -- KOS-Gleichung im Punkt des Maximums = sigma_max
        local y, z = Q.cfd(sr.max_y, sr.max_z)
        zahl(vor .. 'KOS-Gleichung am Maximum = sigma_max', k.c0 + k.cy * y + k.cz * z, sr.sigma_max, 1e-9)
        -- HAS-Gleichung am Minimum = sigma_min
        local ym, zm = Q.cfd(sr.min_y, sr.min_z)
        local c, s = math.cos(k.phi), math.sin(k.phi)
        local eta = (ym - k.ys) * c + (zm - k.zs) * s
        local zeta = -(ym - k.ys) * s + (zm - k.zs) * c
        zahl(vor .. 'HAS-Gleichung am Minimum = sigma_min', k.n0 + k.c_eta * eta + k.c_zeta * zeta, sr.sigma_min, 1e-9)
        -- Momentenbetrag bleibt bei der Drehung erhalten
        local My, Mz = Q.cfd(sr.My_Nmm, sr.Mz_Nmm)
        zahl(vor .. '|M| im HAS = |M| im KOS', math.sqrt(k.M_eta ^ 2 + k.M_zeta ^ 2), math.sqrt(My ^ 2 + Mz ^ 2), 1e-9)
    end

    -- Tabelle: Pfeiltasten scrollen, Verteilung liegt unter der Tabelle
    T.reset()
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } })
    T.rechne()
    Q.sigma(1000, 1e4, 0)
    Q.sigmaTabelleZeigen(true)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    zahl('Start oben', Q.sigmaScroll(), 0)
    -- so weit scrollen, bis die letzte neue Zeile sichtbar ist; die Verteilung muss darunter liegen
    local y_tab, y_vert = nil, nil
    for _ = 1, 40 do
        T.texte, T.pos = {}, {}
        Q.paint(T.gc)
        for _, e in ipairs(T.pos) do
            if e.t:find('HAS: ζ', 1, true) then y_tab = e.y end
            if e.t:find('Verteilung', 1, true) then y_vert = e.y end
        end
        if y_tab then break end
        on.arrowKey('down')
    end
    wahr('neue Zeilen stehen in der Tabelle (nach dem Scrollen sichtbar)', y_tab ~= nil)
    wahr('keine Verteilungsgrafik mehr unter der Tabelle', y_vert == nil, tostring(y_vert))
    for _ = 1, 100 do on.arrowKey('up') end
    on.arrowKey('down'); on.arrowKey('down')
    zahl('zweimal runter: 40 px', Q.sigmaScroll(), 40)
    for _ = 1, 100 do on.arrowKey('down') end
    local maxs = Q.sigmaScroll()
    wahr('Scrollen ist nach unten begrenzt', maxs > 40 and maxs < 2000, maxs)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local sichtbar = false
    for _, e in ipairs(T.pos) do if e.t:find('HAS: ζ', 1, true) and e.y < 212 then sichtbar = true end end
    wahr('ganz unten ist die letzte Tabellenzeile sichtbar', sichtbar)
    for _ = 1, 100 do on.arrowKey('up') end
    zahl('wieder oben', Q.sigmaScroll(), 0)
    Q.sigmaTabelleZeigen(false)
end)

fall('38 Hinweis Profilbeiwert', function()
    T.abschnitt('Torsion eines offenen Profils mit ξ = 1: nachfragen, ob das gewollt ist')
    local alt_xi = torsion_xi
    local function text() local m = Q.meldung(); return m and tostring(m.text) or '' end
    local function anzahl(t, muster)
        local n, pos = 0, 1
        while true do
            local a = t:find(muster, pos, true)
            if not a then return n end
            n, pos = n + 1, a + 1
        end
    end
    local function cProfil()
        T.duenn(P(5, 0), P(0, 0), 1); T.duenn(P(0, 0), P(0, 10), 1); T.duenn(P(0, 10), P(5, 10), 1)
    end
    -- C-Profil, Kraft am Steg (nicht im Schubmittelpunkt): Torsion aus Kraeften
    torsion_xi = 1
    cProfil()
    Q.kraft({ u = 0, v = 5, fa = 0, fb = 1000, fc = 0 })
    T.rechne()
    Q.meldungWeg()
    Q.schub(0, 0)
    wahr('Schub aus Kraeften, offenes Profil, ξ = 1: Hinweis', text():find('ξ = 1', 1, true) ~= nil, text())
    wahr('  nennt die Werte der Formelsammlung', text():find('1,31', 1, true) ~= nil)
    -- mit anderem Beiwert: kein Hinweis
    torsion_xi = 1.12
    T.rechne(); Q.meldungWeg()
    Q.schub(0, 0)
    wahr('ξ = 1.12: kein Hinweis', text():find('Profilbeiwert', 1, true) == nil, text())
    -- aeussere Belastungen mit MT: Hinweis genau einmal, auch wenn Kraefte ebenfalls tordieren
    torsion_xi = 1
    T.rechne(); Q.meldungWeg()
    Q.schub(0, 0)
    Q.menu(8, 1); on.enterKey()
    Q.tippe('0'); Q.tippe('0'); Q.tippe('50')             -- Q_y, Q_z, M_T (kein N mehr)
    wahr('Schub mit MT: Hinweis', text():find('ξ = 1', 1, true) ~= nil, text())
    wahr('  nur einmal in der Box', anzahl(text(), 'Profilbeiwert') == 1, anzahl(text(), 'Profilbeiwert'))
    -- Verwoelbung eines offenen Profils: Warnung plus Hinweis
    on.escapeKey(); on.escapeKey()
    Q.meldungWeg()
    Q.woelbEingabe(100, 81000)
    wahr('Verwoelbung offen: Warnung bleibt', text():find('nicht in der Formelsammlung', 1, true) ~= nil, text())
    wahr('  dazu der Hinweis auf ξ', text():find('ξ = 1', 1, true) ~= nil)
    on.escapeKey(); on.escapeKey()
    -- geschlossenes Profil (Bredt, ohne ξ): kein Hinweis
    T.reset()
    T.zug({ -5, 3, 5, 3, 5, -3, -5, -3, -5, 3 }, 1)
    Q.kraft({ u = 5, v = 0, fa = 0, fb = 1000, fc = 0 })
    T.rechne(); Q.meldungWeg()
    Q.schub(0, 0)
    wahr('geschlossenes Profil: kein Hinweis', text():find('Profilbeiwert', 1, true) == nil, text())
    torsion_xi = alt_xi
end)

fall('39 Hinweis einheitliche Dicke', function()
    T.abschnitt('Alle duennwandigen Elemente in der Standarddicke: einmal bei E, wieder nach dem Loeschen')
    local function text() local m = Q.meldung(); return m and tostring(m.text) or '' end
    local function drueckeE()
        Q.meldungWeg()
        on.charIn('e')                  -- Ergebnisse an ...
        local t = text()
        on.charIn('e')                  -- ... und wieder aus
        return t
    end
    -- Profil in der Standarddicke (t = 1)
    T.zug({ 0, 0, 10, 0, 10, 10 }, 1); T.duenn(P(0, 0), P(0, 10), 1)
    T.rechne()
    local t1 = drueckeE()
    wahr('E: Hinweis auf die Standarddicke', t1:find('Standarddicke', 1, true) ~= nil, t1)
    wahr('  mit dem Wert der Dicke', t1:find('t = 1 mm', 1, true) ~= nil, t1)
    wahr('zweites E: kein erneuter Hinweis', drueckeE() == '')
    -- weitere Elemente zeichnen reicht nicht: erst nach dem Loeschen des ganzen Profils
    T.duenn(P(10, 10), P(20, 10), 1); T.rechne()
    wahr('nach dem Ergaenzen weiterhin still', drueckeE() == '')
    Q.clear()
    T.zug({ 0, 0, 10, 0, 10, 10 }, 1); T.rechne()
    wahr('nach dem Loeschen des ganzen Profils wieder', drueckeE():find('Standarddicke', 1, true) ~= nil)
    -- Profil Element fuer Element entfernen (Zeiger darauf, Del) zaehlt ebenfalls als geloescht
    local x, y = Q.toScreen(10, 5); on.mouseMove(x, y); on.backspaceKey()
    x, y = Q.toScreen(5, 0); on.mouseMove(x, y); on.backspaceKey()
    wahr('  Profil einzeln geleert', #Q.D() == 0, #Q.D())
    T.duenn(P(0, 0), P(0, 10), 1); T.rechne()
    wahr('nach dem einzelnen Leeren wieder', drueckeE():find('Standarddicke', 1, true) ~= nil)
    -- unterschiedliche Dicken: kein Hinweis
    T.reset()
    T.duenn(P(0, 0), P(10, 0), 1); T.duenn(P(10, 0), P(10, 10), 2); T.rechne()
    wahr('unterschiedliche Dicken: kein Hinweis', drueckeE() == '')
    -- einheitlich, aber nicht die Standarddicke: kein Hinweis
    T.reset()
    T.duenn(P(0, 0), P(10, 0), 2); T.duenn(P(10, 0), P(10, 10), 2); T.rechne()
    wahr('alle t = 2, Standard 1: kein Hinweis', drueckeE() == '')
    -- nur massiv: kein Hinweis
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(4, 6) } }); T.rechne()
    wahr('nur massiv: kein Hinweis', drueckeE() == '')
end)

fall('40 sigma-Tabelle ohne Ueberlappung', function()
    T.abschnitt('Zweite Spalte richtet sich nach der breitesten Beschriftung, nichts ragt hinaus')
    -- alle langen Zeilen: KOS nicht im Schwerpunkt, Normal- und Querkraefte, Versatz
    T.massiv({ type = 'rect', points = { P(0, 0), P(-40, -60) } })
    Q.kraft({ u = -10, v = -20, fa = -500, fb = -1000, fc = 2000 })
    T.rechne()
    Q.menu(5, 3); on.enterKey()
    for _, w in ipairs({ '-12345.678', '-98765.4321', '54321.987', '123.456' }) do Q.tippe(w) end
    Q.sigmaTabelleZeigen(true)
    local paare, ueberlappt, zu_breit, schlimmster = 0, 0, 0, ''
    for schritt = 1, 60 do
        T.texte, T.pos = {}, {}
        Q.paint(T.gc)
        -- nur Tabellenzeilen: alles oberhalb der Verteilungsgrafik
        local grenze = math.huge
        for _, e in ipairs(T.pos) do
            if e.t:find('Verteilung', 1, true) then grenze = math.min(grenze, e.y) end
        end
        for _, a in ipairs(T.pos) do
            if a.y < grenze - 1 then
                if a.x + a.w > 318 then zu_breit = zu_breit + 1; schlimmster = a.t end
                if math.abs(a.x - 12) < 0.5 then
                    for _, b in ipairs(T.pos) do
                        if b ~= a and math.abs(b.y - a.y) < 0.5 and b.x > a.x + 1 then
                            paare = paare + 1
                            if a.x + a.w > b.x - 2 then ueberlappt = ueberlappt + 1; schlimmster = a.t .. ' | ' .. b.t end
                        end
                    end
                end
            end
        end
        local vorher = Q.sigmaScroll()
        on.arrowKey('down')
        if Q.sigmaScroll() == vorher then break end
    end
    wahr('Zeilenpaare gefunden', paare > 30, paare)
    wahr('keine Beschriftung ragt in die Werte-Spalte', ueberlappt == 0, ueberlappt .. ': ' .. schlimmster)
    wahr('kein Text ragt ueber den Bildschirmrand', zu_breit == 0, zu_breit .. ': ' .. schlimmster)
    Q.sigmaTabelleZeigen(false)
end)

fall('41 Querschnittswerte ueberschreiben', function()
    T.abschnitt('A, I_y, I_z, I_yz manuell: alle Rechnungen nehmen sie, bis sich der Querschnitt aendert')
    -- Rechteck 40 (y) x 60 (z) im Schwerpunkt, rotation 180 (angezeigte Werte = interne)
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } })
    local r = T.rechne()
    zahl('berechnet: A = 2400', r.A, 2400)
    zahl('berechnet: I_y = 720000', r.Iy, 720000)
    -- Seitenwechsel im Obermenue
    Q.menu(4, 1); on.arrowKey('right'); on.arrowKey('right')
    local _, seite = Q.menuStatus()
    wahr('Optionen -> rechts, rechts: Seite Querschnittswerte', seite == 10, seite)
    local e = Q.menuTexte()
    wahr('acht Punkte (A, drei I, zwei Schwerpunktkoordinaten, wiederherstellen, zurueck)', #e == 8, #e)
    wahr('Zeile 2 nennt I_y,S mit aktuellem Wert', e[2]:find('I_y,S', 1, true) ~= nil and e[2]:find('720000', 1, true) ~= nil, e[2])
    on.arrowKey('right'); _, seite = Q.menuStatus()
    wahr('noch einmal rechts: wieder Optionen', seite == 4, seite)
    on.arrowKey('left'); _, seite = Q.menuStatus()
    wahr('links: wieder Querschnittswerte', seite == 10, seite)

    local function setzeWert(zeile, wert) Q.meldungWeg(); Q.menu(10, zeile); on.enterKey(); Q.tippe(wert) end
    setzeWert(1, '2000'); setzeWert(2, '1000000')
    r = Q.R()
    zahl('A manuell = 2000', r.A, 2000)
    zahl('I_y manuell = 1e6', r.Iy, 1e6)
    zahl('I_z bleibt berechnet', r.Iz, 320000)
    zahl('I_1 neu gebildet', r.I1, 1e6)
    zahl('I_2 neu gebildet', r.I2, 320000)
    zahl('W_y neu = I_y / 30', r.Wu, 1e6 / 30)
    wahr('Menue markiert manuell', (Q.menuTexte()[1] or ''):find('manuell', 1, true) ~= nil, Q.menuTexte()[1])

    -- sigma nutzt die Werte
    local sr = Q.sigma(1000, 1e6, 0)
    zahl('sigma: N/A mit A = 2000', sr.normal, 0.5)
    zahl('sigma_max = N/A + My/I_y * 30', sr.sigma_max, 0.5 + 1e6 * 30 / 1e6)
    -- Schub (massiv): tau_max = Q S / (I_y b) mit I_y = 1e6, S aus der Geometrie
    local res = Q.schub(0, 1000)
    wahr('Schub berechnet', res ~= nil, Q.status())
    if res then zahl('tau_max = 1000 * 18000 / (1e6 * 40)', res.max_tau, 1000 * 18000 / (1e6 * 40), 1e-3) end
    -- Ergebnisfeld und sigma-Tabelle zeigen, was manuell ist
    local ef, markiert = T.ergebnisfeld(), 0
    for _, zeile in ipairs(ef) do if zeile:find('(manuell)', 1, true) then markiert = markiert + 1 end end
    zahl('Ergebnisfeld: A und I_y als manuell markiert', markiert, 2)
    Q.sigma(1000, 1e6, 0); Q.sigmaTabelleZeigen(true)
    T.texte, T.pos = {}, {}; Q.paint(T.gc)
    local hinweis = false
    for _, tx in ipairs(T.texte) do if tx:find('Manuelle Werte: A, I_y', 1, true) then hinweis = true end end
    wahr('sigma-Tabelle nennt die manuellen Werte', hinweis)
    Q.sigmaTabelleZeigen(false)

    -- KOS verschieben, KOS drehen, Kraft setzen: Querschnitt unveraendert, Werte bleiben
    Q.menu(9, 2); on.enterKey(); Q.tippe('5')
    zahl('nach KOS-Verschiebung: A bleibt 2000', Q.R().A, 2000)
    Q.setRotation(90); T.rechne()
    zahl('nach KOS-Drehung: A bleibt 2000', Q.R().A, 2000)
    Q.menu(10, 1)
    e = Q.menuTexte()
    wahr('Drehung 90: angezeigtes I_z ist das manuelle I_y', e[3]:find('manuell', 1, true) ~= nil and e[2]:find('manuell', 1, true) == nil,
        e[2] .. ' / ' .. e[3])
    Q.setRotation(180); T.rechne()
    Q.kraft({ u = 0, v = 0, fa = 0, fb = 0, fc = 100 }); T.rechne()
    zahl('nach Kraft: A bleibt 2000', Q.R().A, 2000)
    torsion_xi = 1.12; T.rechne(); torsion_xi = 1
    zahl('nach Optionsaenderung: I_y bleibt 1e6', Q.R().Iy, 1e6)

    -- ungueltige Eingaben
    setzeWert(1, '-5')
    wahr('negatives A abgelehnt', Q.R().A == 2000 and Q.meldung() and Q.meldung().fehler, Q.R().A)
    setzeWert(4, '2000000')
    wahr('I_yz mit I_y I_z - I_yz^2 <= 0 abgelehnt', Q.R().Iyz == 0 and Q.meldung() and Q.meldung().fehler, Q.R().Iyz)
    setzeWert(4, '100000')
    zahl('I_yz = 1e5 angenommen', Q.R().Iyz, 1e5)
    zahl('Hauptachsenwinkel folgt', Q.R().alpha, 0.5 * math.atan2(2e5, 1e6 - 320000), 1e-12)

    -- berechnete Werte wiederherstellen
    Q.menu(10, 7); on.enterKey()
    zahl('wiederhergestellt: A = 2400', Q.R().A, 2400)
    zahl('wiederhergestellt: I_yz = 0', Q.R().Iyz, 0)

    -- Aenderung am Querschnitt: manuelle Werte fallen weg, mit Hinweis
    setzeWert(1, '2000')
    zahl('(A wieder manuell)', Q.R().A, 2000)
    local pkt = Q.M()[1].points[2]
    pkt.v = pkt.v + 10                      -- Rechteck 10 hoeher
    T.rechne()
    zahl('Querschnitt geaendert: A wieder berechnet (40 x 70)', Q.R().A, 2800)
    local m = Q.meldung()
    wahr('  Hinweis darauf', m ~= nil and tostring(m.text):find('Querschnitt geaendert', 1, true) ~= nil, m and m.text)
    T.rechne()
    wahr('  Hinweis kommt nur einmal', Q.meldung() == nil)
    -- alles loeschen setzt ebenfalls zurueck
    setzeWert(1, '2000')
    Q.clear()
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 40) } })
    zahl('nach Loeschen und gleichem Neuzeichnen: berechnet', T.rechne().A, 2800)
end)

fall('42 Duennwandige Kreise und Boegen', function()
    T.abschnitt('Duennwandiger Kreis und Bogen: Mittellinie mal Dicke, Kreisrohr nach Bredt')
    local R, t = 50, 2
    Q.standardDicke(t)
    -- wie auf dem Rechner: Duennwand-Menue, Kreis, Mittelpunkt und Randpunkt klicken
    Q.menu(2, 2); on.enterKey()
    wahr('Modus duennwandiger Kreis', Q.modus() == 'duenn_kreis', Q.modus())
    local x, y = Q.toScreen(0, 0); on.mouseUp(x, y)
    x, y = Q.toScreen(R, 0); on.mouseUp(x, y)
    wahr('landet bei den duennwandigen Elementen', #Q.D() == 1 and #Q.M() == 0, #Q.D() .. ' / ' .. #Q.M())
    local e = Q.D()[1]
    wahr('  mit Typ und Standarddicke', e and e.type == 'duenn_kreis' and e.t == t, e and (tostring(e.type) .. ' t=' .. tostring(e.t)))
    local r = Q.R()
    zahl('A = 2 pi R t (nicht pi R^2)', r.A, 2 * math.pi * R * t)
    zahl('I_y = pi R^3 t', r.Iy, math.pi * R ^ 3 * t)
    zahl('I_z = pi R^3 t', r.Iz, math.pi * R ^ 3 * t)
    zahl('I_yz = 0', r.Iyz, 0)
    zahl('Schwerpunkt im Mittelpunkt', r.ys, 0)

    -- Kreisrohr: Torsion nach Bredt, Schubmittelpunkt im Mittelpunkt
    local tr = Q.torsion(1e6)
    wahr('Torsion des Kreisrohrs berechnet', tr ~= nil, Q.meldung() and Q.meldung().text)
    if tr then
        wahr('  als geschlossene Zelle', tr.closed)
        zahl('  I_T = 2 pi R^3 t', tr.It, 2 * math.pi * R ^ 3 * t)
        zahl('  tau = M_T / (2 pi R^2 t)', tr.tau, 1e6 / (2 * math.pi * R ^ 2 * t))
    end
    local smp = Q.schubmittelpunkt()
    wahr('Schubmittelpunkt = Mittelpunkt', smp and smp.known and math.abs(smp.u) < 1e-9 and math.abs(smp.v) < 1e-9)
    -- Kraft neben dem Rohr: Torsion aus Kraeften um den Mittelpunkt
    Q.meldungWeg()
    Q.kraft({ u = R, v = 0, fa = 0, fb = 100, fc = 0 }); T.rechne()
    local kt = Q.torsionResults()
    wahr('Torsion aus Kraeften am Rohr', kt ~= nil, Q.meldung() and Q.meldung().text)
    if kt then zahl('  M_T = F R', kt.M, 100 * R) end

    -- Hover: nahe am Umfang ja, nahe am Mittelpunkt nicht (frueher: Strecke Mittelpunkt-Rand)
    x, y = Q.toScreen(0, R + 0.2); on.mouseMove(x, y)
    local ht, hi = Q.hoverZustand()
    wahr('Hover am Umfang trifft den Kreis', ht == 'duenn' and hi == 1, tostring(ht))
    x, y = Q.toScreen(R / 2, 0.1); on.mouseMove(x, y)
    ht = Q.hoverZustand()
    wahr('Hover auf dem Radius trifft ihn nicht mehr', ht ~= 'duenn', tostring(ht))

    -- Schub: der Kreis steht als Sehnenkette im Profilgraph (frueher abgelehnt)
    Q.meldungWeg()
    local res = Q.schub(0, 1000)
    -- Q_z = 1000 (intern -1000) plus die Kraft 100 von oben: |Q| = 900
    zahl('Schub am Kreisrohr: tau_max = Q/(pi R t)', res and res.max_tau, 900 / (math.pi * R * t), 1e-9)

    -- sigma-Ansicht zeichnet den Kreis ohne Fehler
    Q.sigma(1000, 1e6, 0)
    local ok, err = pcall(Q.paint, T.gc)
    wahr('sigma-Ansicht zeichnet', ok, err)

    -- Halbkreisbogen: Schwerpunkt 2R/pi, I_y = R^3 t (pi/2 - 4/pi), I_z = R^3 t pi/2
    Q.clear(); Q.standardDicke(t)
    Q.menu(2, 3); on.enterKey()
    x, y = Q.toScreen(0, 0); on.mouseUp(x, y)
    x, y = Q.toScreen(R, 0); on.mouseUp(x, y)
    x, y = Q.toScreen(-R, 0); on.mouseUp(x, y)
    wahr('Bogen landet bei den duennwandigen Elementen', #Q.D() == 1 and #Q.M() == 0 and Q.D()[1].type == 'duenn_kreis_bogen')
    r = Q.R()
    zahl('Bogen: A = pi R t', r.A, math.pi * R * t)
    zahl('Bogen: z_S = 2R/pi', r.zs, 2 * R / math.pi)
    zahl('Bogen: I_y = R^3 t (pi/2 - 4/pi)', r.Iy, R ^ 3 * t * (math.pi / 2 - 4 / math.pi))
    zahl('Bogen: I_z = R^3 t pi/2', r.Iz, R ^ 3 * t * math.pi / 2)
    -- freier Bogen: offene Torsion I_T = xi/3 L t^3
    tr = Q.torsion(1000)
    wahr('freier Bogen: offene Torsion', tr ~= nil and not tr.closed)
    if tr then zahl('  I_T = L t^3 / 3', tr.It, math.pi * R * t ^ 3 / 3) end
    -- Bogen mit Durchmesser geschlossen: die Zelle steht jetzt im Profilgraph (frueher abgelehnt)
    Q.meldungWeg()
    T.duenn(P(-R, 0), P(R, 0), t); T.rechne()
    tr = Q.torsion(1000)
    wahr('Bogen + Gerade: geschlossene Zelle nach Bredt', tr ~= nil and tr.closed, Q.meldung() and Q.meldung().text)
    if tr then zahl('  I_T = 4 A_m^2 / (pi R/t + 2R/t)', tr.It, 4 * (math.pi * R ^ 2 / 2) ^ 2 / ((math.pi + 2) * R / t), 1e-9) end
end)

-- Kernflaeche: Beschriftungen beim Hovern (Zahl hinter "name=" im gezeichneten Text)
local function kernTexte()
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    return T.pos
end
local function wertNach(pos, praefix)
    for _, e in ipairs(pos) do
        local v = e.t:match('^' .. praefix .. '([%-%d%.eE%+]+)')
        if v then return tonumber(v), e end
    end
    return nil
end

fall('43 Kernflaeche: Abschnitte auf den Hauptachsen, Kernpunkte in KOS und HAS', function()
    for _, rot in ipairs({ 180, 0, 90 }) do
        T.abschnitt('Trapez mit I_yz ~= 0, KOS gedreht um ' .. rot .. ' Grad')
        Q.setRotation(rot)
        T.massiv({ type = 'trapezoid', points = { P(0, 0), P(6, 0), P(6, 4), P(0, 2) } })
        local r = T.rechne()
        wahr('Hauptachsen gedreht (I_yz ~= 0)', math.abs(r.Iyz) > 1e-6, r.Iyz)
        local f = Q.laenge(1)                      -- Laengen wie angezeigt
        local i_eta2, i_zeta2 = r.I1 / r.A * f * f, r.I2 / r.A * f * f
        local linien, ecken = Q.kern(1)
        wahr('vier Geraden, vier Kernpunkte', #linien == 4 and #ecken == 4, #linien .. '/' .. #ecken)
        for i = 1, #linien do
            -- Seite 1: Abschnitte der Geraden i auf den Hauptachsen
            Q.kern(1); Q.kernHover(i, nil)
            local pos = kernTexte()
            local a_eta = wertNach(pos, 'η=')
            local a_zeta = wertNach(pos, 'ζ=')
            -- Seite 2: zugehoeriger Kernpunkt, im KOS und im HAS
            Q.kern(2); Q.kernHover(nil, i)
            pos = kernTexte()
            local ky, kz = pos and wertNach(pos, 'KOS: [%a]='), nil
            local ket = wertNach(pos, 'HAS: η=')
            local kze
            for _, e in ipairs(pos) do
                local v = e.t:match('^HAS: .-ζ=([%-%d%.eE%+]+)')
                if v then kze = tonumber(v) end
                local a, b = e.t:match('^KOS: %a=([%-%d%.eE%+]+), %a=([%-%d%.eE%+]+)')
                if a then ky, kz = tonumber(a), tonumber(b) end
            end
            -- KOS-Koordinaten wie gezeichnet
            local du, dv = Q.cfd(ecken[i].u, ecken[i].v)
            zahl('Gerade ' .. i .. ': Kernpunkt KOS y', ky, du * f, 1e-3)
            zahl('Gerade ' .. i .. ': Kernpunkt KOS z', kz, dv * f, 1e-3)
            -- Handformel im HAS: η_K = -i_ζ²/a_η, ζ_K = -i_η²/a_ζ (Abschnitt unendlich: Kernpunkt auf der Achse)
            if a_eta then zahl('Gerade ' .. i .. ': η_K = -i_ζ²/a_η', ket, -i_zeta2 / a_eta, 2e-3)
            else zahl('Gerade ' .. i .. ': η_K = 0 (parallel zu HA 1)', ket, 0, 2e-3) end
            if a_zeta then zahl('Gerade ' .. i .. ': ζ_K = -i_η²/a_ζ', kze, -i_eta2 / a_zeta, 2e-3)
            else zahl('Gerade ' .. i .. ': ζ_K = 0 (parallel zu HA 2)', kze, 0, 2e-3) end
        end
        -- gezeichnete Hauptachse 1 zeigt in Richtung η
        Q.kern(0)
        local pos = kernTexte()
        local sx, sy = Q.toScreen(r.ys, r.zs)
        local e1u, e1v = kernHAS.richtungen()
        for _, e in ipairs(pos) do
            if e.t == '1' then
                local dx, dy = e.x - 2 - sx, e.y + 8 - sy
                wahr('Achse 1 in Richtung η gezeichnet', dx * e1u - dy * e1v > 0.99 * math.sqrt(dx * dx + dy * dy), dx .. ', ' .. dy)
            end
        end
        T.reset()
    end
end)

fall('44 Kernflaeche Rechteck: Kerndrittel', function()
    T.abschnitt('Rechteck 4 x 6 mit KOS in der Ecke: obere Kante -> a_ζ = h/2, Kernpunkt h/6')
    T.massiv({ type = 'rect', points = { P(0, 0), P(4, 6) } })
    local r = T.rechne()
    local linien = Q.kern(1)
    local f = Q.laenge(1)
    local gefunden = false
    for i, ln in ipairs(linien) do
        Q.kernHover(i, nil)
        local pos = kernTexte()
        local a_eta, a_zeta = wertNach(pos, 'η='), wertNach(pos, 'ζ=')
        local inf = false
        for _, e in ipairs(pos) do if e.t == 'inf' then inf = true end end
        if a_zeta and not a_eta then
            gefunden = true
            zahl('Abschnitt |a_ζ| = h/2 vom Schwerpunkt', math.abs(a_zeta), 3 * f, 1e-6)
            wahr('parallel zu HA 1: Pfeil inf', inf)
            Q.kern(2); Q.kernHover(nil, i)
            pos = kernTexte()
            local kze
            for _, e in ipairs(pos) do
                local v = e.t:match('^HAS: .-ζ=([%-%d%.eE%+]+)')
                if v then kze = tonumber(v) end
            end
            zahl('Kerndrittel: |ζ_K| = h/6', math.abs(kze or 0), 1 * f, 1e-6)
            wahr('Kernpunkt auf der anderen Seite', kze and a_zeta * kze < 0, tostring(kze))
            break
        end
    end
    wahr('Gerade parallel zu einer Hauptachse gefunden', gefunden)
end)

fall('45 Lange Meldung scrollt mit hoch/runter', function()
    T.abschnitt('Meldungsbox laenger als der Bildschirm: Ausschnitt, Zeilenzaehler, Pfeiltasten')
    T.reset()
    qsMeldung = { text = 'Anfang ' .. string.rep('Wort ', 200) .. 'Schluss', titel = 'Hinweis' }
    local function texte() T.texte, T.pos = {}, {}; Q.paint(T.gc); return T.texte end
    local function hat(muster)
        for _, t in ipairs(texte()) do if t:find(muster, 1, true) then return true end end
        return false
    end
    texte()
    local m = Q.meldung()
    wahr('Meldung ist scrollbar', (m.scrollMax or 0) > 0, m.scrollMax)
    wahr('oben: Anfang sichtbar, Schluss nicht', hat('Anfang') and not hat('Schluss'))
    on.arrowKey('down')
    zahl('Pfeil runter: eine Zeile weiter', m.scroll, 1)
    on.arrowKey('up'); on.arrowKey('up')
    zahl('Pfeil hoch: nicht ueber den Anfang hinaus', m.scroll, 0)
    for _ = 1, 300 do on.arrowKey('down') end
    texte()
    zahl('Pfeil runter: nicht ueber das Ende hinaus', m.scroll, m.scrollMax)
    wahr('unten: Schluss sichtbar, Anfang nicht', hat('Schluss') and not hat('Anfang'))
    local zaehler = false
    for _, t in ipairs(texte()) do if t:match('^%d+%-%d+/%d+$') then zaehler = true end end
    wahr('Zeilenzaehler neben [Esc]', zaehler)
    on.escapeKey()
    wahr('Esc schliesst die Meldung', Q.meldung() == nil)
end)

fall('50 Ergebnisfeld bis ganz unten scrollbar', function()
    T.abschnitt('Rechteckrohr mit Schub und Verwoelbung: viele Zeilen, Pfeil runter erreicht das Ende')
    T.reset(); kasten(1, 1); T.rechne()
    Q.schub(0, 1000)
    Q.woelbEingabe(1, 81000)
    Q.menu(nil)
    on.charIn('e')
    wahr('Ergebnisfeld offen', Q.ergebnisOffen() == true)
    local function letzte()
        T.texte, T.pos = {}, {}
        Q.paintErgebnis(T.gc)
        local y = nil
        for _, p in ipairs(T.pos) do if p.t:find('Hauptachsen', 1, true) then y = p.y end end
        return y
    end
    local y0 = letzte()
    wahr('am Anfang liegt die letzte Zeile unter dem Bildschirm', y0 and y0 > 212, y0)
    for _ = 1, 60 do on.arrowKey('down') end
    local y1 = letzte()
    wahr('nach Pfeil runter: letzte Zeile sichtbar (0 < y < 200)', y1 and y1 > 0 and y1 < 200, y1)
    local vorher = y1
    on.arrowKey('down')
    wahr('weiter runter geht nicht', letzte() == vorher)
    for _ = 1, 60 do on.arrowKey('up') end
    wahr('wieder oben: Titel sichtbar', letzte() == y0)
    on.charIn('e')
end)

fall('49 Bemassung', function()
    T.abschnitt('Masskette unten und links wie im Tragwerksskript; mit Schwerpunkt; aus; nicht in der sigma-Ansicht')
    local function texte()
        Q.menu(nil)
        T.texte, T.pos = {}, {}
        Q.paint(T.gc)
        local n = {}
        for _, t in ipairs(T.texte) do n[t] = (n[t] or 0) + 1 end
        return n
    end
    T.reset()
    -- Rechteck 40 x 60 mit Ecke im Ursprung, dazu ein Kreis R = 10 um (60|30)
    T.massiv({ type = 'rect', points = { P(0, 0), P(40, 60) } })
    T.massiv({ type = 'circle', points = { P(60, 30), P(70, 30) } })
    T.rechne()
    zahl('ab Werk: Bemassung an', zeigeBemassung, 1)
    local n = texte()
    -- waagerecht: 0 | 40 | 50 | 60 | 70 -> 40, 10, 10, 10; senkrecht: 0 | 20 | 30 | 40 | 60 -> 20, 10, 10, 20
    wahr('waagerecht 40 (Rechteckbreite)', (n['40'] or 0) >= 1, n['40'])
    wahr('Kreis: 10 | 10 | 10 waagerecht und 10 | 10 senkrecht', (n['10'] or 0) == 5, n['10'])
    wahr('senkrecht 20 | 20 bis Kreisrand und Rechteckkante', (n['20'] or 0) == 2, n['20'])
    wahr('ohne Schwerpunkt keine Marke S', (n['S'] or 0) == 0)
    -- Menue Seite 9, Zeile 6: An -> mit Schwerpunkt -> Aus -> An
    Q.menu(9, 6)
    wahr('Menue zeigt "6. Bemassung (An)"', Q.menuTexte()[6] == '6. Bemassung (An)', Q.menuTexte()[6])
    on.enterKey()
    zahl('Enter: mit Schwerpunkt', zeigeBemassung, 2)
    n = texte()
    wahr('mit Schwerpunkt: zwei Marken S', (n['S'] or 0) == 2, n['S'])
    Q.menu(9, 6); on.enterKey()
    zahl('Enter: aus', zeigeBemassung, 0)
    n = texte()
    wahr('aus: keine Masszahl 40', (n['40'] or 0) == 0, n['40'])
    Q.menu(9, 6); on.enterKey()
    zahl('Enter: wieder an', zeigeBemassung, 1)
    -- sigma-Ansicht zeichnet ueber den Querschnitt: dort keine Bemassung
    Q.sigma(0, 1e6, 0)
    n = texte()
    wahr('sigma-Ansicht: keine Masskette', (n['40'] or 0) == 0 and (n['10'] or 0) == 0, tostring(n['40']) .. '/' .. tostring(n['10']))
    Q.sigmaTabelleZeigen(false)
    -- duennwandig: Mittellinie, L-Profil 100 x 50
    T.reset()
    T.duenn(P(0, 0), P(100, 0), 2); T.duenn(P(0, 0), P(0, 50), 2)
    T.rechne()
    n = texte()
    wahr('duenn: 100 waagerecht, 50 senkrecht', (n['100'] or 0) == 1 and (n['50'] or 0) == 1, tostring(n['100']) .. '/' .. tostring(n['50']))
    Q.menu(nil)
end)

fall('48 Kleine Verwoelbung als Zehnerpotenz', function()
    T.abschnitt('Rechteckrohr 10x6, MT = 1 Nm, G = 81000: u_x und theta als 1.234·10^-4 statt 0')
    T.reset(); kasten(1, 1); T.rechne()
    -- Ecke |u| = 3.75 theta mit theta = 1000 Nmm / (81000 * 450) = 2.743e-5 1/mm
    local r = Q.woelbEingabe(1, 81000)
    wahr('Verwoelbung berechnet', r ~= nil)
    if not r then return end
    local theta = 1000 / (81000 * 450)
    zahl('theta', r.theta, theta, 1e-9)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local ecke = 0
    for _, t in ipairs(T.texte) do
        if t:find('1.029·10^-4', 1, true) then ecke = ecke + 1 end
    end
    wahr('Verlauf: Eckwert als 1.029·10^-4 (vorher als 0 geraten)', ecke > 0, ecke)
    local ef = table.concat(T.ergebnisfeld(), ' | ')
    wahr('Ergebnisfeld: u_x,max = 1.029·10^-4', ef:find('u_x,max = 1.029·10^-4 [mm]', 1, true) ~= nil, ef)
    wahr('Ergebnisfeld: theta = 2.743·10^-5', ef:find('theta = 2.743·10^-5 [1/mm]', 1, true) ~= nil, ef)
    -- Werte ab 0.01 bleiben normal: G = 1, MT = 1000 Nm -> theta = 1e6 / 450 = 2222 1/mm
    r = Q.woelbEingabe(1000, 1)
    ef = table.concat(T.ergebnisfeld(), ' | ')
    wahr('Ergebnisfeld: theta = 2222 (normal)', ef:find('theta = 2222 [1/mm]', 1, true) ~= nil, ef)
end)

fall('47 Schwerpunkt ueberschreiben', function()
    T.abschnitt('y_S, z_S manuell: sigma, W und Normalkraft-Hebel nehmen ihn, Schub bleibt bei der Geometrie')
    T.reset()
    -- Rechteck 40 (y) x 60 (z) im Ursprung; rotation 180: y = -u, z = -v
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } })
    local r = T.rechne()
    local tau_vorher = Q.schub(0, 1000).max_tau
    local function setzeWert(zeile, wert) Q.meldungWeg(); Q.menu(10, zeile); on.enterKey(); Q.tippe(wert) end
    setzeWert(5, '5'); setzeWert(6, '10')
    r = Q.R()
    local ys_d, zs_d = Q.cfd(r.ys, r.zs)
    zahl('y_S angezeigt = 5', ys_d, 5)
    zahl('z_S angezeigt = 10', zs_d, 10)
    zahl('geometrischer Schwerpunkt bleibt gemerkt', r.geo.ys, 0)
    zahl('I_y bleibt berechnet', r.Iy, 720000)
    zahl('W_y mit neuem Randabstand 30 + 10', r.Wu, 720000 / 40)
    local e = Q.menuTexte()
    wahr('Menue: Zeile 5 y_S manuell', (e[5] or ''):find('y_S setzen', 1, true) ~= nil and e[5]:find('manuell', 1, true) ~= nil, e[5])
    -- sigma: Abstand der aeussersten Faser vom neuen Schwerpunkt ist 40
    local sr = Q.sigma(0, 1e6, 0)
    zahl('sigma_max = M_y * 40 / I_y', math.max(math.abs(sr.sigma_max), math.abs(sr.sigma_min)), 1e6 * 40 / 720000, 1e-9)
    -- Normalkraft im Ursprung (geometrischer Schwerpunkt): Hebel zum neuen Schwerpunkt 10 bzw. 5
    -- (Kragtraeger-Fall: Moment aus exzentrischer Normalkraft haengt am Schwerpunkt der Aufgabe)
    Q.kraft({ u = 0, v = 0, fa = 0, fb = 0, fc = 1000 })
    sr = Q.sigma(0, 0, 0)
    zahl('|M_y aus Normalkraft| = 1000 * 10', math.abs(sr.force_Ma_Nmm), 1e4, 1e-9)
    zahl('|M_z aus Normalkraft| = 1000 * 5', math.abs(sr.force_Mb_Nmm), 5e3, 1e-9)
    local ks = Q.K(); for i = #ks, 1, -1 do ks[i] = nil end
    -- Schub rechnet mit dem Schwerpunkt der Geometrie, also wie vorher
    zahl('Schub unveraendert (Geometrie)', Q.schub(0, 1000).max_tau, tau_vorher, 1e-9)
    -- Ergebnisfeld und sigma-Tabelle zeigen es
    local ef, markiert = T.ergebnisfeld(), 0
    for _, zeile in ipairs(ef) do if zeile:find('_s = ', 1, true) and zeile:find('(manuell)', 1, true) then markiert = markiert + 1 end end
    zahl('Ergebnisfeld: y_s und z_s als manuell markiert', markiert, 2)
    Q.sigma(0, 1e6, 0); Q.sigmaTabelleZeigen(true)
    T.texte, T.pos = {}, {}; Q.paint(T.gc)
    local hinweis = false
    for _, tx in ipairs(T.texte) do if tx:find('Manuelle Werte: y_S, z_S', 1, true) then hinweis = true end end
    wahr('sigma-Tabelle nennt den manuellen Schwerpunkt', hinweis)
    Q.sigmaTabelleZeigen(false)
    -- KOS verschieben: der Schwerpunkt bleibt an derselben Stelle des Querschnitts
    local u_rel = Q.R().ys - Q.M()[1].points[1].u
    Q.menu(9, 2); on.enterKey(); Q.tippe('7')
    zahl('nach KOS-Verschiebung: Lage relativ zum Querschnitt gleich', Q.R().ys - Q.M()[1].points[1].u, u_rel, 1e-9)
    -- wiederherstellen
    Q.menu(10, 7); on.enterKey()
    zahl('wiederhergestellt: Schwerpunkt = Geometrie', Q.R().ys, Q.R().geo.ys, 1e-9)
    wahr('keine manuellen Werte mehr', Q.menuTexte()[5]:find('manuell', 1, true) == nil, Q.menuTexte()[5])
    Q.menu(nil)
end)

fall('46 Rasterpunkte: keine, normal, dick', function()
    T.abschnitt('Weitere Optionen, Zeile 5 schaltet die Rasterpunkte Normal -> Dick -> Keine -> Normal')
    T.reset()
    local function punkte()
        local n1, n2, grau = 0, 0, false
        local g = setmetatable({}, { __index = function(_, k)
            if k == 'setColorRGB' then return function(_, r, gg, b) grau = (r == 180 and gg == 180 and b == 180) end end
            if k == 'fillRect' then return function(_, _, _, w, h)
                if grau and w == 1 and h == 1 then n1 = n1 + 1 elseif grau and w == 2 and h == 2 then n2 = n2 + 1 end
            end end
            if k == 'getStringWidth' then return function(_, t) return T.breite(t) end end
            if k == 'getStringHeight' then return function() return 12 end end
            return function() end
        end })
        Q.menu(nil)
        Q.paint(g)
        return n1, n2
    end
    zahl('ab Werk: Normal', rasterPunkte, 1)
    local n1, n2 = punkte()
    wahr('Normal: 1-px-Punkte, keine dicken', n1 > 50 and n2 == 0, n1 .. '/' .. n2)
    local zeilen = Q.menuTexte and (function() Q.menu(9, 5); return Q.menuTexte() end)()
    wahr('Menue zeigt "5. Rasterpunkte (Normal)", "6. Bemassung (An)" und "7. < Zurueck"', zeilen and zeilen[5] == '5. Rasterpunkte (Normal)'
        and zeilen[6] == '6. Bemassung (An)' and zeilen[7] == '7. < Zurueck',
        zeilen and (tostring(zeilen[5]) .. ' | ' .. tostring(zeilen[6]) .. ' | ' .. tostring(zeilen[7])))
    Q.menu(9, 5); on.enterKey()
    zahl('Enter: Dick', rasterPunkte, 2)
    local d1, d2 = punkte()
    wahr('Dick: gleich viele Punkte, alle 2 px', d1 == 0 and d2 == n1, d1 .. '/' .. d2)
    Q.menu(9, 5); on.enterKey()
    zahl('Enter: Keine', rasterPunkte, 0)
    local k1, k2 = punkte()
    wahr('Keine: keine Rasterpunkte', k1 == 0 and k2 == 0, k1 .. '/' .. k2)
    Q.menu(9, 5); on.enterKey()
    zahl('Enter: wieder Normal', rasterPunkte, 1)
    Q.menu(9, 7); on.enterKey()
    local offen, seite = Q.menuStatus()
    wahr('Zeile 7 fuehrt zurueck zu den Optionen', seite == 4, seite)
    Q.menu(nil)
    -- weit herausgezoomt: unter 5 px Abstand keine Punkte mehr (sonst nur graue Flaeche)
    local _, _, alt = Q.ursprung()
    Q.setScale(4 / Q.getRaster())
    local z1 = punkte()
    wahr('Abstand 4 px: keine Rasterpunkte', z1 == 0, z1)
    Q.setScale(6 / Q.getRaster())
    z1 = punkte()
    wahr('Abstand 6 px: Rasterpunkte da', z1 > 50, z1)
    Q.setScale(alt)
end)

-- ============================================================ Eingabe mit ^, HAS, Taste V, Zelle, gedrehtes System
-- formatKlein-Text ("I = 3.200·10^5 [mm^4]" oder "I = 162.7 [mm^4]") als Zahl
local function kleinWert(t)
    if not t then return nil end
    local m, e = t:match('=%s*([%-%d%.]+)·10%^(%-?%d+)')
    if m then return tonumber(m) * 10 ^ tonumber(e) end
    return tonumber(t:match('=%s*([%-%d%.eE%+]+)'))
end
local function zeileMit(texte, praefix)
    for i, t in ipairs(texte) do if t:sub(1, #praefix) == praefix then return t, i end end
    return nil
end

fall('51 Potenzen mit ^ in den Zahlenfeldern', function()
    T.abschnitt('^ kommt ueber die Tastatur in jedem Zahlenfeld an und wird ausgewertet (vorher nur 1e6 statt 10^6)')
    zahl('10^6', Q.evalInput('10^6'), 1e6, 1e-12)
    zahl('2^0.5', Q.evalInput('2^0.5'), math.sqrt(2), 1e-12)
    zahl('1.2*10^-5', Q.evalInput('1.2*10^-5'), 1.2e-5, 1e-12)
    zahl('1,2*10^-5 (Dezimalkomma)', Q.evalInput('1,2*10^-5'), 1.2e-5, 1e-12)
    zahl('10^(-3)', Q.evalInput('10^(-3)'), 1e-3, 1e-12)
    zahl('2^-0.5*4', Q.evalInput('2^-0.5*4'), 4 / math.sqrt(2), 1e-12)
    zahl('-2^2 = -4 (Potenz vor Vorzeichen)', Q.evalInput('-2^2'), -4, 1e-12)
    zahl('2^3^2 = 2^9 (rechtsassoziativ)', Q.evalInput('2^3^2'), 512, 1e-12)
    zahl('1e6 geht weiterhin', Q.evalInput('1e6'), 1e6, 1e-12)
    zahl('2.5E-3', Q.evalInput('2.5E-3'), 2.5e-3, 1e-12)
    zahl('sqrt(1e2)', Q.evalInput('sqrt(1e2)'), 10, 1e-12)
    zahl('x²-Taste: 3²', Q.evalInput('3²'), 9, 1e-12)
    zahl('EE-Taste: 1ᴇ-3', Q.evalInput('1ᴇ-3'), 1e-3, 1e-12)
    zahl('π-Taste: 2*π', Q.evalInput('2*π'), 2 * math.pi, 1e-12)
    wahr('Unsinn bleibt ungueltig', Q.evalInput('10^') == nil)
    -- an den TI geht der vereinheitlichte Text: e-Notation als *10^(...), Exponent mit Vorzeichen geklammert
    local an_ti = {}
    math.eval = function(s) an_ti[#an_ti + 1] = s; error('kein CAS im Test') end
    local ok, wert = pcall(Q.evalInput, '1.5e-3*10^-2')
    math.eval = nil
    wahr('an den TI: approx(1.5*10^(-3)*10^(-2))', an_ti[1] == 'approx(1.5*10^(-3)*10^(-2))', an_ti[1])
    zahl('  der Lua-Ersatz rechnet trotzdem', ok and wert, 1.5e-5, 1e-12)
    -- Tastatur, Menue-Eingabe (Optionen): Standarddicke t = 2^-1
    Q.menu(4, 2); on.enterKey()
    for _, ch in ipairs({ '2', '^', '-', '1' }) do on.charIn(ch) end
    wahr('Optionen: ^ kommt im Feld an', Q.inputText() == '2^-1', Q.inputText())
    on.enterKey()
    zahl('Standarddicke t = 2^-1', Q.standardDicke(), 0.5, 1e-12)
    Q.standardDicke(1); Q.menu(nil)
    -- σx-Maske: N = 10^3 N, My = 2*10^1 Nm, Mz = 0
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } }); T.rechne()
    Q.menu(5, 3); on.enterKey()
    -- ungueltige Eingabe: die Meldung liegt sichtbar ueber der Maske, die Maske bleibt offen
    Q.tippe('10^')
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local box = false
    for _, t in ipairs(T.texte) do if t:find('Ungueltige', 1, true) then box = true end end
    wahr('"10^" ungueltig: Meldung ueber der σx-Maske sichtbar', box and Q.sigmaStep() == 1, Q.sigmaStep())
    on.escapeKey()
    wahr('  Esc schliesst nur die Meldung, die Maske bleibt', Q.meldung() == nil and Q.sigmaStep() == 1, Q.sigmaStep())
    Q.tippe('10^3'); Q.tippe('2*10^1'); Q.tippe('0')
    local sr = Q.sigmaErgebnis()
    wahr('σx-Maske mit ^ gerechnet', sr ~= nil, Q.status())
    if sr then
        zahl('  N = 10^3 N', sr.N, 1000, 1e-12)
        zahl('  M_y = 2*10^1 Nm = 20000 Nmm (angezeigtes KOS)', (Q.cfd(sr.My_Nmm, sr.Mz_Nmm)), 20000, 1e-12)
    end
    -- Verwoelbungsdialog (gleicher Zweig wie Schub-, Torsions- und Winkelabfrage)
    T.reset(); kasten(1, 1); T.rechne()
    Q.menu(5, 7); on.enterKey()
    wahr('Verwoelbung: Dialog offen', Q.woelb().step == 1, Q.woelb().step)
    Q.tippe('10^0')                              -- M_T = 1 Nm
    for _ = 1, 10 do on.backspaceKey() end       -- Vorbelegung G = 81000 loeschen
    Q.tippe('8.1*10^4')
    local wr = Q.woelb().results
    wahr('Verwoelbung mit ^ gerechnet', wr ~= nil, Q.status())
    if wr then
        zahl('  M_T = 10^0 Nm = 1000 Nmm', wr.M, 1000, 1e-12)
        zahl('  G = 8.1*10^4 N/mm^2', wr.G, 81000, 1e-12)
    end
    Q.meldungWeg(); on.escapeKey()
end)

fall('52 HAS in fester Bildschirmgroesse', function()
    T.abschnitt('Hauptachsen 1 und 2 wie das KOS in fester Pixelgroesse (35 % der KOS-Achsen), auch beim Zoomen')
    -- L-Profil: Hauptachsen schraeg (φ* = 19.64 Grad)
    T.massiv({ type = 'rect', points = { P(0, 0), P(1, 10) } })
    T.massiv({ type = 'rect', points = { P(1, 0), P(6, 1) } })
    T.rechne()
    local function laengen()
        T.linien = {}
        Q.paint(T.gc)
        local has, kos = {}, {}
        for _, l in ipairs(T.linien) do
            local L = math.sqrt((l.x2 - l.x1) ^ 2 + (l.y2 - l.y1) ^ 2)
            local f = l.farbe
            if f[1] == 200 and f[2] == 50 and f[3] == 255 then has[#has + 1] = L end
            if f[1] == 35 and f[2] == 150 and f[3] == 70 then kos[#kos + 1] = L end
        end
        T.linien = nil
        return has, kos
    end
    local _, _, alt = Q.ursprung()
    local has, kos = laengen()
    wahr('zwei KOS- und zwei HAS-Achsen gezeichnet', #kos == 2 and #has == 2, #kos .. ' / ' .. #has)
    if #kos < 2 or #has < 2 then return end
    zahl('KOS-Achse = 48 px (ab Werk)', kos[1], 48, 1e-9)
    zahl('HAS-Achse 1 = 35 % der KOS-Achse', has[1], 0.35 * kos[1], 1e-9)
    zahl('HAS-Achse 2 = 35 % der KOS-Achse', has[2], 0.35 * kos[1], 1e-9)
    for _, f in ipairs({ 10, 0.02 }) do
        Q.setScale(alt * f)
        local h2, k2 = laengen()
        zahl(string.format('Zoom x%g: HAS-Achse 1 gleich viele Pixel', f), h2[1], has[1], 1e-9)
        zahl(string.format('Zoom x%g: HAS-Achse 2 gleich viele Pixel', f), h2[2], has[2], 1e-9)
        zahl(string.format('Zoom x%g: KOS-Achse unveraendert', f), k2[1], kos[1], 1e-9)
    end
    Q.setScale(alt)
end)

fall('53 Taste V ohne Schubrechnung: eine Rueckmeldung', function()
    T.abschnitt('V in der Verwoelbungsansicht bzw. ohne Schub: ein Hinweis mit allen Schritten statt zwei Meldungen')
    kasten(1, 1); T.rechne()
    Q.meldungWeg(); on.charIn('v')
    local m1 = Q.meldung()
    local t1 = m1 and tostring(m1.text) or ''
    wahr('ohne Schub: gelber Hinweis', m1 ~= nil and m1.fehler == false and m1.titel == 'Hinweis', t1)
    wahr('  nennt den Weg: b, 5. Schubspannung, danach V', t1:find('b, 5. Schubspannung, danach V', 1, true) ~= nil, t1)
    wahr('  ohne Verwoelbung kein Esc-Hinweis', t1:find('Verwoelbung', 1, true) == nil, t1)
    -- Verwoelbungsansicht offen, kein Schub
    Q.woelbEingabe(1, 81000)
    Q.meldungWeg(); on.charIn('v')
    local m2 = Q.meldung()
    local t2 = m2 and tostring(m2.text) or ''
    wahr('Verwoelbung offen: ein Hinweis mit Esc und Schubrechnung', t2:find('Esc schliesst die Verwoelbungsansicht', 1, true) ~= nil
        and t2:find('b, 5. Schubspannung, danach V', 1, true) ~= nil, t2)
    wahr('  gleicher Anfang wie ohne Verwoelbung', t2:sub(1, 35) == t1:sub(1, 35), t2:sub(1, 40))
    wahr('  alte Texte sind weg', t2:find('gehoert zur', 1, true) == nil and t2:find('Schubspannungsmodus', 1, true) == nil, t2)
    on.escapeKey()
    wahr('erstes Esc schliesst nur die Meldung', Q.meldung() == nil and Q.woelb().visible == true)
    on.escapeKey()
    wahr('zweites Esc schliesst die Verwoelbung', Q.woelb().visible == false)
    on.charIn('v')
    local m3 = Q.meldung()
    wahr('danach derselbe Text wie ganz ohne Verwoelbung (keine zweite, andere Meldung)', m3 ~= nil and tostring(m3.text) == t1,
        m3 and m3.text)
    Q.meldungWeg()
    -- Schub gerechnet und Verwoelbung offen: nur Esc fehlt noch
    Q.schub(0, 1)
    Q.woelbEingabe(1, 81000)
    Q.meldungWeg(); on.charIn('v')
    local m4 = Q.meldung()
    local t4 = m4 and tostring(m4.text) or ''
    wahr('Schub da, Verwoelbung offen: nur Esc, dann V', t4:find('Esc schliesst sie, danach V', 1, true) ~= nil
        and t4:find('b, 5', 1, true) == nil, t4)
    Q.meldungWeg(); on.escapeKey()
    -- Schub gerechnet: V oeffnet die Auswahl, keine Meldung
    on.charIn('v')
    wahr('mit Schub: V oeffnet die Auswahl ohne Meldung', Q.meldung() == nil and Q.status():find('Schubverlauf waehlen', 1, true) ~= nil,
        Q.status())
    Q.selektor(false)
end)

fall('54 Ergebnisfeld: Zellsymmetrie und Herkunft von q0', function()
    T.abschnitt('Geschlossene Zelle: "q0 aus Vertraeglichkeit" statt "q0 offen", jede Zeile passt ins Feld')
    local function zellzeilen()
        T.ergebnisfeld()
        local z, rechts = {}, 0
        for _, p in ipairs(T.pos) do
            if p.t:find('Zellsymmetrie', 1, true) or p.t:find('q0', 1, true) then
                z[#z + 1] = p.t; rechts = math.max(rechts, p.x + p.w)
            end
        end
        return table.concat(z, ' | '), rechts
    end
    -- Dreieckszelle: keine Symmetrie
    T.duenn(P(0, 0), P(40, 0), 2); T.duenn(P(40, 0), P(10, 20), 2); T.duenn(P(10, 20), P(0, 0), 2); T.rechne()
    local z, rechts = zellzeilen()
    wahr('Dreieck: "keine erkannt" und "q0 aus Vertraeglichkeit"', z == 'Zellsymmetrie: keine erkannt |   q0 aus Vertraeglichkeit', z)
    wahr('  kein "q0 offen" mehr', z:find('offen', 1, true) == nil, z)
    wahr('  passt ins Ergebnisfeld (rechter Rand 318 px)', rechts <= 318, rechts)
    -- Kasten: beide Achsen, q0 aus der Symmetrie
    T.reset(); kasten(1, 1); T.rechne()
    z = zellzeilen()
    wahr('Kasten: beide Achsen, keine Zusatzzeile', z == 'Zellsymmetrie: z, y-Achse', z)
    -- Kasten mit Ast auf der senkrechten Achse: nur die z-Achse
    T.reset()
    T.duenn(P(0, 0), P(40, 0), 2); T.duenn(P(40, 0), P(40, 20), 2); T.duenn(P(40, 20), P(20, 20), 2)
    T.duenn(P(20, 20), P(0, 20), 2); T.duenn(P(0, 20), P(0, 0), 2); T.duenn(P(20, 20), P(20, 35), 2)
    T.rechne()
    z, rechts = zellzeilen()
    wahr('nur z-Achse: q0 fuer Q_y aus Vertraeglichkeit', z == 'Zellsymmetrie: z-Achse |   q0 fuer Q_y aus Vertraeglichkeit', z)
    wahr('  passt ins Ergebnisfeld', rechts <= 318, rechts)
    Q.setRotation(90)
    z = zellzeilen()
    wahr('KOS 90 Grad: senkrecht ist y, q0 fuer Q_z aus Vertraeglichkeit', z == 'Zellsymmetrie: y-Achse |   q0 fuer Q_z aus Vertraeglichkeit', z)
    Q.setRotation(180)
    -- offenes Profil: keine Zeile
    T.reset(); T.zug({ 0, 0, 40, 0, 40, 20 }, 2); T.rechne()
    z = zellzeilen()
    wahr('offenes Profil: keine Zellsymmetrie-Zeile', z == '', z)
end)

fall('55 Schubmittelpunkt: eine Zelle ohne Symmetrie, Grund bei Ablehnung', function()
    T.abschnitt('Einzellig ohne Symmetrie: beide Koordinaten (q0 aus der Vertraeglichkeit); sonst nennt die Meldung den Grund')
    T.duenn(P(0, 0), P(40, 0), 2); T.duenn(P(40, 0), P(10, 20), 2); T.duenn(P(10, 20), P(0, 0), 2); T.rechne()
    local m = Q.schubmittelpunkt()
    wahr('Dreieckszelle: beide Koordinaten bestimmt', m and m.known_u and m.known_v, m and (tostring(m.known_u) .. '/' .. tostring(m.known_v)))
    Q.schub(0, 1)
    local ef = table.concat(T.ergebnisfeld(), ' | ')
    wahr('Ergebnisfeld: Schubmittelpunkt mit beiden Koordinaten', ef:find('Schubmittelpunkt = (', 1, true) ~= nil
        and ef:find('statisch unbestimmt', 1, true) == nil, ef)
    -- Bogen am offenen Profil, Kraft quer: frueher "nur gerade Elemente", jetzt Schubmittelpunkt und
    -- Torsion aus Kraeften (Bogen als Sehnenkette im Profilgraph)
    T.reset()
    T.zug({ 0, 0, 40, 0, 40, 20 }, 2)
    table.insert(Q.D(), { type = 'duenn_kreis_bogen', points = { P(40, 30), P(40, 20), P(40, 40) }, t = 2 })
    Q.kraft({ u = 20, v = 0, fa = 0, fb = 100, fc = 0 })
    T.rechne()
    local mm = Q.meldung()
    local tm = mm and tostring(mm.text) or ''
    local smp = Q.schubmittelpunkt()
    wahr('Bogen + Kraft: Schubmittelpunkt bestimmt, keine Ablehnung', smp and smp.known and tm:find('nicht bestimmbar', 1, true) == nil, tm)
    local kt = Q.torsionResults()
    if smp and kt then zahl('  Torsion aus Kraeften: M_T = (u_K - u_M) F', kt.M, (20 - smp.u) * 100, 1e-9) end
    -- Zweizeller mit Kraft: mehrzellig, statisch unbestimmt
    T.reset()
    T.zug({ -6, 3, 6, 3, 6, -3, -6, -3, -6, 3 }, 1); T.duenn(P(0, 3), P(0, -3), 1)
    Q.kraft({ u = 3, v = 0, fa = 0, fb = 100, fc = 0 })
    T.rechne()
    mm = Q.meldung()
    tm = mm and tostring(mm.text) or ''
    wahr('Zweizeller + Kraft: Meldung nennt "Mehrzelliges Profil"', tm:find('Mehrzelliges Profil', 1, true) ~= nil, tm)
end)

fall('56 Gedrehtes System', function()
    T.abschnitt('[b] -> 8: I_η, I_ζ, I_ηζ fuer um φ gedrehte Achsen (Rechteck, Hauptachse, L-Profil gegen Handrechnung)')
    Q.menu(5, 8); on.enterKey()
    wahr('ohne Querschnitt: Meldung, keine Abfrage', qsDreh.step == 0 and Q.meldung() ~= nil, Q.meldung() and Q.meldung().text)
    Q.meldungWeg(); Q.menu(nil)
    -- Rechteck 40 (y) x 60 (z): I_y,S = 720000, I_z,S = 320000, I_yz,S = 0
    T.massiv({ type = 'rect', points = { P(-20, -30), P(20, 30) } }); T.rechne()
    Q.menu(5, 1)
    local items = Q.menuTexte()
    wahr('Menue: 8 = Gedrehtes System, 9 = Schliessen', #items == 9 and items[8]:find('Gedrehtes System', 1, true) ~= nil
        and items[9] == '9. Schliessen', tostring(items[8]) .. ' | ' .. tostring(items[9]))
    on.charIn('8')
    wahr('Taste 8 oeffnet die Winkelabfrage', qsDreh.step == 1, qsDreh.step)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local dialog = table.concat(T.texte, ' | ')
    wahr('Dialog: Titel, Feld φ, Drehsinn, Hauptachsenwinkel', dialog:find('Gedrehtes System', 1, true) ~= nil
        and dialog:find('φ [°]', 1, true) ~= nil and dialog:find('positiv von y nach z (gegen den Uhrzeigersinn)', 1, true) ~= nil
        and dialog:find('Hauptachse 1 (S): φ* = 0°', 1, true) ~= nil, dialog)
    local breit = 0
    for _, p in ipairs(T.pos) do breit = math.max(breit, p.x + p.w) end
    wahr('Dialog passt auf den Bildschirm', breit <= 318, breit)
    for _, ch in ipairs({ '9', '1' }) do on.charIn(ch) end
    on.backspaceKey(); on.charIn('0')
    wahr('Backspace im Dialog', Q.inputText() == '90', Q.inputText())
    on.enterKey()
    zahl('φ = 90 uebernommen', qsDreh.phi, 90)
    wahr('Ergebnisfeld offen', Q.ergebnisOffen() == true)
    local w = qsDreh.werte(90)
    zahl('Rechteck, φ = 90°: I_η = I_z,S = 320000', w.eta, 320000, 1e-12)
    zahl('Rechteck, φ = 90°: I_ζ = I_y,S = 720000', w.zeta, 720000, 1e-12)
    zahl('Rechteck, φ = 90°: I_ηζ = 0', w.etazeta, 0, 1e-12)
    -- Ergebnisfeld: Block direkt unter alpha, nach Enter ohne Scrollen sichtbar
    T.texte, T.pos = {}, {}
    Q.paintErgebnis(T.gc)
    local y_kopf, y_letzte, rechts = nil, nil, 0
    for _, p in ipairs(T.pos) do
        if p.t == '--- Gedrehtes System ---' then y_kopf = p.y end
        if p.t:sub(1, 6) == 'I_ηζ' then y_letzte = p.y end
        local k = p.t:sub(1, 4)
        if k == 'I_η' or k == 'I_ζ' or k == 'φ =' or p.t == '--- Gedrehtes System ---' then rechts = math.max(rechts, p.x + p.w) end
    end
    wahr('Block nach Enter sichtbar (Kopf und letzte Zeile zwischen 0 und 212)', y_kopf and y_letzte and y_kopf > 0 and y_letzte < 212,
        tostring(y_kopf) .. ' / ' .. tostring(y_letzte))
    wahr('Ergebnisfeld-Zeilen passen ins Feld', rechts <= 318, rechts)
    local ef = T.ergebnisfeld()
    local _, i_alpha = zeileMit(ef, 'alpha')
    local _, i_kopf = zeileMit(ef, '--- Gedrehtes System ---')
    wahr('Block steht direkt unter alpha', i_alpha and i_kopf == i_alpha + 1, tostring(i_alpha) .. ' / ' .. tostring(i_kopf))
    wahr('Zeile φ mit Drehsinn', zeileMit(ef, 'φ = 90 [°] (y → η)') ~= nil, table.concat(ef, ' | '))
    local zeile_eta = zeileMit(ef, 'I_η,S')
    wahr('I_η,S als Zehnerpotenz wie formatKlein', zeile_eta == 'I_η,S = 3.200·10^5 [mm^4]', zeile_eta)
    zahl('Zeile I_ζ,S', kleinWert(zeileMit(ef, 'I_ζ,S')), 720000, 1e-3)
    wahr('Zeile I_ηζ,S = 0', zeileMit(ef, 'I_ηζ,S') == 'I_ηζ,S = 0 [mm^4]', zeileMit(ef, 'I_ηζ,S'))
    -- Esc in der Abfrage: Dialog zu, das gerechnete System bleibt
    Q.menu(5, 8); on.enterKey(); on.charIn('4')
    on.escapeKey()
    wahr('Esc in der Abfrage: Dialog zu, φ bleibt', qsDreh.step == 0 and qsDreh.phi == 90, tostring(qsDreh.step) .. ' / ' .. tostring(qsDreh.phi))
    -- ungueltige Eingabe: Meldung, Abfrage bleibt offen
    Q.menu(5, 8); on.enterKey(); Q.tippe('abc')
    wahr('ungueltig: Meldung, Abfrage offen', Q.meldung() ~= nil and qsDreh.step == 1, Q.meldung() and Q.meldung().text)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local box = false
    for _, t in ipairs(T.texte) do if t:find('Ungueltige Eingabe fuer den Winkel', 1, true) then box = true end end
    wahr('  die Meldung ist ueber der offenen Abfrage zu sehen', box)
    Q.meldungWeg()
    Q.tippe('3^2*10')
    zahl('Eingabe mit ^: 3^2*10 = 90', qsDreh.phi, 90, 1e-12)

    -- L-Profil (Handrechnung im angezeigten KOS, y = -u, z = -v): A = 15, u_s = 1.5, v_s = 3.5
    -- I_y,S = 105.833 + 45.417 = 151.25, I_z,S = 10.833 + 30.417 = 41.25, I_yz,S = -Int yz dA = 45
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(1, 10) } })
    T.massiv({ type = 'rect', points = { P(1, 0), P(6, 1) } })
    local r = T.rechne()
    local w0 = qsDreh.werte(0)
    zahl('L: I_y,S = 151.25', w0.Iy, 151.25, 1e-9)
    zahl('L: I_z,S = 41.25', w0.Iz, 41.25, 1e-9)
    zahl('L: I_yz,S = 45', w0.Iyz, 45, 1e-9)
    zahl('L: φ = 0 liefert I_y, I_z, I_yz', w0.eta + w0.zeta + w0.etazeta, 151.25 + 41.25 + 45, 1e-9)
    -- φ = 30°: (I_y+I_z)/2 = 96.25, (I_y-I_z)/2 = 55, cos60 = 0.5, sin60 = 0.8660254
    local w30 = qsDreh.werte(30)
    zahl('φ = 30°: I_η = 96.25 + 55*0.5 + 45*0.8660 = 162.7211', w30.eta, 162.72114317029974, 1e-9)
    zahl('φ = 30°: I_ζ = 96.25 - 27.5 - 38.9711 = 29.7789', w30.zeta, 29.77885682970026, 1e-9)
    zahl('φ = 30°: I_ηζ = -55*0.8660 + 45*0.5 = -25.1314', w30.etazeta, -25.13139720814412, 1e-9)
    -- Gegenprobe ohne Formel: I_η = Int ζ² dA, I_ζ = Int η² dA, I_ηζ = -Int ηζ dA ueber das L
    local p, Ie, Iz_, Iez, n = math.rad(30), 0, 0, 0, 300
    for _, rc in ipairs({ { 0, 1, 0, 10 }, { 1, 6, 0, 1 } }) do
        local du, dv = (rc[2] - rc[1]) / n, (rc[4] - rc[3]) / n
        for i = 0, n - 1 do
            for j = 0, n - 1 do
                local y, z = -(rc[1] + (i + 0.5) * du - 1.5), -(rc[3] + (j + 0.5) * dv - 3.5)
                local eta, zeta = y * math.cos(p) + z * math.sin(p), -y * math.sin(p) + z * math.cos(p)
                Ie, Iz_, Iez = Ie + zeta ^ 2 * du * dv, Iz_ + eta ^ 2 * du * dv, Iez - eta * zeta * du * dv
            end
        end
    end
    zahl('Gegenprobe Flaechenintegral: I_η', w30.eta, Ie, 1e-4)
    zahl('Gegenprobe Flaechenintegral: I_ζ', w30.zeta, Iz_, 1e-4)
    zahl('Gegenprobe Flaechenintegral: I_ηζ', w30.etazeta, Iez, 1e-4)
    -- Hauptachse: φ* = 1/2 atan2(2 I_yz, I_y - I_z) = 19.645°
    zahl('φ* = 19.6447°', w0.phi0, 19.64470343125018, 1e-9)
    zahl('φ* = alpha im Ergebnisfeld', w0.phi0, T.zeileWert(T.ergebnisfeld(), 'alpha'), 1e-3)
    local wh = qsDreh.werte(w0.phi0)
    zahl('φ = φ*: I_ηζ = 0', wh.etazeta, 0, 1e-12)
    zahl('φ = φ*: I_η = I_1 = 167.3134', wh.eta, r.I1, 1e-12)
    zahl('φ = φ*: I_ζ = I_2 = 25.1866', wh.zeta, r.I2, 1e-12)
    zahl('  I_1 nach Handrechnung', r.I1, 167.31335201775948, 1e-9)
    -- ueber die Eingabe mit dem Winkel aus dem Ergebnisfeld (15 Stellen): I_ηζ wird als 0 angezeigt
    Q.menu(5, 8); on.enterKey(); Q.tippe(string.format('%.15g', w0.phi0))
    wahr('Ergebnisfeld: I_ηζ,S = 0 bei φ*', zeileMit(T.ergebnisfeld(), 'I_ηζ,S') == 'I_ηζ,S = 0 [mm^4]', zeileMit(T.ergebnisfeld(), 'I_ηζ,S'))
    -- Bezug KOS-Ursprung (Ecke des L): I_y = 335, I_z = 75, I_yz = -33.75; φ = 90° tauscht, I_ηζ = -I_yz
    Q.ftmBezug('kos')
    local wk = qsDreh.werte(90)
    zahl('KOS-Bezug: I_y = 335', wk.Iy, 335, 1e-9)
    zahl('KOS-Bezug: I_z = 75', wk.Iz, 75, 1e-9)
    zahl('KOS-Bezug: I_yz = -33.75', wk.Iyz, -33.75, 1e-9)
    zahl('KOS-Bezug, φ = 90°: I_η = I_z = 75', wk.eta, 75, 1e-9)
    zahl('KOS-Bezug, φ = 90°: I_ζ = I_y = 335', wk.zeta, 335, 1e-9)
    zahl('KOS-Bezug, φ = 90°: I_ηζ = -I_yz = 33.75', wk.etazeta, 33.75, 1e-9)
    qsDreh.phi = 90
    local efk = T.ergebnisfeld()
    wahr('KOS-Bezug: Zeilen heissen "I_η (KOS)" wie die uebrigen', zeileMit(efk, 'I_η (KOS) = 75 [mm^4]') ~= nil, table.concat(efk, ' | '))
    Q.ftmBezug('schwerpunkt')
    -- KOS um 90 Grad gedreht: y = v, z = -u -> I_y und I_z tauschen, I_yz wechselt das Vorzeichen
    Q.setRotation(90)
    local w90 = qsDreh.werte(0)
    zahl('KOS 90°: I_y,S = 41.25', w90.Iy, 41.25, 1e-9)
    zahl('KOS 90°: I_z,S = 151.25', w90.Iz, 151.25, 1e-9)
    zahl('KOS 90°: I_yz,S = -45', w90.Iyz, -45, 1e-9)
    zahl('KOS 90°: φ* = alpha im Ergebnisfeld', w90.phi0, T.zeileWert(T.ergebnisfeld(), 'alpha'), 1e-3)
    local wh90 = qsDreh.werte(w90.phi0)
    zahl('KOS 90°: bei φ* I_ηζ = 0', wh90.etazeta, 0, 1e-12)
    zahl('KOS 90°: bei φ* I_η = I_1', wh90.eta, r.I1, 1e-12)
    Q.setRotation(180)
    -- Zeichnung: η, ζ orange in fester Pixelgroesse, φ = 90° legt η auf die angezeigte z-Achse
    local function achsen()
        T.linien = {}
        Q.paint(T.gc)
        local dreh, kos = {}, {}
        for _, l in ipairs(T.linien) do
            local d = { x = l.x2 - l.x1, y = l.y2 - l.y1 }
            d.L = math.sqrt(d.x ^ 2 + d.y ^ 2)
            local f = l.farbe
            if f[1] == 230 and f[2] == 120 and f[3] == 0 then dreh[#dreh + 1] = d end
            if f[1] == 35 and f[2] == 150 and f[3] == 70 then kos[#kos + 1] = d end
        end
        T.linien = nil
        return dreh, kos
    end
    qsDreh.phi = 90
    local dreh, kos = achsen()
    wahr('η und ζ gezeichnet', #dreh == 2 and #kos == 2, #dreh .. ' / ' .. #kos)
    if #dreh == 2 and #kos == 2 then
        zahl('η-Achse = 70 % der KOS-Achse', dreh[1].L, 0.7 * kos[1].L, 1e-9)
        zahl('φ = 90°: η zeigt wie z (x)', dreh[1].x / dreh[1].L, kos[2].x / kos[2].L, 1e-9)
        zahl('φ = 90°: η zeigt wie z (y)', dreh[1].y / dreh[1].L, kos[2].y / kos[2].L, 1e-9)
        zahl('φ = 90°: ζ zeigt wie -y (x)', dreh[2].x / dreh[2].L, -kos[1].x / kos[1].L, 1e-9)
        zahl('φ = 90°: ζ zeigt wie -y (y)', dreh[2].y / dreh[2].L, -kos[1].y / kos[1].L, 1e-9)
        -- Drehsinn auf dem Bildschirm (y nach unten): von y nach η gegen den Uhrzeigersinn
        qsDreh.phi = 30
        local d30 = achsen()
        local kreuz = kos[1].x * (-d30[1].y) - (-kos[1].y) * d30[1].x
        wahr('φ = 30°: η liegt gegen den Uhrzeigersinn neben y', kreuz > 0, kreuz)
        local _, _, alt = Q.ursprung()
        Q.setScale(alt * 0.05)
        local dz = achsen()
        zahl('herausgezoomt: η-Achse gleich viele Pixel', dz[1].L, dreh[1].L, 1e-9)
        Q.setScale(alt)
    end
    -- Esc beendet das gedrehte System
    Q.meldungWeg(); Q.menu(nil)
    on.escapeKey()
    wahr('Esc beendet das gedrehte System', qsDreh.phi == nil)
    local ef2 = table.concat(T.ergebnisfeld(), ' | ')
    wahr('danach kein Block mehr im Ergebnisfeld', ef2:find('Gedrehtes System', 1, true) == nil, ef2)
    T.linien = {}
    Q.paint(T.gc)
    local orange = 0
    for _, l in ipairs(T.linien) do if l.farbe[1] == 230 and l.farbe[2] == 120 then orange = orange + 1 end end
    T.linien = nil
    wahr('und keine η-/ζ-Achsen mehr', orange == 0, orange)
    -- Taste 9 schliesst das Menue
    Q.menu(5, 1); on.charIn('9')
    wahr('Taste 9 schliesst das Berechnungsmenue', (Q.menuStatus()) == false)
end)

fall('57 Del loescht das Element unter dem Zeiger', function()
    T.abschnitt('Del (on.backspaceKey, auch on.deleteKey): Hover-Element loeschen, Punkte und Zeichen wie bisher')
    local function zeige(u, v) local x, y = Q.toScreen(u, v); on.mouseMove(x, y); return Q.hoverZustand() end
    local function text() local m = Q.meldung(); return m and tostring(m.text) or '' end
    -- drei Rechtecke nebeneinander, das mittlere wird geloescht (nicht das zuletzt gezeichnete)
    local r1 = T.massiv({ type = 'rect', points = { P(0, 0), P(2, 2) } })
    T.massiv({ type = 'rect', points = { P(3, 0), P(5, 2) } })
    local r3 = T.massiv({ type = 'rect', points = { P(6, 0), P(8, 2) } })
    T.duenn(P(0, 4), P(8, 4), 1)
    Q.kraft({ u = 10, v = 10, fa = 0, fb = 0, fc = 100 })
    T.rechne()
    Q.auswahl('massiv', 3)
    local ht, hi = zeige(4, 1)
    wahr('Zeiger auf dem mittleren Rechteck', ht == 'massiv' and hi == 2, tostring(ht) .. ' ' .. tostring(hi))
    on.backspaceKey()
    wahr('Del: genau das mittlere Rechteck ist weg', #Q.M() == 2 and Q.M()[1] == r1 and Q.M()[2] == r3, #Q.M())
    wahr('  duennwandiges Element und Kraft bleiben', #Q.D() == 1 and #Q.K() == 1)
    zahl('  neu gerechnet: A = 2*4 + 8*1', Q.R().A, 16)
    local _, _, _, st, si = Q.menuStatus()
    wahr('  Auswahl rueckt nach (M3 ist jetzt M2)', st == 'massiv' and si == 2, tostring(st) .. ' ' .. tostring(si))
    wahr('  Hover zurueckgesetzt', (Q.hoverZustand()) == nil)
    -- duennwandiges Element und Kraft
    ht = zeige(4, 4)
    wahr('Zeiger auf der duennen Linie', ht == 'duenn', tostring(ht))
    on.deleteKey()
    wahr('on.deleteKey loescht wie Del', #Q.D() == 0 and #Q.M() == 2, #Q.D())
    ht = zeige(10, 10)
    wahr('Zeiger auf der Kraft', ht == 'kraft', tostring(ht))
    on.backspaceKey()
    wahr('Kraft geloescht (Del erreicht jetzt auch Kraefte)', #Q.K() == 0, #Q.K())
    -- ohne Element unter dem Zeiger: nichts loeschen, Hinweis
    Q.meldungWeg()
    zeige(20, 20)
    on.backspaceKey()
    wahr('kein Hover: nichts geloescht', #Q.M() == 2, #Q.M())
    wahr('  Hinweis, wie Del geht', text():find('Element unter dem Zeiger', 1, true) ~= nil, text())
    -- Linienzug: Del nimmt den letzten Punkt zurueck, Elemente bleiben
    Q.meldungWeg()
    Q.menu(2, 1); on.enterKey()
    for _, pt in ipairs({ { 0, 6 }, { 4, 6 }, { 4, 9 } }) do local x, y = Q.toScreen(pt[1], pt[2]); on.mouseUp(x, y) end
    on.backspaceKey()
    wahr('Linienzug: letzter Punkt zurueck', #Q.pending() == 2 and #Q.M() == 2, #Q.pending())
    on.enterKey()
    wahr('  Rest wird ein Element', #Q.D() == 1, #Q.D())
    -- Eingabe: Del loescht ein Zeichen
    Q.menu(4, 2); on.enterKey(); on.charIn('1'); on.charIn('5'); on.backspaceKey()
    wahr('Eingabefeld: ein Zeichen geloescht', Q.inputText() == '1' and #Q.M() == 2, Q.inputText())
    on.escapeKey()
    -- offenes Menue: nichts loeschen
    zeige(1, 1)
    Q.menu(5, 1)
    on.backspaceKey()
    wahr('offenes Menue: nichts geloescht', #Q.M() == 2 and #Q.D() == 1)
    Q.menu(nil); Q.meldungWeg()
    -- Loch: Zeiger im Loch loescht das Loch, Zeiger daneben das Rechteck (dann Hinweis aufs Loch)
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(10, 10) } })
    T.massiv({ type = 'circle', points = { P(5, 5), P(7, 5) }, is_hole = true })
    T.rechne()
    ht, hi = zeige(5, 5)
    wahr('Zeiger im Loch trifft das Loch', ht == 'massiv' and hi == 2, tostring(hi))
    on.backspaceKey()
    zahl('Loch geloescht: A = 100', Q.R().A, 100)
    T.massiv({ type = 'circle', points = { P(5, 5), P(7, 5) }, is_hole = true }); T.rechne()
    Q.meldungWeg()
    zeige(1, 1); on.backspaceKey()
    wahr('Rechteck um das Loch geloescht: Hinweis auf das verwaiste Loch', #Q.M() == 1 and text():find('Loch', 1, true) ~= nil, text())
    -- Esc, dann Del ohne Hover: Rueckfrage wie bisher; mit Hover: Element loeschen
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(2, 2) } }); T.massiv({ type = 'rect', points = { P(3, 0), P(5, 2) } }); T.rechne()
    zeige(20, 20); on.escapeKey(); on.backspaceKey()
    wahr('Esc + Del ohne Hover: Rueckfrage "alles loeschen"', Q.loeschFrage() == true and #Q.M() == 2)
    on.backspaceKey()
    wahr('  Del waehrend der Rueckfrage loescht nichts', Q.loeschFrage() == true and #Q.M() == 2)
    on.escapeKey()
    on.escapeKey(); zeige(1, 1); on.backspaceKey()
    wahr('Esc + Del mit Hover: nur das Element', Q.loeschFrage() == false and #Q.M() == 1, #Q.M())
    -- nach Esc loescht Del in einem Eingabefeld wieder ein Zeichen (frueher: Rueckfrage)
    on.escapeKey()
    Q.menu(4, 2); on.enterKey(); on.charIn('1'); on.charIn('5'); on.backspaceKey()
    wahr('nach Esc: Del im Eingabefeld loescht ein Zeichen', Q.inputText() == '1' and Q.loeschFrage() == false, Q.inputText())
    on.escapeKey()
    -- Schubverlauf gehoert zur alten Geometrie
    T.reset()
    T.zug({ -10, 10, 10, 10 }, 1); T.duenn(P(0, 10), P(0, -10), 1); T.duenn(P(-10, -10), P(10, -10), 1)
    T.rechne()
    Q.schub(0, 100)
    wahr('Schub gerechnet', Q.schubErgebnis() ~= nil)
    zeige(0, 0); on.backspaceKey()
    wahr('Steg geloescht: alter Schubverlauf verworfen', #Q.D() == 2 and Q.schubErgebnis() == nil, #Q.D())
end)

-- Massiver Schub: Stuetzstellen einer Richtung (nach Lage sortiert)
local function massivVerlauf(res, profil)
    local liste = {}
    for _, s in ipairs(res and res.samples or {}) do if s.profile == profil then liste[#liste + 1] = s end end
    local key = (profil == 'massiv_b') and 'v' or 'u'
    table.sort(liste, function(a, b) return a[key] < b[key] or (a[key] == b[key] and a.parameter < b.parameter) end)
    return liste, key
end
local function massivRand(label, res, profil, lo, hi)
    local l, key = massivVerlauf(res, profil)
    wahr(label .. ': Stuetzstellen genau auf beiden Raendern', #l > 0 and l[1][key] == lo and l[#l][key] == hi,
        #l > 0 and (tostring(l[1][key]) .. ' / ' .. tostring(l[#l][key])) or 'leer')
    wahr(label .. ': tau am Rand = 0 (relativ 1e-9)', #l > 0 and math.abs(l[1].tau) <= 1e-9 * res.max_tau
        and math.abs(l[#l].tau) <= 1e-9 * res.max_tau, #l > 0 and (l[1].tau .. ' / ' .. l[#l].tau) or '')
end
local function massivBei(res, profil, x)   -- alle Stuetzstellen genau bei x (an Spruengen zwei)
    local l, key = massivVerlauf(res, profil)
    local treffer = {}
    for _, s in ipairs(l) do if math.abs(s[key] - x) <= 1e-12 then treffer[#treffer + 1] = s end end
    return treffer
end

fall('58 Massiver Schub: tau am Rand null, Maxima nach Handrechnung', function()
    T.abschnitt('tau = Q S/(I b): S = 0 am Rand, Stuetzstellen auf Raendern, Knicken und Schwerachse')
    -- Rechteck 4 x 6: tau_max = 1.5 Q/A in der Schwerachse, S_max = b h^2 / 8 = 18
    T.massiv({ type = 'rect', points = { P(-2, -3), P(2, 3) } }); local r = T.rechne()
    local res = Q.schub(0, 1000)
    zahl('Rechteck, Q_z: tau_max = 1.5 Q/A', res.max_tau, 1.5 * 1000 / 24, 1e-12)
    zahl('  in der Schwerachse', res.max_v, r.zs, 1e-12)
    massivRand('  Rechteck, Q_z', res, 'massiv_b', -3, 3)
    local mitte = massivBei(res, 'massiv_b', 0)
    zahl('  S in der Schwerachse = b h^2/8 = 18 (Verlauf 3/4)', #mitte == 1 and math.abs(mitte[1].Sy) or nil, 18, 1e-12)
    res = Q.schub(1000, 0)
    zahl('Rechteck, Q_y: tau_max = 1.5 Q/A', res.max_tau, 1.5 * 1000 / 24, 1e-12)
    massivRand('  Rechteck, Q_y', res, 'massiv_a', -2, 2)
    -- Anzeige: die Endwerte der Verlaeufe sind 0 (frueher z. B. 1.553 am oberen Rand)
    Q.meldungWeg(); Q.setShear(Q.schub(0, 1000)); Q.setView(7, true)
    T.texte, T.pos = {}, {}
    Q.paint(T.gc)
    local nullen, klein = 0, nil
    for _, t in ipairs(T.texte) do
        if t == '0' then nullen = nullen + 1 end
        local z = tonumber(t)
        if z and z ~= 0 and math.abs(z) < 2 then klein = t end
    end
    Q.setView(0, false); Q.setShear(nil)
    wahr('  gezeichnete Endwerte: 0 an allen vier Enden, kein kleiner Restwert', nullen >= 4 and klein == nil,
        nullen .. ' / ' .. tostring(klein))

    -- Kreis R = 2: tau_max = 4/3 Q/A im Mittelpunkt, an Scheitel b -> 0, tau -> 0
    T.reset(); T.massiv({ type = 'circle', points = { P(0, 0), P(2, 0) } }); r = T.rechne()
    res = Q.schub(0, 1000)
    zahl('Kreis: tau_max = 4/3 Q/A (Abweichung ~2e-7)', res.max_tau, 4 / 3 * 1000 / (math.pi * 4), 1e-6)
    zahl('  im Mittelpunkt', res.max_v, 0, 1e-12)
    massivRand('  Kreis', res, 'massiv_b', -2, 2)
    local l = massivVerlauf(res, 'massiv_b')
    zahl('  vorletzte Stuetzstelle: tau/tau_max = 1 - (v/R)^2 (geht am Scheitel gegen 0)', l[#l - 1].tau / res.max_tau,
        1 - (l[#l - 1].v / 2) ^ 2, 1e-4)

    -- Dreieck b = h = 6 (Spitze oben): tau_max = 1.5 Q/A auf halber Hoehe, im Schwerpunkt 4/3 Q/A
    T.reset(); T.massiv({ type = 'triangle', points = { P(-3, 0), P(3, 0), P(0, 6) } }); r = T.rechne()
    res = Q.schub(0, 1000)
    zahl('Dreieck: tau_max = 1.5 Q/A', res.max_tau, 1.5 * 1000 / 18, 1e-4)
    zahl('  auf halber Hoehe', res.max_v, 3, 0.02)
    local s = massivBei(res, 'massiv_b', r.zs)
    zahl('  im Schwerpunkt 4/3 Q/A (Stuetzstelle auf der Schwerachse)', #s == 1 and s[1].tau or nil, 4 / 3 * 1000 / 18, 1e-5)
    massivRand('  Dreieck (Basis und Spitze)', res, 'massiv_b', 0, 6)

    -- I-Profil aus Rechtecken: Flansche 10 x 1, Steg 1 x 8. I = 449.333, S_max = 53, S_Flansch = 45
    T.reset()
    T.massiv({ type = 'rect', points = { P(-5, 9), P(5, 10) } })
    T.massiv({ type = 'rect', points = { P(-0.5, 1), P(0.5, 9) } })
    T.massiv({ type = 'rect', points = { P(-5, 0), P(5, 1) } })
    r = T.rechne()
    local I = 2 * (10 / 12 + 10 * 4.5 ^ 2) + 8 ^ 3 / 12
    res = Q.schub(0, 1000)
    zahl('I-Profil: tau_max = Q S_max/(I s) = 117.95', res.max_tau, 1000 * 53 / I, 1e-9)
    massivRand('  I-Profil', res, 'massiv_b', 0, 10)
    local sprung = massivBei(res, 'massiv_b', 9)
    wahr('  Flansch/Steg-Uebergang: zwei Stuetzstellen', #sprung == 2, #sprung)
    if #sprung == 2 then
        zahl('    Steg: Q S_F/(I s)', sprung[1].tau, 1000 * 45 / I, 1e-9)
        zahl('    Flansch: Q S_F/(I B)', sprung[2].tau, 1000 * 45 / (I * 10), 1e-9)
    end
    -- frueher: ein Sprung mitten in einem Streifen verfaelschte S. Flansch 0.95 dick:
    T.reset()
    T.massiv({ type = 'rect', points = { P(-5, 9.05), P(5, 10) } })
    T.massiv({ type = 'rect', points = { P(-0.5, 0.95), P(0.5, 9.05) } })
    T.massiv({ type = 'rect', points = { P(-5, 0), P(5, 0.95) } })
    r = T.rechne()
    local tf, hw = 0.95, 8.1
    local I2 = 2 * (10 * tf ^ 3 / 12 + 10 * tf * (5 - tf / 2) ^ 2) + hw ^ 3 / 12
    res = Q.schub(0, 1000)
    zahl('I-Profil mit Flansch 0.95: tau_max exakt', res.max_tau, 1000 * (10 * tf * (5 - tf / 2) + (hw / 2) ^ 2 / 2) / I2, 1e-9)

    -- Rechteck 4 x 6 mit Kreisloch r = 1 in der Mitte: b = 2, S = 18 - 2/3, I = 72 - pi/4
    T.reset()
    T.massiv({ type = 'rect', points = { P(-2, -3), P(2, 3) } })
    T.massiv({ type = 'circle', points = { P(0, 0), P(1, 0) }, is_hole = true })
    r = T.rechne()
    res = Q.schub(0, 1000)
    zahl('Rechteck mit Loch: tau_max = Q S/(I b) (Abweichung ~1e-7)', res.max_tau, 1000 * (18 - 2 / 3) / ((72 - math.pi / 4) * 2), 1e-6)
    massivRand('  Rechteck mit Loch', res, 'massiv_b', -3, 3)

    -- Halbkreisscheibe (Kreisausschnitt 180 Grad) gegen feine Streifenrechnung
    T.reset(); T.massiv({ type = 'sector', points = { P(0, 0), P(2, 0), P(-2, 0) } }); r = T.rechne()
    res = Q.schub(0, 1000)
    local n, R, ref = 200000, 2, 0
    local S = 0
    for i = n, 1, -1 do   -- von oben: S bis zur Unterkante des Streifens, b an der Unterkante
        local v1, v0 = R * i / n, R * (i - 1) / n
        local vm = (v0 + v1) / 2
        S = S + (vm - r.zs) * 2 * math.sqrt(R * R - vm * vm) * (v1 - v0)
        local b = 2 * math.sqrt(R * R - v0 * v0)
        ref = math.max(ref, 1000 * S / (r.Iy * b))
    end
    zahl('Halbkreisscheibe: tau_max gegen feine Streifenrechnung', res.max_tau, ref, 1e-4)
    massivRand('  Halbkreisscheibe', res, 'massiv_b', 0, 2)
    T.reset(); T.massiv({ type = 'segment', points = { P(0, 0), P(2, 0), P(-2, 0) } }); T.rechne()
    zahl('  als Kreisabschnitt dasselbe', Q.schub(0, 1000).max_tau, ref, 1e-4)
    -- Kreisausschnitt 270 Grad (nicht konvex), Breite exakt: Flaeche aus der Breitenfunktion
    T.reset(); T.massiv({ type = 'sector', points = { P(0, 0), P(0, 2), P(2, 0) } }); r = T.rechne()
    local flaeche = 0
    for _, kn in ipairs(qsMassiv.verlauf(-2, 2, r.zs, false, function(v) return qsMassiv.laenge(Q.M()[1], v, false) end)) do
        flaeche = math.max(flaeche, kn.A or 0)
    end
    zahl('Kreisausschnitt 270 Grad: Integral der Breite = 3 pi', flaeche, 3 * math.pi, 1e-4)
end)

-- Duennwandiger Bogen gegen den Uhrzeigersinn von a1 nach a2 (Grad) und dieselbe Kurve als n gerade Stuecke
local function dBogen(C, R, a1, a2, t)
    local e = { type = 'duenn_kreis_bogen', t = t, points = { P(C[1], C[2]),
        P(C[1] + R * math.cos(math.rad(a1)), C[2] + R * math.sin(math.rad(a1))),
        P(C[1] + R * math.cos(math.rad(a2)), C[2] + R * math.sin(math.rad(a2))) } }
    table.insert(Q.D(), e)
    return e
end
local function dPolygon(C, R, a1, a2, t, n)
    local pts = {}
    for i = 0, n do
        local a = math.rad(a1 + (a2 - a1) * i / n)
        pts[#pts + 1] = C[1] + R * math.cos(a); pts[#pts + 1] = C[2] + R * math.sin(a)
    end
    T.zug(pts, t)
end
-- Resultierende des Schubflusses (Simpson je Kante): muss die Querkraft sein
local function schubResultierende(samples)
    local fu, fv, i = 0, 0, 1
    samples = samples or {}
    while i <= #samples do
        local j = i
        while j < #samples and samples[j + 1].edge_i == samples[i].edge_i and samples[j + 1].path_id == samples[i].path_id do j = j + 1 end
        local m = j - i
        for k = 0, m do
            local s = samples[i + k]
            local g = ((k == 0 or k == m) and 1 or ((k % 2 == 1) and 4 or 2)) * s.ds / 3
            fu, fv = fu + s.tau * s.thickness * s.tangent_u * g, fv + s.tau * s.thickness * s.tangent_v * g
        end
        i = j + 1
    end
    return fu, fv
end
-- Kennwerte eines Profils: Zellen, Schubmittelpunkt, tau_max fuer Q_v = 1, Verwoelbung
local function kennwerte(M)
    local r = T.rechne()
    local It, Am, cells = Q.zellen()
    local smp = Q.schubmittelpunkt()
    local maximum = Q.duennSchub(0, 1)
    local w = M and Q.verwoelbung(M, 81000)
    return { r = r, It = (cells == 1) and It or r.It, Am = Am, cells = cells, smp = smp,
             tau = maximum and maximum.abs_tau, w = w }
end

fall('59 Duennwandige Boegen im Schubgraph', function()
    T.abschnitt('Boegen als Sehnenkette: Laenge und A_m exakt, Stuetzstellen auf dem Bogen; gegen Hand und Polygon')
    local R, t1, t2 = 50, 2, 3
    -- (a) D-Profil: Halbkreis t1 ueber der Platte t2 (Durchmesser)
    dBogen({ 0, 0 }, R, 0, 180, t1); T.duenn(P(-R, 0), P(R, 0), t2)
    local k = kennwerte(1e6)
    local Am = math.pi * R ^ 2 / 2
    local It = 4 * Am ^ 2 / (math.pi * R / t1 + 2 * R / t2)
    wahr('(a) D-Profil: eine Zelle', k.cells == 1, k.cells)
    zahl('  A_m = pi R^2/2 (Sehnenpolygon + Kreissegmente)', k.Am, Am, 1e-12)
    zahl('  I_T = 4 A_m^2 / (pi R/t1 + 2R/t2) (Bogenlaenge)', k.It, It, 1e-12)
    zahl('  I_T(geschlossen) im Ergebnisfeld', k.r.It_closed, It, 1e-12)
    wahr('  Zellsymmetrie: senkrecht ja, waagerecht nein', k.r.sym_v == true and k.r.sym_h == false,
        tostring(k.r.sym_v) .. '/' .. tostring(k.r.sym_h))
    -- Handrechnung Q_y: q0 aus Int q/t ds = 0, Moment um den Mittelpunkt nur vom Bogen
    local Iz = R ^ 3 * (math.pi * t1 / 2 + 2 * t2 / 3)
    local vM = R ^ 2 / Iz * (2 * t1 * R ^ 2 - (4 * math.pi * R ^ 2 / 3) / (math.pi / t1 + 2 / t2))
    zahl('  Schubmittelpunkt auf der Symmetrieachse', k.smp.u, 0, 1e-9)
    zahl('  Schubmittelpunkt v_M = R^2/I_z [2 t1 R^2 - 4 pi R^2/3 / (pi/t1 + 2/t2)] = 20.693', k.smp.v, vM, 1e-9)
    local tr = Q.torsion(1e6)
    zahl('  Torsion: tau = M_T/(2 A_m t_min)', tr and tr.tau, 1e6 / (2 * Am * t1), 1e-12)
    local maximum, samples = Q.duennSchub(0, 1000)
    local fu, fv = schubResultierende(samples)
    zahl('  Resultierende des Schubflusses = Q (senkrecht)', fv, 1000, 1e-9)
    zahl('  Resultierende des Schubflusses waagerecht = 0', fu, 0, 1e-9)
    local n_arc = 0
    for _, s in ipairs(samples) do if s.segment == 1 then n_arc = n_arc + 1 end end
    wahr('  Stuetzstellen auf dem Bogen (Rechenaufwand auf dem Rechner)', n_arc <= 300, n_arc)
    local auf_bogen = true
    for _, s in ipairs(samples) do
        if s.segment == 1 and math.abs(math.sqrt(s.u ^ 2 + s.v ^ 2) - R) > 1e-9 then auf_bogen = false end
    end
    wahr('  alle Stuetzstellen liegen auf dem Bogen', auf_bogen)
    -- gegen das Polygon aus 720 Geraden (alter Weg, nur gerade Elemente)
    T.reset(); dPolygon({ 0, 0 }, R, 0, 180, t1, 720); T.duenn(P(-R, 0), P(R, 0), t2)
    local kp = kennwerte(1e6)
    zahl('  Polygon 720: Schubmittelpunkt v_M (Abweichung ~1.5e-6)', kp.smp.v, vM, 1e-5)
    zahl('  Polygon 720: tau_max', kp.tau, k.tau, 1e-5)
    zahl('  Polygon 720: Verwoelbung u_x,max (Abweichung ~1.4e-4)', kp.w.max_abs, k.w.max_abs, 5e-4)
    zahl('  Verwoelbung: Umlauf schliesst', k.w.schluss, 0, 1e-12)

    -- (b) offener Halbkreis ")": Schubmittelpunkt 4R/pi vom Mittelpunkt auf der konvexen Seite
    T.reset(); dBogen({ 0, 0 }, R, -90, 90, t1)
    k = kennwerte(1e5)
    zahl('(b) offener Halbkreis: u_M = 4R/pi', k.smp.u, 4 * R / math.pi, 1e-9)
    zahl('  v_M = 0', k.smp.v, 0, 1e-9)
    zahl('  tau_max = 2 Q/(pi R t)', k.tau, 2 / (math.pi * R * t1), 1e-9)
    maximum, samples = Q.duennSchub(0, 1)
    local ende = nil
    for _, s in ipairs(samples) do if not ende or s.s > ende.s then ende = s end end
    zahl('  S am zweiten freien Ende = 0 (exakt integriert)', ende.Sy, 0, 1e-9)
    zahl('  offene Torsion I_T = pi R t^3/3', Q.torsion(1000).It, math.pi * R * t1 ^ 3 / 3, 1e-12)

    -- (c) U: Halbkreis R = 20 unten, Stege H = 30 tangential angeschlossen (offen)
    local Rc, H = 20, 30
    T.reset(); T.duenn(P(-Rc, H), P(-Rc, 0), t1); dBogen({ 0, 0 }, Rc, 180, 360, t1); T.duenn(P(Rc, 0), P(Rc, H), t1)
    k = kennwerte(1e5)
    zahl('(c) U aus Halbkreis und Stegen: v_M = -R^2 (H^2 + pi R H + 2R^2)/(2R^2 H + pi R^3/2)', k.smp.v,
        -Rc ^ 2 * (H ^ 2 + math.pi * Rc * H + 2 * Rc ^ 2) / (2 * Rc ^ 2 * H + math.pi * Rc ^ 3 / 2), 1e-9)
    wahr('  offen, Bogen an beiden Enden mit den Stegen verbunden', k.cells == 0 and k.smp.known)
    -- C-Profil mit Viertelkreis-Ecken gegen Polygon
    local function C_profil(mitBogen)
        T.reset()
        T.duenn(P(0, 10), P(0, 50), 2)
        if mitBogen then dBogen({ 10, 50 }, 10, 90, 180, 2); dBogen({ 10, 10 }, 10, 180, 270, 2)
        else dPolygon({ 10, 50 }, 10, 180, 90, 2, 360); dPolygon({ 10, 10 }, 10, 180, 270, 2, 360) end
        T.duenn(P(10, 60), P(40, 60), 2); T.duenn(P(10, 0), P(40, 0), 2)
        return kennwerte(1e5)
    end
    k, kp = C_profil(true), C_profil(false)
    zahl('  C mit Bogen-Ecken: Schubmittelpunkt u_M wie Polygon 360', k.smp.u, kp.smp.u, 1e-5)
    zahl('  C mit Bogen-Ecken: tau_max wie Polygon', k.tau, kp.tau, 1e-5)
    zahl('  C mit Bogen-Ecken: Verwoelbung wie Polygon', k.w.max_abs, kp.w.max_abs, 1e-5)
    -- Steg am Scheitel des Halbkreises (T-Stoss im Inneren des Bogens)
    T.reset(); dBogen({ 0, 0 }, 40, 0, 180, 2); T.duenn(P(0, 40), P(0, 70), 2)
    k = kennwerte(1e5)
    T.reset(); dPolygon({ 0, 0 }, 40, 0, 180, 2, 720); T.duenn(P(0, 40), P(0, 70), 2)
    kp = kennwerte(1e5)
    zahl('  Steg am Bogenscheitel (T-Stoss): v_M wie Polygon', k.smp.v, kp.smp.v, 1e-5)
    zahl('  Steg am Bogenscheitel: Verwoelbung wie Polygon', k.w.max_abs, kp.w.max_abs, 1e-4)

    -- (d) Kreisrohr aus zwei Halbkreisen gegen den Sonderweg (ein duenn_kreis)
    T.reset(); dBogen({ 0, 0 }, R, 0, 180, t1); dBogen({ 0, 0 }, R, 180, 360, t1)
    k = kennwerte(1e6)
    zahl('(d) zwei Halbkreise: I_T = 2 pi R^3 t', k.It, 2 * math.pi * R ^ 3 * t1, 1e-12)
    zahl('  A_m = pi R^2', k.Am, math.pi * R ^ 2, 1e-12)
    wahr('  Schubmittelpunkt im Mittelpunkt', math.abs(k.smp.u) < 1e-9 and math.abs(k.smp.v) < 1e-9)
    zahl('  tau_max = Q/(pi R t)', k.tau, 1 / (math.pi * R * t1), 1e-9)
    zahl('  Kreisrohr verwoelbt sich nicht', k.w.max_abs / (k.w.theta * R ^ 2), 0, 1e-9)
    T.reset(); table.insert(Q.D(), { type = 'duenn_kreis', t = t1, points = { P(0, 0), P(R, 0) } })
    local ks = kennwerte(1e6)
    zahl('  Sonderweg Vollkreis: dasselbe I_T', ks.It, k.It, 1e-12)
    zahl('  Sonderweg Vollkreis: dasselbe tau_max (Schub jetzt auch hier)', ks.tau, k.tau, 1e-12)
    zahl('  Sonderweg Vollkreis: Verwoelbung null', ks.w.max_abs / (ks.w.theta * R ^ 2), 0, 1e-9)

    -- (e) Symmetrieerkennung mit Boegen
    local function sym() local r = T.rechne(); return r.sym_v, r.sym_h end
    T.reset(); dBogen({ 0, 0 }, R, -90, 90, t1); T.duenn(P(0, R), P(0, -R), t2)
    local sv, sh = sym()
    wahr('(e) D gedreht (Platte senkrecht): nur waagerechte Achse', sv == false and sh == true, tostring(sv) .. '/' .. tostring(sh))
    T.reset(); table.insert(Q.D(), { type = 'duenn_kreis', t = 2, points = { P(7, 3), P(7 + 20 * math.cos(math.rad(37)), 3 + 20 * math.sin(math.rad(37))) } })
    sv, sh = sym()
    wahr('  Vollkreis versetzt, Randpunkt bei 37 Grad: beide Achsen', sv == true and sh == true, tostring(sv) .. '/' .. tostring(sh))
    T.reset(); dBogen({ 0, 0 }, R, 0, 180, 2); dBogen({ 0, 0 }, R, 180, 360, 3)
    sv, sh = sym()
    wahr('  Halbkreise t = 2 oben, 3 unten: nur senkrechte Achse', sv == true and sh == false, tostring(sv) .. '/' .. tostring(sh))
    T.reset(); dBogen({ 0, 0 }, R, 10, 190, 2)
    T.duenn(P(R * math.cos(math.rad(190)), R * math.sin(math.rad(190))), P(R * math.cos(math.rad(10)), R * math.sin(math.rad(10))), 2)
    sv, sh = sym()
    wahr('  D um 10 Grad gedreht: keine Achse', sv == false and sh == false, tostring(sv) .. '/' .. tostring(sh))
    -- unsymmetrische Zelle mit Bogen: q0 aus der Vertraeglichkeit, gegen Polygon
    T.reset(); dBogen({ 0, 0 }, 30, 0, 90, 2); T.duenn(P(0, 30), P(0, 0), 3); T.duenn(P(0, 0), P(30, 0), 1.5)
    k = kennwerte(1e5)
    T.reset(); dPolygon({ 0, 0 }, 30, 0, 90, 2, 720); T.duenn(P(0, 30), P(0, 0), 3); T.duenn(P(0, 0), P(30, 0), 1.5)
    kp = kennwerte(1e5)
    zahl('  Viertelkreiszelle ohne Symmetrie: u_M wie Polygon', k.smp.u, kp.smp.u, 1e-5)
    zahl('  Viertelkreiszelle ohne Symmetrie: v_M wie Polygon', k.smp.v, kp.smp.v, 1e-5)
    zahl('  Viertelkreiszelle: I_T wie Polygon', k.It, kp.It, 1e-5)

    -- Knoten: Kreuzung Gerade/Bogen, Bogenenden auf dem Inneren einer Geraden, Kreis auf Platte, zwei Zellen
    T.reset(); dBogen({ 0, 0 }, 20, 0, 180, 1); T.duenn(P(-30, 10), P(30, 10), 1)
    k = kennwerte()
    zahl('Gerade kreuzt den Bogen: eine Zelle, A_m = Kreissegment ueber v = 10', k.Am, 200 * (2 * math.pi / 3 - math.sin(2 * math.pi / 3)), 1e-12)
    T.reset(); dBogen({ 0, 0 }, 20, 0, 180, 1); T.duenn(P(-30, 0), P(30, 0), 1)
    k = kennwerte()
    wahr('Bogenenden im Inneren einer Geraden: eine Zelle (T-Stoesse)', k.cells == 1 and math.abs(k.Am - 200 * math.pi) < 1e-9, k.Am)
    T.reset(); dBogen({ 0, 0 }, 10, -80, 80, 1); dBogen({ 10, 0 }, 10, 100, 260, 1)
    k = kennwerte()
    zahl('Zwei Boegen kreuzen sich im Inneren: Linse als Zelle, A_m = 2 Kreissegmente', k.Am,
        2 * 50 * (2 * math.pi / 3 - math.sin(2 * math.pi / 3)), 1e-12)
    T.reset(); table.insert(Q.D(), { type = 'duenn_kreis', t = 1, points = { P(0, 0), P(20, 0) } }); T.duenn(P(-30, -20), P(30, -20), 1)
    k = kennwerte()
    wahr('Kreis beruehrt Platte: verbunden, eine Zelle mit Ast', k.cells == 1 and k.smp.known and math.abs(k.smp.u) < 1e-9, k.cells)
    T.reset()
    table.insert(Q.D(), { type = 'duenn_kreis_bogen', t = 1, points = { P(0, 0), P(20, 0), P(0, 25) } })   -- P3 neben dem Radius
    T.duenn(P(0, 25), P(-20, 25), 1); T.duenn(P(-20, 25), P(20, 0), 1)
    k = kennwerte()
    wahr('Bogenende am Fangpunkt P3 (P3 nicht auf dem Radius): Zelle geschlossen', k.cells == 1, k.cells)
    T.reset(); dBogen({ 0, 0 }, R, 0, 180, 2); T.duenn(P(-R, 0), P(R, 0), 2); dBogen({ 0, 0 }, R, 180, 360, 2)
    k = kennwerte()
    Q.meldungWeg()
    wahr('Kreis mit Durchmesser: zwei Zellen, Torsion abgelehnt', k.cells == 2 and Q.torsion(1000) == nil
        and tostring(Q.meldung() and Q.meldung().text):find('Mehrzelliges', 1, true) ~= nil)

    -- Anzeige: ein Laufrichtungspfeil je Bogenstueck, Hover zeigt den Bogen in zwei Abschnitten
    T.reset(); dBogen({ 0, 0 }, R, 0, 180, t1); T.duenn(P(-R, 0), P(R, 0), t2); T.rechne()
    Q.meldungWeg()
    Q.schubEingabe(0, 1000); Q.setView(7, true)
    T.linien, T.texte = {}, {}
    local ok, err = pcall(Q.paint, T.gc)
    local pfeil = 0
    for _, l in ipairs(T.linien) do if l.farbe[1] == 145 and l.farbe[2] == 55 and l.farbe[3] == 180 then pfeil = pfeil + 1 end end
    T.linien = nil
    wahr('Schubverlauf am D-Profil zeichnet', ok, err)
    wahr('  Pfeile: 4 Bogenstuecke + 2 Plattenkanten, je 3 Striche', pfeil == 18, pfeil)
    local x, y = Q.toScreen(0, R); on.mouseMove(x, y)
    T.texte = {}
    Q.paint(T.gc)
    local werte = {}
    for _, t in ipairs(T.texte) do if tonumber(t) then werte[#werte + 1] = tonumber(t) end end
    table.sort(werte)
    wahr('  Hover auf dem Bogen: Endwerte 0, 0 und +-tau an den Ecken (zwei Abschnitte)', #werte == 4 and werte[2] == 0
        and werte[3] == 0 and math.abs(werte[1] + werte[4]) < 1e-9 and werte[4] > 5, table.concat(werte, ' '))
    Q.setView(0, false)
end)

fall('60 sigma-Einfaerbung: Baender exakt am Rand statt Raster', function()
    -- Rechteck mit Trapez aus zwei Dreiecken und Rechteck obendrauf, Vollkreis, Loch; schiefe Biegung.
    -- Gefuellt wird mit Vielecken (Baender parallel zur Nulllinie, am Umriss geschnitten): keine
    -- Rechteck-Kacheln mehr im Querschnitt, alle Ecken innerhalb der Elemente, das Loch weiss.
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(4, 3) } })
    T.massiv({ type = 'triangle', points = { P(0, 3), P(1, 3), P(1, 5) } })
    T.massiv({ type = 'rect', points = { P(1, 3), P(3, 5) } })
    T.massiv({ type = 'triangle', points = { P(3, 3), P(4, 3), P(3, 5) } })
    T.massiv({ type = 'circle', points = { P(6, 1), P(7, 1) } })
    T.massiv({ type = 'circle', points = { P(2, 1.2), P(2.5, 1.2) }, is_hole = true })
    Q.berechneSystem()
    Q.zoomen()
    wahr('sigma berechnet', Q.sigma(0, 1e6, 3e5) ~= nil)
    local x0, y0 = Q.toScreen(0, 5)
    local x1, y1 = Q.toScreen(7, 0)
    local xa, xb, ya, yb = math.min(x0, x1), math.max(x0, x1), math.min(y0, y1), math.max(y0, y1)
    local farbe, vielecke, kacheln, aussen, weiss = nil, 0, 0, 0, 0
    local gc = setmetatable({}, { __index = function(_, k)
        if k == 'setColorRGB' then return function(_, r, g, b) farbe = r .. ',' .. g .. ',' .. b end end
        if k == 'fillPolygon' then return function(_, pts)
            vielecke = vielecke + 1
            if farbe == '255,255,255' then weiss = weiss + 1 end
            for i = 1, #pts, 2 do
                if pts[i] < xa - 1.5 or pts[i] > xb + 1.5 or pts[i + 1] < ya - 1.5 or pts[i + 1] > yb + 1.5 then aussen = aussen + 1 end
            end
        end end
        if k == 'fillRect' then return function(_, x, y, w, h)
            -- Kachel im Querschnitt (das alte Raster, etwa 8 Pixel). Rasterpunkte (1 bis 2 Pixel), Hintergrund
            -- und Legende zaehlen nicht
            if w >= 3 and w < 40 and h < 40 and x >= xa and x + w <= xb + 1 and y >= ya and y + h <= yb + 1 then kacheln = kacheln + 1 end
        end end
        if k == 'getStringWidth' then return function(_, t) return 6 * #tostring(t) end end
        if k == 'getStringHeight' then return function() return 12 end end
        return function() end
    end })
    local ok, err = pcall(Q.paint, gc)
    wahr('zeichnet', ok, err)
    wahr('Baender als Vielecke (20 bis 600)', vielecke >= 20 and vielecke <= 600, vielecke)
    wahr('keine Raster-Kacheln mehr im Querschnitt', kacheln == 0, kacheln)
    wahr('alle Ecken innerhalb der Elemente (1,5 Pixel)', aussen == 0, aussen)
    wahr('Loch weiss gefuellt', weiss >= 1, weiss)
    -- nur Normalkraft: eine Farbe je Element, kein Band
    wahr('sigma nur aus N', Q.sigma(1e4, 0, 0) ~= nil)
    vielecke, weiss = 0, 0
    ok, err = pcall(Q.paint, gc)
    wahr('nur N: zeichnet', ok, err)
    -- 6 Elemente plus die beiden Dreiecke der Grundzeichnung (drawShapePath fuellt Dreiecke als Vieleck)
    wahr('nur N: ein Vieleck je Element (6 + 2)', vielecke == 8, vielecke)
end)

fall('61 Kraefte rot, unter dem Zeiger violett', function()
    T.reset()
    T.massiv({ type = 'rect', points = { P(0, 0), P(40, 60) } })
    Q.berechneSystem()
    Q.kraft({ u = 20, v = 30, fa = 0, fb = 1000, fc = -5000 })
    local farben = {}
    local farbe
    local gc = setmetatable({}, { __index = function(_, k)
        if k == 'setColorRGB' then return function(_, r, g, b) farbe = r .. ',' .. g .. ',' .. b end end
        if k == 'drawArc' or k == 'fillArc' then return function() farben[farbe] = true end end
        if k == 'getStringWidth' then return function(_, t) return 6 * #tostring(t) end end
        if k == 'getStringHeight' then return function() return 12 end end
        return function() end
    end })
    Q.hover(nil, nil)
    Q.paint(gc)
    wahr('ohne Hover rot', farben['220,0,0'] == true, next(farben))
    farben = {}
    Q.hover('kraft', 1)
    Q.paint(gc)
    wahr('unter dem Zeiger violett', farben['150,0,250'] == true and not farben['220,0,0'], next(farben))
    Q.hover(nil, nil)
end)

fall('62 Torsionsanteil offener Waende: Vorzeichen unabhaengig von der Zeichenrichtung', function()
    -- Offenes Profil wie ein liegendes K: Gurte oben und unten (t = 0.2), zwei Schraegen (t = 0.3).
    -- Die Waende einmal alle in Laufrichtung, einmal teils umgekehrt gezeichnet. tau_t ist der Wert am
    -- rechten Rand in Laufrichtung: ueberall +M_T t / I_T (Vorzeichen von M_T), in beiden Faellen gleich.
    local function baue(umgekehrt)
        T.reset()
        local function wand(a, b, t) if umgekehrt then T.duenn(b, a, t) else T.duenn(a, b, t) end end
        T.duenn(P(4, 2), P(0, 2), 0.2)
        wand(P(0, 2), P(-2, 0), 0.3)
        T.duenn(P(-2, 0), P(0, -2), 0.3)
        wand(P(0, -2), P(4, -2), 0.2)
        T.rechne()
    end
    for _, umgekehrt in ipairs({ false, true }) do
        for _, M in ipairs({ 5000, -5000 }) do
            baue(umgekehrt)
            local res = Q.schub(0, 1000)
            local tor = Q.torsion(M)
            wahr('Schub und Torsion gerechnet', res ~= nil and tor ~= nil)
            if res and tor then
                Q.setShear(res); Q.setTorsion(tor); Q.update(tor)
                local falsch, n = 0, 0
                for _, s in ipairs(Q.schubErgebnis().samples) do
                    n = n + 1
                    local soll = M / tor.It * s.thickness
                    if math.abs(s.tau_t - soll) > 1e-9 * math.abs(soll) then falsch = falsch + 1 end
                end
                wahr(string.format('%s, M_T = %d: tau_t = M_T t / I_T an allen %d Stuetzstellen',
                    umgekehrt and 'teils umgekehrt gezeichnet' or 'in Laufrichtung gezeichnet', M, n), falsch == 0 and n > 0, falsch)
                -- Gesamtschubspannung (Verlauf 9): Betrag |tau_Q| + |tau_T| mit der Richtung von tau_Q,
                -- wo tau_Q = 0 ist (freie Enden) mit der von M_T
                local fG, mitQ, ohneQ = 0, 0, 0
                for _, s in ipairs(Q.schubErgebnis().samples) do
                    local betrag = math.abs(s.tau) + math.abs(s.tau_t)
                    local richtung = (math.abs(s.tau) > 1e-12 * betrag) and s.tau or M
                    if math.abs(s.tau) > 1e-12 * betrag then mitQ = mitQ + 1 else ohneQ = ohneQ + 1 end
                    local soll = (richtung < 0) and -betrag or betrag
                    if math.abs(s.tau_total - soll) > 1e-9 * betrag then fG = fG + 1 end
                end
                wahr(string.format('  Gesamt mit Vorzeichen von tau_Q (%d Stellen) bzw. M_T (%d Stellen)', mitQ, ohneQ),
                    fG == 0 and mitQ > 0 and ohneQ > 0, fG)
            end
        end
    end
end)

T.ende('Querschnitt')
