#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================================
# armatura.py - i fogli dell'armatura, dai cinque fotogrammi C64 del giro.
#
#   py tools\armatura.py            verifica e scrive OminoArmatura.raw,
#                                   OminoArmaGiro.raw e ArmaturaPosata.raw,
#                                   con i loro .iff
#   py tools\armatura.py --guarda   verifica e anteprime, e dice se i .raw
#                                   su disco sono identici a quelli che
#                                   scriverebbe; non scrive i .raw
#
# Le anteprime vanno in risorse/grafica/: il foglio, l'armatura posata e il
# giro.
#
# Vuole numpy e Pillow, come omino-disegnato.py.
#
# L'ARTE E' QUELLA DEL C64, PIXEL PER PIXEL. Le sorgenti sono i cinque
# fotogrammi del giro che Michele ha dato il 20 dicembre 2026,
# risorse/grafica/armatura-c64-giro-0..4.png, nell'ordine: profilo rivolto a
# destra, tre quarti, fronte, tre quarti, profilo rivolto a sinistra. Profilo,
# tre quarti e fronte di TUTTI i fogli vengono da li': il disegno non si
# tocca, si aggiungono solo la visiera e le due luci, che il C64 con tre
# colori non aveva. Prima di questa ci sono state tre versioni disegnate a
# mano e scartate; la storia sta in claude/armatura.md.
#
# LA GRIGLIA NON E' QUADRATA. Le immagini sono ingrandimenti compressi, e dallo
# spettro dei bordi, uguale su tutti e cinque, il passo e' 10,8 px in
# orizzontale e 5,4 in verticale: il pixel e' largo il doppio che alto, e' il
# pixel MULTICOLOR. Un pixel multicolor diventa due pixel del foglio in
# orizzontale e uno in verticale: le proporzioni dello schermo del C64 rese
# sui pixel lores dell'Amiga, e le figure (9-12 x 39-40 pixel multicolor)
# entrano nella cella 32x48 senza ingrandire ne' ridurre.
#
# I COLORI NON SI RICOPIANO: gli indici di palette li trova questo script
# cercando nella palette del gioco la voce che ha esattamente ARMA_C*_RGB,
# ARMA_ROSSA_RGB e ARMA_BLU_RGB (CostDisplay.i). Se non la trova o ne trova
# due, si ferma.
# ============================================================================
import os
import sys
import importlib.util

import numpy as np
from PIL import Image, ImageDraw

QUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, QUI)
import valori
import copie

RADICE = valori.RADICE


def _modulo(nome, file):
    sp = importlib.util.spec_from_file_location(nome, os.path.join(QUI, file))
    mo = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(mo)
    return mo


mappamod = _modulo('mappa', 'mappa.py')
grafica = _modulo('grafica', 'grafica.py')
mappemod = _modulo('mappe', 'mappe.py')

PIANI = 5
SORGENTI = [os.path.join(RADICE, 'risorse', 'grafica', 'armatura-c64-giro-%d.png' % k)
            for k in range(5)]

# I valori LOCALI dei pixel di una cella. Diventano indici di palette solo
# alla scrittura, per colore: vedi indici_palette().
VUOTO, OMBRA, SCURO, MEDIO, LUCE, ROSSA, BLU, NERO = range(8)
N_VALORI = 8


# ================================================== i fotogrammi del C64 ===
PASSO_X, PASSO_Y = 10.8, 5.4
# I tre colori della figura, misurati con un k-means sui centri delle celle:
# grigio, blu e ciano del C64. Il nero del C64 e' trasparente, ma qui solo
# FUORI dalla figura: il nero dentro l'armatura e' opaco (vedi _nero_dentro).
FIGURA = np.array([(74, 76, 76), (112, 118, 239), (118, 197, 205)], np.float32)
# Piu' lontano di cosi' da tutti e tre non e' l'armatura: negli angoli dei
# ritagli ci sono pezzi del pavimento e di altre grafiche, con grigi a 59 e a
# 92-127 e dei verdi.
TOLLERANZA = 22.0
# Grigio, blu e ciano vanno su scuro, medio e chiaro NELLO STESSO ORDINE DI
# LUMINOSITA'. Le fessure fra le piastre non sono l'ombra della rampa: sono
# NERO, la voce nera opaca della palette.
SU_RAMPA = (SCURO, MEDIO, LUCE)


# =============================================== il nero dentro l'armatura ===
# IL NERO DELL'ARMATURA NON E' SFONDO (Michele, 20 dicembre): nel C64 le
# fessure fra le piastre erano nere come il fondo, e da noi diventavano buchi
# da cui si vedeva il mondo dietro. Adesso sono NERO, cioe' la voce nera opaca
# che usano gia' i fogli dell'omino, e il fondo resta la voce 0.
# QUALE nero e' dell'armatura lo dice la forma, perche' il colore e' lo stesso
# del fondo. Una regola sola, in un passo, sulla figura cosi' come viene dal
# C64:
#   - le fessure larghe UN pixel del C64: in orizzontale due pixel nostri fra
#     due pixel di figura sulla stessa riga, in verticale una riga fra due
#     pixel di figura sulla stessa colonna;
#   - poi i buchi chiusi, quelli che dal bordo della cella non si raggiungono
#     passando per il vuoto (adiacenza a 4).
# Restano trasparenti i vuoti piu' larghi, cioe' fra le gambe sotto il
# ginocchio e attorno alla sagoma. Iterare la regola darebbe sei pixel in piu'
# di profilo, sul contorno della schiena: un passo solo e' prevedibile.
FESSURA_X = 2      # un pixel multicolor del C64, due nostri
FESSURA_Y = 1      # una riga del C64


