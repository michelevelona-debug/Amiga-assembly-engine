#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Disegna risorse/grafica/omino-lancio.gif, la sorgente del foglio del lancio.

    py tools\\omino-lancio.py
    py tools\\omino-da-gif.py OminoLancio.raw --anteprima

PERCHE' DISEGNATO E NON MONTATO. L'arte sorgente dell'omino e' gia' pixel art:
nella GIF del cammino la figura e' alta 236 px ma il pixel logico e' 4x4, cioe'
l'omino e' 19x59 px veri, e il foglio del gioco lo riduce a 42. Non c'e'
nessuna "risoluzione piena" in cui ruotare un braccio ritagliato: a quella
taglia una rotazione lo riduce a un bastoncino. E nessuna delle tre GIF del
personaggio contiene un braccio alzato sopra la testa con il corpo in piedi -
i busti del salto, che erano la sorgente del primo foglio, sono un corpo che
vola orizzontale. L'unica strada che resta e' ridisegnare la figura.

LE PROPORZIONI E LE TINTE SONO MISURATE, non inventate: vengono dal fotogramma
8 di omino-cammino.gif (il piu' stretto, l'omino in piedi) e dalla tavola dei
colori di tutta la GIF, che e' UNA RAMPA SOLA di bruni piu' due accenti -
niente colori separati per pelle e perizoma. Per questo la figura si disegna in
LUMINOSITA' e la rampa si applica alla fine.

LE POSE VENGONO DAL DIAGRAMMA delle fasi del lancio che ha mandato Michele:
sette figure (Start, Hands apart, Foot down, Maximum external rotation,
Acceleration, Ball release, Follow through) piu' una ottava, l'omino che torna
in piedi, che serve perche' l'ultimo fotogramma si TIENE fino alla fine del
cooldown. I gruppi di CostGioco.i ci cascano sopra senza ritocchi: carica 0..3,
scatto 4..5, finale 6..7.

