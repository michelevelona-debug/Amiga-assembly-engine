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
# DUE FORME, perche' due cose diverse.
#
# TRE GIF in risorse/grafica/, una per sequenza in movimento: cammino, corsa,
# salto. Sono 448x512 a blocchi di 4 px (cioe' 112x128 pixel logici) e i
# fotogrammi sono i MOMENTI di un movimento. Il personaggio guarda a SINISTRA:
# la banda SX e' la GIF com'e', la banda DX e' il suo specchio.
#
# UN PNG per l'idle, `omino-idle.png`: non e' un movimento, sono QUATTRO POSE
# IN PIEDI - di fianco a destra, di fianco a sinistra, di fronte, di spalle -
# messe in una griglia. Le quattro pose vanno nelle quattro BANDE, non nei
# quattro fotogrammi, e i fotogrammi li fa il respiro (vedi piu' sotto). Due
# conseguenze volute: la banda GIU dell'idle non e' piu' un segnaposto, e la
# banda DX e' un disegno vero invece dello specchio di quello SX.
#
# Lo sfondo, in tutte e due le forme, diventa l'indice 0, che e' la
# trasparenza del BOB.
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

# Il blocco della sorgente: 4 px di schermo per 1 px logico. Si VERIFICA, non
# si suppone.
BLOCCO = 4

# Quanto puo' differire l'altezza dell'omino fra una sorgente e l'altra prima
# che diventi un errore. Due pixel: il PNG dell'idle lo disegna alto 60 e le
# GIF 59, ed e' la stessa statura con un capello in piu'. Dieci sarebbero due
# personaggi diversi.
SCARTO_ALTEZZA = 2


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
    # LA CADUTA prende dalla GIF del salto le pose che servono a CADERE, non a
    # saltare: la 9 scende dritta, la 10, 11 e 12 sono l'atterraggio -
    # accovacciato, in risalita, in piedi - che sono gia' disegnati e non
    # adattati. Restano fuori tutte le pose del balzo, dalla 3 alla 8: sono
    # corpi raccolti con le gambe piegate sotto, e su una caduta erano il
    # difetto che si vedeva, anche perche' il volo del salto CICLA e su una
    # caduta lunga il corpo si riraggomitolava a mezz'aria.
    'OminoCaduta.raw': dict(gif='omino-salto.gif', pref='OMINO_CADUTA',
                            fotogrammi=[9, 10, 11, 12]),
    # L'IDLE viene dal PNG: quattro pose in piedi, una per banda.
    # `celle` dice quale cella della griglia va in quale banda, e i NOMI delle
    # bande si leggono dalle EQU - se un giorno BANDA_SX e BANDA_GIU si
    # scambiano, il foglio segue invece di uscire girato.
    # La riga 0 della griglia e' lo stesso disegno con la palette VECCHIA, che
    # Michele ha mandato per confronto: non si usa, e se per sbaglio la si
    # scegliesse lo strumento si fermerebbe da solo, perche' #444444 e #555555
    # in palette non ci sono piu' (sono le voci che il personaggio si e' preso).
    # QUALE CELLA GUARDA DOVE non si e' deciso a occhio, e per una buona
    # ragione: a occhio era venuto il contrario. Le due pose di profilo si
    # somigliano troppo per distinguerle guardandole, e la direzione del piede
    # e del busto differiscono di mezzo pixel. Si e' misurato: la sagoma di
    # ogni posa, normalizzata, confrontata con la posa in piedi del cammino,
    # che guarda a sinistra. Cella 0 le somiglia (0.189) e alla sua specchiata
    # no (0.302); cella 1 esattamente il contrario. Quindi cella 0 = SX.
    'OminoIdle.raw': dict(png='omino-idle.png', pref='OMINO_IDLE',
                          griglia=(2, 4), riga=1,
                          celle={'BANDA_SX': 0, 'BANDA_DX': 1,
                                 'BANDA_GIU': 2, 3: 3}),
    # IL GIRO viene dallo STESSO PNG dell'idle, e non ha una GIF sua: le tre
    # pose che servono - i due profili e quella di fronte - sono gia' li'
    # disegnate. Quello che manca, i tre quarti, si ricava comprimendo la posa
    # di fronte: vedi bande_da_giro, che spiega perche' comprimere e non
    # incollare. `profili` dice quale cella e' quale verso (gli stessi numeri
    # dell'idle, e la banda e' il verso di ARRIVO), `passaggio` la cella da
    # cui esce il tre quarti.
    'OminoGiro.raw': dict(png='omino-idle.png', pref='OMINO_GIRO',
                          griglia=(2, 4), riga=1, giro=True,
                          profili={'BANDA_SX': 0, 'BANDA_DX': 1},
                          passaggio=2),
    # IL LANCIO HA UNA SORGENTE SUA, omino-lancio.gif, e non viene da nessuna
    # delle tre GIF del personaggio: nessuna contiene un braccio alzato sopra
    # la testa con il corpo in piedi. Il primo foglio montava i busti della GIF
    # del salto su gambe ferme prese dal cammino, ma quei busti sono un corpo
    # che vola ORIZZONTALE, e su gambe in piedi davano un tuffatore.
    # La sorgente la disegna tools/omino-lancio.py, che costruisce l'omino come
    # figura articolata nelle otto fasi del diagramma biomeccanico (Start,
    # Hands apart, Foot down, Maximum external rotation, Acceleration, Ball
    # release, Follow through, piu' il ritorno in piedi), con le proporzioni e
    # la rampa di tinte MISURATE sul fotogramma 8 di omino-cammino.gif.
    # Da qui in giu' questa voce e' una voce come le altre: 'gif' piu'
    # 'fotogrammi', e la tratta bande_da_gif.
    #
    # NOTA SUL CODICE MORTO: con questa voce nessuno usa piu' 'innesto', e
    # quindi bande_da_innesto, innesta, cintura e centro_fascia non hanno piu'
    # chiamanti. Non li tolgo in questa consegna: vanno nell'audit dei simboli
    # morti, non in una modifica all'arte.
    'OminoLancio.raw': dict(pref='OMINO_LANCIO', gif='omino-lancio.gif',
                            fotogrammi=[0, 1, 2, 3, 4, 5, 6, 7]),
    # LA FRENATA, come il lancio: sorgente disegnata da tools/omino-disegnato.py,
    # perche' lo skid - piedi avanti, busto indietro - non c'e' in nessuna delle
    # tre GIF del personaggio. Fino al 14 dicembre questi quadri li copriva il
    # foglio del CAMMINO, e l'omino camminava mentre pattinava.
    'OminoFrenata.raw': dict(pref='OMINO_FRENATA', gif='omino-frenata.gif',
                             fotogrammi=[0, 1, 2, 3]),
}
ORDINE = ['OminoIdle.raw', 'OminoCammino.raw', 'OminoCorsa.raw', 'OminoSalto.raw',
          'OminoCaduta.raw', 'OminoGiro.raw', 'OminoLancio.raw',
          'OminoFrenata.raw']

