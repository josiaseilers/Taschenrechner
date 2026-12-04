-- Konverter: gespeichertes Tragwerk -> LaTeX/TikZ mit Docu/tragwerk.sty
--
-- Eingabe ist der Text, den das Programm mit "System speichern als" in die Variable system<Nr>
-- schreibt ("TWS1;G:...;K:...;S:..."). Am PC: in der TI-Nspire-Software im Calculator system1
-- eingeben, das Ergebnis kopieren und in eine Textdatei legen (Anfuehrungszeichen duerfen dabei sein).
-- Eine Datei darf mehrere Systeme enthalten (jedes beginnt mit TWS1;, getrennt durch Zeilenumbrueche oder
-- Leerzeilen); alle werden nacheinander gerechnet und landen in derselben Ausgabe.
--
-- Aufruf (aus dem Programmordner):
--   luajit Emulator\tikz.lua system1.txt bild.tex [Optionen]
--   luajit Emulator\tikz.lua system1.txt            (Ausgabe auf dem Bildschirm)
-- Optionen:
--   --seiten=system,e2,e3   welche Bilder: system = Tragwerk mit Lagern, Lasten und Bemassung,
--                           e2 = E-Modus Seite 2 (Freischnitt mit benannten Kraeften),
--                           e3 = E-Modus Seite 3 (Explosionsmethode mit Werten), alle = alle drei
--                           (Standard: system)
--   --einheit=1.2cm         Massstab je Meter (Standard: passend zur Groesse des Systems)
--   --standalone            vollstaendiges Dokument (Klasse standalone, je Bild eine Seite);
--                           ohne: nur die tragwerk-Umgebungen zum Einfuegen in eine eigene Datei
--   --ohne-mass             keine Bemassung im Systembild
--   --stabnummern           Stabnummern im Systembild
--   --kuerzen               Seite 2: Staebe an den Gelenken kuerzen wie auf dem Rechner (Standard: die
--                           Teilsysteme in voller Laenge auseinanderschieben)
--   --ganze-stuecke         Seite 3: auch die Stabstuecke zwischen den Schnitten mit ihrem Ufer zeichnen
--                           (Standard: nur die Knotenstuecke)
--   --seiten=weg            Rechenweg zu Seite 3 als Liste (braucht amssymb; wegtext: nur als Text)
--   --beamer                Praesentation (Klasse beamer): System, Rechenweg Schritt fuer Schritt auf dem
--                           Bild von Seite 3, Rueckrechnung auf N und Q je Stab, zum Schluss die Lagerkraefte.
--                           Ersetzt --seiten und --standalone. Bei Moment- und Kraftsummen steht der Freischnitt
--                           des Teilsystems dabei.
--   --dezimal               Rechenweg und Praesentation mit Dezimalzahlen statt exakter Werte (sqrt(2), Brueche)
--   --fachwerk=beides       Fachwerk: knoten = Knotenschnitt (Lagerkraefte am Gesamtsystem, dann Knoten fuer Knoten,
--                           je Knoten Freischnitt, Gleichungen und Ergebnisse), e3 = Rechenweg zu Seite 3 mit
--                           Rueckrechnung auf N, beides = erst der Knotenschnitt, dann Seite 3 (Standard).
--                           Gilt fuer --beamer und --seiten=weg. Im Fachwerk gibt es keine gestrichelte Faser.
--   --rahmen=beides         Rahmen: teile = Loesungsweg wie auf dem Rechner (Taste L): je Teilsystem (bzw. Gesamtsystem)
--                           eine Folie mit Freischnitt, nummerierten Gleichungen und Ergebnissen; Gleichungen, die
--                           erst spaeter auswertbar sind, mit Verweis. e3 = Rechenweg zu Seite 3, beides = erst die
--                           Teilsysteme, dann Seite 3 (Standard). Gilt fuer --beamer und --seiten=weg.
--   --schrift-min=0.8       Praesentation: kleinster Faktor, mit dem das Bild von Seite 3 auf die Folie kommt
--                           (Schriftgroesse). Reicht der Platz massstaeblich nicht, werden die kurzen Abstaende
--                           zwischen den Knoten gestreckt; die Folie sagt dann "Bild nicht massstaeblich".
-- Seite 3 waehlt den kleinsten Massstab, bei dem nichts ueberlappt (Proportionen bleiben erhalten). Im
-- symbolischen Modus stehen dort Terme aus dem Rechenweg (Emulator/rechenweg.lua).
-- TIKZ_DEBUG=1 schreibt verbliebene Ueberlappungen auf die Konsole.
-- Seite 2 prueft Ueberlappungen selbst: Pfeile und Namen werden so gesetzt, dass nichts uebereinander
-- liegt, sonst ruecken die Teilsysteme weiter auseinander. Bekannte Kraefte (Lasten, Resultierende, auf
-- Seite 3 auch Lagerkraefte) stehen in x- und y-Komponenten zerlegt.
-- Rechnet das System wie die Taste B (CAS-Server wie bei den Tests), das Programm selbst bleibt
-- unveraendert. Die Bilder benutzen nur Befehle aus tragwerk.sty und lassen sich danach von Hand
-- weiter bearbeiten.
io.stdout:setvbuf('no')
local dir = (arg[0]:match('^(.*[/\\])') or '.\\')

-- ---------------------------------------------------------------- Argumente
local eingabe, ausgabe
local opt = { seiten = 'system' }
for _, a in ipairs(arg) do
    local k, v = a:match('^%-%-([%w%-]+)=?(.*)$')
    if k then opt[k] = (v ~= '' and v) or true
    elseif not eingabe then eingabe = a
    elseif not ausgabe then ausgabe = a end
end
if not eingabe then
    io.stderr:write('Aufruf: luajit Emulator\\tikz.lua <system.txt | "TWS1;..."> [ausgabe.tex] [--seiten=system,e2,e3] [--standalone]\n')
    os.exit(1)