COSA GUARDARE SE SI RITOCCA. Due numeri dicono se il foglio e' ancora a posto:
i pixel persi fuori dalla cella, che li stampa omino-da-gif.py, e la
RIPARTIZIONE DEI TONI contro il cammino. La cella e' larga 32 e un lanciatore
in falcata e' largo quanto alto, quindi le pose vanno tenute raccolte; e il
foglio deve avere piu' o meno le stesse percentuali di tinte del cammino, se
no si legge come un personaggio di un altro gioco.
"""
import os
import sys
import math

import numpy as np
import cairocffi as cairo
from PIL import Image

# ---------------------------------------------------------------- misure ---
# Tutte in frazione dell'altezza totale della figura, misurate su cammino f8.
H_PX = 236.0            # altezza dell'omino nella GIF sorgente
TERRA = 495             # riga dei piedi, la stessa delle altre GIF
LARG, ALT = 448, 512    # formato delle GIF sorgente

Y_PIANTA   = 1.00
Y_CAVIGLIA = 0.92
Y_GINOCCHIO= 0.73
Y_ANCA     = 0.50
Y_VITA     = 0.41
Y_SPALLA   = 0.21
Y_COLLO    = 0.19
Y_TESTA    = 0.10       # centro
R_TESTA    = 0.062

L_COSCIA   = Y_GINOCCHIO - Y_ANCA        # 0.23
L_GAMBA    = Y_CAVIGLIA - Y_GINOCCHIO    # 0.19
L_PIEDE    = 0.085
L_BRACCIO  = 0.165
L_AVAMB    = 0.150

# GLI SPESSORI SI LEGGONO IN PIXEL DEL FOGLIO, non in frazioni che suonano
# bene: la cella e' alta 48 e l'omino 42, quindi una frazione x dell'altezza
# diventa 42x pixel. Sotto i 3 px un arto si sfalda nella riduzione e la
# sagoma si legge come rumore: era questo il difetto della prima stesura,
# dove l'avambraccio era 0,046 = DUE pixel.
PX = 1.0 / 42.0         # un pixel del foglio, in frazioni di altezza
S_COSCIA   = 5.0 * PX
S_GAMBA    = 4.2 * PX
S_BRACCIO  = 3.8 * PX
S_AVAMB    = 3.2 * PX
S_COLLO    = 3.4 * PX
S_ORLO     = 0.8 * PX   # quanto l'orlo scuro mangia dentro l'arto

# rampa misurata su omino-cammino.gif, dal piu' scuro al piu' chiaro
RAMPA = [(0, 0, 0), (42, 26, 16), (74, 44, 24), (110, 68, 36),
         (154, 106, 62), (196, 147, 94), (230, 190, 138),
         # DUE ACCENTI FUORI RAMPA che il cammino usa e il lancio non aveva:
         # un bruno caldo (2,7% dei pixel) e un incarnato chiaro (2,2%). Senza
         # di loro il foglio e' tecnicamente giusto ma di un'altra tavolozza.
         (170, 85, 34), (255, 204, 170)]
SFONDO = (34, 34, 68)

# livelli usati dal disegno
# I LIVELLI NON SI SCELGONO A OCCHIO: si pareggiano con la RIPARTIZIONE DEI
# TONI del cammino, misurata sul foglio vero (% dei pixel accesi):
#   21 scuro 10%, 22 medio-scuro 28%, 23 medio 28%, 26 chiaro 17%,
#   28 piu' chiaro 8%, 29 luce 1%.
# La prima stesura aveva il 45% di 21 - l'orlo troppo spesso, e il corpo un
# gradino piu' su - e il lancio si leggeva piu' scuro di tutti gli altri fogli.
L_ORLO, L_SCURO, L_MEDIO, L_CHIARO, L_LUCE = 1, 2, 3, 5, 6
L_LONTANO = 3           # gli arti dall'altra parte del corpo
L_GAMBA_V = 3           # le gambe prendono l'ombra, non un tono proprio
L_CALDO   = 7           # (170, 85, 34) -> indice 18 nel gioco
L_PELLE   = 8           # (255, 204, 170) -> indice 19
L_NERO    = 0           # (0, 0, 0) -> indice 20, il contorno dei capelli
L_GAMBA_L = 2
L_STIVALE = 2


def _ramp(i):
    return tuple(c / 255.0 for c in RAMPA[i])


# ---------------------------------------------------------------- pose -----
# Angoli ASSOLUTI in gradi: 0 = verso destra, 90 = verso l'alto. L'omino guarda
# a destra. "lancio" e' il braccio destro (quello vicino a chi guarda),
# "guida" il sinistro col guanto; "avanti" e' la gamba che si pianta davanti,
# "dietro" quella che spinge.
#
# dx_anca: scorrimento orizzontale dell'anca in frazione di H (il corpo avanza
# durante il gesto); dy_anca: quanto si abbassa il bacino.
POSE_LANCIO = [
    dict(nome='0 start',
         torso=90, testa=0, dx_anca=0.00, dy_anca=0.00,
         av_coscia=-80, av_gamba=-88, av_piede=0,
         di_coscia=-100, di_gamba=-92, di_piede=0,
         la_spalla=-75, la_gomito=-20, gu_spalla=-62, gu_gomito=10),

    dict(nome='1 hands apart',
         torso=96, testa=-6, dx_anca=0.00, dy_anca=0.00,
         av_coscia=-30, av_gamba=-105, av_piede=-40,
         di_coscia=-92, di_gamba=-90, di_piede=0,
         la_spalla=-110, la_gomito=-90, gu_spalla=-75, gu_gomito=-30),

    dict(nome='2 foot down',
         torso=88, testa=10, dx_anca=0.02, dy_anca=0.04,
         av_coscia=-66, av_gamba=-85, av_piede=0,
         di_coscia=-110, di_gamba=-132, di_piede=-155,
         la_spalla=-150, la_gomito=85, gu_spalla=-5, gu_gomito=10),

    dict(nome='3 max ext rot',
         torso=82, testa=14, dx_anca=0.04, dy_anca=0.07,
         av_coscia=-70, av_gamba=-85, av_piede=0,
         di_coscia=-120, di_gamba=-148, di_piede=-160,
         la_spalla=160, la_gomito=100, gu_spalla=-40, gu_gomito=-90),

    dict(nome='4 acceleration',
         torso=76, testa=18, dx_anca=0.06, dy_anca=0.09,
         av_coscia=-75, av_gamba=-88, av_piede=0,
         di_coscia=-120, di_gamba=-138, di_piede=-150,
         la_spalla=100, la_gomito=170, gu_spalla=-130, gu_gomito=-150),

    dict(nome='5 ball release',
         torso=66, testa=22, dx_anca=0.08, dy_anca=0.12,
         av_coscia=-82, av_gamba=-90, av_piede=0,
         di_coscia=-104, di_gamba=136, di_piede=110,
         la_spalla=55, la_gomito=40, gu_spalla=-135, gu_gomito=-170),

    dict(nome='6 follow through',
         torso=50, testa=20, dx_anca=0.10, dy_anca=0.17,
         av_coscia=-88, av_gamba=-92, av_piede=0,
         di_coscia=-98, di_gamba=116, di_piede=92,
         la_spalla=-20, la_gomito=-70, gu_spalla=-140, gu_gomito=-160),

    dict(nome='7 finish',
         torso=90, testa=2, dx_anca=0.10, dy_anca=0.00,
         av_coscia=-82, av_gamba=-90, av_piede=0,
         di_coscia=-98, di_gamba=-90, di_piede=0,
         la_spalla=-72, la_gomito=-30, gu_spalla=-66, gu_gomito=-10),
]

# LA FRENATA: quattro pose per i 24 quadri in cui il player scivola dopo aver
# mollato il tasto a tutta velocita'. Il gesto e' lo SKID - piedi avanti
# puntellati, busto indietro, braccia a bilanciare - e non un arresto da
# camminata: a 24 px di scivolata e' l'unico che dice "sto ancora andando".
# L'ultimo fotogramma e' l'omino in piedi, perche' subito dopo la posa passa
# all'idle.
POSE_FRENATA = [
    dict(nome='0 si pianta',
         torso=106, testa=-8, dx_anca=0.00, dy_anca=0.04,
         av_coscia=-58, av_gamba=-70, av_piede=12,
         di_coscia=-100, di_gamba=-120, di_piede=-45,
         la_spalla=44, la_gomito=20, gu_spalla=-158, gu_gomito=-172),

    dict(nome='1 scivola',
         torso=120, testa=-16, dx_anca=0.00, dy_anca=0.11,
         av_coscia=-50, av_gamba=-66, av_piede=22,
         di_coscia=-96, di_gamba=-128, di_piede=-55,
         la_spalla=22, la_gomito=44, gu_spalla=162, gu_gomito=-176),

    dict(nome='2 si raddrizza',
         torso=104, testa=-6, dx_anca=0.00, dy_anca=0.05,
         av_coscia=-62, av_gamba=-78, av_piede=6,
         di_coscia=-100, di_gamba=-112, di_piede=-20,
         la_spalla=24, la_gomito=-18, gu_spalla=-170, gu_gomito=168),

    dict(nome='3 fermo',
         torso=90, testa=2, dx_anca=0.00, dy_anca=0.00,
         av_coscia=-82, av_gamba=-90, av_piede=0,
         di_coscia=-98, di_gamba=-90, di_piede=0,
         la_spalla=-68, la_gomito=-36, gu_spalla=-80, gu_gomito=-58),
]


SEQUENZE = {
    'omino-lancio.gif': POSE_LANCIO,
    'omino-frenata.gif': POSE_FRENATA,
}


def punto(p, ang, lung):
    a = math.radians(ang)
    return (p[0] + math.cos(a) * lung, p[1] - math.sin(a) * lung)


def scheletro(po):
    """Tutti i giunti, in unita' di altezza, con l'origine alla PIANTA della
    gamba di appoggio e la y che cresce verso il basso."""
    # L'ANCA STA SEMPRE ALLA STESSA VERTICALE. Lo spostamento in avanti del
    # player durante il lancio lo fa il codice (LANCIO_PASSO), non l'arte: se
    # lo facesse anche il disegno, i due si sommerebbero.
    anca = (0.0, -(Y_PIANTA - Y_ANCA) + po['dy_anca'])
    spalla = punto(anca, po['torso'], Y_ANCA - Y_SPALLA)
    collo = punto(anca, po['torso'], Y_ANCA - Y_COLLO)
    testa = punto(collo, po['torso'] + po['testa'], Y_COLLO - Y_TESTA + R_TESTA)
    g = {}
    for lato, pre in (('av', 'avanti'), ('di', 'dietro')):
        gin = punto(anca, po[lato + '_coscia'], L_COSCIA)
        cav = punto(gin, po[lato + '_gamba'], L_GAMBA)
        pie = punto(cav, po[lato + '_piede'], L_PIEDE)
        g[pre] = (anca, gin, cav, pie)
    for lato, pre in (('la', 'lancio'), ('gu', 'guida')):
        gom = punto(spalla, po[lato + '_spalla'], L_BRACCIO)
        man = punto(gom, po[lato + '_gomito'], L_AVAMB)
        g[pre] = (spalla, gom, man)
    g['anca'], g['spalla'], g['collo'], g['testa'] = anca, spalla, collo, testa
    # I PIEDI VANNO A TERRA, sempre: il foglio vuole la pianta sulla stessa
    # riga in tutti i fotogrammi, se no l'omino saltella cambiando posa. Quindi
    # si trova il punto piu' basso disegnato - la pianta piu' bassa, spessore
    # compreso - e si trasla tutta la figura perche' quello stia a quota zero.
    giu = max(max(g['avanti'][2][1], g['avanti'][3][1]),
              max(g['dietro'][2][1], g['dietro'][3][1])) + 0.025
    if giu != 0.0:
        for k, v in g.items():
            if isinstance(v, tuple) and v and isinstance(v[0], tuple):
                g[k] = tuple((p[0], p[1] - giu) for p in v)
            else:
                g[k] = (v[0], v[1] - giu)
    return g


# ---------------------------------------------------------------- disegno --
def capsula(cr, a, b, s, liv, S):
    cr.set_source_rgb(*_ramp(liv))
    cr.set_line_width(s * S)
    cr.set_line_cap(cairo.LINE_CAP_ROUND)
    cr.move_to(a[0] * S, a[1] * S)
    cr.line_to(b[0] * S, b[1] * S)
    cr.stroke()


def arto(cr, a, b, s, liv, S, luce=True, orlo=None):
    """Segmento MODELLATO, non contornato: ombra sotto, luce sopra.

    L'orlo scuro attorno a ogni membro sembrava l'idea giusta e invece era il
    difetto: con arti di 4-5 px un orlo di un pixel per lato e' un terzo
    dell'area, e il foglio e' uscito col 44% del tono piu' scuro contro il 10%
    del cammino - per questo il lancio si leggeva piu' buio di tutti gli altri.
    L'omino vero non ha contorni: ha un LATO in ombra e uno in luce. Qui la
    base e' `liv`, l'ombra sta sotto a destra e la luce sopra a sinistra; a
    tenere separati gli arti ci pensa il salto di tono fra vicini e lontani,
    non una riga nera."""
    ombra = max(liv - 1, 0) if orlo is None else orlo
    capsula(cr, a, b, s, ombra, S)
    d = s * 0.16
    capsula(cr, (a[0] - d, a[1] - d), (b[0] - d, b[1] - d),
            max(s - 0.55 * PX, 1.4 * PX), liv, S)
    if luce:
        d = s * 0.30
        capsula(cr, (a[0] - d, a[1] - d), (b[0] - d, b[1] - d),
                max(s - 1.75 * PX, 1.0 * PX), min(liv + 1, 6), S)


def tronco(cr, g, S):
    """Busto e bacino come un poligono: spalle larghe, vita stretta, fianchi."""
    anca, spalla = g['anca'], g['spalla']
    ux, uy = spalla[0] - anca[0], spalla[1] - anca[1]
    n = math.hypot(ux, uy) or 1.0
    px, py = -uy / n, ux / n                       # normale
    def lato(t, w):
        cx = anca[0] + ux * t, anca[1] + uy * t
        return ((cx[0] + px * w, cx[1] + py * w), (cx[0] - px * w, cx[1] - py * w))
    # Il torso e' la massa che regge la sagoma: se e' stretto quanto un braccio
    # la figura si legge come un fascio di stecchi. Fianchi 7 px, vita 6,
    # petto 8, spalle 9, misurati sul cammino a 42 px di altezza.
    tappe = [(0.00, 3.6 * PX), (0.22, 3.8 * PX), (0.46, 3.0 * PX),
             (0.72, 4.0 * PX), (1.00, 4.6 * PX)]
    sx = [lato(t, w)[0] for t, w in tappe]
    dx = [lato(t, w)[1] for t, w in tappe]
    cr.set_source_rgb(*_ramp(L_MEDIO))
    cr.move_to(sx[0][0] * S, sx[0][1] * S)
    for p in sx[1:]:
        cr.line_to(p[0] * S, p[1] * S)
    for p in reversed(dx):
        cr.line_to(p[0] * S, p[1] * S)
    cr.close_path()
    cr.set_line_width(0.8 * PX * S)
    cr.set_line_join(cairo.LINE_JOIN_ROUND)
    cr.stroke_preserve()
    cr.fill()
    # il corpo e' modellato per fasce: il dorso in ombra, il petto in luce
    cr.set_source_rgb(*_ramp(L_MEDIO + 1))
    cr.set_line_width(3.4 * PX * S)
    cr.set_line_cap(cairo.LINE_CAP_ROUND)
    a = lato(0.86, 0.9 * PX)[1]
    b = lato(0.12, 0.8 * PX)[1]
    cr.move_to(a[0] * S, a[1] * S)
    cr.line_to(b[0] * S, b[1] * S)
    cr.stroke()
    cr.set_source_rgb(*_ramp(L_CHIARO))
    cr.set_line_width(1.8 * PX * S)
    a = lato(0.78, 1.8 * PX)[1]
    b = lato(0.24, 1.5 * PX)[1]
    cr.move_to(a[0] * S, a[1] * S)
    cr.line_to(b[0] * S, b[1] * S)
    cr.stroke()
    cr.set_source_rgb(*_ramp(L_PELLE))
    cr.set_line_width(0.9 * PX * S)
    a = lato(0.70, 2.0 * PX)[1]
    b = lato(0.36, 1.8 * PX)[1]
    cr.move_to(a[0] * S, a[1] * S)
    cr.line_to(b[0] * S, b[1] * S)
    cr.stroke()


def perizoma(cr, g, po, S):
    anca = g['anca']
    ang = math.radians(po['torso'])
    px, py = math.sin(ang), math.cos(ang)
    c = (anca[0] - px * 0.012, anca[1] + py * 0.012)
    cr.save()
    cr.translate(c[0] * S, c[1] * S)
    cr.rotate(math.radians(90 - po['torso']))
    cr.scale(1.0, 1.0)
    cr.set_source_rgb(*_ramp(2))
    cr.rectangle(-0.082 * S, -0.030 * S, 0.164 * S, 0.105 * S)
    cr.fill()
    cr.set_source_rgb(*_ramp(L_CALDO))
    cr.rectangle(-0.082 * S, -0.030 * S, 0.164 * S, 0.020 * S)
    cr.fill()
    cr.restore()


def testa(cr, g, po, S):
    """Cranio, volto di profilo e la CHIOMA, che e' il tratto piu' riconoscibile
    dell'omino: una massa lunga che parte dalla nuca e ricade fino alle spalle,
    nel verso opposto a quello in cui guarda."""
    c = g['testa']
    r = R_TESTA
    ang = po['torso'] + po['testa']
    guarda = -90 + ang           # 0 = destra quando il torso e' verticale

    # 1. la chioma, PRIMA del cranio: cosi' il volto le resta sopra
    nuca = punto(c, guarda + 180, r * 0.45)
    coda = punto(nuca, guarda + 180 + 58, r * 1.65)   # +58: RICADE, non si alza
    cr.set_source_rgb(*_ramp(L_NERO))
    cr.set_line_cap(cairo.LINE_CAP_ROUND)
    cr.set_line_width(r * 1.34 * S)
    cr.move_to(nuca[0] * S, nuca[1] * S)
    cr.line_to(coda[0] * S, coda[1] * S)
    cr.stroke()
    cr.set_source_rgb(*_ramp(L_ORLO))
    cr.set_line_width(r * 0.96 * S)
    cr.move_to(nuca[0] * S, nuca[1] * S)
    cr.line_to(coda[0] * S, coda[1] * S)
    cr.stroke()
    cr.set_source_rgb(*_ramp(L_SCURO))
    cr.set_line_width(r * 0.55 * S)
    m = ((nuca[0] + coda[0]) / 2 - 0.5 * PX,
         (nuca[1] + coda[1]) / 2 - 0.5 * PX)
    cr.move_to((nuca[0] - 0.5 * PX) * S, (nuca[1] - 0.5 * PX) * S)
    cr.line_to(m[0] * S, m[1] * S)
    cr.stroke()

    # 2. cranio
    cr.set_source_rgb(*_ramp(L_SCURO))
    cr.arc(c[0] * S, c[1] * S, r * S, 0, 2 * math.pi)
    cr.fill()
    cr.set_source_rgb(*_ramp(L_MEDIO))
    cr.arc(c[0] * S - 0.6 * PX * S, c[1] * S - 0.6 * PX * S,
           r * 0.86 * S, 0, 2 * math.pi)
    cr.fill()
    # 3. il volto guarda nel verso del gesto
    f = punto(c, guarda, r * 0.38)
    cr.set_source_rgb(*_ramp(L_CHIARO))
    cr.arc(f[0] * S, f[1] * S, r * 0.46 * S, 0, 2 * math.pi)
    cr.fill()
    cr.set_source_rgb(*_ramp(L_PELLE))
    cr.arc(f[0] * S, f[1] * S, r * 0.26 * S, 0, 2 * math.pi)
    cr.fill()
    # 4. la frangia copre la fronte
    fr = punto(c, guarda + 62, r * 0.62)
    cr.set_source_rgb(*_ramp(L_SCURO))
    cr.save()
    cr.translate(fr[0] * S, fr[1] * S)
    cr.rotate(math.radians(-guarda))
    cr.scale(1.35, 0.72)
    cr.arc(0, 0, r * 0.74 * S, 0, 2 * math.pi)
    cr.restore()
    cr.fill()


def mano(cr, p, S, liv=L_MEDIO, orlo=None):
    """Piccola: a 42 px una mano larga due pixel e mezzo di tinta chiara
    diventa una palla bianca grossa come la testa, e la prima stesura ce
    l'aveva proprio sopra la testa nei fotogrammi del caricamento."""
    cr.set_source_rgb(*_ramp(max(liv - 1, 0) if orlo is None else orlo))
    cr.arc(p[0] * S, p[1] * S, 1.9 * PX * S, 0, 2 * math.pi)
    cr.fill()
    cr.set_source_rgb(*_ramp(min(liv + 1, 6)))
    cr.arc(p[0] * S - 0.4 * PX * S, p[1] * S - 0.4 * PX * S,
           1.1 * PX * S, 0, 2 * math.pi)
    cr.fill()


