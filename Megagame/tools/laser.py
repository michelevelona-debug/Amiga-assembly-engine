#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================================
# laser.py - il colpo laser dell'armatura: la carica e il raggio, 16x16.
#
#   py tools\laser.py            verifica e scrive grafica/Laser.raw e il suo
#                                .iff
#   py tools\laser.py --guarda   verifica e anteprime, e dice se il .raw su
#                                disco e' identico a quello che scriverebbe;
#                                non scrive il .raw
#
# Le anteprime vanno in risorse/grafica/: laser-foglio.png (il foglio
# ingrandito) e laser-sparo.gif (l'armatura che spara, coi passi del gioco).
#
# Vuole numpy e Pillow, come armatura.py.
#
# COSA HA CHIESTO MICHELE (29 dicembre 2026): un colpo 16x16 al massimo, come
# la pietra; un paio di fotogrammi di carica di energia e poi il raggio,
# animato. Le scelte, sue: la carica si vede NEL COLPO, sulla punta della
# mano; il colpo va solo a destra o a sinistra; rosso-arancio; un colpo per
# pressione.
#
# IL FOGLIO: LASER_FRAMES fotogrammi per LASER_BANDE bande (CostGioco.i). I
# primi LASER_N_CARICA sono la carica, gli altri il raggio, che cicla. La
# banda e' il verso come per l'omino: BANDA_DX e' il raggio che va a destra,
# BANDA_SX il suo specchio.
#
# I COLORI NON SI RICOPIANO: LASER_C*_RGB in CostGioco.i sono derivate dalle
# tinte del falo' e dalla luce rossa dell'armatura, e qui si cerca nella
# palette del gioco la voce che ha esattamente quel colore. Il laser non ha
# voci di palette sue.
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


grafica = _modulo('grafica', 'grafica.py')
armatura = _modulo('armatura', 'armatura.py')

PIANI = 5
VUOTO, SCURO, ROSSO, MEDIO, NUCLEO = range(5)
N_VALORI = 5
COLORI = {SCURO: 'LASER_C1_RGB', ROSSO: 'LASER_C2_RGB',
          MEDIO: 'LASER_C3_RGB', NUCLEO: 'LASER_C4_RGB'}


# ================================================================ l'arte ===
def carica(k, n_carica, lato):
    """La palla di energia che cresce sulla punta della mano. Rotonda e
    centrata, quindi uguale nelle due bande: il controllo lo fa verifica().
    L'ultimo fotogramma ha quattro scintille in croce: e' quello subito prima
    del colpo."""
    c = (lato - 1) / 2.0
    r = 2.2 + 2.0 * k / max(1, n_carica - 1)
    a = np.zeros((lato, lato), np.uint8)
    for y in range(lato):
        for x in range(lato):
            d = np.hypot(x - c, y - c)
            if d <= r * 0.45:
                a[y, x] = NUCLEO
            elif d <= r * 0.8:
                a[y, x] = MEDIO
            elif d <= r + 0.3:
                a[y, x] = ROSSO
    if k == n_carica - 1:
        # le scintille a coppie di pixel, simmetriche rispetto al centro che
        # cade FRA due pixel: con un pixel solo l'arrotondamento le mette a
        # 2 da un lato e a 1 dall'altro, e la carica non e' piu' lo specchio
        # di se stessa (l'ha trovato verifica())
        m = lato // 2
        for off, v in ((6, MEDIO), (7, ROSSO)):
            for a0 in (m - 1 - off, m + off):
                if 0 <= a0 < lato:
                    a[m - 1:m + 1, a0] = v      # a sinistra e a destra
                    a[a0, m - 1:m + 1] = v      # sopra e sotto
    return a