# IL MOLLEGGIO DELL'IDLE, uno scostamento in pixel per fotogramma.
#
# L'omino PIEGA LE GAMBE: tutto quello che sta sopra il ginocchio scende di d
# pixel e stinchi e piedi restano dove sono, quindi la coscia si accorcia di d.
# E' quello che fa un ginocchio che si flette, e a questa taglia si legge.
#
# NON si alza e abbassa la sagoma intera: quella stacca i piedi dal pavimento e
# sembra che saltelli. E NON si muove solo la testa, che a un pixel quasi non si
# vede e a due la infila nelle spalle - era la prima stesura, cambiata il 13
# dicembre su richiesta di Michele.
#
# 0-1-2-1: scende, scende ancora, risale. Tre immagini distinte in quattro
# slot, e il ciclo dura 4*IDLE_DELAY = 48 quadri, poco meno di un secondo.
RESPIRO_IDLE = (0, 1, 2, 1)

# Dove sta il ginocchio, in millesimi dell'altezza della sagoma. 730 cade fra
# l'orlo del gonnellino e il bordo dello stivale, cioe' sul ginocchio: guardato
# a schermo contro 650 e 800, che piegano la gamba nel posto sbagliato.
# Lo strumento stampa su quale riga cade, cosi' si controlla invece di fidarsi.
GINOCCHIO_PERMILLE = 730

# ------------------------------------------------------------------ il giro
# Dove finisce la testa e cominciano le spalle, in millesimi dell'altezza
# della sagoma, con la stessa convenzione del ginocchio. 190 cade alla riga 13
# della sorgente: sotto il mento e SOPRA la spalla. Tagliare piu' in basso -
# provato a 15, 17 e 19 - mette una spalla di fronte su un torace di profilo,
# e a schermo e' una mensola. Lo strumento stampa la riga a ogni giro.
COLLO_PERMILLE = 190

# Quanto e' stretto il tre quarti, in frazione della posa di fronte. Nella
# sorgente l'omino di fronte e' largo 23 px e di profilo 16: 0.82 porta i 23 a
# 19, cioe' in mezzo ai due, che e' dove sta un tre quarti. Guardato contro
# 0.70 - che e' gia' il profilo, e il giro sparisce - e contro 1.00, che e' la
# posa di fronte intera: li' il corpo si mette del tutto di faccia a meta'
# giro e si legge come "si e' girato due volte" invece che come una rotazione.
GIRO_TREQUARTI = 820