def piede(cr, cav, pie, S, liv, orlo=None):
    capsula(cr, cav, pie, 4.4 * PX, max(liv - 1, 0) if orlo is None else orlo, S)
    capsula(cr, cav, pie, 2.6 * PX, liv, S)


def disegna(po, S, ox=0.46, oy=0.97, W=None, Ht=None):
    """Una posa su una tela (unita' = altezza della figura).

    ox, oy sono l'ANCORA in frazione della tela: ox e' la verticale dell'anca -
    la stessa per tutte le pose, cosi' la figura non scivola nel riquadro - e
    oy la riga di terra.

    LO SPECCHIO E' QUI, nella matrice di cairo, e non sull'immagine finita. Il
    disegno lavora con l'omino rivolto a destra perche' gli angoli si leggono
    meglio cosi' (0 = destra, 90 = su), ma le GIF sorgenti del personaggio lo
    hanno rivolto a SINISTRA e bande_da_gif mette la GIF com'e' nella banda SX.
    Consegnare il disegno non specchiato ha prodotto un foglio con le bande
    scambiate: a schermo l'omino guardava a destra e lanciava all'indietro.
    Specchiando l'IMMAGINE invece della matrice, ox cambierebbe di segno
    rispetto alla figura e la calibrazione dell'ancora - che e' un
    inseguimento - divergerebbe spingendo la posa fuori dal riquadro."""
    W = W or S
    Ht = Ht or S
    sup = cairo.ImageSurface(cairo.FORMAT_RGB24, W, Ht)
    cr = cairo.Context(sup)
    cr.set_source_rgb(*[c / 255.0 for c in SFONDO])
    cr.paint()
    cr.translate(W * ox, Ht * oy)
    cr.scale(-1.0, 1.0)
    cr.set_antialias(cairo.ANTIALIAS_GOOD)
    g = scheletro(po)

    # 1. gamba e braccio LONTANI: due toni piu' scuri di quelli vicini. A 42 px
    # due arti dello stesso tono si fondono in una macchia e la sagoma diventa
    # illeggibile; ma nero pieno no, perche' l'omino non ha buchi neri addosso.
    anca, gin, cav, pie = g['dietro']
    arto(cr, anca, gin, S_COSCIA, L_LONTANO, S, luce=False)
    arto(cr, gin, cav, S_GAMBA, L_LONTANO, S, luce=False)
    piede(cr, cav, pie, S, L_GAMBA_L)
    sp, gom, man = g['guida']
    arto(cr, sp, gom, S_BRACCIO, L_LONTANO, S, luce=False)
    arto(cr, gom, man, S_AVAMB, L_LONTANO, S, luce=False)
    mano(cr, man, S, L_LONTANO)

    # 2. il corpo
    tronco(cr, g, S)
    perizoma(cr, g, po, S)
    capsula(cr, g['spalla'], g['collo'], S_COLLO, L_SCURO, S)
    testa(cr, g, po, S)

    # 3. gamba e braccio VICINI
    anca, gin, cav, pie = g['avanti']
    arto(cr, anca, gin, S_COSCIA, L_GAMBA_V, S)
    arto(cr, gin, cav, S_GAMBA, L_GAMBA_V, S)
    piede(cr, cav, pie, S, L_STIVALE)
    sp, gom, man = g['lancio']
    arto(cr, sp, gom, S_BRACCIO, L_MEDIO, S)
    arto(cr, gom, man, S_AVAMB, L_MEDIO, S)
    mano(cr, man, S, L_CHIARO)

    sup.flush()
    a = np.frombuffer(sup.get_data(), np.uint8).reshape(Ht, -1, 4)[:, :W]
    return a[..., [2, 1, 0]].copy()