def raggio(fase, lato, n_fasi):
    """Il raggio rivolto a DESTRA, disegnato colonna per colonna: la testa a
    destra, piena e chiara; il corpo con un nucleo di due righe e un alone; la
    coda sottile e rossa, che sfuma.
    L'ANIMAZIONE E' L'ENERGIA CHE CORRE IN AVANTI: lungo il nucleo si
    alternano tratti chiari e tratti mezzatinta, e a ogni fase avanzano di
    2 px. Il periodo e' 2 px per fase, cosi' il ciclo torna su se stesso
    esattamente dopo n_fasi fotogrammi e nessuno e' il doppione di un altro.
    Nelle fasi dispari la testa butta due scintille: la punta sfarfalla.
    Una prima versione con un profilo continuo era sottile due righe e
    l'impulso ci cambiava tre pixel: l'animazione non si vedeva."""
    a = np.zeros((lato, lato), np.uint8)
    m = lato // 2                       # le due righe del nucleo: m-1 e m
    periodo = 2 * n_fasi
    coda, testa = 3, lato - 4           # da dove comincia il corpo, e la testa
    for x in range(lato):
        chiaro = ((x - 2 * fase) % periodo) < periodo // 2
        if x < coda:
            # la coda: solo il nucleo, rosso, e il primo pixel piu' scuro
            a[m - 1:m + 1, x] = SCURO if x == 0 else ROSSO
            continue
        if x < testa:
            a[m - 1:m + 1, x] = NUCLEO if chiaro else MEDIO
            a[m - 2, x] = a[m + 1, x] = MEDIO if chiaro else ROSSO
            if x >= lato // 2:
                a[m - 3, x] = a[m + 2, x] = SCURO
            continue
        # la testa: piena, chiara, arrotondata in punta
        punta = x == lato - 1
        a[m - 1:m + 1, x] = MEDIO if punta else NUCLEO
        if not punta:
            a[m - 2, x] = a[m + 1, x] = MEDIO
            a[m - 3, x] = a[m + 2, x] = ROSSO if x < lato - 2 else SCURO
    if fase % 2:
        a[m - 4, lato - 3] = a[m + 3, lato - 3] = ROSSO
        a[m - 2, lato - 1] = a[m + 1, lato - 1] = SCURO
    return a


def celle(tab):
    """[banda][fotogramma]: la banda DX disegnata, la SX il suo specchio."""
    lato = tab['LASER_W']
    nc = tab['LASER_N_CARICA']
    nr = tab['LASER_FRAMES'] - nc
    dx = [carica(k, nc, lato) for k in range(nc)] + [raggio(f, lato, nr) for f in range(nr)]
    sx = [np.fliplr(c) for c in dx]
    bande = {tab['BANDA_DX']: dx, tab['BANDA_SX']: sx}
    return [bande[b] for b in range(tab['LASER_BANDE'])]


# ============================================================ le verifiche ===
def verifica(tab, g):
    guai = []
    lato = tab['LASER_W']
    if tab['LASER_H'] != lato:
        guai.append('LASER_W=%d e LASER_H=%d: il colpo e\' quadrato' % (lato, tab['LASER_H']))
    if lato > 16:
        guai.append('LASER_W=%d: Michele lo vuole 16x16 al massimo, come la pietra' % lato)
    if tab['LASER_BANDE'] != 2:
        guai.append('LASER_BANDE=%d, il colpo ne disegna 2 (DX e SX)' % tab['LASER_BANDE'])
    nc = tab['LASER_N_CARICA']
    if not 0 < nc < tab['LASER_FRAMES']:
        guai.append('LASER_N_CARICA=%d fuori da 1..%d' % (nc, tab['LASER_FRAMES'] - 1))
    dx, sx = g[tab['BANDA_DX']], g[tab['BANDA_SX']]
    for k in range(nc):
        if not np.array_equal(dx[k], np.fliplr(dx[k])):
            guai.append('la carica %d non e\' simmetrica: nelle due bande sarebbe diversa' % k)
    for k in range(nc, tab['LASER_FRAMES']):
        for j in range(k + 1, tab['LASER_FRAMES']):
            if np.array_equal(dx[k], dx[j]):
                guai.append('raggio: fotogrammi %d e %d uguali, l\'animazione li\' sta ferma' % (k, j))
    for k in range(tab['LASER_FRAMES']):
        if not np.array_equal(sx[k], np.fliplr(dx[k])):
            guai.append('banda SX, fotogramma %d: non e\' lo specchio della DX' % k)
        if not dx[k].any():
            guai.append('fotogramma %d vuoto' % k)
    return guai


