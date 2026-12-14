#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================================
# omino-da-gif.py - i fogli VERI del player, ricavati dalle GIF del disegnatore.
#
# USO (dalla cartella Megagame):
#   py tools\omino-da-gif.py --tutti        rifa' idle, cammino, corsa e salto
#   py tools\omino-da-gif.py OminoCorsa.raw uno solo
#   py tools\omino-da-gif.py --guarda       dice cosa farebbe e non scrive
#   py tools\omino-da-gif.py --anteprima    scrive anche le GIF di prova
#
# PRENDE IL POSTO DI genera-omino.py per questi quattro fogli. L'altro resta:
# fa ancora il segnaposto numerato di lancio e armatura, che arte non hanno, e
# fa le bande dell'idle che le GIF non coprono. Da oggi pero' genera-omino.py
# si rifiuta di sovrascrivere un foglio che non e' un suo segnaposto: il
# controllo e' li', non nella memoria di chi lancia i comandi.
#
# DIPENDENZE: solo PIL, che il progetto usa gia' (tools/mappa.py). Niente
# numpy: una dipendenza nuova su una macchina che assembla con Devpac e'
# tempo perso al primo errore di import.
#
# ---------------------------------------------------------------- le sorgenti
# Tre GIF in risorse/grafica/, una per sequenza, 448x512 a blocchi di 4 px
# (cioe' 112x128 pixel logici). Il personaggio guarda a SINISTRA: la banda SX
# e' la GIF com'e', la banda DX e' il suo specchio. Lo sfondo della GIF diventa
# l'indice 0, che e' la trasparenza del BOB.
#
# -------------------------------------------------------- quanto grande esce
# UN NUMERO SOLO, ALTEZZA_OMINO, e tutto il resto discende. L'altezza
# dell'omino in piedi NELLA SORGENTE si MISURA sulla GIF invece di scriverla
# qui, cosi' il giorno che arriva una GIF disegnata piu' grande la scala si
# aggiusta da sola.
#
# PERCHE' 42 E NON 48. Un omino alto 48 px non ci sta in una cella larga 32
# quando apre le gambe: nella sorgente la falcata della corsa e' larga 45 px e
# quella del salto 53, cioe' 37 e 43 una volta ridotte. Misurato: a 48 px il
# salto perde 603 pixel su 11 fotogrammi di 14, il peggiore 120. A 42 il
# cammino non perde niente, la corsa perde 30 px in tutto e il salto 112 - le
# punte dei piedi nelle pose piu' aperte. La soluzione senza tagli e' una cella
# 48x48, cioe' OMINO_W a 48 e il box di collisione staccato: e' sul tavolo, non
# e' stata scelta.
#
# ---------------------------------------------------------------- i colori
# NON SI INVENTANO E NON SI RICOPIANO. Ogni tinta della GIF si cerca nella
# palette del gioco PER CORRISPONDENZA ESATTA, e se una non c'e' lo strumento
# si ferma dicendo quale: il legame tinta<->indice vive solo nel blocco copper
# di Chip.i. Sei tinte ce le ha messe OMINO_C*_RGB in CostDisplay.i, le altre
# quattro (il nero e tre accenti) c'erano gia'.
#
# REGOLA 14: si scrive con `salva` di tools/grafica.py, che produce ANCHE
# l'.iff in risorse/grafica/. REGOLA 15: il foglio di prima viene messo da
# parte, mai sovrascritto e basta.
# ============================================================================
import importlib.util
import os
import sys

from PIL import Image, ImageChops, ImageSequence

QUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, QUI)
import copie
import valori


def _modulo(nome, file):
    sp = importlib.util.spec_from_file_location(nome, os.path.join(QUI, file))
    mo = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(mo)
    return mo


mappa = _modulo('mappa', 'mappa.py')
grafica = _modulo('grafica', 'grafica.py')
# Il segnaposto numerato serve ancora: le bande dell'idle che le GIF non hanno
# (GIU e la quarta) restano quelle, e il disegno lo fa la sua funzione, non una
# seconda copia qui.
segna = _modulo('segna', 'genera-omino.py')

RADICE = valori.RADICE
PIANI = 5
GIF_DIR = os.path.join('risorse', 'grafica')