def quantizza(im):
    """Alla rampa misurata piu' lo sfondo: nessuna tinta nuova.

    INT32 E NON INT16, e non e' pedanteria: fra il nero e il tono piu' chiaro
    ci sono 230 livelli, 230^2 = 52900 e un int16 arriva a 32767. In int16 la
    distanza andava in overflow e diventava negativa, cosi' argmin sceglieva
    il colore SBAGLIATO proprio sui contrasti forti - un orlo nero accanto a
    pelle chiara. E' questo che rendeva confusa la sagoma: non il disegno, la
    quantizzazione."""
    tav = np.array(RAMPA + [SFONDO], np.int32)
    d = ((im.astype(np.int32)[:, :, None, :] - tav[None, None]) ** 2).sum(3)
    return tav[d.argmin(2)].astype(np.uint8)


LOG_W, LOG_H = LARG // 4, ALT // 4        # 112 x 128
SUB = 4                                    # sovracampionamento del disegno
ALTO_LOG = 59                              # l'omino in piedi, come nel cammino
TERRA_LOG = 123                            # la riga dei piedi delle altre GIF
OX = 226 / float(LARG)
# REGOLA FINE DELL'ANCORA, in pixel logici. Non e' una costante estetica: e' il
# valore che minimizza i pixel che la cella taglia via, misurato provando
# -1,5 -1 -0,5 0 +0,5 +1 +1,5 e leggendo quello che stampa omino-da-gif.py
# (39, 24, 20, 20, 31, 40, 20 in tutto). Serve perche' l'ancora e' il centro
# del TERZO ALTO e la figura, in queste pose, sbilancia in basso: mezzo pixel
# di arrotondamento nel ritaglio della cella costa una decina di pixel.
REGOLA_X = -1.5