def _nero_dentro(pieno):
    """La maschera dei pixel vuoti che sono nero DELL'ARMATURA."""
    h, w = pieno.shape
    fess = np.zeros_like(pieno)
    for y in range(h):
        x = 0
        while x < w:
            if pieno[y, x]:
                x += 1
                continue
            s = x
            while x < w and not pieno[y, x]:
                x += 1
            if s > 0 and x < w and x - s <= FESSURA_X:
                fess[y, s:x] = True
    for x in range(w):
        y = 0
        while y < h:
            if pieno[y, x]:
                y += 1
                continue
            s = y
            while y < h and not pieno[y, x]:
                y += 1
            if s > 0 and y < h and y - s <= FESSURA_Y:
                fess[s:y, x] = True
    chiuso = pieno | fess
    # il vuoto raggiungibile dal bordo, a 4: tutto il resto e' dentro
    fuori = np.zeros_like(pieno)
    pila = [(y, x) for y in range(h) for x in range(w)
            if (y in (0, h - 1) or x in (0, w - 1)) and not chiuso[y, x]]
    for y, x in pila:
        fuori[y, x] = True
    while pila:
        y, x = pila.pop()
        for yy, xx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
            if 0 <= yy < h and 0 <= xx < w and not fuori[yy, xx] and not chiuso[yy, xx]:
                fuori[yy, xx] = True
                pila.append((yy, xx))
    return ~pieno & ~fuori


def _fase(g, passo, asse):
    """La fase della griglia: quella su cui cadono i bordi."""
    gr = np.abs(np.diff(g, axis=asse)).sum(1 - asse)
    best = None
    for off in np.arange(0, passo, 0.1):
        pos = np.arange(off, len(gr), passo)
        s = sum(gr[int(round(p))] for p in pos if int(round(p)) < len(gr)) / len(pos)
        if best is None or s > best[0]:
            best = (s, off)
    return best[1] + 0.5