# L'UNICA manopola: quanto e' alto l'omino in piedi, in pixel di gioco.
# Deve stare in OMINO_H, e il margine che avanza e' aria sopra la testa.
ALTEZZA_OMINO = 42

# DOVE SI MISURA L'OMINO IN PIEDI, e perche' una sola volta per tutti i fogli.
# La scala DEVE essere la stessa nelle quattro sequenze: se ogni GIF si
# misurasse da sola, l'omino cambierebbe taglia passando dal cammino alla
# corsa. Succederebbe davvero - nella GIF della corsa non c'e' nessuna posa in
# piedi e il fotogramma piu' raccolto e' alto 55 px invece di 59, cioe' scala
# 0.76 invece di 0.71 e un omino piu' alto di tre pixel appena parte la rampa
# del passo. Percio' si misura UNA volta, sulla GIF del cammino, che e' l'unica
# con una posa in piedi vera.
GIF_RIFERIMENTO = 'omino-cammino.gif'

# Il blocco della GIF: 4 px di schermo per 1 px logico. Si VERIFICA, non si
# suppone.
BLOCCO = 4

# Sotto questa copertura il pixel ridotto e' sfondo. Mezzo pixel: la sagoma
# esce ne' gonfia ne' rosicchiata.
SOGLIA = 0.5

# ------------------------------------------------------------------ i fogli
# 'gif'         quale GIF
# 'pref'        il prefisso delle EQU che descrivono il foglio
# 'fotogrammi'  quali fotogrammi della GIF, nell'ordine in cui vanno nel foglio
# Gli elenchi di fotogrammi sono una SCELTA, e il perche' sta qui accanto.
SHEET = {
    # Il cammino nella GIF e' un ciclo intero: DUE falcate in 16 fotogrammi.
    # Ne serve una sola, perche' otto fotogrammi per CAMM_DELAY=3 quadri a
    # PASSO_LENTO=1 px fanno 24 px di strada, e la falcata disegnata, ridotta,
    # ne misura circa 22: i piedi non pattinano. La seconda meta' (8..15) e'
    # preferita alla prima perche' la prima ha due pose quasi identiche in
    # testa (f0 e f1 differiscono di 385 px su circa 900 accesi) e quella pausa,
    # a otto fotogrammi, si vedrebbe.
    'OminoCammino.raw': dict(gif='omino-cammino.gif', pref='OMINO_CAMM',
                             fotogrammi=[8, 9, 10, 11, 12, 13, 14, 15]),
    # La corsa e' anche lei un ciclo intero, ma in 11 fotogrammi: due falcate
    # da cinque e mezzo. Otto slot vogliono quattro fotogrammi per falcata,
    # presi a passo regolare dentro ognuna. 8 per CORSA_DELAY=2 quadri a
    # PASSO_VELOCE=2 px fanno 32 px di strada contro una falcata disegnata di
    # 32: torna.
    'OminoCorsa.raw': dict(gif='omino-corsa.gif', pref='OMINO_CORSA',
                           fotogrammi=[0, 1, 3, 4, 5, 6, 8, 9]),
    # Il salto: la GIF ha 14 fotogrammi ma il 13 e' identico allo 0, quindi le
    # pose distinte sono 13 e ci stanno tutte. La divisione in gruppi la
    # dettano le EQU SALTO_N_*: 0,1,2 lo stacco (raccolta, spinta, distacco),
    # da 3 a 9 il volo, 10,11,12 l'atterraggio. Qui si controlla solo che i
    # conti tornino.
    'OminoSalto.raw': dict(gif='omino-salto.gif', pref='OMINO_SALTO',
                           fotogrammi=list(range(13))),
    # L'IDLE non ha una GIF sua: sono le quattro pose a gambe quasi unite del
    # cammino, nell'ordine che rende minima la somma degli scarti fra un
    # fotogramma e il successivo (1543 px contro i 1545 e 1658 delle altre due
    # disposizioni possibili). E' un rattoppo DICHIARATO, non un'animazione
    # disegnata: a schermo somma di essere un passo sul posto piu' che un
    # respiro, e regge finche' non arriva una GIF di idle vero.
    'OminoIdle.raw': dict(gif='omino-cammino.gif', pref='OMINO_IDLE',
                          fotogrammi=[15, 0, 1, 8]),
}
ORDINE = ['OminoIdle.raw', 'OminoCammino.raw', 'OminoCorsa.raw', 'OminoSalto.raw']