end
local text
local fh = io.open(eingabe, 'rb')
if fh then text = fh:read('*a'); fh:close() else text = eingabe end
if text:sub(1, 3) == string.char(239, 187, 191) then text = text:sub(4) end
-- Jedes "TWS1;..." ist ein System; Zeilenumbrueche, Leerzeilen und Anfuehrungszeichen trennen nur
local systeme = {}
do
    local pos, a = {}, 1
    while true do
        local s = text:find('TWS1;', a, true)
        if not s then break end
        pos[#pos + 1] = s
        a = s + 5
    end
    for i, s in ipairs(pos) do
        local seg = text:sub(s, (pos[i + 1] or (#text + 1)) - 1)
        seg = seg:gsub('[\r\n]', ''):gsub('[%s"]+$', '')
        systeme[#systeme + 1] = seg
    end
end
if #systeme == 0 then
    io.stderr:write('Keine Tragwerksdatei (der Text muss mit TWS1; beginnen).\n')
    os.exit(1)
end
text = systeme[1]
if #systeme > 1 then io.stderr:write(#systeme .. ' Systeme in der Datei.\n') end
local seiten = {}
for s in tostring(opt.seiten):gmatch('[^,]+') do
    if s == 'alle' then seiten = { 'system', 'e2', 'e3' }; break end
    seiten[#seiten + 1] = s
end

-- ---------------------------------------------------------------- Programm laden und rechnen
local cas = dofile(dir .. 'cas_bridge.lua')
cas.start()
cas.loadBiegelinie(nil, [==[
_G.tikzZustand = function() return { kinematisch = warnungKinematisch, berechnet = systemBerechnet } end
_G.tikzCas = eval_cas_string
]==])
local meldungen = {}
print = function(...) local t = {} for i = 1, select('#', ...) do t[#t + 1] = tostring(select(i, ...)) end meldungen[#meldungen + 1] = table.concat(t, ' ') end
var = var or {}
var.recall = function() return text end
var.store = function() end
zeigeMeldung = function(t) meldungen[#meldungen + 1] = tostring(t) end
if not oeffneSystem(0) then io.stderr:write('System nicht lesbar: ' .. tostring(meldungen[#meldungen]) .. '\n'); cas.stop(); os.exit(1) end
local ok, err = pcall(starteBerechnung)
if not ok then io.stderr:write('Berechnung fehlgeschlagen: ' .. tostring(err) .. '\n') end
local zustand = tikzZustand()
seite3Terme = nil
if not zustand.berechnet then
    io.stderr:write('Hinweis: System nicht berechnet' .. (symbolFehler and (' (' .. symbolFehler .. ')') or '')
        .. ', E-Seite 2 und 3 entfallen.\n')
end
local K, S = getKnoten(), getStaebe()
local rechenweg = dofile(dir .. 'rechenweg.lua')

-- ---------------------------------------------------------------- Hilfen
local function zahl(v)
    if math.abs(v) < 5e-10 then return '0' end
    local s = string.format('%.4f', v):gsub('0+$', ''):gsub('%.$', '')
    if s == '-0' then s = '0' end
    return s
end
local function punkt(x, y) return zahl(x) .. ',' .. zahl(y) end           -- TikZ-Koordinate (y oben)
local function wert(v)                                                    -- Anzeige mit Komma
    local s = string.format('%.2f', math.abs(v)):gsub('0+$', ''):gsub('%.$', '')
    return '$' .. s:gsub('%.', '{,}') .. '$'
end
-- Eingabetext des Programms als Formel: F, 2*F, q0, sqrt(2)*F
local function mathe(t)
    t = tostring(t or ''):gsub('^%s+', ''):gsub('%s+$', '')
    t = t:gsub('^%-%s*', '')
    if t == '' then return '' end
    if tonumber(t) then return wert(tonumber(t)) end
    t = t:gsub('sqrt%(([^()]*)%)', '\\sqrt{%1}')
    -- Funktionen und pi als Formelzeichen (vor dem Index-Muster, damit z. B. log10 nicht zerfaellt)
    for _, f in ipairs({ 'sin', 'cos', 'tan', 'exp', 'ln', 'log' }) do
        t = t:gsub('%f[%a]' .. f .. '%f[^%a]', '\\' .. f)
    end
    t = t:gsub('%f[%a]pi%f[^%a]', '\\pi ')
    t = t:gsub('%*', '\\,'):gsub('(%a)(%d+)', '%1_{%2}')
    return '$' .. t .. '$'
end
local function hatSymbol(t) return t and t ~= '' and not tonumber(t) end
local function funktion(t) return type(t) == 'string' and t:find('x') ~= nil end
local function winkel(x, y) return math.deg(math.atan2(y, x)) end         -- TikZ-Richtung (y oben)
local function norm360(w) w = w % 360; if w < 0 then w = w + 360 end; return w end
local function tk(k) return k.x, -k.y end                                  -- Knoten -> TikZ
local function knotenName(j) return 'K' .. j end

-- Richtungen der Staebe am Knoten j (TikZ-Winkel ins Stabinnere), auch fuer Boegen (Tangente)
local function richtungen(j)
    local r = {}
    for i, s in ipairs(S) do
        if not s.is_cut and (s.k1 == j or s.k2 == j) and s.k1 ~= s.k2 then
            local amAnfang = (s.k1 == j)
            local ux, uy = stabEndAchse(s, amAnfang)
            if not amAnfang then ux, uy = -ux, -uy end
            local gel
            if amAnfang then gel = (s.gelenk_A and 'M') or (s.n_gelenk_A and 'N') or (s.q_gelenk_A and 'Q')
            else gel = (s.gelenk_B and 'M') or (s.n_gelenk_B and 'N') or (s.q_gelenk_B and 'Q') end
            r[#r + 1] = { w = winkel(ux, -uy), ux = ux, uy = -uy, stab = i, gelenk = gel,
                          anderes = amAnfang and s.k2 or s.k1 }
        end
    end
    return r
end
-- wie stark ist die Richtung w (Grad) durch Staebe belegt (1 = genau auf einem Stab)
local function belegung(rs, w)
    local m = -2
    for _, r in ipairs(rs) do m = math.max(m, math.cos(math.rad(r.w - w))) end
    return m
end
local function freieRichtung(rs, kandidaten, extra)
    local best, bw = kandidaten[1], 9
    for _, w in ipairs(kandidaten) do
        local v = belegung(rs, w)
        for _, e in ipairs(extra or {}) do v = math.max(v, math.cos(math.rad(e - w))) end
        if v < bw - 1e-9 then best, bw = w, v end
    end
    return best
end

local function istLager(k) return k.lager_x or k.lager_y or k.lager_m or (k.cx or 0) > 0 or (k.cy or 0) > 0 or (k.cm or 0) > 0 end

-- Ausdehnung des Systems (TikZ-Koordinaten), bei mehreren Systemen je System neu
local xmin, xmax, ymin, ymax, breite, hoehe
local function ausdehnung()
    xmin, xmax, ymin, ymax = math.huge, -math.huge, math.huge, -math.huge
    for _, k in ipairs(K) do
        local x, y = tk(k)
        xmin, xmax, ymin, ymax = math.min(xmin, x), math.max(xmax, x), math.min(ymin, y), math.max(ymax, y)
    end
    breite, hoehe = math.max(xmax - xmin, 1e-6), math.max(ymax - ymin, 1e-6)
end
ausdehnung()
local function einheitFuer(maxB, maxH, lo, hi)
    if opt.einheit then return tonumber((tostring(opt.einheit):gsub('cm', ''))) or 1.2 end
    local e = math.min(maxB / breite, maxH / math.max(hoehe, 0.25 * breite))
    return math.max(lo, math.min(hi, math.floor(e * 20 + 0.5) / 20))
end

-- ---------------------------------------------------------------- Lasten (System und Seite 2)
local function knotenlast(k)
    local r = math.rad(-(k.last_w or 0))
    local c, s = math.cos(r), math.sin(r)
    local fx, fy = (k.last_x or 0) * c - (k.last_y or 0) * s, (k.last_x or 0) * s + (k.last_y or 0) * c
    return fx, -fy                                                         -- TikZ (y oben)
end
local function lastenTikZ(w, E)
    for j, k in ipairs(K) do
        local rs = richtungen(j)
        local fx, fy = knotenlast(k)
        if math.abs(fx) > 1e-12 or math.abs(fy) > 1e-12 then
            local text
            if math.abs(k.last_x or 0) < 1e-12 and hatSymbol(k.last_y_str) then text = mathe(k.last_y_str)
            elseif math.abs(k.last_y or 0) < 1e-12 and hatSymbol(k.last_x_str) then text = mathe(k.last_x_str)
            else text = wert(math.sqrt(fx * fx + fy * fy)) end
            local wk = winkel(fx, fy)
            -- Spitze am Knoten, ausser der Schaft laege auf einem Stab: dann ziehend
            local zieh = belegung(rs, wk + 180) > 0.9 and belegung(rs, wk) < 0.9
            w(string.format('  \\Kraft%s{%s}{%s}{%s}', zieh and '[ziehend]' or '', knotenName(j), zahl(norm360(wk)), text))
        end
        if (k.last_m or 0) ~= 0 then
            local text = hatSymbol(k.last_m_str) and mathe(k.last_m_str) or wert(k.last_m)
            local lu = freieRichtung(rs, { -90, 90, 0, 180, -45, -135, 45, 135 })
            w(string.format('  \\Moment[%sluecke=%s]{%s}{%s}', (k.last_m < 0) and 'uhrzeigersinn, ' or '', zahl(lu), knotenName(j), text))
        end
    end
    for i, s in ipairs(S) do
        local k1, k2 = K[s.k1], K[s.k2]
        local x1, y1 = tk(k1)
        local x2, y2 = tk(k2)
        local L = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local A, B = knotenName(s.k1), knotenName(s.k2)
        if L > 1e-12 and not s.is_cut then
            if (s.bogen_r or 0) ~= 0 then
                local q = (s.q or 0) ~= 0 or (s.n or 0) ~= 0 or (s.gx or 0) ~= 0 or (s.gy or 0) ~= 0 or (s.m or 0) ~= 0
                if q then w(string.format('  %% Stab %d: Last auf dem Bogen nicht gezeichnet', i)) end
            else
                -- Querlast: positiv zur gestrichelten Faser (rechts von A->B), Rahmen gegenueber
                local qA, qB = (s.q or 0) + (s.q_A or 0), (s.q or 0) + (s.q_B or 0)
                local qPts = funktion(s.q_str) and s.q_pts and #s.q_pts == 11 and s.q_pts or nil
                local maxq = 0
                for _, v in ipairs(qPts or {}) do maxq = math.max(maxq, math.abs(v)) end
                if qPts and maxq > 1e-12 then
                    -- Lastfunktion: Umriss als glatte Kurve durch die 11 Stuetzwerte, Pfeile so hoch wie q
                    -- an ihrer Stelle; positive Werte links von A->B (wirken zur Faser), negative rechts
                    local PTm = (E or 1.2) * 28.4527
                    local tx, ty = (x2 - x1) / L, (y2 - y1) / L
                    local lx, ly = -ty, tx
                    local H, ab = 29.6 / PTm, 6.5 / PTm
                    local pos, neg = false, false
                    for _, v in ipairs(qPts) do if v > 1e-12 then pos = true elseif v < -1e-12 then neg = true end end
                    local einseitig = not (pos and neg)
                    local seite = neg and not pos and -1 or 1
                    local function wertBei(tt)
                        local f = tt * 10
                        local i0 = math.min(9, math.floor(f))
                        return qPts[i0 + 1] + (f - i0) * (qPts[i0 + 2] - qPts[i0 + 1])
                    end
                    -- Grundlinie: einseitig im Abstand neben dem Stab, sonst auf der Stabachse
                    local function basis(tt)
                        local bx, by = x1 + (x2 - x1) * tt, y1 + (y2 - y1) * tt
                        if einseitig then bx, by = bx + lx * seite * ab, by + ly * seite * ab end
                        return bx, by
                    end
                    local function oben(tt, v)
                        local bx, by = basis(tt)
                        local h = H * v / maxq
                        if einseitig then h = H * math.abs(v) / maxq * seite end
                        return bx + lx * h, by + ly * h
                    end
                    local kurve, imax = {}, 1
                    for i = 0, 10 do
                        local ox, oy = oben(i / 10, qPts[i + 1])
                        kurve[#kurve + 1] = '(' .. punkt(ox, oy) .. ')'
                        if math.abs(qPts[i + 1]) > math.abs(qPts[imax]) then imax = i + 1 end
                    end
                    local b0x, b0y = basis(0)
                    local b1x, b1y = basis(1)
                    w(string.format('  %% Stab %d: Querlast q(x) = %s (Lastfunktion)', i, tostring(s.q_str)))
                    w(string.format('  \\draw[tw/last] (%s) -- plot[smooth] coordinates {%s} -- (%s) -- cycle;',
                        punkt(b0x, b0y), table.concat(kurve, ' '), punkt(b1x, b1y)))
                    local n = math.max(2, math.floor(L * PTm / 15.4 + 0.5))
                    for k = 1, n do
                        local tt = (k - 0.5) / n
                        local v = wertBei(tt)
                        local h = 29.6 * math.abs(v) / maxq
                        if h > 5 then
                            local sg = einseitig and seite or (v > 0 and 1 or -1)
                            local bx, by = basis(tt)
                            local d1, d2 = sg * h / PTm, sg * 1.24 / PTm
                            w(string.format('  \\draw[tw/last, tw/pfeil] (%s) -- (%s);', punkt(bx + lx * d1, by + ly * d1),
                                punkt(bx + lx * d2, by + ly * d2)))
                        end
                    end
                    local mx, my = oben((imax - 1) / 10, qPts[imax])
                    local sg = einseitig and seite or (qPts[imax] > 0 and 1 or -1)
                    w(string.format('  \\node[tw/lasttext] at (%s) {%s};', punkt(mx + lx * sg * 8 / PTm, my + ly * sg * 8 / PTm), mathe(s.q_str)))
                elseif math.abs(qA) > 1e-12 or math.abs(qB) > 1e-12 then
                    local summe = qA + qB
                    if qPts then summe = 0; for _, v in ipairs(qPts) do summe = summe + v end end
                    local seite = summe >= 0 and 'links' or 'rechts'
                    local a, b = math.abs(qA), math.abs(qB)
                    if a < 1e-12 and b < 1e-12 then a, b = 1, 1 end
                    local text
                    if (s.q_A or 0) == 0 and (s.q_B or 0) == 0 then text = mathe(s.q_str or wert(qA))
                    elseif b >= a then text = mathe((s.q_B_str and s.q_B_str ~= '0') and s.q_B_str or tostring(qB))
                    else text = mathe((s.q_A_str and s.q_A_str ~= '0') and s.q_A_str or tostring(qA)) end
                    w(string.format('  \\Streckenlast[seite=%s]{%s}{%s}{%s}{%s}{%s}', seite, A, B, zahl(a), zahl(b), text))
                end
                -- Laengslast
                local nA, nB = (s.n or 0) + (s.n_A or 0), (s.n or 0) + (s.n_B or 0)
                local nPts = funktion(s.n_str) and s.n_pts and #s.n_pts == 11 and s.n_pts or nil
                if math.abs(nA) > 1e-12 or math.abs(nB) > 1e-12 or nPts then
                    local summe = nA + nB
                    if nPts then summe = 0; for _, v in ipairs(nPts) do summe = summe + v end end
                    local text = mathe((s.n_str and s.n_str ~= '0') and s.n_str or tostring(nA ~= 0 and nA or nB))
                    w(string.format('  \\Laengslast[seite=links%s]{%s}{%s}{%s}', summe < 0 and ', gegen' or '', A, B, text))
                end
                -- globale Linienlasten
                local tx, ty = (x2 - x1) / L, (y2 - y1) / L
                local lx, ly = -ty, tx
                for _, g in ipairs({ { f = 'gx', dx = 1, dy = 0 }, { f = 'gy', dx = 0, dy = -1 } }) do
                    local v = s[g.f] or 0
                    local pts = funktion(s[g.f .. '_str']) and s[g.f .. '_pts'] or nil
                    if pts and #pts == 11 and v == 0 then for _, p in ipairs(pts) do v = v + p end end
                    if math.abs(v) > 1e-12 then
                        local dx, dy = g.dx * (v > 0 and 1 or -1), g.dy * (v > 0 and 1 or -1)
                        local seite = (lx * dx + ly * dy) < 0 and 'links' or 'rechts'
                        local text = mathe((s[g.f .. '_str'] and s[g.f .. '_str'] ~= '0') and s[g.f .. '_str'] or tostring(s[g.f] or v))
                        w(string.format('  \\Streckenlast[seite=%s, richtung=%s]{%s}{%s}{1}{1}{%s}', seite, zahl(winkel(dx, dy)), A, B, text))
                    end
                end
                if (s.m or 0) ~= 0 or (s.m_str and s.m_str:find('x')) then w(string.format('  %% Stab %d: Streckenmoment m = %s (kein Symbol)', i, tostring(s.m_str or s.m))) end
            end
            if (s.To or 0) ~= 0 or (s.Tu or 0) ~= 0 then
                w(string.format('  %% Stab %d: Temperatur To = %s, Tu = %s', i, tostring(s.To_str or s.To), tostring(s.Tu_str or s.Tu)))
            end
        end
    end
end

-- ---------------------------------------------------------------- Systembild
local function tikzSystem()
    local E = einheitFuer(11, 8, 0.5, 2.0)
    local o = {}
    local function w(t) o[#o + 1] = t end
    w(string.format('\\begin{tragwerk}[einheit=%scm]', zahl(E)))
    for j, k in ipairs(K) do
        local x, y = tk(k)
        w(string.format('  \\Knoten{%s}{%s}{%s}', knotenName(j), zahl(x), zahl(y)))
    end
    -- Staebe
    for i, s in ipairs(S) do
        if not s.is_cut and s.k1 ~= s.k2 then
            local A, B = knotenName(s.k1), knotenName(s.k2)
            if (s.bogen_r or 0) ~= 0 then
                w(string.format('  \\Bogen[faser=rechts]{%s}{%s}{%s}', A, B, zahl(s.bogen_r)))
            elseif stabBiegesteif(s) then
                w(string.format('  \\StarrerStab{%s}{%s}', A, B))
            else
                w(string.format('  \\Stab%s{%s}{%s}', fachwerkModus and '[faser=keine]' or '', A, B))
            end
            if opt.stabnummern then w(string.format('  \\Stabnummer[links]{%s}{%s}{%d}', A, B, i)) end
        end
    end
    -- Ecken, Gelenke, Lager
    local nEcke = 0
    for j, k in ipairs(K) do
        local rs = richtungen(j)
        local P = knotenName(j)
        -- biegesteife Ecken: je benachbartes Paar steif angeschlossener Staebe mit Winkel unter 180 Grad
        if not k.gelenk then
            local steif = {}
            for _, r in ipairs(rs) do if not r.gelenk then steif[#steif + 1] = r end end
            table.sort(steif, function(a, b) return norm360(a.w) < norm360(b.w) end)
            if #steif >= 2 then
                for a = 1, #steif do
                    local r1, r2 = steif[a], steif[a % #steif + 1]
                    local gap = norm360(r2.w - r1.w)
                    if #steif == 2 and a == 2 then break end
                    if #steif == 2 and gap > 180 then r1, r2 = r2, r1; gap = 360 - gap end
                    if gap > 1 and gap < 179 then
                        nEcke = nEcke + 1
                        w(string.format('  \\coordinate (e%da) at ($(%s)+(%s:1)$); \\coordinate (e%db) at ($(%s)+(%s:1)$);',
                            nEcke, P, zahl(r1.w), nEcke, P, zahl(r2.w)))
                        w(string.format('  \\Ecke{%s}{e%da}{e%db}', P, nEcke, nEcke))
                    end
                end
            end
        end
        -- Gelenke an Stabenden (am Gelenkknoten zeichnet \Gelenk den ganzen Kreis)
        for _, r in ipairs(rs) do
            if r.gelenk and not k.gelenk then
                local cmd = ({ M = 'Angelenk', N = 'NGelenk', Q = 'QGelenk' })[r.gelenk]
                w(string.format('  \\%s[%s]{%s}', cmd, zahl(norm360(r.w)), P))
            end
        end
        -- Lager
        local alpha = k.winkel or 0
        local x, y, m = k.lager_x, k.lager_y, k.lager_m
        local function beste(kand)
            -- erste Richtung, in der kein Stab liegt; sonst die freieste
            for _, wk in ipairs(kand) do
                if belegung(rs, wk - 90) < 0.3 then return norm360(wk) end
            end
            local best, bw = kand[1], 9
            for _, wk in ipairs(kand) do
                local v = belegung(rs, wk - 90)
                if v < bw - 1e-9 then best, bw = wk, v end
            end
            return norm360(best)
        end
        local steifeAnzahl = 0
        for _, r in ipairs(rs) do if not r.gelenk then steifeAnzahl = steifeAnzahl + 1 end end
        local halb = (not k.gelenk and steifeAnzahl >= 2) and ',halb' or ''
        local lagerCmd, wl
        if x and y and m then lagerCmd, wl, halb = 'Einspannung', norm360((rs[1] and rs[1].w or 90) + 270), ''
        elseif x and y then lagerCmd, wl = 'Festlager', beste({ alpha, alpha + 90, alpha + 180, alpha + 270 })
        elseif m and x then lagerCmd, wl, halb = 'Fuehrung', beste({ alpha, alpha + 180 }), ''
        elseif m and y then lagerCmd, wl, halb = 'Fuehrung', beste({ alpha + 90, alpha + 270 }), ''
        elseif y then lagerCmd, wl = 'Loslager', beste({ alpha, alpha + 180 })
        elseif x then lagerCmd, wl = 'Loslager', beste({ alpha + 90, alpha + 270 }) end
        local boden = {}
        if lagerCmd then
            w(string.format('  \\%s[%s%s]{%s}', lagerCmd, zahl(wl), halb, P))
            boden[#boden + 1] = wl - 90
        end
        if (k.cy or 0) > 0 and not y then local wf = beste({ alpha, alpha + 180 }); w(string.format('  \\Feder[%s]{%s}', zahl(wf), P)); boden[#boden + 1] = wf - 90 end
        if (k.cx or 0) > 0 and not x then local wf = beste({ alpha + 90, alpha + 270 }); w(string.format('  \\Feder[%s]{%s}', zahl(wf), P)); boden[#boden + 1] = wf - 90 end
        if (k.cm or 0) > 0 and not m then w(string.format('  \\Drehfeder{%s}', P)); boden[#boden + 1] = 135 end
        if k.gelenk and not (lagerCmd == 'Festlager' or lagerCmd == 'Loslager') then w(string.format('  \\Gelenk{%s}', P)) end
        if istLager(k) then
            local wn = freieRichtung(rs, { -30, -150, 30, 150, -60, -120, 60, 120, 0, 180 }, boden)
            w(string.format('  \\Lagername[%s]{%s}{%s}', zahl(wn), P, getSuppLetter(j)))
        end
    end
    lastenTikZ(w, E)
    -- Bemassung: Kette unten (x) und links (y)
    if not opt['ohne-mass'] then
        local function eindeutig(werte)
            table.sort(werte)
            local r = {}
            for _, v in ipairs(werte) do if #r == 0 or v - r[#r] > 1e-6 then r[#r + 1] = v end end
            return r
        end
        local xs, ys = {}, {}
        for _, k in ipairs(K) do local x, y = tk(k); xs[#xs + 1] = x; ys[#ys + 1] = y end
        xs, ys = eindeutig(xs), eindeutig(ys)
        local abst = 1.3 / E                                             -- etwa 1,3 cm unter dem System
        -- links: weiter weg, wenn am linken Rand eine Last quer zum senkrechten Stab haengt
        local abstLinks = abst
        for _, s in ipairs(S) do
            local x1, x2 = tk(K[s.k1]), tk(K[s.k2])
            local quer = (s.q or 0) ~= 0 or (s.q_A or 0) ~= 0 or (s.q_B or 0) ~= 0 or (s.gx or 0) ~= 0
            if quer and math.abs(x1 - xmin) < 1e-6 and math.abs(x2 - xmin) < 1e-6 then abstLinks = 2.6 / E end
        end
        local function massText(d)
            if symbolischer_modus and rasterMass and rasterMass > 0 then
                local f = d / rasterMass
                local s = (math.abs(f - 1) < 1e-9) and '' or (string.format('%.3f', f):gsub('0+$', ''):gsub('%.$', ''):gsub('%.', '{,}'))
                return '$' .. s .. symbLSym .. '$'
            end
            return wert(d)
        end
        for a = 1, #xs - 1 do
            w(string.format('  \\MassH{%s,0}{%s,0}{%s}{%s}', zahl(xs[a]), zahl(xs[a + 1]), zahl(ymin - abst), massText(xs[a + 1] - xs[a])))
        end
        for a = #ys - 1, 1, -1 do
            w(string.format('  \\MassV{0,%s}{0,%s}{%s}{%s}', zahl(ys[a + 1]), zahl(ys[a]), zahl(xmin - abstLinks), massText(ys[a + 1] - ys[a])))
        end
        if not symbolischer_modus and (#xs > 1 or #ys > 1) then
            w(string.format('  \\Einheit{%s,%s}{[m]}', zahl(xmin - abstLinks), zahl(ymin - abst)))
        end
    end
    w('\\end{tragwerk}')
    return table.concat(o, '\n')
end

-- ---------------------------------------------------------------- Seite 2 (benannte Kraefte)
-- ---------------------------------------------------------------- Kraftkomponenten
-- Beschriftung einer Resultierenden wie auf dem Rechner (symbolisch der CAS-Term), ohne "R ="
local function resultierendeTerm(...)
    local ok, t = pcall(resultierendenLabel, ...)
    if not ok or type(t) ~= 'string' then return nil end
    t = t:gsub('^%s*R%s*=%s*', ''):gsub('·', '*')
    return t
end
-- Betrag einer Komponente als Formel: Term mal Richtungskosinus exakt im CAS, sonst die Zahl
local function komponentenText(term, faktor, zahlwert)
    faktor = math.abs(faktor)
    if term and symbolischer_modus then
        if math.abs(faktor - 1) < 1e-12 then return mathe(term) end
        local ok, f = pcall(smartToFracStr, faktor, 1e-9)
        if ok and type(f) == 'string' and tikzCas then
            local ok2, r = pcall(tikzCas, '(' .. term .. ')*(' .. f .. ')', true)
            if ok2 and type(r) == 'string' and r ~= '' then return mathe(r) end
        end
    end
    return wert(zahlwert)
end
-- Kraft (fx, fy) in TikZ-Richtungen zerlegen: { {ax, ay, betrag, anteil} }, anteil = Richtungskosinus
local function zerlege(fx, fy)
    local b = math.sqrt(fx * fx + fy * fy)
    local r = {}
    if b < 1e-12 then return r end
    if math.abs(fx) > 1e-9 * b then r[#r + 1] = { ax = fx > 0 and 1 or -1, ay = 0, betrag = math.abs(fx), anteil = math.abs(fx) / b, achse = 'x' } end
    if math.abs(fy) > 1e-9 * b then r[#r + 1] = { ax = 0, ay = fy > 0 and 1 or -1, betrag = math.abs(fy), anteil = math.abs(fy) / b, achse = 'y' } end
    return r
end

-- ---------------------------------------------------------------- Ueberlappungspruefung
-- Grobe Groesse eines Textes in pt (Normalschrift): Hauptzeichen 5,6 pt, Indizes 4 pt
local function textMass(t)
    local s = tostring(t):gsub('%$', '')
    local klein = 0
    -- Bruch: so breit wie sein laengerer Teil, aber hoeher
    local hoch = false
    s = s:gsub('\\frac(%b{})(%b{})', function(z, n)
        hoch = true
        z, n = z:sub(2, -2), n:sub(2, -2)
        return (#z >= #n) and z or n
    end)
    s = s:gsub('[_^](%b{})', function(x)
        local inner = x:sub(2, -2):gsub('\\[%a]+', 'X'):gsub('[{}]', '')
        klein = klein + #inner
        return ''
    end)
    s = s:gsub('[_^](.)', function() klein = klein + 1; return '' end)
    s = s:gsub('\\sqrt', 'W'):gsub('\\[%a]+', ''):gsub('\\.', ''):gsub('[{}]', ''):gsub(' ', '')
    local n = 0
    for _ in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do n = n + 1 end
    return n * 5.6 + klein * 4.0 + 2, hoch and 15 or ((klein > 0) and 11 or 9)
end
local function pktSeg(px, py, s)
    local dx, dy = s[3] - s[1], s[4] - s[2]
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and math.max(0, math.min(1, ((px - s[1]) * dx + (py - s[2]) * dy) / l2)) or 0
    local qx, qy = s[1] + t * dx - px, s[2] + t * dy - py
    return math.sqrt(qx * qx + qy * qy)
end
local function schneiden(a, b)
    local function kreuz(ox, oy, ax, ay, bx, by) return (ax - ox) * (by - oy) - (ay - oy) * (bx - ox) end
    local d1 = kreuz(b[1], b[2], b[3], b[4], a[1], a[2])
    local d2 = kreuz(b[1], b[2], b[3], b[4], a[3], a[4])
    local d3 = kreuz(a[1], a[2], a[3], a[4], b[1], b[2])
    local d4 = kreuz(a[1], a[2], a[3], a[4], b[3], b[4])
    return ((d1 > 0 and d2 < 0) or (d1 < 0 and d2 > 0)) and ((d3 > 0 and d4 < 0) or (d3 < 0 and d4 > 0))
end
local function segDist(a, b)
    if schneiden(a, b) then return 0 end
    return math.min(pktSeg(a[1], a[2], b), pktSeg(a[3], a[4], b), pktSeg(b[1], b[2], a), pktSeg(b[3], b[4], a))
end
local function boxSegDist(k, s)
    local x0, x1, y0, y1 = k.cx - k.hw, k.cx + k.hw, k.cy - k.hh, k.cy + k.hh
    local function innen(x, y) return x >= x0 and x <= x1 and y >= y0 and y <= y1 end
    if innen(s[1], s[2]) or innen(s[3], s[4]) then return 0 end
    local m = math.huge
    for _, r in ipairs({ { x0, y0, x1, y0 }, { x1, y0, x1, y1 }, { x1, y1, x0, y1 }, { x0, y1, x0, y0 } }) do
        m = math.min(m, segDist(r, s))
    end
    return m
end
local function boxBox(a, b, pad)
    return math.abs(a.cx - b.cx) < a.hw + b.hw + pad and math.abs(a.cy - b.cy) < a.hh + b.hh + pad
end

-- Pfeile mit Namen ohne Ueberlappung platzieren. pfeile: { P = {x, y} (pt), d = {x, y} (Kraftrichtung),
-- L (pt), text }; staebe: Strecken in pt; fest: Kaesten (Momente). Je Pfeil: Spitze am Punkt oder vom
-- Punkt weg, 0 bis 2 Pfeillaengen gestaffelt, Name hinter dem freien Ende oder links bzw. rechts daneben.
-- Gewaehlt wird die Variante mit der kleinsten Strafe; der Pfeil, der einem Namen am naechsten liegt,
-- muss sein eigener sein. Liefert die Gesamtstrafe fuer Ueberlappungen (0 = frei).
local function platziere(pfeile, staebe, fest)
    local gesetzt = {}
    -- die engsten Stellen zuerst
    for _, a in ipairs(pfeile) do
        a.eng = 0
        for _, b in ipairs(pfeile) do
            if a ~= b and math.abs(a.P[1] - b.P[1]) + math.abs(a.P[2] - b.P[2]) < 40 then a.eng = a.eng + 1 end
        end
    end
    local reihe = {}
    for i, a in ipairs(pfeile) do reihe[i] = a end
    table.sort(reihe, function(a, b) if a.eng ~= b.eng then return a.eng > b.eng end return a.nr < b.nr end)
    local gesamt = 0
    for _, a in ipairs(reihe) do
        local hw, hh = textMass(a.text)
        local sk = a.skala or 1                                       -- 0,7 fuer \\scriptsize
        hw, hh = hw * sk / 2, hh * sk / 2
        local best
        -- a.quer: der Pfeil darf auch quer versetzt neben dem Punkt stehen (parallel zu einem anderen Pfeil
        -- am selben Punkt, statt auf einem Stab oder hinter ihm)
        local dl = math.sqrt(a.d[1] * a.d[1] + a.d[2] * a.d[2])
        local qx, qy = -a.d[2] / dl, a.d[1] / dl
        for _, quer in ipairs(a.quer and { 0, 6, -6 } or { 0 }) do
        for _, modus in ipairs({ 'drueck', 'zieh' }) do
            for stufe = 0, (a.maxStufe or 2) do
                local ab = stufe * (a.L + 4)
                local dx, dy = a.d[1], a.d[2]
                local px, py = a.P[1] + qx * quer, a.P[2] + qy * quer
                local tx, ty, hx, hy, fx, fy, fdx, fdy
                if modus == 'drueck' then
                    hx, hy = px - dx * ab, py - dy * ab
                    tx, ty = hx - dx * a.L, hy - dy * a.L
                    fx, fy, fdx, fdy = tx, ty, -dx, -dy
                else
                    tx, ty = px + dx * ab, py + dy * ab
                    hx, hy = tx + dx * a.L, ty + dy * a.L
                    fx, fy, fdx, fdy = hx, hy, dx, dy
                end
                -- Schaft fuer die Pruefung: am Punkt 2 pt kuerzer (dort beruehrt er seinen Stab)
                local schaft = { tx, ty, hx, hy }
                if ab == 0 then
                    if modus == 'drueck' then schaft = { tx, ty, hx - dx * 2, hy - dy * 2 }
                    else schaft = { tx + dx * 2, ty + dy * 2, hx, hy } end
                end
                local mx, my = (tx + hx) / 2, (ty + hy) / 2
                -- mit a.quer auch hinter dem Ende, aber zur Seite gerueckt (breite Namen neben einem Pfeil, der
                -- parallel daneben steht)
                for _, lage in ipairs(a.quer and { 'ende', 'links', 'rechts', 'endeL', 'endeR' } or { 'ende', 'links', 'rechts' }) do
                    local cx, cy
                    if lage == 'ende' or lage == 'endeL' or lage == 'endeR' then
                        cx = fx + fdx * (2.5 + math.abs(fdx) * hw + math.abs(fdy) * hh)
                        cy = fy + fdy * (2.5 + math.abs(fdx) * hw + math.abs(fdy) * hh)
                        if lage ~= 'ende' then
                            local nx, ny = -dy, dx
                            if lage == 'endeR' then nx, ny = dy, -dx end
                            cx = cx + nx * (1 + math.abs(nx) * hw + math.abs(ny) * hh)
                            cy = cy + ny * (1 + math.abs(nx) * hw + math.abs(ny) * hh)
                        end
                    else
                        local nx, ny = -dy, dx
                        if lage == 'rechts' then nx, ny = dy, -dx end
                        cx = mx + nx * (2.5 + math.abs(nx) * hw + math.abs(ny) * hh)
                        cy = my + ny * (2.5 + math.abs(nx) * hw + math.abs(ny) * hh)
                    end
                    local box = { cx = cx, cy = cy, hw = hw, hh = hh }
                    local strafe = 0
                    for _, s in ipairs(staebe) do
                        -- eine Last laengs ihres eigenen Stabes liegt zwangslaeufig auf ihm
                        if not (a.eigene and a.eigene[s]) and segDist(schaft, s) < 1.5 then strafe = strafe + 6 end
                        if boxSegDist(box, s) < 0.5 then strafe = strafe + 6 end
                    end
                    for _, k in ipairs(fest) do
                        if boxBox(box, k, 0.5) then strafe = strafe + 6 end
                        if not k.nurText and boxSegDist(k, schaft) < 0.5 then strafe = strafe + 4 end
                    end
                    local eigen = pktSeg(cx, cy, { tx, ty, hx, hy })
                    for _, q in ipairs(gesetzt) do
                        if segDist(schaft, q.schaft) < 1.2 then strafe = strafe + 6 end
                        if boxBox(box, q.box, 0.5) then strafe = strafe + 6 end
                        if boxSegDist(box, q.schaft) < 0.3 then strafe = strafe + 4 end
                        if boxSegDist(q.box, schaft) < 0.3 then strafe = strafe + 4 end
                        -- Zuordnung: zu jedem Namen ist der eigene Pfeil der naechste
                        if pktSeg(cx, cy, q.voll) < eigen + 1 then strafe = strafe + 3 end
                        if pktSeg(q.box.cx, q.box.cy, { tx, ty, hx, hy }) < q.eigen + 1 then strafe = strafe + 3 end
                    end
                    local vorliebe = (modus == 'zieh' and 0.4 or 0) + stufe * 1.5
                        + ((lage == 'ende') and 0 or ((lage == 'endeL' or lage == 'endeR') and 0.2 or 0.3))
                        + ((quer ~= 0) and (1.2 + ((stufe > 0) and 2 or 0)) or 0)
                    if not best or strafe + vorliebe < best.strafe + best.vorliebe then
                        best = { strafe = strafe, vorliebe = vorliebe, zieh = (modus == 'zieh'), ab = ab, box = box,
                                 schaft = schaft, voll = { tx, ty, hx, hy }, eigen = eigen, P = { px, py } }
                    end
                end
            end
        end
        end
        a.plan = best
        if os.getenv('TIKZ_DEBUG') and best.strafe > 0 then
            io.stderr:write(string.format('Strafe %d: %s bei (%.0f, %.0f)\n', best.strafe, tostring(a.text), a.P[1], a.P[2]))
        end
        gesetzt[#gesetzt + 1] = best
        gesamt = gesamt + best.strafe
    end
    return gesamt
end

-- ---------------------------------------------------------------- Seite 2 (benannte Kraefte)
local function nameLatex(n)
    local a, b = tostring(n):match('^([^_]+)_(.+)$')
    if not a then return '$' .. tostring(n) .. '$' end
    if #a == 2 and a:sub(1, 1) == 'G' then return '$G_{' .. a:sub(2) .. ',' .. b .. '}$' end
    return '$' .. a .. '_{' .. b .. '}$'
end
local nullgc = setmetatable({}, { __index = function(_, k)
    if k == 'getStringWidth' then return function(_, t) return #tostring(t) * 6 end end
    if k == 'getStringHeight' then return function() return 12 end end
    return function() end
end })

-- Lasten fuer Seite 2 als Kraftkomponenten { x, y (TikZ m), ax, ay, text } und Momente { x, y, uz, text }:
-- Einzellasten an ihrem Knoten, Streckenlasten als Resultierende auf ihrer Wirkungslinie (wie auf dem
-- Rechner), jede Kraft in x und y zerlegt. sv(stab): Verschiebung des Teilsystems. nimm(stab): nur Lasten an
-- diesen Staeben (Knotenlasten am Stab von lastStabKnoten), ohne nimm alle.
local function lastenSeite2(sv, nimm)
    local kraefte, momente = {}, {}
    local function dazu(x, y, fx, fy, textFn, eigeneStaebe)
        local teile = zerlege(fx, fy)
        for _, k in ipairs(teile) do
            kraefte[#kraefte + 1] = { x = x, y = y, ax = k.ax, ay = k.ay, text = textFn(k, #teile), staebe = eigeneStaebe }
        end
    end
    for j, k in ipairs(K) do
      if not nimm or nimm(lastStabKnoten(j)) then
        local fx, fy = knotenlast(k)
        local dx, dy = sv(lastStabKnoten(j))
        local x, y = tk(k)
        x, y = x + dx, y + dy
        local amKnoten = {}
        for si, s in ipairs(S) do if s.k1 == j or s.k2 == j then amKnoten[#amKnoten + 1] = si end end
        dazu(x, y, fx, fy, function(c)
            local str = (c.achse == 'x') and k.last_x_str or k.last_y_str
            if (k.last_w or 0) == 0 and hatSymbol(str) then return mathe(str) end
            return wert(c.betrag)
        end, amKnoten)
        if (k.last_m or 0) ~= 0 then
            momente[#momente + 1] = { x = x, y = y, uz = k.last_m < 0, text = hatSymbol(k.last_m_str) and mathe(k.last_m_str) or wert(k.last_m) }
        end
      end
    end
    local function resultierende(x, y, fx, fy, term, stab)
        dazu(x, y, fx, fy, function(c, n)
            local f = komponentenText(term, c.anteil, c.betrag)
            local name = (n == 1) and 'R' or ('R_' .. c.achse)
            return '$' .. name .. ' = ' .. f:sub(2)
        end, { stab })
    end
    for i, s in ipairs(S) do
        local k1, k2 = K[s.k1], K[s.k2]
        local dxm, dym = k2.x - k1.x, k2.y - k1.y                         -- Programm: y nach unten
        local L = math.sqrt(dxm * dxm + dym * dym)
        if L > 1e-12 and not s.is_cut and (not nimm or nimm(i)) then
            local vx, vy = sv(i)
            if (s.bogen_r or 0) ~= 0 then
                local res = bogenLastResultierende(s)
                local g = bogenGeometrie(s)
                if res and g and (math.abs(res.summe[1]) > 1e-12 or math.abs(res.summe[2]) > 1e-12) then
                    local pm = g.pts[math.floor(g.n / 2)]
                    resultierende(pm.x + vx, -pm.y + vy, res.summe[1], -res.summe[2], nil, i)
                end
            else
                local ux, uy = dxm / L, dym / L
                local nx, ny = -uy, ux
                local function anStelle(xR, rx, ry, R, term)
                    -- xR: Lage ab Stabanfang (m), (rx, ry): Einheitsrichtung im Programm (y unten)
                    local px, py = k1.x + ux * xR, k1.y + uy * xR
                    resultierende(px + vx, -py + vy, math.abs(R) * rx, -math.abs(R) * ry, term, i)
                end
                local qA, qB = (s.q or 0) + (s.q_A or 0), (s.q or 0) + (s.q_B or 0)
                if qA ~= 0 or qB ~= 0 or (s.q_pts and #s.q_pts == 11) then
                    local R, Sm = lastResultierende(s.q_pts, L, qA, qB, s.R_q_cas, s.S_q_cas)
                    if math.abs(R) > 1e-12 then
                        local vz = R > 0 and 1 or -1
                        anStelle(Sm / R, nx * vz, ny * vz, R, resultierendeTerm(L, L, s.q_str, s.q_A_str, s.q_B_str, s.R_q_cas_str, s.S_q_cas_str, R, Sm, 'q'))
                    end
                end
                local nA, nB = (s.n or 0) + (s.n_A or 0), (s.n or 0) + (s.n_B or 0)
                if nA ~= 0 or nB ~= 0 or (s.n_pts and #s.n_pts == 11) then
                    local R, Sm = lastResultierende(s.n_pts, L, nA, nB, s.R_n_cas, s.S_n_cas)
                    if math.abs(R) > 1e-12 then
                        local vz = R > 0 and 1 or -1
                        anStelle(Sm / R, ux * vz, uy * vz, R, resultierendeTerm(L, L, s.n_str, s.n_A_str, s.n_B_str, s.R_n_cas_str, s.S_n_cas_str, R, Sm, 'q'))
                    end
                end
                for _, gl in ipairs({ { f = 'gx', ex = 1, ey = 0, proj = math.abs(dym) }, { f = 'gy', ex = 0, ey = 1, proj = math.abs(dxm) } }) do
                    local v = s[gl.f] or 0
                    local pts = s[gl.f .. '_pts']
                    if v ~= 0 or (pts and #pts == 11) then
                        local Leff = s[gl.f .. '_proj'] and gl.proj or L
                        local R, Sm = lastResultierende(pts, L, v, v, s['R_' .. gl.f .. '_cas'], s['S_' .. gl.f .. '_cas'], Leff / L)
                        if math.abs(R) > 1e-12 then
                            local vz = R > 0 and 1 or -1
                            anStelle(Sm / R, gl.ex * vz, gl.ey * vz, R, resultierendeTerm(L, Leff, s[gl.f .. '_str'], nil, nil,
                                s['R_' .. gl.f .. '_cas_str'], s['S_' .. gl.f .. '_cas_str'], R, Sm, 'g'))
                        end
                    end
                end
                if (s.m or 0) ~= 0 or (s.m_pts and #s.m_pts == 11) then
                    local Rm = lastResultierende(s.m_pts, L, s.m or 0, s.m or 0, s.R_m_cas, nil)
                    if math.abs(Rm) > 1e-12 then
                        momente[#momente + 1] = { x = k1.x + dxm / 2 + vx, y = -(k1.y + dym / 2) + vy, uz = Rm < 0,
                                                  text = '$M = ' .. wert(Rm):sub(2) }
                    end
                end
            end
        end
    end
    return kraefte, momente
end

-- mitTS: jedes Teilsystem mit seinem Namen (TS 1, TS 2 ...) beschriften, wie es der Rechenweg nennt
local function tikzSeite2(mitTS)
    if not zustand.berechnet or zustand.kinematisch then
        return '% Seite 2: System nicht berechnet oder kinematisch' .. (symbolFehler and (' (' .. symbolFehler .. ')') or '')
    end
    local E = einheitFuer(12, 9, 0.6, 2.2)
    local PT = E * 28.4527                                            -- pt je Meter
    local ppm, ox, oy = 100, 10000, 10000
    E2_PROTOKOLL, E2_STAEBE = {}, {}
    local alt = { pxProMeter, offsetX, offsetY, ansichtsModus, explosionPage }
    pxProMeter, offsetX, offsetY, ansichtsModus, explosionPage = ppm, ox, oy, 'E', 2
    local okP, errP = pcall(on.paint, nullgc)
    local prot, staebe2 = E2_PROTOKOLL, E2_STAEBE or {}
    E2_PROTOKOLL, E2_STAEBE = nil, nil
    pxProMeter, offsetX, offsetY, ansichtsModus, explosionPage = alt[1], alt[2], alt[3], alt[4], alt[5]
    if not okP then return '% Seite 2 nicht moeglich: ' .. tostring(errP):gsub('\n.*', '') end
    local function p(x, y) return (x - ox) / ppm, -(y - oy) / ppm end

    -- Enden der Stuecke, wie der Rechner sie zeichnet: daran haengen die Pfeile des Protokolls
    local enden = {}
    for _, e in ipairs(staebe2) do
        local s = S[e.stab]
        if s then
            local x1, y1 = p(e.x1, e.y1)
            local x2, y2 = p(e.x2, e.y2)
            enden[#enden + 1] = { x = x1, y = y1, stab = e.stab, knoten = s.k1 }
            enden[#enden + 1] = { x = x2, y = y2, stab = e.stab, knoten = s.k2 }
        end
    end
    local function naechstesEnde(x, y)
        local best, bd = nil, math.huge
        for _, en in ipairs(enden) do
            local d = (en.x - x) ^ 2 + (en.y - y) ^ 2
            if d < bd then best, bd = en, d end
        end
        return best
    end

    -- Teilsysteme in voller Laenge vom Schwerpunkt des Systems weg schieben (Standard) statt die Staebe an
    -- den Gelenken zu kuerzen (--kuerzen). Startfaktor: etwa 1,3 cm an jedem Gelenk; bleiben Ueberlappungen,
    -- ruecken die Teile schrittweise weiter auseinander.
    local ts = glob_ts_scheibe or {}
    local verschieben = not opt['kuerzen']
    local cx, cy, cl, gx, gy, gl = {}, {}, {}, 0, 0, 0
    for i, s in ipairs(S) do
        local t = ts[i]
        if t and not s.is_cut then
            local x1, y1 = tk(K[s.k1])
            local x2, y2 = tk(K[s.k2])
            local L = math.max(1e-9, math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2))
            cx[t] = (cx[t] or 0) + (x1 + x2) / 2 * L; cy[t] = (cy[t] or 0) + (y1 + y2) / 2 * L; cl[t] = (cl[t] or 0) + L
            gx, gy, gl = gx + (x1 + x2) / 2 * L, gy + (y1 + y2) / 2 * L, gl + L
        end
    end
    for t, l in pairs(cl) do cx[t], cy[t] = cx[t] / l, cy[t] / l end
    gx, gy = gx / math.max(gl, 1e-9), gy / math.max(gl, 1e-9)
    local faktor0 = 0.08
    for j in ipairs(K) do
        local hier, liste = {}, {}
        for i, s in ipairs(S) do
            if not s.is_cut and ts[i] and (s.k1 == j or s.k2 == j) then hier[ts[i]] = true end
        end
        for t in pairs(hier) do liste[#liste + 1] = t end
        for a = 1, #liste do
            for b = a + 1, #liste do
                local d = math.sqrt((cx[liste[a]] - cx[liste[b]]) ^ 2 + (cy[liste[a]] - cy[liste[b]]) ^ 2)
                if d > 1e-9 then faktor0 = math.max(faktor0, (1.3 / E) / d) end
            end
        end
    end
    faktor0 = math.min(faktor0, 0.6)

    -- Bild fuer einen Verschiebungsfaktor aufbauen und die Pfeile platzieren
    -- Fuer den Rechenweg (mitTS): ein Lager mit nur einer Kraft heisst wie das Lager (B statt B_v), wie dort
    local einKraftLager = {}
    if mitTS then
        local anzahl, moment = {}, {}
        for _, e in ipairs(prot) do
            local n = tostring(e.name or '')
            local l = n:match('^(%u)_[hv]$')
            if l and e.dx then anzahl[l] = (anzahl[l] or 0) + 1 end
            local lm = n:match('^M_(%u)$')
            if lm then moment[lm] = true end
        end
        for l, a in pairs(anzahl) do
            if a == 1 and not moment[l] then
                einKraftLager[l .. '_h'], einKraftLager[l .. '_v'] = l, l
            end
        end
    end

    local function aufbau(faktor)
        local shift = {}
        if verschieben then
            for t in pairs(cl) do shift[t] = { faktor * (cx[t] - gx), faktor * (cy[t] - gy) } end
        end
        local function sv(stab)
            local t = stab and ts[stab]
            local v = t and shift[t]
            if v then return v[1], v[2] end
            return 0, 0
        end
        -- Staebe (TikZ m) und als Strecken in pt
        local bild = { staebe = {}, strecken = {}, pfeile = {}, momente = {}, fest = {} }
        local segVon = {}
        if verschieben then
            for i, s in ipairs(S) do
                if not s.is_cut and s.k1 ~= s.k2 then
                    local x1, y1 = tk(K[s.k1])
                    local x2, y2 = tk(K[s.k2])
                    local dx, dy = sv(i)
                    bild.staebe[#bild.staebe + 1] = { s = s, a = { x1 + dx, y1 + dy }, b = { x2 + dx, y2 + dy } }
                    local g = ((s.bogen_r or 0) ~= 0) and bogenGeometrie(s) or nil
                    segVon[i] = {}
                    if g then
                        for k = 1, g.n do
                            bild.strecken[#bild.strecken + 1] = { (g.pts[k - 1].x + dx) * PT, (-g.pts[k - 1].y + dy) * PT,
                                                                  (g.pts[k].x + dx) * PT, (-g.pts[k].y + dy) * PT }
                            table.insert(segVon[i], bild.strecken[#bild.strecken])
                        end
                    else
                        bild.strecken[#bild.strecken + 1] = { (x1 + dx) * PT, (y1 + dy) * PT, (x2 + dx) * PT, (y2 + dy) * PT }
                        table.insert(segVon[i], bild.strecken[#bild.strecken])
                    end
                end
            end
        else
            for _, e in ipairs(staebe2) do
                local s = S[e.stab]
                local x1, y1 = p(e.x1, e.y1)
                local x2, y2 = p(e.x2, e.y2)
                bild.staebe[#bild.staebe + 1] = { s = s, a = { x1, y1 }, b = { x2, y2 } }
                bild.strecken[#bild.strecken + 1] = { x1 * PT, y1 * PT, x2 * PT, y2 * PT }
                segVon[e.stab] = segVon[e.stab] or {}
                table.insert(segVon[e.stab], bild.strecken[#bild.strecken])
            end
        end
        -- Unbekannte aus dem Protokoll an ihrem Stabende
        local nr = 0
        for _, e in ipairs(prot) do
            if e.x and not tostring(e.name):find('=', 1, true) then   -- Lasten ('F = 3') zeichnet lastenSeite2
                local x, y = p(e.x, e.y)
                local en = naechstesEnde(x, y)
                if verschieben and en then
                    local kx, ky = tk(K[en.knoten])
                    local dx, dy = sv(en.stab)
                    x, y = kx + dx, ky + dy
                end
                local farbe = (e.art == 'lager' or (e.r or 0) >= 28) and 'twblau' or 'twgruen'
                if e.m then
                    local r = math.min(13, (e.r or 16) * 0.5)
                    bild.momente[#bild.momente + 1] = { x = x, y = y, uz = e.m < 0, text = nameLatex(e.name), farbe = farbe, r = r }
                elseif e.dx then
                    nr = nr + 1
                    bild.pfeile[#bild.pfeile + 1] = { nr = nr, P = { x * PT, y * PT }, d = { e.dx, -e.dy }, L = 13,
                                                      text = nameLatex(einKraftLager[e.name] or e.name), farbe = farbe }
                end
            end
        end
        -- Lasten, in x und y zerlegt
        local kraefte, momente = lastenSeite2(verschieben and sv or function() return 0, 0 end)
        for _, k in ipairs(kraefte) do
            nr = nr + 1
            local eigene = {}
            for _, si in ipairs(k.staebe or {}) do for _, sg in ipairs(segVon[si] or {}) do eigene[sg] = true end end
            bild.pfeile[#bild.pfeile + 1] = { nr = nr, P = { k.x * PT, k.y * PT }, d = { k.ax, k.ay }, L = 17, text = k.text,
                                              farbe = 'twrot', maxStufe = 0, eigene = eigene }   -- Lasten immer am Stab
        end
        for _, m in ipairs(momente) do
            m.farbe, m.r = 'twrot', 11
            bild.momente[#bild.momente + 1] = m
        end
        -- Momente sind feste Hindernisse: Bogen und Name daruber
        for _, m in ipairs(bild.momente) do
            local hw, hh = textMass(m.text)
            bild.fest[#bild.fest + 1] = { cx = m.x * PT, cy = m.y * PT, hw = m.r + 1, hh = m.r + 1 }
            bild.fest[#bild.fest + 1] = { cx = m.x * PT, cy = m.y * PT + m.r + 2 + hh / 2, hw = hw / 2, hh = hh / 2 }
        end
        bild.strafe = platziere(bild.pfeile, bild.strecken, bild.fest)
        bild.segVon = segVon
        return bild
    end

    local bild, faktor = nil, faktor0
    for versuch = 0, (verschieben and 7 or 0) do
        local b = aufbau(faktor)
        if not bild or b.strafe < bild.strafe then bild = b end
        if b.strafe == 0 then break end
        faktor = math.min(faktor * 1.3, 1.5)
    end

    local o = {}
    local function w(t) o[#o + 1] = t end
    w(string.format('\\begin{tragwerk}[einheit=%scm]', zahl(E)))
    if bild.strafe > 0 then w('  % Hinweis: einzelne Beschriftungen liegen noch nah beieinander, ggf. von Hand verschieben') end
    for _, st in ipairs(bild.staebe) do
        local s = st.s
        if s and (s.bogen_r or 0) ~= 0 then
            w(string.format('  \\Bogen[faser=rechts]{%s}{%s}{%s}', punkt(st.a[1], st.a[2]), punkt(st.b[1], st.b[2]), zahl(s.bogen_r)))
        elseif s and stabBiegesteif(s) then
            w(string.format('  \\StarrerStab{%s}{%s}', punkt(st.a[1], st.a[2]), punkt(st.b[1], st.b[2])))
        else
            w(string.format('  \\Stab%s{%s}{%s}', fachwerkModus and '[faser=keine]' or '', punkt(st.a[1], st.a[2]), punkt(st.b[1], st.b[2])))
        end
    end
    for _, m in ipairs(bild.momente) do
        w(string.format('  \\Moment[farbe=%s, radius=%s%s]{%s}{%s}', m.farbe, zahl(m.r), m.uz and ', uhrzeigersinn' or '',
            punkt(m.x, m.y), m.text))
    end
    for _, a in ipairs(bild.pfeile) do
        local pl = a.plan
        local wk = zahl(norm360(winkel(a.d[1], a.d[2])))
        local opt2 = (pl.zieh and ', ziehend' or '') .. ((pl.ab > 0) and (', abstand=' .. zahl(pl.ab) .. 'pt') or '')
        w(string.format('  \\Kraft[farbe=%s, laenge=%s%s]{%s}{%s}{}', a.farbe, zahl(a.L), opt2, punkt(a.P[1] / PT, a.P[2] / PT), wk))
        w(string.format('  \\node[text=%s, inner sep=0pt] at (%s) {%s};', a.farbe, punkt(pl.box.cx / PT, pl.box.cy / PT), a.text))
    end
    -- Namen der Teilsysteme (Rechenweg: "Momentensumme am Teilsystem TS 2"), neben einem ihrer Staebe an der
    -- freiesten Stelle: moeglichst weit weg von Staeben, Pfeilen, Momenten und den anderen Namen
    if mitTS then
        local namen = {}
        local liste = {}
        for i in pairs(bild.segVon or {}) do
            local t = ts[i]
            if t then liste[t] = liste[t] or {}; table.insert(liste[t], i) end
        end
        local reihe = {}
        for t in pairs(liste) do reihe[#reihe + 1] = t end
        table.sort(reihe)
        for _, t in ipairs(reihe) do
            local text = 'TS ' .. t
            local bw, bh = textMass(text)
            bw = bw * 1.3                                     -- fett gesetzt
            local wahl, wenig
            table.sort(liste[t])
            for _, i in ipairs(liste[t]) do
                for _, sg in ipairs(bild.segVon[i]) do
                    local dx, dy = sg[3] - sg[1], sg[4] - sg[2]
                    local l = math.sqrt(dx * dx + dy * dy)
                    if l > 1e-6 then
                        local nx, ny = -dy / l, dx / l
                        for _, f in ipairs({ 0.5, 0.3, 0.7 }) do
                            for _, ab in ipairs({ 10, 15, 21 }) do
                                for _, sg2 in ipairs({ 1, -1 }) do
                                    local k = { cx = sg[1] + f * dx + sg2 * nx * (ab + bh / 2), cy = sg[2] + f * dy + sg2 * ny * (ab + bh / 2),
                                                hw = bw / 2 + 1, hh = bh / 2 + 1 }
                                    local st = ab / 100 + math.abs(f - 0.5)
                                    for _, s in ipairs(bild.strecken) do if boxSegDist(k, s) < 1 then st = st + 4 end end
                                    for _, a in ipairs(bild.pfeile) do
                                        if boxBox(k, a.plan.box, 5) then st = st + 3 end
                                        if a.plan.schaft and boxSegDist(k, a.plan.schaft) < 1 then st = st + 3 end
                                    end
                                    for _, fe in ipairs(bild.fest) do if boxBox(k, fe, 1) then st = st + 2 end end
                                    for _, n in ipairs(namen) do if boxBox(k, n, 2) then st = st + 5 end end
                                    if not wenig or st < wenig then wahl, wenig = k, st end
                                end
                            end
                        end
                    end
                end
            end
            if wahl then
                wahl.text = text
                namen[#namen + 1] = wahl
            end
        end
        for _, n in ipairs(namen) do
            w(string.format('  \\node[font=\\bfseries, text=black!55, inner sep=0pt] at (%s) {%s};', punkt(n.cx / PT, n.cy / PT), n.text))
        end
    end
    w('\\end{tragwerk}')
    return table.concat(o, '\n')
end

-- ---------------------------------------------------------------- Seite 3 (Explosionsmethode)
-- Baut das Bild aus den Daten d und waehlt den Massstab. mitNamen: Platz fuer die Namen der Knotenstuecke (Beamer)
local function seite3Bild(d, mitNamen, beschrifte, abb, pruef)
    local schnitteVonTeil
    -- abb: optionale Verzerrung (Bild nicht massstaeblich), Punkt im Programm (y unten) -> Punkt (y unten)
    local function P(x, y) if abb then return abb(x, y) end return x, y end
    local function laengeM(st)
        if st.punkte then
            local l = 0
            for j = 2, #st.punkte do
                local x1, y1 = P(st.punkte[j - 1].x, st.punkte[j - 1].y)
                local x2, y2 = P(st.punkte[j].x, st.punkte[j].y)
                l = l + math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
            end
            return l
        end
        local ax, ay = P(st.a.x, st.a.y)
        local bx, by = P(st.b.x, st.b.y)
        return math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    end
    -- Richtung vom Knotenstueck ins Stabstueck (y unten), nach einer Verzerrung neu aus den Endpunkten
    local function richtung(sn)
        if not abb then return sn.dx, sn.dy end
        local st = sn.stueck
        if st.punkte or not st.a then return sn.dx, sn.dy end
        local tx, ty = P(sn.teil.x, sn.teil.y)
        local ax, ay = P(st.a.x, st.a.y)
        local bx, by = P(st.b.x, st.b.y)
        local ox, oy = bx, by
        if (ax - tx) ^ 2 + (ay - ty) ^ 2 > (bx - tx) ^ 2 + (by - ty) ^ 2 then ox, oy = ax, ay end
        local dx, dy = ox - tx, oy - ty
        local l = math.sqrt(dx * dx + dy * dy)
        if l < 1e-12 then return sn.dx, sn.dy end
        return dx / l, dy / l
    end
    local function stummelWinkel(t)
        local rs = {}
        for k, sm in ipairs(t.stummel) do
            local a1, a2 = sm.dx, sm.dy
            local sn = schnitteVonTeil and schnitteVonTeil[t] and schnitteVonTeil[t][k]
            if sn then a1, a2 = richtung(sn) end
            rs[#rs + 1] = { w = winkel(a1, -a2) }
        end
        return rs
    end
    -- Massstab: das kuerzeste Stabstueck soll etwa 3,6 cm lang werden, hoechstens 5 cm je Meter und 26 cm Breite
    local E = einheitFuer(20, 16, 1.0, 3.5)
    if not opt.einheit then
        local kurz = math.huge
        for _, st in ipairs(d.stuecke) do local l = laengeM(st); if l > 1e-9 then kurz = math.min(kurz, l) end end
        if kurz < math.huge then
            E = math.max(E, math.min(5, 3.6 / kurz, 26 / breite))
            E = math.floor(E * 20 + 0.5) / 20
        end
    end
    local null = 1e-6 * math.max(1, d.maxKraft)
    local gezeichnet, enden = {}, {}
    schnitteVonTeil = {}
    for _, st in ipairs(d.stuecke) do gezeichnet[st] = (st.last ~= nil) or opt['ganze-stuecke'] or false end
    for _, sn in ipairs(d.schnitte) do
        enden[sn.stueck] = enden[sn.stueck] or {}
        table.insert(enden[sn.stueck], sn)
        -- in derselben Reihenfolge wie t.stummel (beide entstehen in explosionsMethodeDaten zusammen)
        schnitteVonTeil[sn.teil] = schnitteVonTeil[sn.teil] or {}
        table.insert(schnitteVonTeil[sn.teil], sn)
    end
    local function vorn(q, l)
        local rest = l
        for i = 1, #q - 1 do
            local sx, sy = q[i + 1].x - q[i].x, q[i + 1].y - q[i].y
            local sl = math.sqrt(sx * sx + sy * sy)
            if sl >= rest then
                local f = sl > 0 and rest / sl or 0
                local r = { { x = q[i].x + sx * f, y = q[i].y + sy * f } }
                for j = i + 1, #q do r[#r + 1] = q[j] end
                return r
            end
            rest = rest - sl
        end
        return { q[#q] }
    end
    local function um(q) local r = {}; for j = #q, 1, -1 do r[#r + 1] = q[j] end; return r end
    local function kuerze(q, a, e) return um(vorn(um(vorn(q, a)), e)) end

    -- Bild fuer einen Massstab und einen Faktor fuer die Arme der Knotenstuecke aufbauen und platzieren.
    -- Alle Laengen in pt, TikZ-Koordinaten (y oben).
    local function bauen(E, armFaktor)
        local PT = E * 28.4527
        local b = { E = E, PT = PT, arme = {}, symbole = {}, stuecke = {}, nullen = {}, momente = {}, pfeile = {}, strecken = {}, fest = {} }
        -- Schnitt rund um den Knoten: alle Staebe eines Knotens im selben Abstand; Arme hoechstens 0,47 L,
        -- damit sich die Arme zweier Knoten nicht treffen
        local mass = {}
        for _, sn in ipairs(d.schnitte) do
            local L = laengeM(sn.stueck) * PT
            local m = mass[sn.teil] or { off = 42, lmin = math.huge }
            m.off = math.min(m.off, 0.42 * L)
            m.lmin = math.min(m.lmin, L)
            mass[sn.teil] = m
        end
        for _, m in pairs(mass) do
            m.arm = math.max(3, math.min(0.45 * m.off * armFaktor, 0.47 * m.lmin))
            m.off = math.max(m.off, m.arm + 8)
            m.pf = math.max(5, math.min(12, (m.lmin - 2 * m.arm) / 2 - 2))
        end
        local nr = 0
        local armeVon = {}
        local function pfeil(px, py, ax, ay, L, text, farbe, maxStufe, eigene, tag)
            nr = nr + 1
            b.pfeile[#b.pfeile + 1] = { nr = nr, P = { px, py }, d = { ax, ay }, L = L, text = text, farbe = farbe,
                                        skala = 0.7, maxStufe = maxStufe, eigene = eigene, tag = tag }
        end
        -- Knotenstuecke: Arme, Gelenk, Lager, Resultierenden-Punkt
        for _, t in ipairs(d.teile) do
            if not t.frei then
                local tx0, ty0 = P(t.x, t.y)
                local x, y = tx0 * PT, -ty0 * PT
                local arm = (mass[t] or { arm = 6 }).arm
                for k, sm in ipairs(t.stummel) do
                    local sn = schnitteVonTeil[t] and schnitteVonTeil[t][k]
                    local rdx, rdy = sm.dx, sm.dy
                    if sn then rdx, rdy = richtung(sn) end
                    local s = { x, y, x + rdx * arm, y - rdy * arm }
                    -- Stabanfang? (die Faser liegt rechts vom Stabanfang zum Stabende)
                    s.aEnde = sn and enden[sn.stueck] and enden[sn.stueck][1] == sn
                    b.arme[#b.arme + 1] = s
                    armeVon[t] = armeVon[t] or {}
                    armeVon[t][s] = true
                    b.strecken[#b.strecken + 1] = s
                end
                b.symbole[#b.symbole + 1] = { t = t, x = x, y = y, arm = arm }
                if mitNamen and t.art ~= 'lager' then
                    local rs = stummelWinkel(t)
                    local wn = freieRichtung(rs, { 135, 45, -135, -45, 90, 180, 0, -90 })
                    b.symbole[#b.symbole].wn = wn
                    b.fest[#b.fest + 1] = { cx = x + 9 * math.cos(math.rad(wn)), cy = y + 9 * math.sin(math.rad(wn)), hw = 6, hh = 4 }
                end
                if t.art == 'lager' then
                    local rs = stummelWinkel(t)
                    local wn = freieRichtung(rs, { -135, -45, 135, 45, 180, 0, -90, 90 })
                    b.symbole[#b.symbole].wn = wn
                    local cx, cy = x + 9 * math.cos(math.rad(wn)), y + 9 * math.sin(math.rad(wn))
                    b.fest[#b.fest + 1] = { cx = cx, cy = cy, hw = 4, hh = 5 }
                end
                if t.art == 'gelenk' then b.fest[#b.fest + 1] = { cx = x, cy = y, hw = 3, hh = 3 } end
            end
        end
        -- Stabstuecke mit Last (Bogen) bzw. mit --ganze-stuecke
        for _, st in ipairs(d.stuecke) do
            if gezeichnet[st] then
                local e = enden[st] or {}
                local offA = e[1] and mass[e[1].teil].off or 0
                local offB = e[2] and mass[e[2].teil].off or 0
                local q = {}
                local function pq2(x0, y0) local x1, y1 = P(x0, y0); return { x = x1 * PT, y = -y1 * PT } end
                if st.punkte then for _, pq in ipairs(st.punkte) do q[#q + 1] = pq2(pq.x, pq.y) end
                else q = { pq2(st.a.x, st.a.y), pq2(st.b.x, st.b.y) } end
                local ges = 0
                for k = 2, #q do ges = ges + math.sqrt((q[k].x - q[k - 1].x) ^ 2 + (q[k].y - q[k - 1].y) ^ 2) end
                if ges - offA - offB > 1 then
                    local pts = kuerze(q, offA, offB)
                    b.stuecke[#b.stuecke + 1] = pts
                    for k = 2, #pts do b.strecken[#b.strecken + 1] = { pts[k - 1].x, pts[k - 1].y, pts[k].x, pts[k].y } end
                end
            end
        end
        -- Schnittkraefte: am Arm des Knotenstuecks (Kraft -F), am gezeichneten Stueck auch dessen Ufer (F)
        local function komponenten(qx, qy, ix, iy, fx, fy, L, sn)
            for _, c in ipairs({ { 1, 0, fx, 'twh' }, { 0, 1, fy, 'twv' } }) do
                local ax, ay, v, farbe = c[1], c[2], c[3], c[4]
                local tag = { sn = sn, achse = (ax == 1) and 'H' or 'V' }
                if math.abs(v) < null then
                    -- null: kurzer Strich mit Kringel, vom Stueck weg
                    local zx, zy = ax, ay
                    if zx * (-ix) + zy * (-iy) < -0.3 then zx, zy = -zx, -zy end
                    b.nullen[#b.nullen + 1] = { x = qx, y = qy, w = norm360(winkel(zx, zy)), farbe = farbe, tag = tag }
                    b.fest[#b.fest + 1] = { cx = qx + zx * 6, cy = qy + zy * 6, hw = 3 + math.abs(zx) * 3, hh = 3 + math.abs(zy) * 3 }
                else
                    pfeil(qx, qy, ax * (v > 0 and 1 or -1), ay * (v > 0 and 1 or -1), L, (beschrifte and beschrifte(tag)) or wert(v), farbe, 0, nil, tag)
                end
            end
        end
        for _, sn in ipairs(d.schnitte) do
            if not sn.teil.frei then
                local m = mass[sn.teil]
                local sx0, sy0 = P(sn.teil.x, sn.teil.y)
                local x, y = sx0 * PT, -sy0 * PT
                local rdx, rdy = richtung(sn)
                local ix, iy = rdx, -rdy
                komponenten(x + ix * m.arm, y + iy * m.arm, -ix, -iy, -sn.fx, sn.fy, m.pf, sn)
                if gezeichnet[sn.stueck] then komponenten(x + ix * m.off, y + iy * m.off, ix, iy, sn.fx, -sn.fy, m.pf, sn) end
                if sn.gelenk == 'M' then b.symbole[#b.symbole + 1] = { angelenk = true, x = x + ix * m.arm, y = y + iy * m.arm } end
            end
        end
        -- Lasten und Lagerkraefte am Knotenstueck, in x und y zerlegt
        local function zerlegt(x, y, fx, fy, farbe, L, name, eigene, lagerTeil, lastTeil)
            local teile = zerlege(fx, fy)
            for _, c in ipairs(teile) do
                local tag = (lagerTeil and { lager = lagerTeil, achse = c.achse }) or (lastTeil and { last = lastTeil, achse = c.achse }) or nil
                local text = (beschrifte and tag and beschrifte(tag)) or wert(c.betrag)
                if name then text = '$' .. ((#teile == 1) and name or (name .. '_' .. c.achse)) .. ' = ' .. text:sub(2) end
                pfeil(x, y, c.ax, c.ay, L, text, farbe, 0, eigene, tag)   -- Lasten und Lagerkraefte am Punkt
            end
        end
        for _, t in ipairs(d.teile) do
            if not t.frei then
                local tx0, ty0 = P(t.x, t.y)
                local x, y = tx0 * PT, -ty0 * PT
                if t.last then zerlegt(x, y, t.last.fx, -t.last.fy, 'twrot', 18, (t.art == 'resultierende') and 'R' or nil, armeVon[t], nil, t) end
                local lx, ly = 0, 0
                for _, r in ipairs(t.lager or {}) do lx, ly = lx + r.fx, ly - r.fy end
                if math.sqrt(lx * lx + ly * ly) > null then zerlegt(x, y, lx, ly, 'twlager', 16, nil, armeVon[t], t) end
                if t.moment then
                    local ms = symbolischer_modus and K[t.idx] and K[t.idx].last_m_str
                    b.momente[#b.momente + 1] = { x = x, y = y, r = 9, uz = t.moment < 0, farbe = 'twrot',
                                                  text = (hatSymbol(ms) and mathe(ms)) or wert(t.moment) }
                end
                if t.lagerMoment then
                    b.momente[#b.momente + 1] = { x = x, y = y, r = 12, uz = t.lagerMoment < 0, farbe = 'twlager',
                                                  text = (beschrifte and beschrifte({ mVar = t })) or wert(t.lagerMoment), tag = { mVar = t } }
                end
            end
        end
        for _, st in ipairs(d.stuecke) do
            if st.last then
                local lx0, ly0 = P(st.last.x, st.last.y)
                zerlegt(lx0 * PT, -ly0 * PT, st.last.fx, -st.last.fy, 'twrot', 18, 'R')
            end
        end
        for _, mo in ipairs(b.momente) do
            b.fest[#b.fest + 1] = { cx = mo.x, cy = mo.y, hw = mo.r + 1, hh = mo.r + 1 }
            b.fest[#b.fest + 1] = { cx = mo.x, cy = mo.y + mo.r + 6, hw = 10, hh = 4 }
        end
        b.strafe = platziere(b.pfeile, b.strecken, b.fest)
        return b
    end

    -- So klein wie moeglich, ohne dass etwas ueberlappt: Massstab von klein nach gross, je Massstab erst
    -- laengere Arme (Enden der Staebe) versuchen. Die Proportionen des Systems bleiben dabei erhalten.
    -- Mit --einheit bleibt der Massstab fest, dann werden nur die Arme laenger.
    -- pruef(b): optional, nur Bilder, fuer die pruef wahr ist (Praesentation: Schrift gross genug); gibt es
    -- keines, nil. Mit wachsendem Massstab wird die Schrift auf der Folie kleiner, also Abbruch beim ersten
    -- Massstab, der gar nicht mehr passt.
    local massstaebe = {}
    if opt.einheit then massstaebe = { E }
    else
        local e = 0.6
        while e <= 8 do massstaebe[#massstaebe + 1] = math.floor(e * 20 + 0.5) / 20; e = e * 1.15 end
    end
    local best
    for _, Ek in ipairs(massstaebe) do
        local passt = false
        for _, af in ipairs({ 1, 1.25, 1.56, 1.95 }) do
            local b = bauen(Ek, af)
            if not pruef or pruef(b) then
                passt = true
                if not best or b.strafe < best.strafe then best = b end
                if b.strafe == 0 then best = b; break end
            end
        end
        if best and best.strafe == 0 then break end
        if pruef and best and not passt then break end
    end
    if best then best.abb = abb end
    return best
end

-- LaTeX-Code des Bildes. ab(tag): optional, Overlay-Zahl, ab der ein Element sichtbar ist (Beamer);
-- zusatz(w, pk): optional, schreibt am Anfang des Bildes weitere Elemente (Rahmen, Markierungen)
local function seite3Code(b, ab, zusatz)
    local PT = b.PT
    local function pk(x, y) return punkt(x / PT, y / PT) end

    local o = {}
    local function w(t) o[#o + 1] = t end
    local function sichtbar(tag, code)
        local n = ab and ab(tag) or 1
        if n > 1 then w('  \\only<' .. n .. '->{' .. code:gsub('^%s+', '') .. '}') else w(code) end
    end
    w(string.format('\\begin{tragwerk}[einheit=%scm]', zahl(b.E)))
    if b.strafe > 0 then w('  % Hinweis: einzelne Werte liegen noch nah beieinander, ggf. von Hand verschieben') end
    if zusatz then zusatz(w, pk) end
    for _, s in ipairs(b.arme) do w(string.format('  \\draw[tw/stab] (%s) -- (%s);', pk(s[1], s[2]), pk(s[3], s[4]))) end
    for _, pts in ipairs(b.stuecke) do
        local teile = {}
        for _, q in ipairs(pts) do teile[#teile + 1] = '(' .. pk(q.x, q.y) .. ')' end
        w('  \\draw[tw/stab] ' .. table.concat(teile, ' -- ') .. ';')
    end
    -- dezente gestrichelte Faser rechts vom Stabanfang zum Stabende, wie im Systembild (Vorzeichen von Q)
    local function faser(x1, y1, x2, y2)
        if fachwerkModus then return end          -- im Fachwerk gibt es kein Q, also keine Faser
        local dx, dy = x2 - x1, y2 - y1
        local l = math.sqrt(dx * dx + dy * dy)
        if l < 5 then return end
        local nx, ny = dy / l * 2.2, -dx / l * 2.2
        w(string.format('  \\draw[gray, line width=0.35pt, dash pattern=on 2pt off 2pt] (%s) -- (%s);',
            pk(x1 + nx, y1 + ny), pk(x2 + nx, y2 + ny)))
    end
    for _, s in ipairs(b.arme) do
        -- erst ein Stueck vom Knoten weg, dort laufen die Arme zusammen
        local dx, dy = s[3] - s[1], s[4] - s[2]
        local l = math.sqrt(dx * dx + dy * dy)
        if l > 6 then
            local x0, y0 = s[1] + dx / l * 3.5, s[2] + dy / l * 3.5
            if s.aEnde then faser(x0, y0, s[3], s[4]) else faser(s[3], s[4], x0, y0) end
        end
    end
    for _, pts in ipairs(b.stuecke) do
        for k = 2, #pts do faser(pts[k - 1].x, pts[k - 1].y, pts[k].x, pts[k].y) end
    end
    for _, sy in ipairs(b.symbole) do
        if sy.angelenk then
            w(string.format('  \\filldraw[tw/symbol, fill=white] (%s) circle[radius=2.2pt];', pk(sy.x, sy.y)))
        elseif sy.t.art == 'gelenk' then
            w(string.format('  \\Gelenk{%s}', pk(sy.x, sy.y)))
        elseif sy.t.art == 'lager' then
            w(string.format('  \\Lagerkreuz{%s}', pk(sy.x, sy.y)))
            w(string.format('  \\node[font=\\small] at ($(%s)+(%s:9pt)$) {%s};', pk(sy.x, sy.y), zahl(sy.wn), sy.t.name or ''))
        elseif sy.t.art == 'resultierende' then
            w(string.format('  \\fill (%s) circle[radius=1.2pt];', pk(sy.x, sy.y)))
        end
        if sy.t and sy.t.art ~= 'lager' and sy.wn and sy.t.kurz then
            w(string.format('  \\node[font=\\tiny, text=gray] at ($(%s)+(%s:9pt)$) {%s};', pk(sy.x, sy.y), zahl(sy.wn), sy.t.kurz))
        end
    end
    for _, n in ipairs(b.nullen) do sichtbar(n.tag, string.format('  \\Nullkraft[%s]{%s}{%s}', n.farbe, pk(n.x, n.y), zahl(n.w))) end
    for _, mo in ipairs(b.momente) do
        sichtbar(mo.tag, string.format('  \\Moment[farbe=%s, radius=%s%s]{%s}{\\scriptsize $M = %s}', mo.farbe, zahl(mo.r),
            mo.uz and ', uhrzeigersinn' or '', pk(mo.x, mo.y), mo.text:sub(2)))
    end
    for _, a in ipairs(b.pfeile) do
        local pl = a.plan
        local opt2 = (pl.zieh and ', ziehend' or '') .. ((pl.ab > 0) and (', abstand=' .. zahl(pl.ab) .. 'pt') or '')
        sichtbar(a.tag, string.format('  \\Kraft[farbe=%s, laenge=%s%s]{%s}{%s}{}\n  \\node[text=%s, font=\\scriptsize, inner sep=0pt] at (%s) {%s};',
            a.farbe, zahl(a.L), opt2, pk(a.P[1], a.P[2]), zahl(norm360(winkel(a.d[1], a.d[2]))),
            a.farbe, pk(pl.box.cx, pl.box.cy), a.text))
    end
    w('\\end{tragwerk}')
    return table.concat(o, '\n')
end

local function tikzSeite3()
    local d = explosionsMethodeDaten()
    if #d.stuecke == 0 or zustand.kinematisch or not zustand.berechnet then
        return '% Seite 3: System nicht berechnet oder kinematisch' .. (symbolFehler and (' (' .. symbolFehler .. ')') or '')
    end
    -- Im symbolischen Modus stehen an den Pfeilen die Terme aus dem Rechenweg (statisch bestimmte Systeme)
    local beschrifte
    if symbolischer_modus then
        local ok, weg = pcall(rechenweg.erstelle, d)
        if ok and not weg.fehler and not weg.unbestimmt and #weg.abweichungen == 0 then
            beschrifte = function(tag) return rechenweg.beschriftung(weg, tag) end
            seite3Terme = true
        end
    end
    return seite3Code(seite3Bild(d, false, beschrifte))
end

-- ---------------------------------------------------------------- Knotenschnitt (Fachwerk)
-- Der Knotenweg wie auf dem Rechner (Taste L): Lagerkraefte am Gesamtsystem, dann Knoten fuer Knoten, je Seite
-- der Freischnitt mit den Gleichungen und gruen, welche Kraft aus welcher Gleichung folgt. Stabkraefte als Zug
-- (vom Knoten weg) angetragen. --fachwerk=knoten|e3|beides waehlt, was Praesentation und Rechenweg zeigen.
local fwArt = tostring(opt.fachwerk or 'beides')
if fwArt ~= 'knoten' and fwArt ~= 'e3' and fwArt ~= 'beides' then
    io.stderr:write('--fachwerk=' .. fwArt .. ' unbekannt (knoten, e3, beides), nehme beides.\n')
    fwArt = 'beides'
end
-- Rahmen: --rahmen=teile|e3|beides (Teilsysteme wie Taste L, Seite 3 oder beides)
local rahmenArt = tostring(opt.rahmen or 'beides')
if rahmenArt ~= 'teile' and rahmenArt ~= 'e3' and rahmenArt ~= 'beides' then
    io.stderr:write('--rahmen=' .. rahmenArt .. ' unbekannt (teile, e3, beides), nehme beides.\n')
    rahmenArt = 'beides'
end
-- art: 'teile' (Knotenschnitt bzw. Teilsysteme wie Taste L) oder 'e3' (Rechenweg zu Seite 3)
local function wegMit(art)
    local a = fachwerkModus and fwArt or rahmenArt
    if a == 'knoten' then a = 'teile' end
    return a == 'beides' or a == art
end

-- Ergebnis- bzw. Koeffiziententext (CAS) als LaTeX; krumme Zahlen und --dezimal als Dezimalzahl
local function texWert(t)
    t = lgsWeg.schoen(tostring(t or ''))
    local nurZahl = not t:gsub('sqrt', ''):find('%a')
    if nurZahl and (opt.dezimal or t:find('%.') or t:find('%d%d%d%d%d')) then
        local z = lgsWeg.zahl(t)
        if z then return (rechenweg.kurzZahl(z):gsub('%.', '{,}')) end
    end
    return rechenweg.texSym(t)
end
local function texName(n) return (tostring(n):gsub('_(%w+)', '_{%1}')) end

-- Loesungsweg in Seiten aus dem Programm (dasselbe wie auf dem Rechner, Taste L): Knoten im Fachwerk,
-- Teilsysteme im Rahmen; nil, wenn es keinen gibt (z. B. statisch unbestimmt)
local function knotenwegDaten()
    if not zustand.berechnet or zustand.kinematisch then return nil end
    local ok, err = pcall(exportLGSMatrixToTI, true)
    if not ok then io.stderr:write('Knotenweg: ' .. tostring(err) .. '\n'); return nil end
    local erg = lgs_weg_ergebnis
    if not (erg and erg.M and lgs_fw_seiten and #lgs_fw_seiten > 0) then return nil end
    if lgs_fem_warnung then io.stderr:write('Knotenweg: ' .. lgs_fem_warnung .. '\n') end
    return { M = erg.M, seiten = lgs_fw_seiten, werte = erg.werte, zeilen = lgs_weg_zeilen }
end

-- Bezeichnung einer Gleichung: Summe H, Summe V, Momentensumme um ein Lager (Name) bzw. einen Knoten
local function glKopfTex(M, g)
    local name = g.name
    if not name and g.basis then name = tostring(M.namen[g.basis][1] or ''):gsub('^%(%d+%)%s*', '') end
    name = name or ''
    if name:sub(1, #'→') == '→' then return '\\sum H' end
    if name:sub(1, #'↑') == '↑' then return '\\sum V' end
    local p = name:match('^ΣM P(%d+)')
    if p then
        local i = tonumber(p)
        local n = (K[i] and istLager(K[i])) and getSuppLetter(i) or ('K' .. i)
        return '\\circlearrowleft\\sum M^{(' .. n .. ')}'
    end
    if name:find('^ΣM S') then return '\\circlearrowleft\\sum M^{(S)}' end
    local q = name:match('^ΣF quer zu ([%w_]+)')
    if q then return '\\sum F_{\\perp ' .. texName(q) .. '}' end
    return '\\text{' .. name .. '}'
end

-- Gleichung als LaTeX: Summe Koeffizient * Unbekannte = rechte Seite (wie im LGS)
local function glTex(M, g)
    local teile = {}
    for _, v in ipairs(g.vars) do
        local c = lgsWeg.schoen(lgsWeg.teilText(M, g, v))
        if c ~= '0' then
            local n = texName(M.namen_x[v])
            if c == '1' then teile[#teile + 1] = '+' .. n
            elseif c == '-1' then teile[#teile + 1] = '-' .. n
            else
                local ct = texWert(c)
                if ct:sub(2):find('[%+%-]') then ct = '+\\left(' .. ct .. '\\right)'
                elseif ct:sub(1, 1) ~= '-' then ct = '+' .. ct end
                teile[#teile + 1] = ct .. '\\,' .. n
            end
        end
    end
    local l = table.concat(teile, ' '):gsub('^%+', '')
    if l == '' then l = '0' end
    return l .. ' = ' .. texWert(lgsWeg.teilText(M, g, nil))
end

-- Ergebniszeile des Weges ("(2) mit (1): S_3 = 3*sqrt(5)/2 kN") als LaTeX
local function ergTex(z)
    local nr, name, expr = tostring(z):match('^(.-):%s*([%w_]+) = (.-)%s*$')
    if not nr then return '\\text{' .. tostring(z) .. '}' end
    expr = expr:gsub('%s*kNm?$', '')
    return '\\text{\\scriptsize ' .. nr .. '}\\;\\Rightarrow\\; ' .. texName(name) .. ' = ' .. texWert(expr)
end

-- Farbe und Text einer Unbekannten im Bild: bekannt schwarz mit Wert, auf dieser Seite bestimmt blau
local function fwBeschriftung(d, seite, v, sonst)
    local n = texName(d.M.namen_x[v])
    if seite.vorher[v] and d.werte[v] then return 'black', '$' .. n .. ' = ' .. texWert(d.werte[v]) .. '$' end
    if seite.neu[v] then return 'twblau', '$' .. n .. '$' end
    return sonst, '$' .. n .. '$'
end

-- Knotenlast als Text (symbolisch mit Namen)
local function lastText(k, achse, f)
    local roh = (k.last_w or 0) == 0
    local t = roh and ((achse == 'x') and k.last_x_str or k.last_y_str) or nil
    if symbolischer_modus and hatSymbol(t) then return mathe(t) end
    return wert(f)
end

-- Freischnitt eines Knotens als tikzpicture (Koordinaten in cm, Knoten im Ursprung)
local function knotenBildTex(d, seite, kp)
    local o = {}
    local function w(s) o[#o + 1] = s end
    w('\\begin{tikzpicture}[x=1cm, y=1cm, line join=miter]')
    local staebe, lager = {}, {}
    for v, u in pairs(d.M.unbekannte) do
        for _, e in ipairs(u.eintraege) do
            if e.koerper == kp then
                local t = { v = v, w = winkel(e.fx, -e.fy) }
                if u.quelle and u.quelle.komp == 'S' then staebe[#staebe + 1] = t else lager[#lager + 1] = t end
            end
        end
    end
    table.sort(staebe, function(a, b) return a.v < b.v end)
    table.sort(lager, function(a, b) return a.v < b.v end)
    for _, s in ipairs(staebe) do
        w(string.format('  \\draw[tw/stab] (0,0) -- (%s:0.75);', zahl(s.w)))
        local f, t = fwBeschriftung(d, seite, s.v, 'gray')
        w(string.format('  \\Kraft[farbe=%s, laenge=24, ziehend, abstand=24pt]{0,0}{%s}{%s}', f, zahl(s.w), t))
    end
    for _, l in ipairs(lager) do
        local f, t = fwBeschriftung(d, seite, l.v, 'twlager')
        w(string.format('  \\Kraft[farbe=%s, laenge=24, abstand=4pt]{0,0}{%s}{%s}', f, zahl(l.w), t))
    end
    local k = K[kp.knoten]
    if k then
        local fx, fy = lgsWeg.knotenlast(k)
        for _, c in ipairs({ { fx, 'x', fx > 0 and 0 or 180 }, { fy, 'y', fy > 0 and -90 or 90 } }) do
            if math.abs(c[1]) > 1e-12 then
                w(string.format('  \\Kraft[farbe=twrot, laenge=24, abstand=4pt]{0,0}{%s}{%s}', zahl(c[3]), lastText(k, c[2], math.abs(c[1]))))
            end
        end
    end
    w('  \\filldraw[tw/symbol, fill=white] (0,0) circle[radius=2.4pt];')
    -- Name des Knotens in die freieste Richtung (Staebe, Lager und Lasten belegen ihre Richtungen)
    local belegt = {}
    for _, s in ipairs(staebe) do belegt[#belegt + 1] = { w = s.w } end
    for _, l in ipairs(lager) do belegt[#belegt + 1] = { w = l.w + 180 } end
    if k then
        local fx, fy = lgsWeg.knotenlast(k)
        if math.abs(fx) > 1e-12 then belegt[#belegt + 1] = { w = (fx > 0) and 180 or 0 } end
        if math.abs(fy) > 1e-12 then belegt[#belegt + 1] = { w = (fy > 0) and 90 or -90 } end
    end
    local wn = freieRichtung(belegt, { 45, 135, -45, -135, 90, -90, 0, 180 })
    w(string.format('  \\node[font=\\scriptsize, text=gray] at (%s:0.32) {%s};', zahl(wn), kp.kurz or ''))
    w('\\end{tikzpicture}')
    return table.concat(o, '\n')
end

-- Gesamtsystem als tikzpicture: Staebe, Lasten, Lagerkraefte mit Namen, Bezugspunkte der Momentensummen
local function gesamtBildTex(d, seite)
    local E = math.max(0.5, math.min(1.6, 5.0 / breite, 3.6 / math.max(hoehe, 0.2 * breite)))
    local function p(k) return punkt(k.x * E, -k.y * E) end
    local o = {}
    local function w(s) o[#o + 1] = s end
    w('\\begin{tikzpicture}[x=1cm, y=1cm, line join=miter]')
    for _, s in ipairs(S) do
        if not s.is_cut and K[s.k1] and K[s.k2] and s.k1 ~= s.k2 then
            w(string.format('  \\draw[tw/stab] (%s) -- (%s);', p(K[s.k1]), p(K[s.k2])))
        end
    end
    for i, k in ipairs(K) do
        w(string.format('  \\filldraw[tw/symbol, fill=white] (%s) circle[radius=1.8pt];', p(k)))
        if seite.punkte and seite.punkte[i] then
            w(string.format('  \\draw[twblau, line width=0.8pt] (%s) circle[radius=4.5pt];', p(k)))
        end
        local fx, fy = lgsWeg.knotenlast(k)
        for _, c in ipairs({ { fx, 'x', fx > 0 and 0 or 180 }, { fy, 'y', fy > 0 and -90 or 90 } }) do
            if math.abs(c[1]) > 1e-12 then
                w(string.format('  \\Kraft[farbe=twrot, laenge=20, abstand=2.5pt]{%s}{%s}{%s}', p(k), zahl(c[3]), lastText(k, c[2], math.abs(c[1]))))
            end
        end
    end
    for v, u in pairs(d.M.unbekannte) do
        local q, e = u.quelle, u.eintraege[1]
        if q and q.knoten and not q.stab and q.komp ~= 'S' and K[q.knoten] and e then
            local f, t = fwBeschriftung(d, seite, v, 'twlager')
            w(string.format('  \\Kraft[farbe=%s, laenge=20, abstand=2.5pt]{%s}{%s}{%s}', f, p(K[q.knoten]), zahl(winkel(e.fx, -e.fy)), t))
        end
    end
    for i, k in ipairs(K) do
        if istLager(k) then
            w(string.format('  \\node[font=\\scriptsize, text=gray, anchor=north west] at ($(%s)+(2pt,-2pt)$) {%s};', p(k), getSuppLetter(i)))
        end
    end
    w('\\end{tikzpicture}')
    return table.concat(o, '\n')
end

-- Freischnitt einer Gruppe im Rahmen (Teilsystem, zusammengefasste Teilsysteme, Gesamtsystem) als tragwerk-Bild:
-- Staebe, Gelenke, Lasten wie auf Seite 2 (Streckenlasten als Resultierende, in x und y zerlegt) und die
-- Unbekannten am Rand der Gruppe in ihrer positiven Richtung wie auf Seite 2. Innere Gelenkkraefte (beide Seiten
-- in der Gruppe) heben sich auf und fehlen. Bezugspunkte der Momentensummen als blauer Ring.
local function gruppenBildTex(d, seite)
    local M = d.M
    local idx, drin = {}, {}
    for i, kp in ipairs(M.koerper) do idx[kp] = i end
    for _, i in ipairs(seite.gruppe or {}) do drin[i] = true end
    local ganz = #(seite.gruppe or {}) == #M.koerper
    local ts = glob_ts_scheibe or {}
    local stabDrin, liste = {}, {}
    local xa, xe, ya, ye = math.huge, -math.huge, math.huge, -math.huge
    local function rein(x, y) xa, xe, ya, ye = math.min(xa, x), math.max(xe, x), math.min(ya, y), math.max(ye, y) end
    for i, s in ipairs(S) do
        if not s.is_cut and K[s.k1] and K[s.k2] and s.k1 ~= s.k2 and (ganz or (ts[i] and drin[ts[i]])) then
            stabDrin[i] = true
            liste[#liste + 1] = i
            rein(tk(K[s.k1])); rein(tk(K[s.k2]))
            local g = ((s.bogen_r or 0) ~= 0) and bogenGeometrie(s) or nil
            if g then for k = 0, g.n do rein(g.pts[k].x, -g.pts[k].y) end end
        end
    end
    local bolzen = {}
    for _, i in ipairs(seite.gruppe or {}) do
        local kp = M.koerper[i]
        if kp and kp.bolzen then bolzen[#bolzen + 1] = kp; rein(kp.px, -kp.py) end
    end
    if xa == math.huge then return nil end
    local bx, by = math.max(xe - xa, 1e-6), math.max(ye - ya, 1e-6)
    local E = math.max(0.4, math.min(2.2, 4.4 / bx, 4.0 / math.max(by, 0.25 * bx)))
    if opt.einheit then E = tonumber((tostring(opt.einheit):gsub('cm', ''))) or E end
    E = math.floor(E * 20 + 0.5) / 20
    local PT = E * 28.4527
    -- Staebe als Strecken (pt)
    local strecken, pfeile, momente, fest, segVon = {}, {}, {}, {}, {}
    for _, i in ipairs(liste) do
        local s = S[i]
        segVon[i] = {}
        local g = ((s.bogen_r or 0) ~= 0) and bogenGeometrie(s) or nil
        if g then
            for k = 1, g.n do
                strecken[#strecken + 1] = { g.pts[k - 1].x * PT, -g.pts[k - 1].y * PT, g.pts[k].x * PT, -g.pts[k].y * PT }
                table.insert(segVon[i], strecken[#strecken])
            end
        else
            local x1, y1 = tk(K[s.k1])
            local x2, y2 = tk(K[s.k2])
            strecken[#strecken + 1] = { x1 * PT, y1 * PT, x2 * PT, y2 * PT }
            table.insert(segVon[i], strecken[#strecken])
        end
    end
    -- Lasten der Gruppe (Knotenlasten am Teilsystem von lastStabKnoten, wie im LGS)
    local nr = 0
    local kraefte, lastM = lastenSeite2(function() return 0, 0 end, function(st) return st and stabDrin[st] end)
    for _, k in ipairs(kraefte) do
        nr = nr + 1
        local eigene = {}
        for _, si in ipairs(k.staebe or {}) do for _, sg in ipairs(segVon[si] or {}) do eigene[sg] = true end end
        pfeile[#pfeile + 1] = { nr = nr, P = { k.x * PT, k.y * PT }, d = { k.ax, k.ay }, L = 15, text = k.text,
                                farbe = 'twrot', maxStufe = 0, eigene = eigene, quer = true }
    end
    for _, m in ipairs(lastM) do
        m.farbe, m.r = 'twrot', 10
        momente[#momente + 1] = m
    end
    -- Unbekannte am Rand der Gruppe: Lager orange, Gelenkkraefte gruen, bekannt schwarz mit Wert, neu blau
    local vars = {}
    for v in pairs(M.unbekannte) do vars[#vars + 1] = v end
    table.sort(vars)
    for _, v in ipairs(vars) do
        local u = M.unbekannte[v]
        local innen = #u.eintraege >= 2
        for _, e in ipairs(u.eintraege) do if not drin[idx[e.koerper]] then innen = false end end
        if not innen then
            local q = u.quelle or {}
            local f, t = fwBeschriftung(d, seite, v, (q.knoten and not q.stab) and 'twlager' or 'twgruen')
            for _, e in ipairs(u.eintraege) do
                if drin[idx[e.koerper]] then
                    if math.abs(e.fx) + math.abs(e.fy) > 1e-12 then
                        nr = nr + 1
                        pfeile[#pfeile + 1] = { nr = nr, P = { e.x * PT, -e.y * PT }, d = { e.fx, -e.fy }, L = 13, text = t, farbe = f, quer = true }
                    elseif math.abs(e.m or 0) > 1e-12 then
                        momente[#momente + 1] = { x = e.x, y = -e.y, uz = e.m < 0, text = t, farbe = f, r = 9 }
                    end
                end
            end
        end
    end
    -- Momente und Bezugspunkte sind feste Hindernisse
    for _, m in ipairs(momente) do
        local hw, hh = textMass(m.text)
        fest[#fest + 1] = { cx = m.x * PT, cy = m.y * PT, hw = m.r + 1, hh = m.r + 1 }
        fest[#fest + 1] = { cx = m.x * PT, cy = m.y * PT + m.r + 2 + hh / 2, hw = hw / 2, hh = hh / 2 }
    end
    local ringe = {}
    for _, q in ipairs(seite.punktListe or {}) do
        ringe[#ringe + 1] = { x = q.x, y = -q.y }
        fest[#fest + 1] = { cx = q.x * PT, cy = -q.y * PT, hw = 5, hh = 5, nurText = true }   -- Pfeile duerfen den Punkt beruehren
    end
    platziere(pfeile, strecken, fest)
    local o = {}
    local function w(t) o[#o + 1] = t end
    w(string.format('\\begin{tragwerk}[einheit=%scm]', zahl(E)))
    for _, i in ipairs(liste) do
        local s = S[i]
        local A, B = punkt(tk(K[s.k1])), punkt(tk(K[s.k2]))
        if (s.bogen_r or 0) ~= 0 then w(string.format('  \\Bogen[faser=rechts]{%s}{%s}{%s}', A, B, zahl(s.bogen_r)))
        elseif stabBiegesteif(s) then w(string.format('  \\StarrerStab{%s}{%s}', A, B))
        else w(string.format('  \\Stab{%s}{%s}', A, B)) end
    end
    -- Gelenke an den Staeben der Gruppe
    for j, k in ipairs(K) do
        local rs = {}
        for _, r in ipairs(richtungen(j)) do if stabDrin[r.stab] then rs[#rs + 1] = r end end
        if #rs > 0 then
            local P = punkt(tk(k))
            if k.gelenk then w(string.format('  \\Gelenk{%s}', P))
            else
                for _, r in ipairs(rs) do
                    if r.gelenk then
                        local cmd = ({ M = 'Angelenk', N = 'NGelenk', Q = 'QGelenk' })[r.gelenk]
                        w(string.format('  \\%s[%s]{%s}', cmd, zahl(norm360(r.w)), P))
                    end
                end
            end
        end
    end
    for _, kp in ipairs(bolzen) do w(string.format('  \\Gelenk{%s}', punkt(kp.px, -kp.py))) end
    for _, m in ipairs(momente) do
        w(string.format('  \\Moment[farbe=%s, radius=%s%s]{%s}{%s}', m.farbe, zahl(m.r), m.uz and ', uhrzeigersinn' or '',
            punkt(m.x, m.y), m.text))
    end
    for _, a in ipairs(pfeile) do
        local pl = a.plan
        local opt2 = (pl.zieh and ', ziehend' or '') .. ((pl.ab > 0) and (', abstand=' .. zahl(pl.ab) .. 'pt') or '')
        local P = pl.P or a.P
        w(string.format('  \\Kraft[farbe=%s, laenge=%s%s]{%s}{%s}{}', a.farbe, zahl(a.L), opt2, punkt(P[1] / PT, P[2] / PT),
            zahl(norm360(winkel(a.d[1], a.d[2])))))
        w(string.format('  \\node[text=%s, inner sep=0pt] at (%s) {%s};', a.farbe, punkt(pl.box.cx / PT, pl.box.cy / PT), a.text))
    end
    for _, q in ipairs(ringe) do
        local pq = punkt(q.x, q.y)
        w(string.format('  \\draw[twblau, line width=0.8pt] (%s) circle[radius=3.5pt];\\fill[twblau] (%s) circle[radius=0.9pt];', pq, pq))
    end
    w('\\end{tragwerk}')
    return table.concat(o, '\n')
end

-- Ueberschrift einer Seite
local function seitenTitel(d, seite)
    local g = seite.gruppe or seite.gruppen[1] or {}
    if #g == #d.M.koerper and #g > 1 then return 'Gesamtsystem', 'ges' end
    if not d.M.fachwerk then
        local kp = (#g == 1) and d.M.koerper[g[1]]
        if kp and kp.bolzen then return 'Gelenkbolzen ' .. kp.kurz, 'ts' end
        return ((#g > 1) and 'Teilsysteme ' or 'Teilsystem ') .. lgsWeg.gruppenName(d.M, g), 'ts'
    end
    local namen = {}
    for _, gr in ipairs(seite.gruppen) do
        local kp = (#gr == 1) and d.M.koerper[gr[1]]
        if kp and kp.knoten then
            local t = 'Knoten ' .. kp.kurz
            if K[kp.knoten] and istLager(K[kp.knoten]) then t = t .. ' (Lager ' .. getSuppLetter(kp.knoten) .. ')' end
            namen[#namen + 1] = t
        end
    end
    return table.concat(namen, ', '), 'knoten'
end

-- Bilder einer Seite (Fachwerk: Gesamtsystem oder Knoten, Rahmen: Freischnitt der Gruppe)
local function seitenBilder(d, seite)
    local bilder = {}
    if not d.M.fachwerk then
        local b = gruppenBildTex(d, seite)
        if b then bilder[1] = b end
        return bilder
    end
    for _, gr in ipairs(seite.gruppen) do
        if #gr == #d.M.koerper and #gr > 1 then bilder[#bilder + 1] = gesamtBildTex(d, seite)
        elseif #gr == 1 and d.M.koerper[gr[1]] then bilder[#bilder + 1] = knotenBildTex(d, seite, d.M.koerper[gr[1]]) end
    end
    return bilder
end

-- Zeilen einer Seite: { tex, art = 'gl'|'erg'|'alt'|'info' }. alt: Gleichung einer frueheren Seite, die hier
-- ausgewertet wird (grau wiederholt, mit Nummer und Seite)
local function glZeile(d, g, nr, zusatz)
    return '\\text{\\scriptsize (' .. nr .. ')' .. (zusatz or '') .. '}\\; ' .. glKopfTex(d.M, g) .. ':\\; ' .. glTex(d.M, g)
end
local function seitenZeilen(d, seite)
    local z = {}
    for _, it in ipairs(seite.items or {}) do
        if it.art == 'gl' then z[#z + 1] = { art = 'gl', tex = glZeile(d, it.g, it.nr) }
        elseif it.art == 'erg' then z[#z + 1] = { art = 'erg', tex = ergTex(it.text) }
        elseif it.art == 'verweis' then
            for _, r in ipairs(it.refs or {}) do z[#z + 1] = { art = 'alt', tex = glZeile(d, r.g, r.nr, ' von Seite ' .. r.seite) } end
        elseif it.art == 'spaeter' then z[#z + 1] = { art = 'info', tex = tostring(it.text) }
        elseif it.art == 'info' then z[#z + 1] = { art = 'info', tex = 'Alle Auflagerkräfte bestimmt.' } end
    end
    return z
end

-- Stabkraefte am Ende: Wert und Zug bzw. Druck
local function stabkraftZeilen(d)
    local z = {}
    local liste = {}
    for v, u in pairs(d.M.unbekannte) do
        if u.quelle and u.quelle.komp == 'S' and d.werte[v] then liste[#liste + 1] = { v = v, stab = u.quelle.stab } end
    end
    table.sort(liste, function(a, b) return a.stab < b.stab end)
    for _, e in ipairs(liste) do
        local zahlwert = lgsWeg.zahl(d.werte[e.v]) or 0
        local art = (math.abs(zahlwert) < 1e-9) and 'Nullstab' or ((zahlwert > 0) and 'Zug' or 'Druck')
        z[#z + 1] = '$' .. texName(d.M.namen_x[e.v]) .. ' = ' .. texWert(d.werte[e.v]) .. '$ (' .. art .. ')'
    end
    return z
end

-- Folien des Knotenwegs (je Seite eine; Gleichungen und Ergebnisse nacheinander aufgedeckt)
local function knotenFolien(d, nr)
    local o = {}
    local function w(s) o[#o + 1] = s end
    local n = #d.seiten
    for i, seite in ipairs(d.seiten) do
        local titel = seitenTitel(d, seite)
        w('\\begin{frame}[plain,c]')
        w('\\begin{minipage}[c]{6.3cm}\\centering')
        local art = select(2, seitenTitel(d, seite))
        for _, b in ipairs(seitenBilder(d, seite)) do
            -- Knoten in festem Massstab (gleich grosse Schrift auf allen Folien), das Gesamtsystem im Fachwerk
            -- eingepasst; Teilsysteme im Rahmen nur verkleinert, wenn sie nicht passen
            if not d.M.fachwerk then w('\\twHoechstens{6.1cm}{6.5cm}{%')
            elseif art == 'ges' then w('\\twEinpassen{6.1cm}{6.5cm}{%')
            else w('\\scalebox{' .. ((#seite.gruppen > 1) and '0.8' or '1.15') .. '}{%') end
            w(b)
            w('}\\par\\medskip')
        end
        w('\\end{minipage}%')
        w('\\hfill')
        w('\\begin{minipage}[c]{9.0cm}\\raggedright')
        w(string.format('{\\small %s%s, Seite %d von %d}\\\\[1pt]', d.M.fachwerk and 'Knotenschnitt' or 'Lösungsweg',
            nr and (' System ' .. nr) or '', i, n))
        w('\\textbf{' .. titel .. '}\\\\[6pt]')
        local zeilen = seitenZeilen(d, seite)
        for k, zl in ipairs(zeilen) do
            local inhalt
            if zl.art == 'gl' then inhalt = '$' .. zl.tex .. '$'
            elseif zl.art == 'erg' then inhalt = '{\\color{twh}$' .. zl.tex .. '$}'
            elseif zl.art == 'alt' then inhalt = '{\\color{gray}$' .. zl.tex .. '$}'
            else inhalt = '{\\small\\itshape ' .. zl.tex .. '}' end
            local naechste = zeilen[k + 1]
            w(string.format('\\uncover<%d->{%s}\\\\[%s]', k, inhalt, ((zl.art == 'gl' or zl.art == 'alt') and naechste and naechste.art == zl.art) and '2pt' or '6pt'))
        end
        w('\\par\\vspace{6pt}{\\scriptsize ' .. (d.M.fachwerk and 'Stabkräfte als Zug angetragen (vom Knoten weg).'
            or 'Kräfte in ihrer positiven Richtung wie auf Seite 2, Gelenkkräfte grün, Lagerkräfte orange.')
            .. ' Blau: auf dieser Seite bestimmt, schwarz: schon bekannt.}')
        w('\\end{minipage}')
        w('\\end{frame}')
    end
    return table.concat(o, '\n')
end

-- Knotenweg als LaTeX-Liste (--seiten=weg)
local function knotenListe(d)
    local o = { d.M.fachwerk
        and '\\paragraph{Knotenschnitt} Lagerkräfte am Gesamtsystem, dann Knoten für Knoten. Stabkräfte als Zug angetragen (vom Knoten weg).'
        or '\\paragraph{Lösungsweg} Je Teilsystem die Gleichungen, die der Weg braucht, fortlaufend nummeriert. Gleichungen, die erst später auswertbar sind, werden dort mit Nummer und Seite wieder aufgegriffen.',
        '\\begin{enumerate}' }
    for _, seite in ipairs(d.seiten) do
        o[#o + 1] = '  \\item \\textbf{' .. seitenTitel(d, seite) .. '}\\par\\smallskip'
        for _, b in ipairs(seitenBilder(d, seite)) do o[#o + 1] = '    \\scalebox{0.8}{' .. b .. '}\\par\\smallskip' end
        for _, zl in ipairs(seitenZeilen(d, seite)) do
            if zl.art == 'info' then o[#o + 1] = '    \\textit{' .. zl.tex .. '}\\\\'
            elseif zl.art == 'alt' then o[#o + 1] = '    {\\color{gray}$' .. zl.tex .. '$}\\\\'
            else o[#o + 1] = '    $' .. zl.tex .. '$\\\\' end
        end
    end
    o[#o + 1] = '\\end{enumerate}'
    local sk = stabkraftZeilen(d)
    if #sk > 0 then o[#o + 1] = '\\paragraph{Stabkräfte} ' .. table.concat(sk, ',\\quad ') end
    return table.concat(o, '\n')
end

-- ---------------------------------------------------------------- Rechenweg zu Seite 3
local wegOpts = { dezimal = opt.dezimal and true or false }

-- Freischnitt des Teilsystems zu Schritt i als kleines Bild. maxB, maxH: Groesse in cm. Nutzt eine tikzpicture
-- ohne die Umgebung tragwerk, damit es auch in einer Standalone-Seite stehen kann. Liefert LaTeX oder nil.
local function freischnittCode(weg, i, maxB, maxH)
    local fs = rechenweg.freischnitt(weg, i)
    if not fs then return nil end
    local function bauen(E)
        local PT = E * 28.4527
        local b = { E = E, PT = PT, strecken = {}, pfeile = {}, fest = {}, labels = {}, nullen = {} }
        for _, q in ipairs(fs.segmente) do
            for k = 2, #q do
                b.strecken[#b.strecken + 1] = { q[k - 1].x * PT, q[k - 1].y * PT, q[k].x * PT, q[k].y * PT }
            end
        end
        for _, kn in ipairs(fs.knoten) do
            local x, y = kn.x * PT, kn.y * PT
            if kn.gelenk then b.fest[#b.fest + 1] = { cx = x, cy = y, hw = 2, hh = 2 } end
        end
        local function amPunkt(x, y)
            local set = {}
            for _, st in ipairs(b.strecken) do if pktSeg(x, y, st) < 0.5 then set[st] = true end end
            return set
        end
        for nr, e in ipairs(fs.pfeile) do
            local x, y = e.x * PT, e.y * PT
            b.pfeile[nr] = { nr = nr, P = { x, y }, d = { e.dx, e.dy }, L = 13, text = e.text, farbe = e.farbe, skala = 0.7,
                             maxStufe = 0, eigene = amPunkt(x, y), neu = e.neu }
        end
        for _, e in ipairs(fs.nullen) do
            local x, y = e.x * PT, e.y * PT
            -- Strich auf der freien Seite der Achse
            local w1 = winkel(e.dx, e.dy)
            local rs = {}
            for _, st in ipairs(b.strecken) do
                if math.abs(st[1] - x) + math.abs(st[2] - y) < 0.5 then rs[#rs + 1] = { w = winkel(st[3] - st[1], st[4] - st[2]) }
                elseif math.abs(st[3] - x) + math.abs(st[4] - y) < 0.5 then rs[#rs + 1] = { w = winkel(st[1] - st[3], st[2] - st[4]) } end
            end
            local w = freieRichtung(rs, { w1, w1 + 180 })
            b.nullen[#b.nullen + 1] = { x = x, y = y, w = norm360(w), farbe = e.farbe }
            b.fest[#b.fest + 1] = { cx = x + 7 * math.cos(math.rad(w)), cy = y + 7 * math.sin(math.rad(w)), hw = 5, hh = 5 }
        end
        for _, mo in ipairs(fs.momente) do
            b.fest[#b.fest + 1] = { cx = mo.x * PT, cy = mo.y * PT, hw = 10, hh = 10 }
            b.fest[#b.fest + 1] = { cx = mo.x * PT, cy = mo.y * PT + 15, hw = 11, hh = 5 }
        end
        if fs.punkt and fs.punkt.schnitt then b.fest[#b.fest + 1] = { cx = fs.punkt.x * PT, cy = fs.punkt.y * PT, hw = 5, hh = 5 } end
        b.strafe = platziere(b.pfeile, b.strecken, b.fest)
        -- Namen der Knoten zuletzt, an die freieste Stelle rund um den Knoten
        local gesetzt = {}
        for _, kn in ipairs(fs.knoten) do
            local x, y = kn.x * PT, kn.y * PT
            local wahl, wenig
            for _, wn in ipairs({ -135, -45, 135, 45, 180, 0, -90, 90 }) do
                local box = { cx = x + 10 * math.cos(math.rad(wn)), cy = y + 10 * math.sin(math.rad(wn)), hw = 6, hh = 4 }
                local st = 0
                for _, s in ipairs(b.strecken) do if boxSegDist(box, s) < 0.5 then st = st + 2 end end
                for _, a in ipairs(b.pfeile) do
                    if boxBox(box, a.plan.box, 0.5) then st = st + 3 end
                    if boxSegDist(box, a.plan.schaft) < 0.5 then st = st + 3 end
                end
                for _, f in ipairs(b.fest) do if boxBox(box, f, 0.5) then st = st + 1 end end
                for _, g in ipairs(gesetzt) do if boxBox(box, g, 0.5) then st = st + 3 end end
                if not wenig or st < wenig then wahl, wenig = box, st end
            end
            gesetzt[#gesetzt + 1] = wahl
            b.labels[#b.labels + 1] = { x = wahl.cx, y = wahl.cy, text = kn.name, kn = kn, px = x, py = y }
        end
        return b
    end
    -- Massstab: das Teilsystem soll den Platz gut fuellen (nicht nur so klein wie ohne Ueberlappung moeglich)
    local wx0, wx1, wy0, wy1 = math.huge, -math.huge, math.huge, -math.huge
    for _, q in ipairs(fs.segmente) do
        for _, pq in ipairs(q) do wx0, wx1, wy0, wy1 = math.min(wx0, pq.x), math.max(wx1, pq.x), math.min(wy0, pq.y), math.max(wy1, pq.y) end
    end
    local eStart = 0.35
    if wx1 > wx0 or wy1 > wy0 then
        eStart = 0.62 * math.min(maxB / math.max(wx1 - wx0, 1e-6), maxH / math.max(wy1 - wy0, 1e-6))
        eStart = math.max(0.35, math.min(6, eStart))
    end
    local best
    local e = eStart
    while e <= 6 do
        local b = bauen(math.floor(e * 20 + 0.5) / 20)
        if not best or b.strafe < best.strafe then best = b end
        if b.strafe == 0 then best = b; break end
        e = e * 1.15
    end
    local b = best
    local PT = b.PT
    local function pk(x, y) return punkt(x / PT, y / PT) end
    local o = {}
    local function w(s) o[#o + 1] = s end
    -- Ausdehnung fuer den Massstab auf der Folie
    local xa, xe, ya, ye = math.huge, -math.huge, math.huge, -math.huge
    local function rein(x, y) xa, xe, ya, ye = math.min(xa, x), math.max(xe, x), math.min(ya, y), math.max(ye, y) end
    for _, st in ipairs(b.strecken) do rein(st[1], st[2]); rein(st[3], st[4]) end
    for _, a in ipairs(b.pfeile) do
        local bx = a.plan.box
        rein(bx.cx - bx.hw, bx.cy - bx.hh); rein(bx.cx + bx.hw, bx.cy + bx.hh)
        if a.plan.voll then rein(a.plan.voll[1], a.plan.voll[2]); rein(a.plan.voll[3], a.plan.voll[4]) end
    end
    for _, f in ipairs(b.fest) do rein(f.cx - f.hw, f.cy - f.hh); rein(f.cx + f.hw, f.cy + f.hh) end
    for _, l in ipairs(b.labels) do rein(l.x - 6, l.y - 4); rein(l.x + 6, l.y + 4) end
    if fs.punkt then rein(fs.punkt.x * PT - 6, fs.punkt.y * PT - 6); rein(fs.punkt.x * PT + 6, fs.punkt.y * PT + 6) end
    local bcm, hcm = (xe - xa + 4) / 28.4527, (ye - ya + 4) / 28.4527
    local f = math.min(1.1, maxB / math.max(bcm, 0.1), maxH / math.max(hcm, 0.1))
    w(string.format('\\scalebox{%s}{\\begin{tikzpicture}[x=%scm, y=%scm, line join=miter]', zahl(math.floor(f * 1000) / 1000), zahl(b.E), zahl(b.E)))
    for _, a in ipairs(b.pfeile) do
        if a.neu then
            local bx = a.plan.box
            w(string.format('  \\fill[twneu, rounded corners=1pt] (%s) rectangle (%s);', pk(bx.cx - bx.hw - 1, bx.cy - bx.hh - 1), pk(bx.cx + bx.hw + 1, bx.cy + bx.hh + 1)))
        end
    end
    for _, q in ipairs(fs.segmente) do
        local teile = {}
        for _, p in ipairs(q) do teile[#teile + 1] = '(' .. pk(p.x * PT, p.y * PT) .. ')' end
        w('  \\draw[tw/stab] ' .. table.concat(teile, ' -- ') .. ';')
        -- duenne gestrichelte Faser rechts vom Stabanfang zum Stabende (wie im Systembild), nicht im Fachwerk
        for k = 2, fachwerkModus and 1 or #q do
            local A, B = pk(q[k - 1].x * PT, q[k - 1].y * PT), pk(q[k].x * PT, q[k].y * PT)
            w(string.format('  \\draw[line width=0.35pt, dash pattern=on 1.8pt off 1.8pt] ($(%s)!1.7pt!-90:(%s)$) -- ($(%s)!1.7pt!90:(%s)$);', A, B, B, A))
        end
    end
    for _, p in ipairs(fs.punkte) do w(string.format('  \\fill (%s) circle[radius=1.2pt];', pk(p.x * PT, p.y * PT))) end
    for _, l in ipairs(b.labels) do
        if l.kn.lager then w(string.format('  \\Lagerkreuz{%s}', pk(l.px, l.py))) end
        if l.kn.gelenk then w(string.format('  \\filldraw[tw/symbol, fill=white] (%s) circle[radius=2pt];', pk(l.px, l.py))) end
        w(string.format('  \\node[font=\\tiny, text=gray] at (%s) {%s};', pk(l.x, l.y), l.text))
    end
    for _, n in ipairs(b.nullen) do w(string.format('  \\Nullkraft[%s]{%s}{%s}', n.farbe, pk(n.x, n.y), zahl(n.w))) end
    for _, mo in ipairs(fs.momente) do
        w(string.format('  \\Moment[farbe=%s, radius=9%s]{%s}{\\scriptsize $%s$}', mo.farbe, mo.uz and ', uhrzeigersinn' or '', pk(mo.x * PT, mo.y * PT), mo.text))
    end
    for _, a in ipairs(b.pfeile) do
        local pl = a.plan
        local opt2 = (pl.zieh and ', ziehend' or '') .. ((pl.ab > 0) and (', abstand=' .. zahl(pl.ab) .. 'pt') or '')
        w(string.format('  \\Kraft[farbe=%s, laenge=%s%s]{%s}{%s}{}', a.farbe, zahl(a.L), opt2, pk(a.P[1], a.P[2]), zahl(norm360(winkel(a.d[1], a.d[2])))))
        w(string.format('  \\node[text=%s, font=\\scriptsize, inner sep=0pt] at (%s) {%s};', a.farbe, pk(pl.box.cx, pl.box.cy), a.text))
    end
    if fs.punkt then
        local pp = pk(fs.punkt.x * PT, fs.punkt.y * PT)
        w(string.format('  \\draw[twblau, line width=0.8pt] (%s) circle[radius=3.5pt];\\fill[twblau] (%s) circle[radius=0.9pt];', pp, pp))
        -- Bezugspunkt ausserhalb des Teilsystems: mit Namen, damit man ihn im Bild wiederfindet
        if fs.punktName then
            w(string.format('  \\node[text=twblau, font=\\tiny, anchor=south west, inner sep=1pt] at ($(%s)+(2.5pt,2.5pt)$) {%s};', pp, fs.punktName))
        end
    end
    w('\\end{tikzpicture}}')
    return table.concat(o, '\n'), f
end

local function tikzWegText()
    local weg = rechenweg.erstelle(nil, wegOpts)
    return (rechenweg.alsText(weg):gsub('([^\n]+)', '%% %1'))
end
local tikzWegSeite3
local function tikzWeg()
    -- Knotenschnitt bzw. Teilsysteme (Taste L) und/oder Seite 3 (--fachwerk, --rahmen)
    local teile = {}
    if wegMit('teile') then
        local kd = knotenwegDaten()
        local t = kd and knotenListe(kd) or '% Loesungsweg in Seiten: keiner (z. B. statisch unbestimmt)'
        if kd and opt.standalone then t = '\\begin{rechenweg}\n' .. t .. '\n\\end{rechenweg}' end
        teile[#teile + 1] = t
    end
    if wegMit('e3') then teile[#teile + 1] = tikzWegSeite3() end
    return table.concat(teile, '\n\n')
end
tikzWegSeite3 = function()
    local d = explosionsMethodeDaten()
    if #d.stuecke == 0 or zustand.kinematisch or not zustand.berechnet then return '% Rechenweg: System nicht berechnet oder kinematisch' end
    local weg = rechenweg.erstelle(d, wegOpts)
    if weg.fehler then return '% Rechenweg: ' .. weg.fehler end
    local tex = rechenweg.alsTex(weg, function(i)
        local s = weg.schritte[i]
        if s.regel ~= 'moment' then return nil end
        return (freischnittCode(weg, i, 12, 6))
    end)
    if weg.unbestimmt then
        tex = 'Das System ist statisch unbestimmt: ' .. weg.unbestimmt .. ' Größen stammen aus dem KGV/WGV.\n' .. tex
    end
    if opt.standalone then tex = '\\begin{rechenweg}\n' .. tex .. '\n\\end{rechenweg}' end
    return tex
end

-- Vorspann der Praesentation
local function beamerVorspann()
    return table.concat({
        '% Erzeugt mit Emulator/tikz.lua (--beamer). Benoetigt tragwerk.sty im selben Ordner.',
        '\\documentclass[aspectratio=169,11pt]{beamer}',
        '\\usepackage[utf8]{inputenc}',
        '\\usepackage[T1]{fontenc}',
        '\\usepackage{lmodern}',
        '\\usepackage[ngerman]{babel}',
        '\\usepackage{tragwerk}',
        '\\setbeamertemplate{navigation symbols}{}',
        '\\setbeamersize{text margin left=3mm, text margin right=3mm}',
        '% Inhalt (#3) so gross wie moeglich in Breite #1 und Hoehe #2, Seitenverhaeltnis bleibt',
        '\\newsavebox\\twEinpassBox',
        '\\newcommand\\twEinpassen[3]{\\sbox\\twEinpassBox{\\resizebox{#1}{!}{#3}}%',
        '  \\ifdim\\dimexpr\\ht\\twEinpassBox+\\dp\\twEinpassBox\\relax>#2\\relax\\resizebox{!}{#2}{#3}\\else\\usebox\\twEinpassBox\\fi}',
        '% wie \\twEinpassen, aber nur verkleinern (gleiche Schrift auf allen Folien, solange das Bild passt)',
        '\\newsavebox\\twHoechstBox',
        '\\newcommand\\twHoechstens[3]{\\sbox\\twHoechstBox{#3}%',
        '  \\ifdim\\wd\\twHoechstBox>#1\\relax\\twEinpassen{#1}{#2}{#3}\\else',
        '  \\ifdim\\dimexpr\\ht\\twHoechstBox+\\dp\\twHoechstBox\\relax>#2\\relax\\twEinpassen{#1}{#2}{#3}\\else\\usebox\\twHoechstBox\\fi\\fi}',
        '\\begin{document}', '' }, '\n')
end

-- Verzerrung fuer Bilder, deren Schrift auf der Folie zu klein wuerde: Abstaende zwischen benachbarten
-- Knotenkoordinaten (x und y getrennt) bekommen eine Mindestlaenge q * Spannweite, grosse Abstaende bleiben.
-- Knoten wandern dadurch, Staebe bleiben gerade, Punkte auf einem Stab behalten ihren Anteil der Stablaenge.
-- Liefert abb(x, y) (Programmkoordinaten, y unten) oder nil, wenn nichts zu strecken ist.
local function verzerrung(q)
    local function achse(werte)
        table.sort(werte)
        local u = {}
        for _, v in ipairs(werte) do if #u == 0 or v - u[#u] > 1e-9 then u[#u + 1] = v end end
        return u
    end
    local xs, ys = {}, {}
    for _, k in ipairs(K) do xs[#xs + 1] = k.x; ys[#ys + 1] = k.y end
    xs, ys = achse(xs), achse(ys)
    if #xs == 0 then return nil end
    local spann = math.max(xs[#xs] - xs[1], ys[#ys] - ys[1], 1e-9)
    local gmin = q * spann
    local function karte(u)
        local neu, geaendert = { u[1] }, false
        for i = 2, #u do
            local g = u[i] - u[i - 1]
            if g < gmin then geaendert = true end
            neu[i] = neu[i - 1] + math.max(g, gmin)
        end
        return neu, geaendert
    end
    local nx, gx = karte(xs)
    local ny, gy = karte(ys)
    if not (gx or gy) then return nil end
    local function lin(u, n, v)
        if v <= u[1] then return n[1] + (v - u[1]) end
        if v >= u[#u] then return n[#n] + (v - u[#u]) end
        for i = 2, #u do
            if v <= u[i] then return n[i - 1] + (v - u[i - 1]) / (u[i] - u[i - 1]) * (n[i] - n[i - 1]) end
        end
        return v
    end
    local function knotenAbb(k) return lin(xs, nx, k.x), lin(ys, ny, k.y) end
    local tol = 1e-7 * spann
    return function(x, y)
        for _, k in ipairs(K) do
            if math.abs(k.x - x) < tol and math.abs(k.y - y) < tol then return knotenAbb(k) end
        end
        for _, st in ipairs(S) do
            local a, b = K[st.k1], K[st.k2]
            if a and b and not st.is_cut and (st.bogen_r or 0) == 0 then
                local dx, dy = b.x - a.x, b.y - a.y
                local L2 = dx * dx + dy * dy
                if L2 > 1e-18 then
                    local t = ((x - a.x) * dx + (y - a.y) * dy) / L2
                    local qx, qy = a.x + t * dx, a.y + t * dy
                    if t > -1e-9 and t < 1 + 1e-9 and (qx - x) ^ 2 + (qy - y) ^ 2 < tol * tol then
                        local ax, ay = knotenAbb(a)
                        local bx, by = knotenAbb(b)
                        return ax + t * (bx - ax), ay + t * (by - ay)
                    end
                end
            end
        end
        return lin(xs, nx, x), lin(ys, ny, y)
    end
end

-- Praesentation eines Systems: ein Bild, das sich Schritt fuer Schritt fuellt (Overlay 1 = Ausgangslage,
-- Overlay k + 1 = Schritt k), danach die Rueckrechnung auf N und Q und die Lagerkraefte. nr: Nummer des Systems,
-- wenn die Datei mehrere enthaelt. Liefert die Folien (ohne Vorspann) oder nil.
local function beamerFolien(nr)
    local wo = nr and (' (System ' .. nr .. ')') or ''
    local d = explosionsMethodeDaten()
    if #d.stuecke == 0 or zustand.kinematisch or not zustand.berechnet then
        io.stderr:write('Praesentation' .. wo .. ': System nicht berechnet oder kinematisch.\n')
        return nil
    end
    local weg = rechenweg.erstelle(d, wegOpts)
    if weg.fehler then
        io.stderr:write('Praesentation' .. wo .. ': ' .. weg.fehler .. '.\n')
        return nil
    end
    local beschr = function(tag) return rechenweg.beschriftung(weg, tag) end
    -- Bezugspunkt einer Momentensumme (y oben) im Bild, ggf. verzerrt
    local abb
    local function pp(P)
        if abb then
            local x, y = abb(P.x, -P.y)
            return x, -y
        end
        return P.x, P.y
    end
    -- Ausdehnung (pt) und Faktor auf der Folie: hohe Bilder links mit Text daneben, breite Bilder oben
    local function folienMass(b)
        local PT = b.PT
        local xa, xe, ya, ye = math.huge, -math.huge, math.huge, -math.huge
        local function rein(x, y) xa, xe, ya, ye = math.min(xa, x), math.max(xe, x), math.min(ya, y), math.max(ye, y) end
        for _, s in ipairs(b.arme) do rein(s[1], s[2]); rein(s[3], s[4]) end
        for _, a in ipairs(b.pfeile) do
            local bx = a.plan.box
            rein(bx.cx - bx.hw, bx.cy - bx.hh); rein(bx.cx + bx.hw, bx.cy + bx.hh)
            local v = a.plan.voll
            if v then rein(v[1], v[2]); rein(v[3], v[4]) end
        end
        for _, s in ipairs(b.fest) do rein(s.cx - s.hw, s.cy - s.hh); rein(s.cx + s.hw, s.cy + s.hh) end
        for _, s in ipairs(weg.schritte) do
            if s.punkt then
                local px, py = pp(s.punkt)
                rein(px * PT - 8, py * PT - 8); rein(px * PT + 8, py * PT + 8)
            end
        end
        local bcm, hcm = (xe - xa + 6) / 28.4527, (ye - ya + 6) / 28.4527
        local fNeben = math.min(1.6, 9.6 / math.max(bcm, 0.1), 8.3 / math.max(hcm, 0.1))
        local fOben = math.min(1.6, 15.4 / math.max(bcm, 0.1), 4.4 / math.max(hcm, 0.1))
        local neben = fNeben > fOben
        return { xa = xa, xe = xe, ya = ya, ye = ye, neben = neben, f = neben and fNeben or fOben }
    end
    -- Untergrenze fuer die Schrift (--schrift-min, Faktor der Bildschrift auf der Folie, Standard 0,8):
    -- 1. massstaeblich ohne Ueberlappung, wenn die Schrift dabei gross genug bleibt (wie bisher)
    -- 2. sonst massstaeblich nur mit Massstaeben, bei denen die Schrift gross genug bleibt
    -- 3. bleiben dabei Ueberlappungen, die kurzen Abstaende zwischen den Knoten strecken (so wenig wie noetig)
    -- Gewaehlt wird das Bild mit den wenigsten Ueberlappungen; bei Gleichstand das massstaebliche.
    -- Seite 3 (Bild, Rechenweg, Rueckrechnung) nur, wenn sie gebraucht wird (--fachwerk, --rahmen): das Bild
    -- mit Schrift-Untergrenze ist der teuerste Teil
    local bild, bildNQ, nq, neben, fs, nichtMass = nil, nil, {}, true, '1', nil
    local texte, bilder = {}, {}
    if wegMit('e3') then
    local b = seite3Bild(d, true, beschr)
    local ma = folienMass(b)
    local fMin = tonumber(opt['schrift-min']) or 0.8
    local hatBogen = false
    for _, st in ipairs(d.stuecke) do if st.punkte then hatBogen = true end end
    if ma.f < fMin and not opt.einheit then
        local f0 = ma.f
        local function gross(bb) return folienMass(bb).f >= fMin end
        local wahl = seite3Bild(d, true, beschr, nil, gross)
        local wahlAbb
        if not (wahl and wahl.strafe == 0) and not hatBogen then
            for _, q in ipairs({ 0.08, 0.12, 0.16, 0.2, 0.25, 0.3, 0.4 }) do
                local ab = verzerrung(q)
                if ab then
                    abb = ab
                    local b2 = seite3Bild(d, true, beschr, ab, gross)
                    abb = nil
                    if b2 and (not wahl or b2.strafe < wahl.strafe) then wahl, wahlAbb = b2, ab end
                    if b2 and b2.strafe == 0 then break end
                end
            end
        end
        if wahl then
            abb = wahlAbb
            b, ma = wahl, folienMass(wahl)
            io.stderr:write(string.format('Praesentation%s: Schrift auf Seite 3 %.2f statt %.2f%s.\n', wo, ma.f, f0,
                abb and ', Bild nicht massstaeblich' or ''))
        end
    end
    local PT = b.PT
    local n = #weg.schritte

    -- Schritt, in dem ein Element bekannt wird (0 = von Anfang an)
    local function stufe(tag)
        if not tag then return 0 end
        if tag.sn then
            local st = tag.sn.stueck
            if st.pendel then
                local e = (tag.achse == 'H') and st.pendel.ex or st.pendel.ey
                if math.abs(e) < 1e-9 then return 0 end
                return st.pendel.var.gesetzt or 0
            end
            local v = (tag.achse == 'H') and st.H or st.V
            return v and v.gesetzt or 0
        end
        if tag.lager then
            local s = 0
            for _, v in ipairs(tag.lager.vars or {}) do
                local c = (tag.achse == 'x') and v.cx or v.cy
                if math.abs(c) > 1e-9 then s = math.max(s, v.gesetzt or 0) end
            end
            return s
        end
        if tag.mVar then return tag.mVar.mVar and tag.mVar.mVar.gesetzt or 0 end
        return 0
    end

    -- Ausdehnung des Bildes (pt), damit es zwischen den Overlays nicht springt
    local xa, xe, ya, ye = ma.xa, ma.xe, ma.ya, ma.ye
    local function knotenMarke(w, pk, ov, t)
        if t.frei or not t.x then return end
        local tx, ty = t.x, t.y
        if abb then tx, ty = abb(tx, ty) end
        w(string.format('  \\only<%d>{\\fill[twmark] (%s) circle[radius=12pt];}', ov, pk(tx * PT, -ty * PT)))
    end
    local function kastenMarke(w, pk, ov, a)
        local bx = a.plan.box
        w(string.format('  \\only<%d>{\\fill[twneu, rounded corners=1pt] (%s) rectangle (%s);}', ov,
            pk(bx.cx - bx.hw - 1, bx.cy - bx.hh - 1), pk(bx.cx + bx.hw + 1, bx.cy + bx.hh + 1)))
    end

    -- Bild des Rechenwegs mit den Markierungen der Schritte
    local function zusatz(w, pk)
        w(string.format('  \\path[use as bounding box] (%s) rectangle (%s);', pk(xa - 3, ya - 3), pk(xe + 3, ye + 3)))
        for i, s in ipairs(weg.schritte) do
            local ov = i + 1
            if s.teil then knotenMarke(w, pk, ov, s.teil) end
            if s.koerper then
                local gemerkt = {}
                for _, sn in ipairs(d.schnitte) do
                    if s.koerper.menge[weg.m.scheibe(sn.stueck.stab)] and not gemerkt[sn.teil] then
                        gemerkt[sn.teil] = true
                        knotenMarke(w, pk, ov, sn.teil)
                    end
                end
            end
            for _, a in ipairs(b.pfeile) do if stufe(a.tag) == i then kastenMarke(w, pk, ov, a) end end
        end
    end
    local function ab(tag)
        local s = stufe(tag)
        return (s > 0) and (s + 1) or 1
    end
    bild = seite3Code(b, ab, zusatz)
    -- Bezugspunkte der Momentensummen zuletzt, damit sie oben liegen
    local marken = {}
    for i, s in ipairs(weg.schritte) do
        if s.punkt then
            local mp = punkt(pp(s.punkt))
            marken[#marken + 1] = string.format('  \\only<%d>{\\draw[twblau, line width=1pt] (%s) circle[radius=4pt];\\fill[twblau] (%s) circle[radius=1pt];}', i + 1, mp, mp)
        end
    end
    if #marken > 0 then bild = bild:gsub('\\end{tragwerk}$', function() return table.concat(marken, '\n') .. '\n\\end{tragwerk}' end) end

    -- Bild der Rueckrechnung: alle Kraefte, je Overlay die Enden eines Stabes markiert
    nq = rechenweg.schnittgroessen(weg)
    local function zusatzNQ(w, pk)
        w(string.format('  \\path[use as bounding box] (%s) rectangle (%s);', pk(xa - 3, ya - 3), pk(xe + 3, ye + 3)))
        for k, e in ipairs(nq) do
            knotenMarke(w, pk, k, e.snA.teil)
            knotenMarke(w, pk, k, e.snB.teil)
            for _, a in ipairs(b.pfeile) do
                if a.tag and a.tag.sn and (a.tag.sn == e.snA or a.tag.sn == e.snB) then kastenMarke(w, pk, k, a) end
            end
        end
    end
    bildNQ = (#nq > 0) and seite3Code(b, nil, zusatzNQ) or nil

    -- Freischnitte der Moment- und Kraftsummen
    local hatBild = false
    for _, s in ipairs(weg.schritte) do if s.koerper then hatBild = true end end

    -- Aufbau der Folie: hohe Bilder links mit Text daneben, breite Bilder oben mit Text darunter
    neben = ma.neben
    local f = ma.f
    fs = zahl(math.floor(f * 1000) / 1000)
    nichtMass = abb and '{\\scriptsize\\color{gray} Bild nicht maßstäblich (kurze Abstände gestreckt)}' or nil

    -- Texte der Overlays
    local start = rechenweg.startTex(weg)
    local ausgang = fachwerkModus
        and ('Das Fachwerk ist an jedem Knoten geschnitten. Gesucht sind H und V an jedem Stabende. Zuerst die Lagerkräfte '
            .. 'am Gesamtsystem, dann Knoten für Knoten; am schrägen Stab folgt V aus H (bzw. umgekehrt) über die Stabneigung.')
        or ('Das System ist an jedem Knoten und an jeder Resultierenden geschnitten. '
            .. 'Gesucht sind H und V an jedem Schnitt. Gleichungen an Teilsystemen rechnen wie auf Seite 2 mit den Gelenkkräften G, '
            .. 'ein Übergang trägt sie danach als H und V ein.')
    texte[#texte + 1] = '\\only<1>{\\textbf{Ausgangslage}\\\\ ' .. ausgang .. ((#start > 0) and ('\\\\[2pt] Von Anfang an null:\\\\ ' .. table.concat(start, '\\\\ ')) or '') .. '}'
    for i = 1, n do
        local st = rechenweg.schrittTex(weg, i, true)
        local z = {}
        for _, g in ipairs(st.zeilen) do z[#z + 1] = '$' .. g .. '$' end
        local hw = st.hinweis and ('{\\footnotesize ' .. st.hinweis .. '}\\\\[1pt] ') or ''
        texte[#texte + 1] = string.format('\\only<%d>{\\textbf{%d. %s}\\\\[2pt] %s%s}', i + 1, i, st.kopf, hw, table.concat(z, '\\\\ '))
        if weg.schritte[i].koerper then
            -- neben: Platz unter dem Text (grob: Zeilen der Ueberschrift und Formeln, lange Formeln zweizeilig)
            local hoch = 3.0
            if neben then
                local hw2 = st.hinweis and st.hinweis:gsub("%$", ""):gsub("_%b{}", "xx") or nil
                local zeilen = 2 + (hw2 and math.ceil(#hw2 / 55) or 0)
                for _, g in ipairs(st.zeilen) do zeilen = zeilen + ((#g > 70) and 2 or 1) end
                hoch = math.max(1.8, math.min(3.6, 5.2 - 0.45 * zeilen))
            end
            local code = freischnittCode(weg, i, neben and 5.6 or 6.0, hoch)
            if code then bilder[#bilder + 1] = string.format('\\only<%d>{%s}', i + 1, code) end
        end
    end
    local stat = rechenweg.statistik(weg)
    local nm, nk = stat.moment or 0, stat.kopf or 0
    texte[#texte + 1] = string.format('\\only<%d>{\\textbf{Alle Kräfte bestimmt}\\\\ %d Schritte, davon %d %s%s. Den Momentenverlauf liefert danach Q.}', n + 2, n, nm,
        (nm == 1) and 'Momentensumme' or 'Momentensummen', (nk > 0) and (' und ' .. nk .. ' im Kopf') or '')

    end
    local systembild = ''
    local okS, sb = pcall(tikzSystem)
    if okS then systembild = sb end
    -- Freischnitt von Seite 2 mit den Namen der Teilsysteme, auf die sich der Rechenweg bezieht
    local freischnittbild = ''
    local okF, fb = false, nil
    if not fachwerkModus then okF, fb = pcall(tikzSeite2, true) end
    if okF and type(fb) == 'string' and fb:find('\\begin{tragwerk}', 1, true) then freischnittbild = fb end
    local lager = rechenweg.lagerTex(weg)

    local o = {}
    local function w(s) o[#o + 1] = s end
    local function lagerListe()
        w('\\textbf{Lagerkräfte}\\par')
        for _, l in ipairs(lager) do w(string.format('\\only<%d->{$%s$\\par}', l.schritt + 1, l.text)) end
    end
    -- Folie mit Bild und Text; bilderListe: Freischnitte (oder leer), mitLager: Lagerkraefte darunter (nur neben)
    local function folie(code, texteListe, bilderListe, mitLager, fussnote)
        if neben then
            w('\\begin{frame}[plain,c]')
            w('\\begin{minipage}[c]{9.7cm}\\centering')
            w('\\scalebox{' .. fs .. '}{%')
            w(code)
            w('}')
            if nichtMass then w('\\par ' .. nichtMass) end
            w('\\end{minipage}%')
            w('\\hfill')
            w('\\begin{minipage}[c]{5.6cm}\\raggedright\\small')
            w('\\begin{overlayarea}{\\linewidth}{8.4cm}')
            if #bilderListe > 0 then
                -- Bild direkt unter dem Text desselben Overlays (seine Hoehe richtet sich nach dem Text)
                w('\\begin{minipage}[t][5.8cm][t]{\\linewidth}')
                for _, s in ipairs(texteListe) do w(s) end
                w('\\par\\smallskip{\\centering')
                for _, s in ipairs(bilderListe) do w(s) end
                w('\\par}')
                w('\\end{minipage}\\par')
            else
                w('\\begin{minipage}[t][' .. (mitLager and '5.8' or '8.0') .. 'cm][t]{\\linewidth}')
                for _, s in ipairs(texteListe) do w(s) end
                w('\\end{minipage}\\par')
            end
            if mitLager then lagerListe() end
            if fussnote then w('{\\scriptsize ' .. fussnote .. '}') end
            w('\\end{overlayarea}')
            w('\\end{minipage}')
            w('\\end{frame}')
        else
            w('\\begin{frame}[plain,c]')
            w('\\centering')
            w('\\scalebox{' .. fs .. '}{%')
            w(code)
            w('}')
            if nichtMass then w('\\par ' .. nichtMass) end
            w('\\vfill')
            w('\\begin{overlayarea}{\\textwidth}{3.4cm}')
            if #bilderListe > 0 then
                w('\\begin{minipage}[t][3.0cm][t]{9.2cm}\\raggedright\\small')
                for _, s in ipairs(texteListe) do w(s) end
                w('\\end{minipage}%')
                w('\\hfill')
                w('\\begin{minipage}[t][3.0cm][c]{6.1cm}\\centering')
                for _, s in ipairs(bilderListe) do w(s) end
                w('\\end{minipage}')
            else
                w('\\begin{minipage}[t][3.0cm][t]{15.4cm}\\raggedright\\small')
                for _, s in ipairs(texteListe) do w(s) end
                if fussnote then w('\\par{\\scriptsize ' .. fussnote .. '}') end
                w('\\end{minipage}')
            end
            w('\\end{overlayarea}')
            w('\\end{frame}')
        end
    end

    if systembild ~= '' then
        w('\\begin{frame}{System' .. (nr and (' ' .. nr) or '') .. '}')
        if freischnittbild ~= '' then
            -- links das System, rechts der Freischnitt von Seite 2 mit den Teilsystemen
            w('\\begin{minipage}[c]{0.49\\linewidth}\\centering')
            w('{\\small System}\\par\\smallskip')
            w('\\twEinpassen{\\linewidth}{0.72\\textheight}{%')
            w(systembild)
            w('}')
            w('\\end{minipage}\\hfill')
            w('\\begin{minipage}[c]{0.49\\linewidth}\\centering')
            w('{\\small Freischnitt wie auf Seite 2, mit den Teilsystemen}\\par\\smallskip')
            w('\\twEinpassen{\\linewidth}{0.72\\textheight}{%')
            w(freischnittbild)
            w('}')
            w('\\end{minipage}')
        else
            w('\\centering')
            w('\\resizebox{!}{0.8\\textheight}{%')
            w(systembild)
            w('}')
        end
        w('\\end{frame}')
    end
    local kd = wegMit('teile') and knotenwegDaten() or nil
    if kd then w(knotenFolien(kd, nr)) end
    if wegMit('e3') then folie(bild, texte, bilder, true) end
    if bildNQ and wegMit('e3') then
        local tNQ = {}
        for k, e in ipairs(nq) do
            local st = rechenweg.schnittTex(weg, e)
            local z = {}
            for _, g in ipairs(st.zeilen) do z[#z + 1] = g:find('^\\textit') and g or ('$' .. g .. '$') end
            -- Hinweise im selben Textfluss, damit nichts uebereinander liegt
            local fuss = fachwerkModus and rechenweg.fachwerkFuss or 'N als Zug positiv, Q positiv zur gestrichelten Faser (rechts vom Stabanfang zum Stabende).'
            if st.hinweis then fuss = st.hinweis .. ' ' .. fuss end
            tNQ[#tNQ + 1] = string.format('\\only<%d>{\\footnotesize\\textbf{%s}\\\\[2pt]\\textbf{%s}\\\\[2pt] %s\\par\\smallskip{\\scriptsize %s}}', k,
                fachwerkModus and 'Rückrechnung auf N' or 'Rückrechnung auf N und Q', st.kopf, table.concat(z, '\\\\[1pt] '), fuss)
        end
        folie(bildNQ, tNQ, {}, false)
    end
    w('\\begin{frame}{' .. (fachwerkModus and 'Lager- und Stabkräfte' or 'Lagerkräfte') .. (nr and (' System ' .. nr) or '') .. '}')
    if weg.unbestimmt then w('Das System ist statisch unbestimmt: ' .. weg.unbestimmt .. ' Größen stammen aus dem KGV/WGV.') end
    w('  \\begin{itemize}')
    for _, l in ipairs(lager) do w('    \\item $' .. l.text .. '$') end
    w('  \\end{itemize}')
    -- Fachwerk: alle Stabkraefte mit Zug bzw. Druck
    local kdS = kd or (fachwerkModus and knotenwegDaten()) or nil
    local sk = kdS and stabkraftZeilen(kdS) or {}
    if #sk > 0 then
        w('  \\medskip\\textbf{Stabkräfte}\\par')
        w('  \\begin{columns}[T]')
        local halb = math.ceil(#sk / 2)
        for sp = 0, 1 do
            w('  \\begin{column}{0.45\\textwidth}')
            for j = sp * halb + 1, math.min(#sk, (sp + 1) * halb) do w('    ' .. sk[j] .. '\\par') end
            w('  \\end{column}')
        end
        w('  \\end{columns}')
    end
    w('\\end{frame}')
    for _, a in ipairs(weg.nqAbweichungen or {}) do io.stderr:write('Achtung N/Q' .. wo .. ': ' .. a .. '\n') end
    return table.concat(o, '\n') .. '\n', weg
end

-- Naechstes System der Datei laden und rechnen (alles, was vom vorigen abhaengt, neu)
local function ladeSystem(t)
    text = t
    sym_vars, symbolischer_modus, symbolFehler = {}, false, nil
    if cas.reset then cas.reset() end
    meldungen = {}
    if not oeffneSystem(0) then return false, 'System nicht lesbar: ' .. tostring(meldungen[#meldungen]) end
    local okB, errB = pcall(starteBerechnung)
    if not okB then io.stderr:write('Berechnung fehlgeschlagen: ' .. tostring(errB) .. '\n') end
    zustand = tikzZustand()
    seite3Terme = nil
    K, S = getKnoten(), getStaebe()
    ausdehnung()
    if not zustand.berechnet then
        io.stderr:write('Hinweis: System nicht berechnet' .. (symbolFehler and (' (' .. symbolFehler .. ')') or '') .. ', E-Seite 2 und 3 entfallen.\n')
    end
    return true
end

-- ---------------------------------------------------------------- Ausgabe (alle Systeme der Datei)
local titel = { system = 'System', e2 = 'E-Modus Seite 2: Freischnitt mit benannten Kraeften',
                e3 = 'E-Modus Seite 3: Explosionsmethode (H gruen, V lila, Lager orange)' }
local function seitenEinesSystems(nr)
    local teile = {}
    for _, s in ipairs(seiten) do
        local f = ({ system = tikzSystem, e2 = tikzSeite2, e3 = tikzSeite3, wegtext = tikzWegText, weg = tikzWeg })[s]
        if f then
            local okF, res = pcall(f)
            teile[#teile + 1] = '% ' .. (titel[s] or s) .. '\n' .. (okF and res or ('% Fehler: ' .. tostring(res)))
        else
            io.stderr:write('Unbekannte Seite: ' .. s .. ' (system, e2, e3, weg, wegtext, alle)\n')
        end
    end
    local kopf = nr and ('% ================================ System ' .. nr .. '\n') or ''
    if zustand.kinematisch then kopf = kopf .. '% Achtung: Das System ist kinematisch, Kraefte fehlen.\n' end
    if symbolischer_modus and not seite3Terme then kopf = kopf .. '% Symbolischer Modus: Werte auf Seite 3 sind Zahlen mit den Platzhalterwerten.\n' end
    return kopf .. table.concat(teile, '\n\n')
end

local mehrere = #systeme > 1
local stuecke, folien = {}, {}
for i, sys in ipairs(systeme) do
    local geladen = true
    if i > 1 then
        local okL, fehler = ladeSystem(sys)
        if not okL then io.stderr:write('System ' .. i .. ': ' .. tostring(fehler) .. '\n'); geladen = false end
    end
    if geladen then
        if opt.beamer then
            local okB, fo = pcall(beamerFolien, mehrere and i or nil)
            if okB and fo then folien[#folien + 1] = fo
            else io.stderr:write('Praesentation' .. (mehrere and (' System ' .. i) or '') .. ' fehlgeschlagen: ' .. tostring(fo) .. '\n') end
        else
            stuecke[#stuecke + 1] = seitenEinesSystems(mehrere and i or nil)
        end
    end
end

local ergebnis
if opt.beamer then
    ergebnis = beamerVorspann() .. table.concat(folien, '\n') .. '\\end{document}\n'
else
    ergebnis = '% Erzeugt mit Emulator/tikz.lua aus einem gespeicherten Tragwerk. Benoetigt \\usepackage{tragwerk}.\n'
        .. table.concat(stuecke, '\n\n') .. '\n'
    if opt.standalone then
        ergebnis = '\\documentclass[border=8pt]{standalone}\n\\usepackage[utf8]{inputenc}\n\\usepackage[T1]{fontenc}\n\\usepackage{lmodern}\n\\usepackage[ngerman]{babel}\n\\usepackage{amsmath,amssymb}\n\\usepackage{tragwerk}\n'
            .. '\\newenvironment{rechenweg}{\\begin{minipage}{17cm}}{\\end{minipage}}\n'
            .. '\\standaloneenv{tragwerk,rechenweg}\n\\begin{document}\n' .. ergebnis .. '\\end{document}\n'
    end
end
if ausgabe then
    local f = assert(io.open(ausgabe, 'wb'))
    f:write(ergebnis)
    f:close()
    io.write('geschrieben: ' .. ausgabe .. '\n')
else
    io.write(ergebnis)
end
cas.stop()