def verifica_bocca(tab):
    """LA BOCCA DEL LASER sull'arte vera dell'armatura. LASER_BOCCA_X/Y sono
    dati nella cella rivolta a DESTRA; il codice li specchia con OMINO_W, quindi
    l'asse dell'armatura deve essere OMINO_W-1. Di profilo la bocca sta un pixel
    oltre la punta della mano; di fronte cade sulla mano destra (a destra dello
    schermo), cioe' a non piu' di due pixel da un pixel di figura."""
    guai = []
    fg = armatura.Foglio(tab)
    if fg.asse != tab['OMINO_W'] - 1:
        guai.append('l\'asse dell\'armatura e\' %d, ma il codice specchia con '
                    'OMINO_W-1 = %d' % (fg.asse, tab['OMINO_W'] - 1))
    bx, by = tab['LASER_BOCCA_X'], tab['LASER_BOCCA_Y']
    prof = fg.pose.armatura('profilo', True, True)
    righe = range(by - 2, by + 3)
    punta = max(int(np.nonzero(prof[y])[0].max()) for y in righe if prof[y].any())
    if punta != bx - 1:
        guai.append('di profilo la mano arriva alla colonna %d nelle righe %d..%d: '
                    'la bocca va a %d, non a %d' % (punta, by - 2, by + 2, punta + 1, bx))
    fronte = fg.pose.armatura('fronte', True, True)
    ys, xs = np.nonzero(fronte)
    dmin = np.min(np.maximum(np.abs(xs - bx), np.abs(ys - by)))
    if dmin > 2:
        guai.append('di fronte la bocca (%d,%d) sta a %d px dalla figura' % (bx, by, dmin))
    return guai, fg