def _logica(po, scala, oy, ox=OX):
    """Una posa, ridotta a pixel logici, quantizzata e RIVOLTA A SINISTRA.

    Il disegno lavora con l'omino rivolto a destra, perche' gli angoli si
    leggono piu' facilmente cosi' (0 = destra, 90 = su). Ma le GIF sorgenti del
    personaggio hanno l'omino rivolto a SINISTRA, e bande_da_gif mette la GIF
    com'e' nella banda SX e il suo specchio nella DX. Consegnare il disegno non
    specchiato ha prodotto un foglio con le due bande scambiate: a schermo
    l'omino guardava a destra e lanciava a sinistra. Lo specchio sta QUI, prima
    della calibrazione dell'ancora, cosi' il centro del terzo alto viene
    misurato sulla figura che finisce davvero nella GIF."""
    big = disegna(po, scala, ox=ox, oy=oy, W=LARG * SUB, Ht=ALT * SUB)
    pic = Image.fromarray(big).resize((LOG_W, LOG_H), Image.BOX)
    return quantizza(np.array(pic))


def _testa(m, frazione=0.20, w=16, h=12):
    """Il quinto ALTO della sagoma, ritagliato e normalizzato.

    Il confronto di verso si fa sulla testa e non sulla figura intera: chioma
    dietro e volto davanti sono la stessa cosa in ogni posa, mentre braccia e
    gambe cambiano e il confronto annega nel rumore. Misurato: sulla figura
    intera il lancio in piedi dista 0,44 dal cammino e 0,39 dal suo specchio -
    cioe' RISPONDE AL CONTRARIO - mentre sulla testa i due numeri sono 0,25 e
    0,43, e la risposta e' giusta su tutte e tre le GIF del personaggio."""
    ys, xs = np.nonzero(m)
    lim = ys.min() + int((ys.max() - ys.min() + 1) * frazione)
    sub = m[ys.min():lim + 1]
    _, xx = np.nonzero(sub)
    t = sub[:, xx.min():xx.max() + 1].astype(np.uint8) * 255
    return np.asarray(Image.fromarray(t).resize((w, h))) / 255.0