def leggi_c64(percorso):
    """La mappa del fotogramma: -1 fondo, 0/1/2 grigio/blu/ciano."""
    if not os.path.isfile(percorso):
        raise SystemExit('manca %s' % os.path.relpath(percorso, RADICE))
    a = np.array(Image.open(percorso).convert('RGB')).astype(np.float32)
    g = a.mean(2)
    ox, oy = _fase(g, PASSO_X, 1), _fase(g, PASSO_Y, 0)
    nx = int((a.shape[1] - ox) // PASSO_X)
    ny = int((a.shape[0] - oy) // PASSO_Y)
    m = np.full((ny, nx), -1, int)
    for i in range(ny):
        for j in range(nx):
            cy = oy + (i + 0.5) * PASSO_Y
            cx = ox + (j + 0.5) * PASSO_X
            # il CENTRO della cella, con la mediana: i bordi sono sporcati
            # dalla compressione e dall'ingrandimento
            zona = a[max(0, int(cy - 1)):int(cy + 2), max(0, int(cx - 2)):int(cx + 3)]
            c = np.median(zona.reshape(-1, 3), axis=0)
            d = np.sqrt(((FIGURA - c) ** 2).sum(1))
            if d.min() <= TOLLERANZA:
                m[i, j] = int(d.argmin())
    return _solo_figura(m)


def _solo_figura(m):
    """Tiene la figura e butta i pezzi staccati negli angoli del ritaglio.

    Non basta la componente connessa piu' grande: l'armatura del C64 e' fatta
    di pezzi separati da fessure di un pixel, e la si spezzerebbe. Si tiene
    ogni pezzo entro DUE pixel dalla figura, tranne i pezzetti di uno o due
    pixel sulla prima o sull'ultima riga: quelli sono angoli di un'altra
    grafica. Sui bordi laterali no, li' puo' esserci la punta di un gomito."""
    pieno = m >= 0
    h, w = m.shape
    lab = np.zeros((h, w), int)
    n = 0
    for y in range(h):
        for x in range(w):
            if pieno[y, x] and not lab[y, x]:
                n += 1
                pila = [(y, x)]
                lab[y, x] = n
                while pila:
                    cy, cx = pila.pop()
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            yy, xx = cy + dy, cx + dx
                            if 0 <= yy < h and 0 <= xx < w and pieno[yy, xx] and not lab[yy, xx]:
                                lab[yy, xx] = n
                                pila.append((yy, xx))
    if not n:
        raise SystemExit('nessuna figura riconosciuta: i colori non tornano')
    grande = np.bincount(lab.ravel())[1:].argmax() + 1
    tieni = {grande}
    gy, gx = np.nonzero(lab == grande)
    for k in range(1, n + 1):
        if k == grande:
            continue
        ky, kx = np.nonzero(lab == k)
        dist = min(max(abs(a - b), abs(c - e)) for a, c in zip(ky, kx) for b, e in zip(gy, gx))
        angolo = len(ky) <= 2 and (ky.min() == 0 or ky.max() == h - 1)
        if dist <= 2 and not angolo:
            tieni.add(k)
    out = m.copy()
    out[~np.isin(lab, list(tieni))] = -1
    return out


RIGHE_TESTA = 5


def in_cella(m, cw, ch, riga_piedi, colonna_asse):
    """La mappa C64 nella cella: ogni pixel multicolor diventa due pixel in
    orizzontale, i piedi sulla riga dei piedi, e il centro della TESTA sulla
    colonna dell'asse.

    LA TESTA E' IL RIFERIMENTO perche' e' l'unico pezzo rigido che nel giro
    ruota sul posto, ed e' dove guarda l'occhio. I ritagli sono fatti a mano e
    la posizione che i fotogrammi avevano sullo schermo e' persa: va rimessa,
    misurata sulla stessa cosa in tutti."""
    ys, xs = np.nonzero(m >= 0)
    sub = m[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    largo = np.repeat(sub, 2, axis=1)
    h, w = largo.shape
    testa = np.nonzero((largo[:RIGHE_TESTA] >= 0).any(0))[0]
    cx = (testa.min() + testa.max()) / 2.0
    x0 = int(round(colonna_asse - cx))
    y0 = riga_piedi - (h - 1)
    c = np.zeros((ch, cw), np.uint8)
    for y in range(h):
        for x in range(w):
            if largo[y, x] >= 0:
                yy, xx = y0 + y, x0 + x
                if not (0 <= yy < ch and 0 <= xx < cw):
                    raise SystemExit('il fotogramma esce dalla cella (%d,%d)' % (xx, yy))
                c[yy, xx] = SU_RAMPA[largo[y, x]]
    return c


# ============================================================= le pose ===
class Pose(object):
    """Profilo, tre quarti e fronte, dai fotogrammi 0, 1 e 2 del C64.

    Il quarto e il quinto NON si usano: sono lo specchio del secondo e del
    primo, a meno di 13 e 19 pixel multicolor sparsi sui bordi - il rumore
    della compressione, non un disegno diverso. Usare gli specchi e' quello
    che fa combaciare al pixel il giro con le celle del foglio da tutti e due
    i lati."""

    # I PIEDI SULLA RIGA 41 e non sul fondo della cella: le figure sono alte
    # 40 righe e la fluttuazione le muove di una riga in su e una in giu'.
    RIGA_PIEDI = 41
    # Le posizioni qui sotto sono scelte sulla griglia coi piedi sulla 39 e si
    # spostano con loro: _DY e' derivato.
    _DY = RIGA_PIEDI - 39
    # Visiera e luci, rivolte a DESTRA. La visiera, di fronte e di tre quarti,
    # e' il BUCO che il C64 lasciava nella faccia, riempito di rosso; di
    # profilo e' il davanti del casco, solo sui pixel gia' pieni, cosi' la
    # sagoma non si allarga. Le pastiglie stanno su pixel gia' pieni: la blu
    # sul davanti del petto, la rossa sulla schiena, che di fronte spunta
    # appena sul fianco e di tre quarti sta dietro il braccio. E' la rossa che
    # dice il verso di un tre quarti.
    POSTI = {
        'profilo':   {'visiera': [(17, 3, 4, 2)], 'solo_pieni': True,
                      'blu': (17, 12), 'rossa': (9, 13)},
        'trequarti': {'visiera': [(15, 3, 4, 2)], 'solo_pieni': False,
                      'blu': (19, 10), 'rossa': (7, 10)},
        'fronte':    {'visiera': [(13, 4, 6, 1), (15, 5, 2, 1)], 'solo_pieni': False,
                      'blu': (15, 12), 'rossa': (11, 15)},
    }
    INDICE = {'profilo': 0, 'trequarti': 1, 'fronte': 2}

    def __init__(self, cw, ch):
        self.cw, self.ch = cw, ch
        self._base = {}
        self._nero = {}

    def nero(self, chi, riga_piedi=None):
        """Il nero dentro la figura, calcolato sulla figura del C64 e basta:
        visiera e pastiglie non lo spostano."""
        rp = self.RIGA_PIEDI if riga_piedi is None else riga_piedi
        k = (chi, rp)
        if k not in self._nero:
            self._nero[k] = _nero_dentro(self.base(chi, rp) > 0)
        return self._nero[k]

    def base(self, chi, riga_piedi=None):
        rp = self.RIGA_PIEDI if riga_piedi is None else riga_piedi
        k = (chi, rp)
        if k not in self._base:
            m = leggi_c64(SORGENTI[self.INDICE[chi]])
            self._base[k] = in_cella(m, self.cw, self.ch, rp, (self.cw - 1) / 2.0)
        return self._base[k]

    def armatura(self, chi, rossa_on, blu_on, quota=0, riga_piedi=None):
        rp = self.RIGA_PIEDI if riga_piedi is None else riga_piedi
        dy = rp - 39
        c = self.base(chi, rp).copy()
        p = self.POSTI[chi]
        # LA VISIERA SI ACCENDE CON L'UNA O CON L'ALTRA LUCE, e da spenta e'
        # il tono piu' scuro della rampa: succede solo all'armatura posata.
        accesa = ROSSA if (rossa_on or blu_on) else OMBRA
        for x, y, w, h in p['visiera']:
            for yy in range(y + dy, y + dy + h):
                for xx in range(x, x + w):
                    if c[yy, xx] or not p['solo_pieni']:
                        c[yy, xx] = accesa
        # Una pastiglia spenta prende il tono del posto in cui sta: la rossa
        # sulla schiena scura va sul tono scuro, la blu sul petto va sul
        # medio. Con lo stesso tono scuro la blu era un buco in mezzo al petto.
        bx, by = p['blu']
        c[by + dy:by + dy + 2, bx:bx + 2] = BLU if blu_on else MEDIO
        rx, ry = p['rossa']
        c[ry + dy:ry + dy + 2, rx:rx + 2] = ROSSA if rossa_on else SCURO
        # IL NERO PER ULTIMO, e solo dove e' rimasto vuoto: la visiera di
        # fronte e di tre quarti sta proprio in un buco nero, e prende il suo
        # pezzo prima; il resto del buco, sotto, resta nero.
        c[(c == VUOTO) & self.nero(chi, rp)] = NERO
        if quota:
            # uno spostamento VERO, non np.roll: roll rimette in fondo alla
            # cella le righe che escono in cima. Quello che uscirebbe deve non
            # esistere, e si controlla invece di tagliare.
            via = c[:-quota] if quota < 0 else c[self.ch - quota:]
            if via.any():
                raise SystemExit('la quota %d porta la figura fuori dalla cella' % quota)
            c = np.roll(c, quota, axis=0)
        return c


# ============================================================ gli sbuffi ===
# DUE DIREZIONI SOLE, e sono la conseguenza di due regole di Michele: non
# esiste un getto verso l'alto - per scendere l'armatura smette di spingere -
# e non esiste un getto che esce dal davanti, quello che la manda avanti esce
# da DIETRO. Chi va a sinistra e' lo specchio di chi va a destra.
GIU, DIETRO = 0, 1
# Ogni ugello: (x, y, dx, dy, lunghezza, meta' larghezza). Gli ugelli stanno
# DENTRO la sagoma e l'armatura si compone SOPRA il getto, che resta tagliato
# esattamente sul contorno. I numeri sono per la sagoma C64 coi piedi sulla
# riga 41, e li controlla verifica_getti().
# I DUE GETTI DI SOTTO sono piccoli, sono due e sono obliqui: la meta' bassa
# della cella e' tutta gambe, e un getto verticale ci passa dentro e si vede a
# tratti. Di fronte partono dalla VITA, dove la figura e' stretta: dall'anca
# restavano nascosti dietro le gambe divaricate, che scendono con la stessa
# pendenza del getto.
UGELLI = {
    GIU:    [(11, 22, -1, 1, 7, 1), (11, 26, -1, 1, 7, 1)],
    DIETRO: [(9, 16, -1, 0, 7, 3)],
}
UGELLI_FRONTE = {
    GIU:    [(11, 24, -1, 1, 7, 1), (20, 24, 1, 1, 7, 1)],
    DIETRO: [(8, 18, -1, 0, 7, 3)],
}
# Le quattro fasi: uno scarto sulla lunghezza e la punta staccata.
FASI = ((0, False), (+1, False), (-1, True), (-2, False))


def sbuffo(cw, ch, direzione, fase, fronte=False):
    """Il getto di aria compressa: largo alla base e stretto in punta, nucleo
    chiaro e bordi un tono sotto, mai lo scuro del metallo - un tono che il
    corpo ha gia' sparisce appena i due si toccano."""
    a = np.zeros((ch, cw), np.uint8)

    def pix(x, y, v):
        if 0 <= y < ch and 0 <= x < cw:
            a[y, x] = v
    scarto, staccata = FASI[fase % 4]
    for ux, uy, dx, dy, lbase, mezza in (UGELLI_FRONTE if fronte else UGELLI)[direzione]:
        lung = lbase + scarto
        px_, py_ = -dy, dx
        for d in range(lung):
            m = mezza - (d * mezza + lung // 2) // lung
            for k in range(-m, m + 1):
                liv = LUCE if abs(k) < m or m == 0 else MEDIO
                cx = ux + dx * d + px_ * k
                cy = uy + dy * d + py_ * k
                pix(cx, cy, liv)
                # un getto obliquo va ingrossato: a 45 gradi i pixel si
                # toccano solo per gli angoli e la forma esce a scacchiera
                if dx and dy:
                    pix(cx + dx, cy, liv)
        # la punta staccata solo sui getti grossi: su quelli da un pixel i due
        # puntini si leggono come sporco, non come aria dispersa
        if staccata and mezza >= 2:
            for k in (-1, 1):
                pix(ux + dx * (lung + 1) + px_ * k, uy + dy * (lung + 1) + py_ * k, MEDIO)
    return a


# ============================================================= il foglio ===
def ottanti():
    """Gli ottanti, da DirectionDeltas in Variabili.i: (dx, dy), Y in giu'."""
    import re
    t = '\n'.join(valori._espandi(valori.SORGENTE))
    # L'ETICHETTA, cioe' in colonna 0: il nome seguito dai due punti compare
    # anche nei commenti, e la prima volta che e' successo la tabella e' venuta
    # di 24 righe.
    i = re.search(r'^DirectionDeltas:', t, re.M).start()
    j = re.search(r'^DirectionDeltasFine:', t, re.M).start()
    out = []
    for riga in t[i:j].splitlines():
        m = re.match(r'\s*dc\.w\s+(-?\d+)\s*,\s*(-?\d+)', riga)
        if m:
            out.append((int(m.group(1)), int(m.group(2))))
    return out


# La fluttuazione da fermo, CENTRATA sulla quota del volo: quando si parte,
# AvanzaArmatura salta al primo fotogramma di volo, che sta a quota zero, e
# con una fluttuazione tutta sopra l'armatura cadeva di colpo di due pixel.
QUOTE_FERMO = (0, -1, 0, +1)
# MAI tutte e due le luci spente: la visiera si accende con l'una o con
# l'altra, e a luci spente l'armatura si legge come un rottame.
LUCI_FERMO = ((True, False), (True, True), (False, True), (True, True))
LUCI_VOLO = ((True, False), (False, True), (True, False), (False, True))


class Foglio(object):
    def __init__(self, tab):
        self.cw, self.ch = tab['OMINO_W'], tab['OMINO_H']
        self.frames = tab['OMINO_ARMA_FRAMES']
        self.bande = tab['OMINO_ARMA_BANDE']
        self.n_fermo = tab['ARMA_N_FERMO']
        self.sw, self.sh = tab['OMINO_ARMA_SHEET_W'], tab['OMINO_ARMA_SHEET_H']
        self.ott = ottanti()
        if len(self.ott) != self.bande:
            raise SystemExit('DirectionDeltas ha %d righe e OMINO_ARMA_BANDE vale %d'
                             % (len(self.ott), self.bande))
        if len(QUOTE_FERMO) != self.n_fermo or len(LUCI_VOLO) != self.frames - self.n_fermo:
            raise SystemExit('le tabelle delle quote e delle luci non tornano con '
                             'ARMA_N_FERMO=%d e OMINO_ARMA_FRAMES=%d'
                             % (self.n_fermo, self.frames))
        self.pose = Pose(self.cw, self.ch)
        # L'ASSE DEL CORPO, attorno a cui si specchia: x' = ASSE - x. Si
        # misura sulla TESTA del fronte e si CONTROLLA su profilo e tre quarti.
        # Specchiare ricentrando sul contenuto farebbe ballare la figura di un
        # pixel a ogni getto acceso o spento.
        self.asse = self._doppio_centro_testa(self.pose.armatura('fronte', True, True))
        for chi in ('profilo', 'trequarti'):
            if self._doppio_centro_testa(self.pose.armatura(chi, True, True)) != self.asse:
                raise SystemExit('la testa del %s non e\' in colonna col fronte' % chi)

    @staticmethod
    def _doppio_centro_testa(c):
        ys = np.nonzero(c.any(1))[0]
        xs = np.nonzero(c[ys.min():ys.min() + RIGHE_TESTA].any(0))[0]
        return int(xs.min() + xs.max())

    def rifletti(self, c):
        out = np.zeros_like(c)
        for x in range(self.cw):
            d = self.asse - x
            if 0 <= d < self.cw:
                out[:, d] = c[:, x]
        return out

    @staticmethod
    def getti(dx, dy):
        """I getti accesi per un ottante gia' portato a destra. Scendendo non
        si soffia."""
        g = []
        if dx > 0:
            g.append(DIETRO)
        if dy < 0:
            g.append(GIU)
        return g

    def cella(self, banda, fot):
        """Profilo per chi si muove di lato, fronte per chi va solo su o solo
        giu'. Si costruisce sempre rivolti a DESTRA e si specchia alla fine:
        una tabella di ugelli sola."""
        dx, dy = self.ott[banda]
        verso = -1 if dx < 0 else 1
        dx = abs(dx)
        chi = 'profilo' if dx else 'fronte'
        if fot < self.n_fermo:
            rossa, blu = LUCI_FERMO[fot]
            c = self.pose.armatura(chi, rossa, blu, QUOTE_FERMO[fot])
        else:
            f = fot - self.n_fermo
            rossa, blu = LUCI_VOLO[f]
            arm = self.pose.armatura(chi, rossa, blu, 0)
            out = np.zeros_like(arm)
            for g in self.getti(dx, dy):
                s = sbuffo(self.cw, self.ch, g, f, fronte=(dx == 0))
                out = np.where(s > 0, s, out)
            c = np.where(arm > 0, arm, out)
        return c if verso > 0 else self.rifletti(c)

    def celle(self):
        return [[self.cella(b, f) for f in range(self.frames)] for b in range(self.bande)]

    def montato(self, celle):
        """Le celle nel foglio: lo slot e' l'arte piu' la word di stacco a
        destra, una banda per riga di bande."""
        slot = self.sw // self.frames
        out = np.zeros((self.sh, self.sw), np.uint8)
        for b in range(self.bande):
            for f in range(self.frames):
                out[b * self.ch:(b + 1) * self.ch, f * slot:f * slot + self.cw] = celle[b][f]
        return out


# ============================================================== il giro ===
# IL GIRO E' NEL GIOCO dal 20 dicembre, sera: grafica/OminoArmaGiro.raw,
# POSA_ARMA_GIRO, e lo sceglie e lo guida ScegliPosaArmatura in Player.i, che
# ne usa anche le due meta' per il mezzo giro fra un profilo e il fronte.
#
# CINQUE FOTOGRAMMI, e il terzo e' il FRONTE PIENO: profilo, tre quarti,
# fronte, tre quarti, profilo. Una versione a quattro andava da un tre quarti
# all'altro e la rotazione non arrivava mai a meta'.
# BANDA = VERSO DI ARRIVO, come il giro dell'omino: banda 0 arriva a destra,
# banda 1 a sinistra. Il giro che Michele ha dato e' la banda 1; la 0 e' lo
# stesso all'indietro.
# NIENTE GETTI: la spinta orizzontale si sta invertendo. E' anche quello che fa
# combaciare il primo e l'ultimo fotogramma con le celle del foglio.
# NEI DUE TRE QUARTI LA ROSSA E' ACCESA: la sagoma del tre quarti e' simmetrica,
# e quello che dice da che parte si gira e' dove sta la pastiglia rossa. Nel
# fronte, punto di mezzo, basta la blu.
GIRO_N = 5
LUCI_GIRO = ((True, False), (True, True), (False, True), (True, True), (True, False))


def giro(fg):
    """[banda][fotogramma] per le due bande del giro."""
    p = fg.pose
    # da rivolta a sinistra a rivolta a destra: le pose si disegnano rivolte a
    # destra, quindi le prime due si specchiano
    verso_destra = [lambda r, b: fg.rifletti(p.armatura('profilo', r, b)),
                    lambda r, b: fg.rifletti(p.armatura('trequarti', r, b)),
                    lambda r, b: p.armatura('fronte', r, b),
                    lambda r, b: p.armatura('trequarti', r, b),
                    lambda r, b: p.armatura('profilo', r, b)]
    a_destra = [verso_destra[k](*LUCI_GIRO[k]) for k in range(GIRO_N)]
    # LA BANDA 1 E' LA 0 ALL'INDIETRO, non il suo specchio, ed e' la sequenza
    # del C64 cosi' come Michele l'ha data: profilo destro, tre quarti, fronte,
    # e poi gli specchi. Lo specchio intero ribaltava anche il FRONTE, che nel
    # C64 non e' simmetrico: 10 pixel diversi dal fronte del foglio, cioe' uno
    # scatto in ogni mezzo giro verso sinistra. Le luci del giro sono
    # simmetriche, quindi all'indietro restano giuste.
    a_sinistra = a_destra[::-1]
    return [a_destra, a_sinistra]


def verifica_giro(fg, g, celle):
    """I cinque fotogrammi tutti diversi (se due combaciano il giro li' sta
    fermo), e il CORPO del primo e dell'ultimo uguale a quello delle celle di
    volo da cui si parte e a cui si arriva: il foglio ha il getto acceso e il
    giro no, ed e' voluto, quindi si confronta solo dove il giro ha un pixel."""
    guai = []
    est, ovest = 0, fg.bande // 2      # le bande del foglio: E e W
    for b, parte, arriva in ((0, ovest, est), (1, est, ovest)):
        for i in range(GIRO_N):
            for j in range(i + 1, GIRO_N):
                if np.array_equal(g[b][i], g[b][j]):
                    guai.append('giro banda %d: fotogrammi %d e %d uguali' % (b, i, j))
        for k, ott in ((0, parte), (GIRO_N - 1, arriva)):
            c = celle[ott][fg.n_fermo + (k % (fg.frames - fg.n_fermo))]
            d = int(((g[b][k] > 0) & (g[b][k] != c)).sum())
            if d:
                guai.append('giro banda %d fotogramma %d: %d pixel di corpo diversi '
                            'dalla cella di volo' % (b, k, d))
        # IL FRONTE, per il MEZZO GIRO: li' il giro si ferma o comincia, e la
        # cella da cui si parte o a cui si arriva e' il fronte del foglio (N e
        # S). Le luci possono essere altre - in volo lampeggiano comunque - la
        # SAGOMA no, se no il mezzo giro scatterebbe.
        fr = GIRO_N // 2
        for ott in range(fg.bande):
            if fg.ott[ott][0] != 0:
                continue
            for f in (0, fg.n_fermo):
                c = celle[ott][f]
                d = int(((g[b][fr] > 0) & (c == 0)).sum())
                if d:
                    guai.append('giro banda %d, fronte: %d pixel fuori dalla sagoma '
                                'del fronte dell\'ottante %d fotogramma %d'
                                % (b, d, ott, f))
    return guai


def verifica_forma_giro(tab):
    """Il foglio del giro come lo dichiara il sorgente: fotogrammi, bande e
    il fotogramma del fronte, che ScegliPosaArmatura usa per il mezzo giro."""
    guai = []
    if tab['OMINO_ARMAGIRO_FRAMES'] != GIRO_N:
        guai.append('OMINO_ARMAGIRO_FRAMES=%d, il giro ne disegna %d'
                    % (tab['OMINO_ARMAGIRO_FRAMES'], GIRO_N))
    if tab['OMINO_ARMAGIRO_BANDE'] != 2:
        guai.append('OMINO_ARMAGIRO_BANDE=%d, il giro ne disegna 2'
                    % tab['OMINO_ARMAGIRO_BANDE'])
    if tab['ARMA_GIRO_FRONTE'] != GIRO_N // 2:
        guai.append('ARMA_GIRO_FRONTE=%d, ma il fronte e\' il fotogramma %d'
                    % (tab['ARMA_GIRO_FRONTE'], GIRO_N // 2))
    return guai


def armatura_posata(tab, pose):
    """L'armatura quando non la indossa nessuno: di fronte, luci e visiera
    spente, i PIEDI SUL FONDO DELLA CELLA - poggia, non galleggia. Quando la
    si prende si accende e si alza fino alla riga dei piedi del volo."""
    w, h = tab['ARMA_POSATA_W'], tab['ARMA_POSATA_H']
    if (w, h) != (pose.cw, pose.ch):
        raise SystemExit('la cella dell\'armatura posata (%dx%d) deve essere quella '
                         'del player (%dx%d): chi la prende ne prende la X/Y'
                         % (w, h, pose.cw, pose.ch))
    return pose.armatura('fronte', False, False, 0, riga_piedi=h - 1)


# ============================================================ le verifiche ===
def verifica(fg, celle, posata):
    guai = []
    # 1. i getti nascono dentro la sagoma (se no galleggiano) e ne escono
    for nome, dz, chi, fronte in (('giu, profilo', GIU, 'profilo', False),
                                  ('giu, fronte', GIU, 'fronte', True),
                                  ('dietro', DIETRO, 'profilo', False)):
        arm = fg.pose.armatura(chi, True, True)
        for f in range(4):
            s = sbuffo(fg.cw, fg.ch, dz, f, fronte)
            dentro = int(((arm > 0) & (s > 0)).sum())
            visti = int(((arm == 0) & (s > 0)).sum())
            if dentro == 0 or visti < 8:
                guai.append('getto %s fase %d: %d px dentro la sagoma, %d fuori'
                            % (nome, f, dentro, visti))
    # 2. la testa sta nella stessa colonna in tutte le celle
    for b in range(fg.bande):
        for f in range(fg.frames):
            if fg._doppio_centro_testa(celle[b][f]) != fg.asse:
                guai.append('banda %d fotogramma %d: la testa non e\' in colonna' % (b, f))
    # 3. niente sul bordo laterale: li' il blit taglierebbe di netto
    for b in range(fg.bande):
        for f in range(fg.frames):
            xs = np.nonzero(celle[b][f].any(0))[0]
            if xs.min() == 0 or xs.max() == fg.cw - 1:
                guai.append('banda %d fotogramma %d tocca il bordo laterale' % (b, f))
    # 4. la fluttuazione non perde pixel
    for chi in ('profilo', 'fronte'):
        n = {q: int((fg.pose.armatura(chi, True, True, q) > 0).sum()) for q in set(QUOTE_FERMO)}
        if len(set(n.values())) != 1:
            guai.append('%s: la fluttuazione taglia (%s)' % (chi, n))
    # 5. l'armatura posata poggia sul fondo della cella
    ys = np.nonzero(posata.any(1))[0]
    if ys.max() != fg.ch - 1:
        guai.append('l\'armatura posata ha i piedi sulla riga %d e non sul fondo' % ys.max())
    return guai


def verifica_direzione_presa(tab, fg):
    """ARMA_DIREZIONE_PRESA (CostGioco.i) e' un indice di DirectionDeltas, e
    deve cadere su una riga con dx nulla: quelle sono le bande che questo
    script disegna di FRONTE, come l'armatura posata."""
    d = tab['ARMA_DIREZIONE_PRESA']
    if not 0 <= d < len(fg.ott):
        return ['ARMA_DIREZIONE_PRESA=%d, ma DirectionDeltas ha %d righe' % (d, len(fg.ott))]
    if fg.ott[d][0] != 0:
        return ['ARMA_DIREZIONE_PRESA=%d e\' la riga %s di DirectionDeltas: di '
                'profilo, non di fronte come l\'armatura posata' % (d, fg.ott[d])]
    return []


def verifica_partenza(tab):
    """La casella di partenza dell'armatura, sulla mappa VERA: la cella
    libera e qualcosa di solido sotto. L'assemblatore non lo puo' sapere, e uno
    spawn dentro un muro e' un difetto che in questo progetto e' gia' costato
    due volte."""
    k = tab['ARMA_PARTENZA_MAPPA']
    col, riga = tab['ARMA_PARTENZA_COL'], tab['ARMA_PARTENZA_RIGA']
    fogli, blocchi = mappemod.leggi_fonte()
    if not 0 <= k < len(blocchi):
        return ['ARMA_PARTENZA_MAPPA=%d, ma i blocchi sono %d' % (k, len(blocchi))], None
    nome = blocchi[k][0]
    cols, righe = tab['MAPPA_COLS'], tab['MAPPA_ROWS']
    import struct
    p = os.path.join(RADICE, 'grafica', nome + '.raw')
    d = open(p, 'rb').read()
    v = struct.unpack('>%dH' % (cols * righe), d)
    griglia = [list(v[r * cols:(r + 1) * cols]) for r in range(righe)]
    foglio_raw, foglio_n = mappamod.foglio_di(nome)
    flags = mappamod.leggi_tileflags(foglio_n)
    boxc, boxr = tab['ARMA_POSATA_W'] // 16, tab['ARMA_POSATA_H'] // 16

    def solido(c, r):
        if not (0 <= c < cols and 0 <= r < righe):
            return False
        t = griglia[r][c]
        return t < len(flags) and flags[t] != 0
    guai = []
    occupate = [(col + dc, riga + dr) for dc in range(boxc) for dr in range(boxr)
                if solido(col + dc, riga + dr)]
    if occupate:
        guai.append('la cella dell\'armatura in %s (%d,%d) copre tile solide: %s'
                    % (nome, col, riga, occupate))
    if not any(solido(col + dc, riga + boxr) for dc in range(boxc)):
        guai.append('sotto l\'armatura in %s (%d,%d) non c\'e\' niente di solido'
                    % (nome, col, riga))
    sotto = [griglia[riga + boxr][col + dc] for dc in range(boxc)]
    return guai, '%s (blocco %d), colonne %d-%d righe %d-%d, sotto le tile %s' % (
        nome, k, col, col + boxc - 1, riga, riga + boxr - 1, sotto)


# ============================================================= scrittura ===
def indici_palette(tab, pal):
    """Valore locale -> indice di palette, cercando i COLORI nella palette del
    gioco. Il legame tinta<->indice vive nel blocco copper: qui si ritrova."""
    voluti = {OMBRA: 'ARMA_C1_RGB', SCURO: 'ARMA_C2_RGB', MEDIO: 'ARMA_C3_RGB',
              LUCE: 'ARMA_C4_RGB', ROSSA: 'ARMA_ROSSA_RGB', BLU: 'ARMA_BLU_RGB',
              NERO: None}
    out = {VUOTO: 0}
    for loc, nome in voluti.items():
        # NERO non ha una EQU sua: e' il nero (0,0,0), cioe' la voce nera
        # opaca che usano gia' i fogli dell'omino. La voce 0 e' il fondo e
        # resta fuori dalla ricerca come tutte le altre.
        rgb = (0, 0, 0) if nome is None else grafica.rgb24(tab[nome])
        if nome is None:
            nome = 'il nero opaco'
        trovati = [i for i in range(1, len(pal)) if tuple(pal[i]) == rgb]
        if len(trovati) != 1:
            raise SystemExit('%s = %s: nella palette del gioco compare %d volte, '
                             'deve comparire una volta sola'
                             % (nome, rgb, len(trovati)))
        out[loc] = trovati[0]
    return out


def _planare(img, w, h):
    """I byte che salva() scriverebbe nel .raw: piani separati, PIANI piani.
    Serve solo al confronto col file che c'e' gia'."""
    rowb = w // 8
    psz = rowb * h
    d = bytearray(psz * PIANI)
    for y in range(h):
        for x in range(w):
            v = int(img[y][x])
            for k in range(PIANI):
                if (v >> k) & 1:
                    d[k * psz + y * rowb + (x >> 3)] |= 1 << (7 - (x & 7))
    return bytes(d)


def anteprima(path, img, pal_loc, z=4):
    rgb = np.array([pal_loc[i] for i in range(N_VALORI)], np.uint8)
    Image.fromarray(rgb[img]).resize((img.shape[1] * z, img.shape[0] * z),
                                     Image.NEAREST).save(path)


def main():
    guarda = '--guarda' in sys.argv[1:]
    tab = valori.leggi()
    fg = Foglio(tab)
    celle = fg.celle()
    posata = armatura_posata(tab, fg.pose)

    print('fotogrammi C64 letti: profilo, tre quarti, fronte; asse del corpo %d'
          % fg.asse)
    print('foglio %dx%d: %d fotogrammi (%d da fermo) x %d bande'
          % (fg.sw, fg.sh, fg.frames, fg.n_fermo, fg.bande))
    distinte = len(set(celle[b][f].tobytes() for b in range(fg.bande) for f in range(fg.frames)))
    print('celle distinte: %d su %d' % (distinte, fg.bande * fg.frames))

    g = giro(fg)
    guai = (verifica(fg, celle, posata) + verifica_direzione_presa(tab, fg)
            + verifica_giro(fg, g, celle) + verifica_forma_giro(tab))
    g2, dove = verifica_partenza(tab)
    guai += g2
    if dove:
        print('partenza: %s' % dove)
    if guai:
        print('\nNON SCRIVO:')
        for g in guai:
            print('  - ' + g)
        return 1
    print('verifiche: getti dentro la sagoma e visibili, testa in colonna in '
          'tutte le celle, niente sul bordo, la fluttuazione non taglia, '
          'l\'armatura posata poggia, la partenza e\' libera e ha il pavimento '
          'sotto, la direzione della presa e\' una vista di fronte, il giro ha '
          'cinque fotogrammi diversi e combacia col foglio ai due capi')

    pal = mappamod.palette_gioco(tab)
    idx = indici_palette(tab, pal)
    print('indici di palette, ritrovati per colore: %s'
          % ', '.join('%s=%d' % (n, idx[v]) for n, v in
                      (('ombra', OMBRA), ('scuro', SCURO), ('medio', MEDIO),
                       ('luce', LUCE), ('rossa', ROSSA), ('blu', BLU),
                       ('nero', NERO))))
    lut = np.zeros(N_VALORI, np.uint8)
    for loc, i in idx.items():
        lut[loc] = i
    foglio = lut[fg.montato(celle)]
    pw, ph = tab['ARMA_POSATA_SHEET_W'], tab['ARMA_POSATA_SHEET_H']
    fposata = np.zeros((ph, pw), np.uint8)
    fposata[:, :fg.cw] = lut[posata]

    pal_loc = [pal[idx[v]] if v else (26, 26, 52) for v in range(N_VALORI)]
    d_ant = os.path.join(RADICE, 'risorse', 'grafica')
    os.makedirs(d_ant, exist_ok=True)
    anteprima(os.path.join(d_ant, 'armatura-foglio.png'), fg.montato(celle), pal_loc)
    anteprima(os.path.join(d_ant, 'armatura-posata.png'), posata, pal_loc, z=8)
    striscia = np.zeros((2 * fg.ch, GIRO_N * fg.cw), np.uint8)
    for b in range(2):
        for k in range(GIRO_N):
            striscia[b * fg.ch:(b + 1) * fg.ch, k * fg.cw:(k + 1) * fg.cw] = g[b][k]
    anteprima(os.path.join(d_ant, 'armatura-giro.png'), striscia, pal_loc)
    print('anteprime: risorse/grafica/armatura-foglio.png, armatura-posata.png, '
          'armatura-giro.png')
    # IL FOGLIO DEL GIRO: lo slot e' l'arte piu' la word di stacco a destra,
    # come negli altri fogli; una banda per riga di bande.
    gw, gh = tab['OMINO_ARMAGIRO_SHEET_W'], tab['OMINO_ARMAGIRO_SHEET_H']
    gslot = gw // GIRO_N
    fgiro = np.zeros((gh, gw), np.uint8)
    for b in range(2):
        for k in range(GIRO_N):
            fgiro[b * fg.ch:(b + 1) * fg.ch, k * gslot:k * gslot + fg.cw] = lut[g[b][k]]
    # IL CONFRONTO COL .raw CHE C'E' GIA'. Dice se rigenerare cambierebbe
    # qualcosa, ed e' anche la prova che le sorgenti PNG sul disco danno gli
    # stessi pixel da cui e' uscito il .raw: il ponte fra la sessione e il
    # disco RICODIFICA le immagini (i PNG arrivano sul disco piu' grandi di
    # come partono), e un PNG ricodificato male cambierebbe l'arte in silenzio.
    fogli = (('OminoArmatura.raw', foglio, fg.sw, fg.sh),
             ('OminoArmaGiro.raw', fgiro, gw, gh),
             ('ArmaturaPosata.raw', fposata, pw, ph))
    for nome, img, w, h in fogli:
        path = os.path.join(RADICE, 'grafica', nome)
        if not os.path.isfile(path):
            print('%s: non c\'e\' ancora' % nome)
            continue
        vecchi = open(path, 'rb').read()
        nuovi = _planare(img, w, h)
        if vecchi == nuovi:
            print('%s: identico a quello su disco' % nome)
        else:
            diversi = sum(1 for a, b in zip(vecchi, nuovi) if a != b)
            print('%s: DIVERSO da quello su disco (%d byte su %d, lunghezze %d e %d)'
                  % (nome, diversi + abs(len(vecchi) - len(nuovi)), len(nuovi),
                     len(vecchi), len(nuovi)))
    if guarda:
        print('--guarda: non scrivo niente')
        return 0

    for nome, img, w, h in fogli:
        path = os.path.join(RADICE, 'grafica', nome)
        vecchio = copie.metti_da_parte(path, sposta=True, numera=True)
        if vecchio:
            print('il %s di prima e\' in %s' % (nome, os.path.relpath(vecchio, RADICE)))
        n_raw, n_iff, p_iff = grafica.salva(path, img.tolist(), w, h, PIANI, pal)
        atteso = (w // 8) * h * PIANI
        if n_raw != atteso:
            raise SystemExit('ERRORE: %s e\' %d byte invece di %d' % (nome, n_raw, atteso))
        print('scritti: grafica/%s (%d byte) e %s (%d byte)'
              % (nome, n_raw, os.path.relpath(p_iff, RADICE), n_iff))
    return 0


if __name__ == '__main__':
    sys.exit(main())