def verifica_impatto(tab, g):
    """LA FINESTRA D'IMPATTO di Laser.i e' derivata dall'ARTE: in CostGioco.i
    LASER_COLPO_DX da' per scontato che il raggio occupi tutta la cella in
    larghezza, dalla coda alla punta, e LASER_COLPO_DY che occupi sempre
    LASER_SPESSORE righe a meta' altezza. Se l'arte cambia e quei numeri no, il
    raggio sparisce contro l'aria o passa attraverso i nemici: qui si
    controlla che l'arte dica quello che dicono le EQU.
    Le scintille della punta possono uscire di UN pixel dallo spessore: sono
    un pixel, e non contano per il colpo."""
    guai = []
    lato, sp = tab['LASER_W'], tab['LASER_SPESSORE']
    if sp % 2 or not 0 < sp <= tab['LASER_H']:
        return ['LASER_SPESSORE=%d: va pari e dentro la cella' % sp]
    nc = tab['LASER_N_CARICA']
    raggi = g[tab['BANDA_DX']][nc:]
    att = list(range(tab['LASER_H'] // 2 - sp // 2, tab['LASER_H'] // 2 + sp // 2))
    sempre = np.logical_and.reduce([r.any(axis=1) for r in raggi])
    righe = [int(y) for y in np.nonzero(sempre)[0]]
    if righe != att:
        guai.append('il raggio occupa in tutti i fotogrammi le righe %s, ma '
                    'LASER_SPESSORE=%d vuole le righe %d..%d'
                    % (righe, sp, att[0], att[-1]))
    for k, r in enumerate(raggi):
        ys = np.nonzero(r.any(axis=1))[0]
        if ys.min() < att[0] - 1 or ys.max() > att[-1] + 1:
            guai.append('raggio, fotogramma %d: righe %d..%d, piu\' di un pixel '
                        'fuori dallo spessore' % (nc + k, ys.min(), ys.max()))
        if not (r[:, 0].any() and r[:, lato - 1].any()):
            guai.append('raggio, fotogramma %d: non arriva ai due bordi della '
                        'cella, e LASER_COLPO_DX lo da\' per scontato' % (nc + k))
    return guai


def verifica_posizione(tab):
    """Gli spostamenti che usa Laser.i, ricalcolati qui: devono mettere il
    centro del colpo sulla bocca, e lo specchio a sinistra."""
    guai = []
    lato = tab['LASER_W']
    if tab['LASER_DX_DESTRA'] + lato // 2 != tab['LASER_BOCCA_X']:
        guai.append('LASER_DX_DESTRA non mette il colpo sulla bocca')
    if tab['LASER_DX_SINISTRA'] != tab['OMINO_W'] - lato - tab['LASER_DX_DESTRA']:
        guai.append('LASER_DX_SINISTRA non e\' lo specchio di LASER_DX_DESTRA')
    if tab['LASER_DY'] + tab['LASER_H'] // 2 != tab['LASER_BOCCA_Y']:
        guai.append('LASER_DY non mette il colpo all\'altezza della bocca')
    return guai


# ============================================================= scrittura ===
def indici_palette(tab, pal):
    out = {VUOTO: 0}
    for loc, nome in COLORI.items():
        rgb = grafica.rgb24(tab[nome])
        trovati = [i for i in range(1, len(pal)) if tuple(pal[i]) == rgb]
        if len(trovati) != 1:
            raise SystemExit('%s = %s: nella palette del gioco compare %d volte, '
                             'deve comparire una volta sola' % (nome, rgb, len(trovati)))
        out[loc] = trovati[0]
    return out


def montato(tab, g, lut):
    w, h = tab['LASER_SHEET_W'], tab['LASER_SHEET_H']
    lato = tab['LASER_W']
    slot = w // tab['LASER_FRAMES']
    out = np.zeros((h, w), np.uint8)
    for b in range(tab['LASER_BANDE']):
        for f in range(tab['LASER_FRAMES']):
            out[b * lato:(b + 1) * lato, f * slot:f * slot + lato] = lut[g[b][f]]
    return out


def _planare(img, w, h):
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


def anteprima_gif(tab, g, pal, idx, fg, path):
    """L'armatura di profilo che spara a destra, coi passi del gioco: un
    fotogramma della GIF per quadro. Il fondo e' mappa3 se c'e' la sua
    anteprima, se no il cielo."""
    pmap = os.path.join(RADICE, 'risorse', 'grafica', 'mappa3-arte.png')
    if os.path.isfile(pmap):
        fondo = np.array(Image.open(pmap).convert('RGB'))[128:224, 0:320]
    else:
        fondo = np.zeros((96, 320, 3), np.uint8)
        fondo[:] = pal[0]
    aidx = armatura.indici_palette(tab, pal)
    lut_a = {v: pal[i] for v, i in aidx.items() if v}
    lut_l = {v: pal[i] for v, i in idx.items() if v}

    def comp(img, cella, x, y, lut):
        for v, col in lut.items():
            ys, xs = np.nonzero(cella == v)
            ok = (y + ys >= 0) & (y + ys < img.shape[0]) & (x + xs >= 0) & (x + xs < img.shape[1])
            img[(y + ys)[ok], (x + xs)[ok]] = col
    ax, ay = 40, 22
    sx, sy = ax + tab['LASER_DX_DESTRA'], ay + tab['LASER_DY']
    nc = tab['LASER_N_CARICA']
    nr = tab['LASER_FRAMES'] - nc
    seq = []
    for k in range(nc):
        seq += [('c', k)] * tab['LASER_DELAY_CARICA']
    voli = tab['LASER_GITTATA'] // tab['LASER_PASSO']
    for q in range(min(voli, 40)):
        seq.append(('r', q))
    seq += [('-', 0)] * 10
    dx = g[tab['BANDA_DX']]
    quadri = []
    for q, (tipo, k) in enumerate(seq):
        img = fondo.copy()
        # l'armatura ferma, con la sua fluttuazione al passo del gioco
        comp(img, fg.cella(0, (q // tab['ARMA_DELAY_FERMO']) % fg.n_fermo), ax, ay, lut_a)
        if tipo == 'c':
            comp(img, dx[k], sx, sy, lut_l)
        elif tipo == 'r':
            fot = nc + (k // tab['LASER_DELAY_RAGGIO']) % nr
            comp(img, dx[fot], sx + k * tab['LASER_PASSO'], sy, lut_l)
        quadri.append(Image.fromarray(img).resize((img.shape[1] * 3, img.shape[0] * 3), Image.NEAREST))
    quadri[0].save(path, save_all=True, append_images=quadri[1:], duration=20, loop=0,
                   optimize=False)


def main():
    guarda = '--guarda' in sys.argv[1:]
    tab = valori.leggi()
    g = celle(tab)
    g_bocca, fg = verifica_bocca(tab)
    guai = verifica(tab, g) + g_bocca + verifica_posizione(tab) + verifica_impatto(tab, g)
    print('colpo %dx%d: %d fotogrammi (%d di carica) x %d bande, foglio %dx%d'
          % (tab['LASER_W'], tab['LASER_H'], tab['LASER_FRAMES'], tab['LASER_N_CARICA'],
             tab['LASER_BANDE'], tab['LASER_SHEET_W'], tab['LASER_SHEET_H']))
    print('bocca nella cella dell\'armatura rivolta a destra: (%d,%d); colpo a %+d/%+d, %+d'
          % (tab['LASER_BOCCA_X'], tab['LASER_BOCCA_Y'], tab['LASER_DX_DESTRA'],
             tab['LASER_DX_SINISTRA'], tab['LASER_DY']))
    if guai:
        print('\nNON SCRIVO:')
        for x in guai:
            print('  - ' + x)
        return 1
    print('verifiche: colpo quadrato e non oltre 16, carica simmetrica, raggio coi '
          'fotogrammi tutti diversi, banda SX specchio della DX, bocca sulla punta '
          'della mano di profilo e sulla mano di fronte, spostamenti coerenti, '
          'raggio largo quanto la cella e spesso LASER_SPESSORE come vuole la '
          'finestra d\'impatto')

    mp = _modulo('mappa', 'mappa.py')
    pal = mp.palette_gioco(tab)
    idx = indici_palette(tab, pal)
    print('indici di palette, ritrovati per colore: %s'
          % ', '.join('%s=%d' % (n, idx[v]) for n, v in
                      (('scuro', SCURO), ('rosso', ROSSO), ('medio', MEDIO), ('nucleo', NUCLEO))))
    lut = np.zeros(N_VALORI, np.uint8)
    for loc, i in idx.items():
        lut[loc] = i
    foglio = montato(tab, g, lut)
    w, h = tab['LASER_SHEET_W'], tab['LASER_SHEET_H']

    d_ant = os.path.join(RADICE, 'risorse', 'grafica')
    os.makedirs(d_ant, exist_ok=True)
    rgb = np.array([pal[i] if i else (40, 40, 60) for i in lut], np.uint8)
    loc = montato(tab, g, np.arange(N_VALORI, dtype=np.uint8))
    Image.fromarray(rgb[loc]).resize((w * 6, h * 6), Image.NEAREST).save(
        os.path.join(d_ant, 'laser-foglio.png'))
    anteprima_gif(tab, g, pal, idx, fg, os.path.join(d_ant, 'laser-sparo.gif'))
    print('anteprime: risorse/grafica/laser-foglio.png, laser-sparo.gif')

    path = os.path.join(RADICE, 'grafica', 'Laser.raw')
    if os.path.isfile(path):
        if open(path, 'rb').read() == _planare(foglio, w, h):
            print('Laser.raw: identico a quello su disco')
        else:
            print('Laser.raw: DIVERSO da quello su disco')
    else:
        print('Laser.raw: non c\'e\' ancora')
    if guarda:
        print('--guarda: non scrivo niente')
        return 0
    vecchio = copie.metti_da_parte(path, sposta=True, numera=True)
    if vecchio:
        print('il Laser.raw di prima e\' in %s' % os.path.relpath(vecchio, RADICE))
    n_raw, n_iff, p_iff = grafica.salva(path, foglio.tolist(), w, h, PIANI, pal)
    atteso = (w // 8) * h * PIANI
    if n_raw != atteso:
        raise SystemExit('ERRORE: Laser.raw e\' %d byte invece di %d' % (n_raw, atteso))
    print('scritti: grafica/Laser.raw (%d byte) e %s (%d byte)'
          % (n_raw, os.path.relpath(p_iff, RADICE), n_iff))
    return 0


if __name__ == '__main__':
    sys.exit(main())