def controlla_verso(qq, cartella):
    """Si ferma se l'omino disegnato guarda dalla parte sbagliata.

    E' lo stesso controllo che il 13 dicembre ha preso le due pose di profilo
    dell'idle invertite, e che qui non era stato fatto: il foglio e' uscito con
    le bande scambiate, e a schermo l'omino guardava a destra e lanciava
    all'indietro. Le due pose di profilo si somigliano troppo perche' l'occhio
    le distingua, ma la testa normalizzata non lascia dubbi."""
    rif = os.path.join(cartella, 'omino-cammino.gif')
    if not os.path.exists(rif):
        print('  (verso non controllato: manca %s)' % rif)
        return
    g = Image.open(rif)
    g.seek(8)                                  # il fotogramma piu' stretto
    a = np.asarray(g.convert('RGB')).astype(int)
    t_rif = _testa(np.abs(a - a[0, 0]).sum(2) > 40)
    for nome, q in qq:
        t = _testa(np.abs(q.astype(int) - np.array(SFONDO)).sum(2) > 30)
        uguale = float(np.abs(t - t_rif).mean())
        specchio = float(np.abs(t - t_rif[:, ::-1]).mean())
        print('  verso %-18s uguale %.3f  specchio %.3f  -> %s'
              % (nome, uguale, specchio,
                 'ok' if uguale < specchio else 'OPPOSTO'))
        if specchio < uguale:
            raise SystemExit(
                'La posa "%s" guarda dalla parte OPPOSTA a omino-cammino.gif. '
                'Consegnato cosi\', il foglio esce con le due bande scambiate. '
                'Lo specchio si mette nella matrice di cairo, in disegna().'
                % nome)