# --------------------------------------------------------------- il lancio
# Sotto questa luminanza il pixel e' "scuro", e sopra questa frazione di riga
# scura c'e' la CINTURA. Serve a trovare dove tagliare fra busto e gambe, e si
# CERCA invece di calcolarla come frazione dell'altezza: nel salto la sagoma
# e' raccolta, quindi la stessa frazione cade in un punto anatomicamente
# diverso e la giuntura finisce in mezzo ai fianchi, dove busto e gambe hanno
# larghezze diverse e si vede uno scalino.
# La cintura e' il posto giusto per due ragioni: e' una fascia orizzontale,
# quindi il taglio segue una linea che nel disegno c'e' gia'; ed e' scura,
# quindi un pixel di scarto non si legge.
CINTURA_SCURO = 95
CINTURA_QUOTA = 0.72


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


def leggi_png(nome, griglia, riga):
    """Le celle di una riga della griglia, come immagini RGB logiche.

    Stessa verifica del blocco che si fa sulle GIF: qui il PNG arriva dallo
    stesso disegnatore e con lo stesso ingrandimento, e se un giorno non fosse
    cosi' e' meglio fermarsi che perdere pixel in silenzio."""
    path = os.path.join(RADICE, GIF_DIR, nome)
    if not os.path.exists(path):
        raise SystemExit('manca %s.' % os.path.relpath(path, RADICE))
    g = Image.open(path).convert('RGB')
    if g.width % BLOCCO or g.height % BLOCCO:
        raise SystemExit('%s e\' %dx%d, non divisibile per il blocco %d'
                         % (nome, g.width, g.height, BLOCCO))
    piccolo = g.resize((g.width // BLOCCO, g.height // BLOCCO), Image.NEAREST)
    if ImageChops.difference(
            piccolo.resize(g.size, Image.NEAREST), g).getbbox() is not None:
        raise SystemExit('%s non e\' a blocchi di %d px.' % (nome, BLOCCO))
    nr, nc = griglia
    if piccolo.width % nc or piccolo.height % nr:
        raise SystemExit('%s e\' %dx%d logici: non si divide in %dx%d celle'
                         % (nome, piccolo.width, piccolo.height, nr, nc))
    w, h = piccolo.width // nc, piccolo.height // nr
    return [piccolo.crop((c * w, riga * h, (c + 1) * w, (riga + 1) * h))
            for c in range(nc)]


def ginocchio(mm):
    """La riga del ginocchio, come frazione dell'altezza della sagoma.

    UNA FRAZIONE E NON UNA RICERCA, e non per pigrizia: cercare l'articolazione
    dal profilo della sagoma e' stato provato per il collo e dava due risposte
    sbagliate su quattro pose - la riga piu' stretta del quarto alto trova la
    cima del capo sulle pose di fronte, e "la piu' stretta dopo il punto piu'
    largo" trova il torace. Una frazione misurata e STAMPATA e' piu' onesta di
    un'euristica che sbaglia in silenzio."""
    x0, y0, x1, y1 = riquadro(mm)
    return y0 + (y1 - y0 + 1) * GINOCCHIO_PERMILLE // 1000


def piega_gambe(im, mm, bg, d):
    """Tutto quello che sta sopra il ginocchio scende di d pixel.

    Stinchi e piedi non si muovono, quindi la coscia si accorcia di d: e' la
    flessione del ginocchio. Il pixel che si libera in cima torna sfondo."""
    if not d:
        return im, mm
    y = ginocchio(mm)
    im2, mm2 = im.copy(), mm.copy()
    testa_i, testa_m = im.crop((0, 0, im.width, y)), mm.crop((0, 0, mm.width, y))
    vuoto = Image.new('RGB', (im.width, y + d), bg)
    im2.paste(vuoto, (0, 0))
    mm2.paste(Image.new('L', (mm.width, y + d), 0), (0, 0))
    im2.paste(testa_i, (0, d))
    mm2.paste(testa_m, (0, d))
    return im2, mm2


def collo(mm):
    """La riga sotto cui comincia la spalla. Stessa convenzione del ginocchio:
    una frazione misurata e stampata, non una ricerca sul profilo della sagoma
    - quella e' stata provata per il collo e dava due risposte sbagliate su
    quattro pose."""
    x0, y0, x1, y1 = riquadro(mm)
    return y0 + (y1 - y0 + 1) * COLLO_PERMILLE // 1000


def comprimi(im, mm, bg, x_rif, f_testa, f_corpo, y_collo, sfuma=3):
    """Stringe in orizzontale attorno a x_rif, con fattore che varia con y.

    Sopra y_collo vale f_testa, sotto f_corpo, e in mezzo si passa dall'uno
    all'altro in `sfuma` righe: il collo si TORCE invece di spezzarsi.
    x_rif resta fermo, ed e' lo stesso punto su cui ancora
    cella_da_fotogramma: cosi' comprimere non sposta la figura nella cella.
    La media d'area e' 1D e PREMOLTIPLICATA, come la riduzione: senza, il
    bordo della sagoma si sporcherebbe del colore del fondo."""
    W, H = im.size
    px, mp = im.load(), mm.load()
    out = Image.new('RGB', (W, H), bg)
    outm = Image.new('L', (W, H), 0)
    op, omp = out.load(), outm.load()
    for y in range(H):
        if y <= y_collo - sfuma:
            f = f_testa
        elif y >= y_collo + sfuma:
            f = f_corpo
        else:
            t = (y - (y_collo - sfuma)) / float(2 * sfuma)
            f = f_testa + (f_corpo - f_testa) * t
        if f >= 0.999:
            for x in range(W):
                op[x, y] = px[x, y]
                omp[x, y] = mp[x, y]
            continue
        for xo in range(W):
            a = x_rif + (xo - 0.5 - x_rif) / f     # [a,b) e' quello che questo
            b = x_rif + (xo + 0.5 - x_rif) / f     # pixel copre nell'ingresso
            r = g = bl = cop = peso = 0.0
            for xi in range(max(0, int(a // 1)), min(W - 1, int(b // 1)) + 1):
                q = min(b, xi + 1.0) - max(a, float(xi))
                if q <= 0:
                    continue
                peso += q
                if mp[xi, y]:
                    c = px[xi, y]
                    r += c[0] * q
                    g += c[1] * q
                    bl += c[2] * q
                    cop += q
            if peso <= 0 or cop < SOGLIA * peso:
                continue
            op[xo, y] = (int(round(r / cop)), int(round(g / cop)),
                         int(round(bl / cop)))
            omp[xo, y] = 255
    return out, outm


def innesta(corpo, mcorpo, testa, mtesta, y):
    """Le righe sopra y vengono dalla testa, le altre dal corpo. Le celle
    della griglia sono gia' allineate fra loro: non c'e' niente da
    registrare."""
    c, m = corpo.copy(), mcorpo.copy()
    c.paste(testa.crop((0, 0, testa.width, y)), (0, 0))
    m.paste(mtesta.crop((0, 0, mtesta.width, y)), (0, 0))
    return c, m


def specchia(im, mm, bg):
    """Specchia e RIMETTE la sagoma dov'era. Lo specchio da solo la sposta
    dall'altra parte della cella - il centro_alto passa da 22 a 40 - e la
    testa, che non si specchia, resterebbe staccata dal corpo."""
    si = im.transpose(Image.FLIP_LEFT_RIGHT)
    sm = mm.transpose(Image.FLIP_LEFT_RIGHT)
    d = int(round(centro_alto(mm) - centro_alto(sm)))
    oi = Image.new('RGB', im.size, bg)
    om = Image.new('L', mm.size, 0)
    oi.paste(si, (d, 0))
    om.paste(sm, (d, 0))
    return oi, om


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


def riga_terra_ridotta(h_sorg, terra, s):
    """In quale riga dell'immagine RIDOTTA finisce la riga dei piedi.

    Si MISURA invece di calcolarla: una colonna di prova accesa fino a `terra`
    passa per lo stesso filtro e la stessa soglia, e si guarda dove finisce.
    E' una prova a costanti note (regola 12), e serve perche' il conto a mano
    sbaglia: la media d'area spalma la riga sorgente su due righe ridotte, e
    quale delle due superi la soglia dipende da dove cadono i bordi del
    riquadro. Con `int(terra*s)` l'idle perdeva sette pixel per fotogramma -
    l'ultima riga dei piedi finiva una riga sotto il bordo della cella - e il
    cammino no: stessa formula, due risposte, perche' le due sorgenti sono alte
    128 e 64."""
    m = Image.new('L', (8, h_sorg), 0)
    m.paste(255, (0, 0, 8, terra + 1))
    r = m.resize((max(1, int(round(8 * s))), max(1, int(round(h_sorg * s)))),
                 Image.BOX)
    bb = r.point(lambda v: 255 if v >= SOGLIA * 255 else 0).getbbox()
    if bb is None:
        raise SystemExit('la riduzione a %.4f cancella la sagoma' % s)
    return bb[3] - 1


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
    oy = (H - 1) - riga_terra_ridotta(im.height, terra, s)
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


# ------------------------------------------------------------------ il giro
def scala_e_terra(pal):
    """(scala, riga dei piedi delle GIF, altezza in piedi), misurate UNA volta.

    Controlla anche due cose che, se saltassero, si vedrebbero a schermo e non
    nei numeri: che le tre GIF abbiano i piedi sulla STESSA riga - se no
    allinearle per i piedi farebbe saltare l'omino cambiando posa - e che il
    PNG dell'idle disegni l'omino della stessa ALTEZZA delle GIF, se no
    fermarsi a camminare lo farebbe crescere."""
    fr = leggi_gif(GIF_RIFERIMENTO)
    bg = sfondo(fr)
    mm = [maschera(im, bg) for im in fr]
    terra = max(riquadro(m)[3] for m in mm)
    # l'omino in piedi e' il fotogramma piu' STRETTO: gambe unite
    i_fermo = min(range(len(mm)),
                  key=lambda i: riquadro(mm[i])[2] - riquadro(mm[i])[0])
    x0, y0, x1, y1 = riquadro(mm[i_fermo])
    alto = y1 - y0 + 1
    for g in sorted({s['gif'] for s in SHEET.values() if 'gif' in s}):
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
    for spec in SHEET.values():
        if 'png' not in spec:
            continue
        celle = leggi_png(spec['png'], spec['griglia'], spec['riga'])
        bgp = sfondo(celle)
        for k, im in enumerate(celle):
            x0, y0, x1, y1 = riquadro(maschera(im, bgp))
            h = y1 - y0 + 1
            if abs(h - alto) > SCARTO_ALTEZZA:
                raise SystemExit(
                    '%s cella %d: l\'omino e\' alto %d px e in %s ne e\' alto '
                    '%d. Piu\' di %d di scarto vuol dire che le due sorgenti '
                    'non sono disegnate alla stessa taglia, e a schermo '
                    'l\'omino cambierebbe statura fermandosi.'
                    % (spec['png'], k, h, GIF_RIFERIMENTO, alto, SCARTO_ALTEZZA))
    return float(ALTEZZA_OMINO) / alto, terra, alto


def bande_da_gif(spec, tab, pal, s, terra, W, H, FRAMES):
    """{banda: [celle]} per un foglio di movimento: SX com'e', DX allo specchio."""
    fr = leggi_gif(spec['gif'])
    bg = sfondo(fr)
    scelti = spec['fotogrammi']
    if max(scelti) >= len(fr):
        raise SystemExit('%s: ho chiesto il fotogramma %d ma ne ha %d'
                         % (spec['gif'], max(scelti), len(fr)))
    mm = {i: maschera(fr[i], bg) for i in scelti}
    tinte = tavola_tinte([fr[i] for i in scelti], bg, pal)
    ammessi = _ammessi(tinte)
    # L'ancora orizzontale e' la MEDIA sui fotogrammi scelti: cosi' le sequenze
    # si allineano fra loro, e lo scarto DENTRO una sequenza - la pendenza
    # della corsa, la traslazione del salto - resta come e' disegnato.
    x_rif = sum(centro_alto(mm[i]) for i in scelti) / len(scelti)
    celle_sx, perduti = [], []
    for i in scelti:
        c, p = cella_da_fotogramma(fr[i], mm[i], s, x_rif, terra, W, H, pal,
                                   ammessi)
        celle_sx.append(c)
        perduti.append(p)
    celle_dx = [[r[::-1] for r in c] for c in celle_sx]
    info = ['da %s, terra alla riga %d' % (spec['gif'], terra),
            'fotogrammi presi: %s' % ', '.join(str(v) for v in scelti),
            _riga_tinte(tinte),
            'pixel persi fuori dalla cella: %d in tutto, %d nel peggiore '
            '(fotogramma %d)'
            % (sum(perduti), max(perduti),
               scelti[perduti.index(max(perduti))])]
    return {tab['BANDA_DX']: celle_dx, tab['BANDA_SX']: celle_sx}, info


def bande_da_png(spec, tab, pal, s, W, H, FRAMES):
    """{banda: [celle]} per l'idle: una POSA per banda, i fotogrammi li fa il
    respiro.

    Qui l'ancora orizzontale e' PER POSA e non mediata: le quattro pose non
    sono momenti di un movimento, sono quattro disegni diversi, e ognuno va
    centrato sul proprio asse. Di fronte e di spalle sono larghi sette pixel
    piu' dei profili: mediarli li sposterebbe tutti e quattro."""
    celle = leggi_png(spec['png'], spec['griglia'], spec['riga'])
    bg = sfondo(celle)
    quali = {}
    for k, v in spec['celle'].items():
        b = tab[k] if isinstance(k, str) else k
        quali[b] = v
    usate = [celle[v] for v in sorted(quali.values())]
    tinte = tavola_tinte(usate, bg, pal)
    ammessi = _ammessi(tinte)
    if len(RESPIRO_IDLE) != FRAMES:
        raise SystemExit('RESPIRO_IDLE ha %d voci ma i fotogrammi sono %d'
                         % (len(RESPIRO_IDLE), FRAMES))
    fuori, ginocchi, persi = {}, [], 0
    for b, v in sorted(quali.items()):
        im = celle[v]
        mm = maschera(im, bg)
        terra = riquadro(mm)[3]
        x_rif = centro_alto(mm)
        ginocchi.append(ginocchio(mm) - riquadro(mm)[1])
        lista = []
        for d in RESPIRO_IDLE:
            i2, m2 = piega_gambe(im, mm, bg, d)
            c, p = cella_da_fotogramma(i2, m2, s, x_rif, terra, W, H, pal,
                                       ammessi)
            lista.append(c)
            persi += p
        fuori[b] = lista
    info = ['da %s, riga %d di %d della griglia, celle %s'
            % (spec['png'], spec['riga'], spec['griglia'][0],
               ', '.join('banda %d = cella %d' % (b, v)
                         for b, v in sorted(quali.items()))),
            'molleggio sulle gambe: %s px; il ginocchio cade alla riga %s '
            'della sagoma' % (', '.join(str(d) for d in RESPIRO_IDLE),
                              ', '.join(str(v) for v in ginocchi)),
            _riga_tinte(tinte),
            'pixel persi fuori dalla cella: %d' % persi]
    return fuori, info


def bande_da_giro(spec, tab, pal, s, W, H, FRAMES):
    """{banda: [celle]} per il giro, costruito dalle pose in piedi.

    PERCHE' COMPRIMERE E NON INCOLLARE. Una figura che ruota attorno all'asse
    verticale non cambia disegno, cambia LARGHEZZA APPARENTE: l'omino di
    fronte e' largo 23 px nella sorgente e di profilo 16, e un tre quarti sta
    in mezzo. Stringere la posa di fronte fino a 19 e' la proiezione di quella
    rotazione; il disegno resta quello disegnato, nessun pezzo viene da
    un'altra parte. La versione col corpo di fronte INTERO e' stata guardata a
    confronto: a meta' giro l'omino si mette del tutto di faccia, e si legge
    come due mezzi giri invece che come una rotazione.

    QUELLO CHE LA COMPRESSIONE NON DA' E' IL VERSO - una sagoma stretta
    simmetricamente e' uguale di qua e di la' - e il verso lo danno due cose:
    la TESTA, che gira in anticipo sul corpo (e' la prima cosa che si muove,
    come chiesto), e lo SPECCHIO della posa di fronte nella seconda meta', che
    ribalta i dettagli asimmetrici - la cintura, le mani - e quindi dice da
    che parte si sta andando.

    IL PRIMO E L'ULTIMO FOTOGRAMMA NON SONO COSTRUITI: sono i due profili
    disegnati. L'ultimo deve esserlo per forza, se no alla fine del giro
    l'omino scatta entrando nell'idle, e infatti e' verificato che esca
    identico pixel per pixel alla posa dell'idle di quel verso."""
    celle = leggi_png(spec['png'], spec['griglia'], spec['riga'])
    bg = sfondo(celle)
    passaggio = spec['passaggio']
    versi = {}
    for k, v in spec['profili'].items():
        versi[tab[k] if isinstance(k, str) else k] = v
    if len(versi) != 2:
        raise SystemExit('il giro vuole DUE profili, ne ho %d' % len(versi))
    masc = {k: maschera(celle[k], bg) for k in set(versi.values()) | {passaggio}}
    tinte = tavola_tinte([celle[k] for k in sorted(masc)], bg, pal)
    ammessi = _ammessi(tinte)
    y_collo = collo(masc[passaggio])
    tq = GIRO_TREQUARTI / 1000.0

    fuori, persi, larghezze = {}, 0, []
    for banda, cella in sorted(versi.items()):
        altra = [v for b, v in versi.items() if b != banda][0]
        # (posa del corpo, da specchiare, quanto stringerlo, posa della testa)
        passi = [(altra,     False, 1.0, passaggio),
                 (passaggio, False, tq,  passaggio),
                 (passaggio, True,  tq,  cella),
                 (cella,     False, 1.0, cella)]
        if len(passi) != FRAMES:
            raise SystemExit('il giro ha %d passi ma %s_FRAMES dice %d'
                             % (len(passi), spec['pref'], FRAMES))
        lista, box = [], []
        for corpo, spec_c, fc, testa in passi:
            ic, mc = celle[corpo], masc[corpo]
            x_rif = centro_alto(mc)
            if spec_c:
                ic, mc = specchia(ic, mc, bg)
            im, mm = innesta(ic, mc, celle[testa], masc[testa], y_collo)
            if fc < 0.999:
                im, mm = comprimi(im, mm, bg, x_rif, 1.0, fc, y_collo)
            c, p = cella_da_fotogramma(im, mm, s, x_rif, riquadro(mm)[3],
                                       W, H, pal, ammessi)
            lista.append(c)
            persi += p
            xs = [x for y in range(H) for x in range(W) if c[y][x]]
            box.append(max(xs) - min(xs) + 1)
        fuori[banda] = lista
        larghezze.append('banda %d: %s' % (banda, ', '.join(map(str, box))))
    info = ['da %s, riga %d della griglia: profili %s, passaggio cella %d'
            % (spec['png'], spec['riga'],
               ', '.join('banda %d = cella %d' % kv
                         for kv in sorted(versi.items())), passaggio),
            'il collo cade alla riga %d della sorgente; il tre quarti stringe '
            'la posa di fronte al %d%%' % (y_collo, GIRO_TREQUARTI // 10),
            'larghezza della sagoma, fotogramma per fotogramma: %s'
            % '; '.join(larghezze),
            _riga_tinte(tinte),
            'pixel persi fuori dalla cella: %d' % persi]
    return fuori, info


def cintura(im, mm):
    """La riga della cintura: la prima, sotto il petto, in cui la maggior
    parte della sagoma e' scura. Si cerca invece di calcolarla - vedi
    CINTURA_SCURO - e lo strumento la stampa, cosi' si controlla."""
    x0, y0, x1, y1 = riquadro(mm)
    px, mp = im.load(), mm.load()
    alto = y1 - y0 + 1
    for y in range(y0 + alto * 30 // 100, y0 + alto * 70 // 100):
        n = scuri = 0
        for x in range(x0, x1 + 1):
            if not mp[x, y]:
                continue
            n += 1
            r, g, b = px[x, y]
            if (r * 299 + g * 587 + b * 114) // 1000 < CINTURA_SCURO:
                scuri += 1
        if n and scuri >= CINTURA_QUOTA * n:
            return y
    raise SystemExit('cintura non trovata: nessuna riga fra il 30%% e il 70%% '
                     'dell\'altezza e\' scura per il %d%%'
                     % int(CINTURA_QUOTA * 100))


def centro_fascia(mm, y, quante=3):
    """Centro orizzontale della sagoma nelle righe attorno a y: e' il punto su
    cui busto e gambe si devono incontrare. Il centro della sagoma INTERA non
    va bene, perche' le due pose hanno gambe e braccia in posti diversi."""
    px = mm.load()
    somma = n = 0
    for yy in range(max(0, y - quante), min(mm.height, y + quante + 1)):
        for x in range(mm.width):
            if px[x, yy]:
                somma += x
                n += 1
    return float(somma) / max(1, n)


def bande_da_innesto(spec, tab, pal, s, terra, W, H, FRAMES):
    """{banda: [celle]} per il lancio: busto da una GIF, gambe da un'altra.

    PERCHE' QUESTO GESTO SI LASCIA SMONTARE E ALTRI NO. Il giro e' una
    rotazione, cioe' una trasformazione di una posa INTERA, e si costruisce
    senza inventare niente. Il lancio invece chiede di articolare un braccio
    su un corpo in piedi, e quel braccio nella posa di profilo non esiste
    proprio: di lato il braccio sta dietro il corpo e la mano non si vede.
    Provato a ritagliare il braccio dalla posa di fronte e a ruotarlo sulla
    spalla: a 42 px la rotazione lo riduce a un bastoncino.
    Quello che invece esiste e' il BUSTO giusto: nella GIF del salto il
    braccio passa per tutte le posizioni di un tiro - piegato al petto, sopra
    la testa, teso in avanti, sceso davanti - solo che sotto c'e' un corpo che
    salta. Si tiene il busto e si cambiano le gambe.

    LE GAMBE SONO UN FOTOGRAMMA SOLO e non si muovono, perche' il player si
    FERMA per lanciare: se cambiassero camminerebbe sul posto. Vengono dal
    cammino e non dalla posa in piedi, e il motivo sta nel riferimento che ha
    mandato Michele: chi tira sta su una gamba avanti, col peso spostato, e
    sotto un busto proteso due gambe unite fanno un gobbo invece che un
    lanciatore."""
    gnome, gidx = spec['gambe']
    bnome, scelti = spec['busto']
    gfr = leggi_gif(gnome)
    bfr = gfr if bnome == gnome else leggi_gif(bnome)
    if gidx >= len(gfr):
        raise SystemExit('%s: ho chiesto il fotogramma %d ma ne ha %d'
                         % (gnome, gidx, len(gfr)))
    if max(scelti) >= len(bfr):
        raise SystemExit('%s: ho chiesto il fotogramma %d ma ne ha %d'
                         % (bnome, max(scelti), len(bfr)))
    if len(scelti) != FRAMES:
        raise SystemExit('%s: ho elencato %d busti ma %s_FRAMES dice %d'
                         % (bnome, len(scelti), spec['pref'], FRAMES))
    bg = sfondo(gfr)
    gim, gmm = gfr[gidx], maschera(gfr[gidx], bg)
    yg = cintura(gim, gmm)
    cg = centro_fascia(gmm, yg)
    x_rif = centro_alto(gmm)
    tinte = tavola_tinte([bfr[i] for i in scelti] + [gim], bg, pal)
    ammessi = _ammessi(tinte)

    celle_sx, persi, note = [], 0, []
    for i in scelti:
        bm = maschera(bfr[i], bg)
        yb = cintura(bfr[i], bm)
        dx = int(round(cg - centro_fascia(bm, yb)))
        dy = yg - yb
        im, mm = gim.copy(), gmm.copy()
        op, omp = im.load(), mm.load()
        for y in range(0, yg):               # via il busto delle gambe
            for x in range(im.width):
                op[x, y] = bg
                omp[x, y] = 0
        src, sm = bfr[i].load(), bm.load()
        for y in range(0, yb):               # dentro quello del busto
            for x in range(bfr[i].width):
                if not sm[x, y]:
                    continue
                cx, cy = x + dx, y + dy
                if 0 <= cx < im.width and 0 <= cy < im.height:
                    op[cx, cy] = src[x, y]
                    omp[cx, cy] = 255
        c, p = cella_da_fotogramma(im, mm, s, x_rif, terra, W, H, pal, ammessi)
        celle_sx.append(c)
        persi += p
        note.append('f%d (cintura %d, spostato di %+d,%+d)' % (i, yb, dx, dy))
    celle_dx = [[r[::-1] for r in c] for c in celle_sx]
    info = ['gambe da %s f%d, cintura alla riga %d; busti da %s: %s'
            % (gnome, gidx, yg, bnome, ', '.join(note)),
            _riga_tinte(tinte),
            'pixel persi fuori dalla cella: %d' % persi]
    return {tab['BANDA_DX']: celle_dx, tab['BANDA_SX']: celle_sx}, info


def _ammessi(tinte):
    a = sorted(set(tinte.values()))
    if max(a) >= 1 << PIANI:
        raise SystemExit('indice %d fuori dai %d piani dello sheet'
                         % (max(a), PIANI))
    return a


def _riga_tinte(tinte):
    return 'tinte -> indici: %s' % ', '.join(
        '#%02x%02x%02x=%d' % (t[0], t[1], t[2], i)
        for t, i in sorted(tinte.items(), key=lambda kv: kv[1]))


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
    if 'fotogrammi' in spec and len(spec['fotogrammi']) != FRAMES:
        raise SystemExit('%s: ho elencato %d fotogrammi ma %s_FRAMES dice %d. '
                         'Sono due dichiarazioni della stessa cosa, e una '
                         'delle due e\' sbagliata.'
                         % (nome, len(spec['fotogrammi']), pref, FRAMES))
    if ALTEZZA_OMINO > H:
        raise SystemExit('ALTEZZA_OMINO=%d non ci sta in OMINO_H=%d'
                         % (ALTEZZA_OMINO, H))

    print('%s: %dx%d px per frame, %d fotogrammi x %d bande, foglio %dx%d'
          % (nome, W, H, FRAMES, BANDE, SW, SH))
    print('  scala %.4f (misurata su %s: in piedi %d px -> %d) in una cella '
          'alta %d' % (s, GIF_RIFERIMENTO, alto_sorg, ALTEZZA_OMINO, H))
    if 'innesto' in spec:
        bande, info = bande_da_innesto(spec, tab, pal, s, terra, W, H, FRAMES)
    elif 'giro' in spec:
        bande, info = bande_da_giro(spec, tab, pal, s, W, H, FRAMES)
    elif 'png' in spec:
        bande, info = bande_da_png(spec, tab, pal, s, W, H, FRAMES)
    else:
        bande, info = bande_da_gif(spec, tab, pal, s, terra, W, H, FRAMES)
    for r in info:
        print('  %s' % r)

    mancanti = [b for b in range(BANDE) if b not in bande]
    if mancanti:
        raise SystemExit(
            '%s: le bande %s non hanno arte. Finche\' una banda esiste nel '
            'foglio va riempita, se no DisegnaBOB ci disegna un buco: o si '
            'aggiunge la posa, o si abbassa %s_BANDE.'
            % (nome, mancanti, pref))

    foglio = [[0] * SW for _ in range(SH)]
    for b in range(BANDE):
        for f in range(FRAMES):
            c = bande[b][f]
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
        scrivi_anteprima(nome, [bande[b] for b in range(BANDE)], pal)


def scrivi_anteprima(nome, per_banda, pal, k=4):
    """Una GIF animata per guardare la sequenza, in risorse/grafica/: le bande
    una accanto all'altra, nell'ordine in cui stanno nel foglio.

    Non e' un doppione dell'.iff: l'.iff e' il foglio da ritoccare, questa e'
    il movimento, che su un foglio fermo non si vede."""
    H = len(per_banda[0][0])
    W = len(per_banda[0][0][0])
    nb = len(per_banda)
    quadri = []
    for f in range(len(per_banda[0])):
        im = Image.new('RGB', (nb * (W + 4) - 4, H), (28, 28, 48))
        px = im.load()
        for b in range(nb):
            c = per_banda[b][f]
            for y in range(H):
                for x in range(W):
                    if c[y][x]:
                        px[b * (W + 4) + x, y] = tuple(pal[c[y][x]])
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
    s, terra, alto = scala_e_terra(pal)
    for n in quali:
        uno(n, tab, pal, guarda, anteprima, s, terra, alto)
        print()
    return 0


if __name__ == '__main__':
    sys.exit(main())