# L'etichetta della cella in alto a sinistra delle bande di segnaposto: si
# legge da genera-omino.py invece di ripeterla.
SEQ_IDLE = segna.SHEET['OminoIdle.raw']['seq']


# ------------------------------------------------------------ lettura GIF
def leggi_gif(nome):
    """I fotogrammi logici di una GIF, come immagini RGB 112x128."""
    path = os.path.join(RADICE, GIF_DIR, nome)
    if not os.path.exists(path):
        raise SystemExit('manca %s. Le GIF del personaggio stanno in %s: sono '
                         'la sorgente, e senza non si rigenera niente.'
                         % (os.path.relpath(path, RADICE), GIF_DIR))
    im = Image.open(path)
    fuori = []
    for f in ImageSequence.Iterator(im):
        g = f.convert('RGB')
        if g.width % BLOCCO or g.height % BLOCCO:
            raise SystemExit('%s e\' %dx%d, non divisibile per il blocco %d'
                             % (nome, g.width, g.height, BLOCCO))
        piccolo = g.resize((g.width // BLOCCO, g.height // BLOCCO), Image.NEAREST)
        # il blocco si VERIFICA: ringrandendo si deve riottenere l'originale
        if ImageChops.difference(
                piccolo.resize(g.size, Image.NEAREST), g).getbbox() is not None:
            raise SystemExit('%s non e\' a blocchi di %d px: la riduzione '
                             'perderebbe pixel. Controlla come e\' stata '
                             'salvata.' % (nome, BLOCCO))
        fuori.append(piccolo)
    return fuori


def sfondo(fr):
    """Il colore di fondo: quello dell'angolo, confermato come il piu' diffuso."""
    c = fr[0].getpixel((0, 0))
    quanti = sum(n for n, v in fr[0].getcolors(1 << 16) if v == c)
    tot = fr[0].width * fr[0].height
    if quanti * 2 < tot:
        raise SystemExit('il colore dell\'angolo %s copre solo il %d%% del '
                         'primo fotogramma: non e\' lo sfondo.'
                         % (c, 100 * quanti // tot))
    return c


def maschera(im, bg):
    """'L' a 255 dove c'e' il personaggio, 0 sullo sfondo."""
    piatto = Image.new('RGB', im.size, bg)
    d = ImageChops.difference(im, piatto).convert('L')
    return d.point(lambda v: 255 if v else 0)


def riquadro(mm):
    """(x0, y0, x1, y1) inclusivi della sagoma."""
    b = mm.getbbox()
    if b is None:
        raise SystemExit('un fotogramma e\' tutto sfondo')
    return b[0], b[1], b[2] - 1, b[3] - 1


def centro_alto(mm):
    """Centroide x del terzo superiore: testa e torace, che non sbracciano.

    E' l'ancora orizzontale. La scatola intera non va bene perche' si allarga
    e si stringe con le gambe, e l'omino ballerebbe dentro la cella."""
    x0, y0, x1, y1 = riquadro(mm)
    lim = y0 + (y1 - y0) // 3
    px = mm.load()
    somma = n = 0
    for y in range(y0, lim + 1):
        for x in range(x0, x1 + 1):
            if px[x, y]:
                somma += x
                n += 1
    return float(somma) / n


# ------------------------------------------------------ riduzione e colori
def riduci(im, mm, s):
    """(colore, copertura) ridotti con media d'area, SENZA sbavature di fondo.

    Il trucco e' che lo sfondo diventa nero E trasparente: la media d'area di
    PIL fa la media di ogni canale per conto suo, quindi il colore medio esce
    gia' premoltiplicato e basta dividerlo per la copertura per riavere il
    colore vero del personaggio. Senza, il bordo della sagoma si sporcherebbe
    del colore del fondo."""
    nero = Image.new('RGB', im.size, (0, 0, 0))
    rgba = Image.composite(im, nero, mm).convert('RGBA')
    rgba.putalpha(mm)
    pic = rgba.resize((max(1, int(round(im.width * s))),
                       max(1, int(round(im.height * s)))), Image.BOX)
    return pic


def tavola_tinte(fr, bg, pal):
    """{tinta: indice di palette}, per corrispondenza ESATTA.

    Si ferma se una tinta in palette non c'e': e' il controllo che tiene il
    colore in un posto solo."""
    tinte = set()
    for im in fr:
        tinte |= {c for _, c in im.getcolors(1 << 16)}
    fuori = {}
    for t in sorted(tinte):
        if t == bg:
            continue
        dove = [i for i in range(len(pal)) if tuple(pal[i]) == t]
        if not dove:
            raise SystemExit(
                'la tinta #%02x%02x%02x della GIF non e\' in palette. Mettila '
                'in una voce libera di GamePalHi/GamePalLo (vedi OMINO_C*_RGB '
                'in CostDisplay.i) invece di farmela approssimare qui.' % t)
        fuori[t] = dove[0]
    return fuori


def cella_da_fotogramma(im, mm, s, x_rif, terra, W, H, pal, ammessi):
    """Una cella H x W di indici: piedi sul bordo basso, corpo centrato.

    Torna anche quanti pixel accesi sono rimasti fuori dalla cella, che e' il
    numero da guardare: e' quanto la cella taglia via del disegno."""
    pic = riduci(im, mm, s)
    px = pic.load()
    ox = int(round(W / 2.0 - x_rif * s))
    oy = int(round(H - terra * s))
    out = [[0] * W for _ in range(H)]
    tav = [(pal[i][0], pal[i][1], pal[i][2], i) for i in ammessi]
    dentro = fuori = 0
    for y in range(pic.height):
        for x in range(pic.width):
            r, g, b, a = px[x, y]
            if a < SOGLIA * 255:
                continue
            cx, cy = x + ox, y + oy
            if not (0 <= cx < W and 0 <= cy < H):
                fuori += 1
                continue
            # il colore premoltiplicato torna vero dividendolo per la copertura
            r, g, b = r * 255 // a, g * 255 // a, b * 255 // a
            best = None
            bd = 1 << 30
            for pr, pg, pb, i in tav:
                d = (r - pr) ** 2 + (g - pg) ** 2 + (b - pb) ** 2
                if d < bd:
                    bd, best = d, i
            out[cy][cx] = best
            dentro += 1
    return out, fuori


# ------------------------------------------------- le bande di segnaposto
def cella_segnaposto(pal, W, H, f, dx, dy, seq):
    """Un fotogramma di segnaposto numerato, col disegno di genera-omino.py.

    Serve alle bande dell'idle che le GIF non hanno (GIU e la quarta). Tenerlo
    visibile e' voluto: se a schermo l'omino diventa un blocco arancione
    numerato, sta mostrando una banda per cui arte non c'e'."""
    fondo, _ = segna.indice_fondo(pal, 'arancio')
    segno = segna.indici_colore(pal)[1]
    giu = segna.RESPIRO[f % len(segna.RESPIRO)]
    c = segna.cella(f, dx, dy, fondo, segno, giu)
    c_seq = segna.cella(seq, dx, dy, fondo, segno, giu)
    out = [[0] * W for _ in range(H)]
    for cy in range(H // segna.CELLA):
        for cx in range(W // segna.CELLA):
            src = c_seq if (cx == 0 and cy == 0) else c
            for y in range(segna.CELLA):
                for x in range(segna.CELLA):
                    out[cy * segna.CELLA + y][cx * segna.CELLA + x] = src[y][x]
    return out


# ------------------------------------------------------------------ il giro
def scala_e_terra():
    """(scala, riga dei piedi, altezza in piedi), misurate UNA volta.

    Controlla anche che le GIF abbiano i piedi sulla stessa riga: se non ce li
    hanno non sono lo stesso personaggio inquadrato allo stesso modo, e
    allinearle per i piedi farebbe saltare l'omino cambiando posa."""
    fr = leggi_gif(GIF_RIFERIMENTO)
    bg = sfondo(fr)
    mm = [maschera(im, bg) for im in fr]
    terra = max(riquadro(m)[3] for m in mm)
    # l'omino in piedi e' il fotogramma piu' STRETTO: gambe unite
    i_fermo = min(range(len(mm)), key=lambda i: riquadro(mm[i])[2] - riquadro(mm[i])[0])
    x0, y0, x1, y1 = riquadro(mm[i_fermo])
    alto = y1 - y0 + 1
    for g in sorted({s['gif'] for s in SHEET.values()}):
        if g == GIF_RIFERIMENTO:
            continue
        b = leggi_gif(g)
        s2 = sfondo(b)
        t2 = max(riquadro(maschera(im, s2))[3] for im in b)
        if t2 != terra:
            raise SystemExit(
                '%s ha i piedi alla riga %d e %s alla %d. Le GIF vanno '
                'inquadrate sulla stessa linea di terra, se no l\'omino salta '
                'cambiando posa.' % (g, t2, GIF_RIFERIMENTO, terra))
    return float(ALTEZZA_OMINO) / alto, terra, alto


def uno(nome, tab, pal, guarda, anteprima, s, terra, alto_sorg):
    spec = SHEET[nome]
    pref = spec['pref']
    W, H = tab['OMINO_W'], tab['OMINO_H']
    SW, SH = tab[pref + '_SHEET_W'], tab[pref + '_SHEET_H']
    FRAMES, BANDE = tab[pref + '_FRAMES'], tab[pref + '_BANDE']
    slot = SW // FRAMES
    if SH != H * BANDE:
        raise SystemExit('%s_SHEET_H=%d non torna con OMINO_H*%s_BANDE=%d'
                         % (pref, SH, pref, H * BANDE))
    if len(spec['fotogrammi']) != FRAMES:
        raise SystemExit('%s: ho elencato %d fotogrammi ma %s_FRAMES dice %d. '
                         'Sono due dichiarazioni della stessa cosa, e una '
                         'delle due e\' sbagliata.'
                         % (nome, len(spec['fotogrammi']), pref, FRAMES))
    if ALTEZZA_OMINO > H:
        raise SystemExit('ALTEZZA_OMINO=%d non ci sta in OMINO_H=%d'
                         % (ALTEZZA_OMINO, H))

    fr = leggi_gif(spec['gif'])
    bg = sfondo(fr)
    scelti = spec['fotogrammi']
    if max(scelti) >= len(fr):
        raise SystemExit('%s: ho chiesto il fotogramma %d ma %s ne ha %d'
                         % (nome, max(scelti), spec['gif'], len(fr)))
    mm = {i: maschera(fr[i], bg) for i in scelti}
    tinte = tavola_tinte([fr[i] for i in scelti], bg, pal)
    ammessi = sorted(set(tinte.values()))
    if max(ammessi) >= 1 << PIANI:
        raise SystemExit('indice %d fuori dai %d piani dello sheet'
                         % (max(ammessi), PIANI))
    # L'ancora orizzontale e' la MEDIA sui fotogrammi scelti: cosi' le quattro
    # sequenze si allineano fra loro, e lo scarto DENTRO una sequenza - la
    # pendenza della corsa, la traslazione del salto - resta come e' disegnato.
    x_rif = sum(centro_alto(mm[i]) for i in scelti) / len(scelti)

    print('%s: %dx%d px per frame, %d fotogrammi x %d bande, foglio %dx%d'
          % (nome, W, H, FRAMES, BANDE, SW, SH))
    print('  da %s, terra alla riga %d; scala %.4f (misurata su %s: in piedi '
          '%d px -> %d) in una cella alta %d'
          % (spec['gif'], terra, s, GIF_RIFERIMENTO, alto_sorg, ALTEZZA_OMINO, H))
    print('  fotogrammi presi: %s' % ', '.join(str(v) for v in scelti))
    print('  tinte -> indici: %s'
          % ', '.join('#%02x%02x%02x=%d' % (t[0], t[1], t[2], i)
                      for t, i in sorted(tinte.items(), key=lambda kv: kv[1])))

    # ---- le due bande con l'arte: SX come disegnata, DX allo specchio ----
    celle_sx, perduti = [], []
    for i in scelti:
        c, p = cella_da_fotogramma(fr[i], mm[i], s, x_rif, terra, W, H, pal, ammessi)
        celle_sx.append(c)
        perduti.append(p)
    celle_dx = [[r[::-1] for r in c] for c in celle_sx]
    print('  pixel persi fuori dalla cella: %d in tutto, %d nel peggiore '
          '(fotogramma %d della GIF)'
          % (sum(perduti), max(perduti), scelti[perduti.index(max(perduti))]))

    bande = {tab['BANDA_DX']: celle_dx, tab['BANDA_SX']: celle_sx}
    versi = segna.versi(tab, BANDE)
    foglio = [[0] * SW for _ in range(SH)]
    for b in range(BANDE):
        for f in range(FRAMES):
            if b in bande:
                c = bande[b][f]
            else:
                # banda senza arte: segnaposto numerato, con la freccia che
                # punta dove dicono le EQU BANDA_* (le legge genera-omino.py)
                c = cella_segnaposto(pal, W, H, f, versi[b][0], versi[b][1],
                                     SEQ_IDLE)
            for y in range(H):
                riga = foglio[b * H + y]
                riga[f * slot:f * slot + W] = c[y]

    path = os.path.join(RADICE, 'grafica', nome)
    atteso = (SW // 8) * SH * PIANI
    if guarda:
        print('  --guarda: non scrivo. Verrebbero %d byte.' % atteso)
        return
    vecchio = copie.metti_da_parte(path, sposta=True, numera=True)
    if vecchio:
        print('  il %s di prima e\' in %s'
              % (nome, os.path.relpath(vecchio, RADICE)))
    n_raw, n_iff, p_iff = grafica.salva(path, foglio, SW, SH, PIANI, pal)
    if n_raw != atteso:
        raise SystemExit('ERRORE: %d byte invece di %d' % (n_raw, atteso))
    print('  scritti: grafica/%s (%d byte) e %s (%d byte); corrisponde a '
          '%s_SHEET_W/8 * %s_SHEET_H * %d piani, la guardia in Chip.i torna.'
          % (nome, n_raw, os.path.relpath(p_iff, RADICE), n_iff, pref, pref,
             PIANI))
    if anteprima:
        scrivi_anteprima(nome, celle_sx, celle_dx, pal)


def scrivi_anteprima(nome, celle_sx, celle_dx, pal, k=4):
    """Una GIF animata per guardare la sequenza, in risorse/grafica/.

    Non e' un doppione dell'.iff: l'.iff e' il foglio da ritoccare, questa e'
    il movimento, che su un foglio fermo non si vede."""
    quadri = []
    H = len(celle_sx[0])
    W = len(celle_sx[0][0])
    for cs, cd in zip(celle_sx, celle_dx):
        im = Image.new('RGB', (W * 2 + 4, H), (28, 28, 48))
        px = im.load()
        for y in range(H):
            for x in range(W):
                if cs[y][x]:
                    px[x, y] = tuple(pal[cs[y][x]])
                if cd[y][x]:
                    px[W + 4 + x, y] = tuple(pal[cd[y][x]])
        quadri.append(im.resize((im.width * k, im.height * k), Image.NEAREST))
    out = os.path.join(RADICE, GIF_DIR, os.path.splitext(nome)[0] + '-prova.gif')
    quadri[0].save(out, save_all=True, append_images=quadri[1:],
                   duration=100, loop=0)
    print('  anteprima: %s' % os.path.relpath(out, RADICE))


def main():
    arg = sys.argv[1:]
    guarda = '--guarda' in arg
    anteprima = '--anteprima' in arg
    nomi = [x for x in arg if x.endswith('.raw')]
    quali = nomi or ORDINE
    for n in quali:
        if n not in SHEET:
            raise SystemExit('non so da quale GIF viene %s. I fogli che '
                             'conosco: %s' % (n, ', '.join(ORDINE)))
    tab = valori.leggi()
    pal = mappa.palette_gioco(tab)
    s, terra, alto = scala_e_terra()
    for n in quali:
        uno(n, tab, pal, guarda, anteprima, s, terra, alto)
        print()
    return 0


if __name__ == '__main__':
    sys.exit(main())