def _maschera(q):
    return np.abs(q.astype(int) - np.array(SFONDO)).sum(2) > 30


def _riquadro(q):
    ys, xs = np.nonzero(_maschera(q))
    return xs.min(), ys.min(), xs.max(), ys.max()


def _centro_alto(q):
    """La stessa ancora che usa omino-da-gif.py: il centro di massa del TERZO
    alto della sagoma. Qui serve per pre-compensarla: lo strumento ne fa la
    media sui fotogrammi, e se le pose ce l'hanno in posti diversi quelle
    estreme escono dalla cella. Allineandole tutte alla stessa verticale, la
    media coincide con ognuna e non si perde piu' niente ai bordi."""
    m = _maschera(q)
    ys, xs = np.nonzero(m)
    lim = ys.min() + (ys.max() - ys.min()) // 3
    sel = ys <= lim
    return xs[sel].mean()


def genera(dove, POSE):
    scala = 236.0 * SUB                    # prima stima: 59 logici x 4 x 4
    oy = 496 / float(ALT)
    for giro in range(6):
        q0 = _logica(POSE[0], scala, oy)
        _, y0, _, y1 = _riquadro(q0)
        alto = y1 - y0 + 1
        giu = max(_riquadro(_logica(p, scala, oy))[3] for p in POSE)
        if alto == ALTO_LOG and giu == TERRA_LOG:
            break
        scala *= float(ALTO_LOG) / alto
        oy += (TERRA_LOG - giu) / float(LOG_H)
    else:
        raise SystemExit('non sono riuscito a centrare altezza %d e terra %d: '
                         'ultimo giro alto %d, piedi alla %d'
                         % (ALTO_LOG, TERRA_LOG, alto, giu))
    print('scala %.1f, ancora y %.5f -> in piedi %d px logici, piedi alla %d'
          % (scala, oy, alto, giu))

    # ogni posa trova la SUA ancora orizzontale, perche' tutte abbiano il
    # centro del terzo alto sulla stessa verticale
    # LA POSA DI RIFERIMENTO E' LA PIU' VERTICALE della sequenza, non la prima:
    # con il busto molto inclinato - lo skid della frenata - il centro del terzo
    # alto e la testa si spostano, e prendere quella come zero sbilancia tutta
    # la sequenza e fa scattare il controllo del verso su una posa che e'
    # giusta.
    rif = min(range(len(POSE)), key=lambda k: abs(POSE[k]['torso'] - 90))
    bersaglio = _centro_alto(_logica(POSE[rif], scala, oy)) + REGOLA_X
    ox = []
    for po in POSE:
        o = OX
        for _ in range(5):
            c = _centro_alto(_logica(po, scala, oy, o))
            if abs(c - bersaglio) < 0.25:
                break
            o -= (c - bersaglio) / float(LOG_W)
        ox.append(o)

    fr = []
    for po, o in zip(POSE, ox):
        q = _logica(po, scala, oy, o)
        x0, y0, x1, y1 = _riquadro(q)
        print('  %-18s logici w%2d h%2d  piedi %d  centro %.1f  (cella 45)'
              % (po['nome'], x1 - x0 + 1, y1 - y0 + 1, y1, _centro_alto(q)))
        fr.append(np.array(Image.fromarray(q).resize((LARG, ALT), Image.NEAREST)))
    controlla_verso([(POSE[rif]['nome'], _logica(POSE[rif], scala, oy, ox[rif]))],
                    os.path.dirname(dove))
    ims = [Image.fromarray(a) for a in fr]
    ims[0].save(dove, save_all=True, append_images=ims[1:], duration=120,
                loop=0, optimize=False)
    print('scritta', dove)


def main():
    qui = os.path.dirname(os.path.abspath(__file__))
    for nome, pose in SEQUENZE.items():
        dove = os.path.join(os.path.dirname(qui), 'risorse', 'grafica', nome)
        print(nome)
        genera(dove, pose)
        print()
    print()
    print('ora: py tools\\omino-da-gif.py OminoLancio.raw --anteprima')
    return 0


if __name__ == '__main__':
    sys.exit(main())
