#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================================
# genera-omino.py - il foglio SEGNAPOSTO del player, a qualunque geometria.
#
# USO (dalla cartella Megagame):
#   py tools\genera-omino.py --tutti           rifa' i fogli SENZA arte
#   py tools\genera-omino.py OminoLancio.raw   uno solo
#   py tools\genera-omino.py Nemico32.raw      il nemico, che ha ancora gli ottanti
#   py tools\genera-omino.py --guarda          dice cosa farebbe e non scrive
#   py tools\genera-omino.py X.raw --forza     rimette il segnaposto SOPRA l'arte
#
# DAL 13 DICEMBRE 2026 QUESTO SCRIPT NON FA PIU' TUTTO IL PLAYER. Idle,
# cammino, corsa e salto sono arte vera, fatta da tools\omino-da-gif.py dalle
# GIF in risorse/grafica/. Qui restano lancio e armatura, che arte non hanno,
# piu' il nemico. `--tutti` quindi vuol dire "rifa' i miei segnaposto", e i
# fogli con arte li salta dicendolo. Il controllo guarda il FILE - un
# segnaposto ha tre tinte, l'arte dieci - non un elenco di nomi da tenere
# aggiornato a mano: vedi e_mio() in fondo.
#
# LE BANDE NON SONO PIU' GLI OTTANTI, per il player a piedi. I cinque fogli di
# idle, cammino, corsa, salto e lancio hanno le bande DX, SX, GIU (e una libera
# nell'idle), nell'ordine che dicono le EQU BANDA_* di CostDisplay.i: l'ordine
# si LEGGE da li', non si ricopia qui, se no il giorno che si scambiano due
# costanti il foglio esce girato e nessuno lo collega alla modifica.
# DUE ECCEZIONI, e per la STESSA ragione: il nemico e l'ARMATURA tengono gli
# ottanti, perche' si muovono davvero in otto direzioni - il nemico per la sua
# AI, l'armatura perche' vola senza gravita'. Per loro le bande restano
# DirectionDeltas. La gravita' e' quello che decide: inchioda il player a piedi
# a destra e sinistra, e li' sei bande su otto sarebbero pagate per niente.
#
# IL NUMERO DELLA SEQUENZA STA NELLA CELLA IN ALTO A SINISTRA. Le altre cinque
# celle portano il numero del FOTOGRAMMA, come prima. Serve a rispondere a
# vista a "quale dei cinque fogli sto guardando": 0 idle, 1 cammino, 2 corsa,
# 3 salto, 4 lancio. Non dipende dalla palette, quindi e' esatto anche dove un
# colore non si distinguerebbe.
#
# IL FOGLIO IDLE non e' un terzo personaggio: e' lo stesso segnaposto con due
# differenze volute, entrambe diagnostiche.
#   - FONDO ARANCIONE invece di nero, col colore cercato nella palette vera
#     dalla stessa funzione di genera-foglio-numerato.py. Serve a rispondere a
#     vista a una domanda sola: lo scambio di foglio e' avvenuto? Se il player
#     fermo diventa arancione, bob_Gfx punta all'idle; se resta nero, lo scambio
#     non e' scattato e il difetto e' nel codice, non nell'arte.
#     E NON COSTA NIENTE, che e' il punto: il fondo del segnaposto NON e'
#     trasparente, e' l'indice piu' scuro della palette (20, nero opaco), quindi
#     il BOB e' GIA' un rettangolo pieno 32x48 e la sua maschera e' GIA' un
#     blocco. L'arancione cambia solo di che colore e' quel blocco: nessun
#     pixel in piu' coperto, nessuna sagoma diversa nel cookie-cut. Lo stacco
#     fra un fotogramma e l'altro resta indice 0, come deve.
#   L'etichetta della sequenza: 0 idle, 1 cammino, 2 corsa, 3 salto, 4 lancio,
#   5 armatura.
#   - IL RESPIRO: il disegno scende di [0,1,2,1] px a seconda del fotogramma,
#     cosi' l'idle e' un MOVIMENTO e non quattro numeri che si alternano. Se a
#     schermo l'omino fermo non sale e scende, l'animazione non sta avanzando.
#
# PERCHE' ESISTE. L'arte del player non e' arte: e' un segnaposto, celle 16x16
# nere col numero del fotogramma e la freccia della direzione. Finche' la
# taglia e' stata 32x32 e' bastato il file che c'era; dal 15 novembre 2026 il
# player e' 32x48 e quel file non va piu' bene. Un segnaposto che si rigenera
# vale piu' di un segnaposto corretto una volta a mano: la prossima volta che
# la geometria cambia, qui non si tocca niente.
#
# LA GEOMETRIA NON E' SCRITTA QUI. OMINO_W, OMINO_H, SHEET_FRAMES e
# SHEET_BANDE si LEGGONO dalle EQU di CostDisplay.i, e da quelle discendono
# quante celle fa un frame, quanto e' largo lo slot e quanto viene lungo il
# file. Se le EQU cambiano, questo script segue; se il file che produce non ha
# la lunghezza che le EQU dichiarano, GUARDIA_OMINO_RAW ferma l'assemblaggio.
#
# LE FRECCE NON SONO DECORAZIONE. La direzione di ogni banda la si LEGGE da
# `DirectionDeltas` nel sorgente, la stessa tabella che usano AI e
# combattimento: la banda k porta la freccia che punta dove dice la riga k.
# Cosi' il foglio e' una prova a costanti note (regola 12): se a schermo il
# player cammina a destra mostrando una freccia che punta in giu', il difetto
# e' nell'accoppiamento banda<->direzione, non nell'arte.
#
# I COLORI NON SI INVENTANO: nero e bianco si cercano nella palette vera.
# REGOLA 14: si scrive con `salva` di tools/grafica.py, che produce ANCHE
# l'.iff in risorse/grafica/. REGOLA 15: il foglio di prima viene messo da
# parte, mai sovrascritto e basta.
# ============================================================================
import importlib.util
import os
import re
import sys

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
segnaposto = _modulo('segnaposto', 'genera-tile-segnaposto.py')
# L'arancione del fondo idle lo cerca la stessa funzione che fa il foglio di
# tile numerato: una sola copia della regola "quale voce di palette e'
# arancione", che e' una regola di colore e non di geometria.
numerato = _modulo('numerato', 'genera-foglio-numerato.py')

RADICE = valori.RADICE
CELLA = 16          # la cella del segnaposto e' una TILE: si conta a vista
PIANI = 5

# Quante tinte ha un segnaposto di questo script: lo zero dello stacco, il
# fondo e il segno. Non una di piu'. Serve a RICONOSCERLO, vedi sotto.
MAX_SEGNAPOSTO = 3

# Quale coppia di EQU descrive quale file. Non e' un elenco di comodo: e'
# l'unico posto che lega un nome di file alla sua geometria, e serve perche'
# lo stesso disegno fa da segnaposto a piu' sheet con taglie diverse.
# Ogni voce dice SOLO i nomi delle EQU: i valori stanno nel sorgente e si
# leggono, non si ricopiano. 'frames' e 'bande' sono per foglio perche' l'idle
# ne ha quattro invece di otto; 'fondo' e 'respiro' sono le due differenze
# diagnostiche descritte in testa.
def _player(nome, pref, seq, fondo='scuro', respiro=False):
    return (nome, dict(
        w='OMINO_W', h='OMINO_H',
        sw=pref + '_SHEET_W', sh=pref + '_SHEET_H',
        frames=pref + '_FRAMES', bande=pref + '_BANDE',
        fondo=fondo, respiro=respiro, verso=True, seq=seq))

SHEET = dict([
    _player('OminoIdle.raw',    'OMINO_IDLE',   0, fondo='arancio', respiro=True),
    _player('OminoCammino.raw', 'OMINO_CAMM',   1),
    _player('OminoCorsa.raw',   'OMINO_CORSA',  2),
    _player('OminoSalto.raw',   'OMINO_SALTO',  3),
    _player('OminoLancio.raw',  'OMINO_LANCIO', 4),
    # IL GIRO, segnaposto al 13 dicembre 2026: l'arte e' una GIF che non c'e'
    # ancora, e questo foglio serve a provare la MECCANICA - gli 8 quadri
    # fermo, l'aggancio con idle e cammino, il giro in coda alla frenata.
    # Una cosa il segnaposto non la puo' mostrare, e va saputa guardandolo: la
    # banda del giro e' il verso di ARRIVO, mentre la freccia disegnata qui
    # dice "questa e' la banda DX" come in tutti gli altri fogli. Quindi
    # girandosi verso destra si vedono quattro fotogrammi con la freccia gia'
    # a destra, e non e' un errore.
    _player('OminoGiro.raw',    'OMINO_GIRO',   6),
    # L'ARMATURA e' del player ma ha le bande in ORDINE DI OTTANTE, come il
    # nemico: vola senza gravita', quindi si muove in otto direzioni vere e le
    # otto bande si vedono tutte. Percio' verso=False - le direzioni le legge da
    # DirectionDeltas - ma seq=5, perche' resta una delle sequenze del player e
    # l'etichetta in alto a sinistra serve a riconoscerla a schermo.
    # Il RESPIRO qui marca le due META': i primi ARMA_N_FERMO fotogrammi sono
    # l'armatura che si tiene su e si alzano e abbassano, gli altri sono i
    # propulsori e stanno fermi. Serve a rispondere a vista a "quale meta' sta
    # girando", che altrimenti si distinguerebbe solo contando i numeri.
    # Il limite si LEGGE dalla EQU: la divisione dei fotogrammi sta nel
    # sorgente, qui non si ricopia.
    ('OminoArmatura.raw', dict(
        w='OMINO_W', h='OMINO_H',
        sw='OMINO_ARMA_SHEET_W', sh='OMINO_ARMA_SHEET_H',
        frames='OMINO_ARMA_FRAMES', bande='OMINO_ARMA_BANDE',
        fondo='scuro', respiro=True, respiro_primi='ARMA_N_FERMO',
        verso=False, seq=5)),
    ('Nemico32.raw', dict(
        w='NEMICO_W', h='NEMICO_H', sw='NEMICO_SHEET_W', sh='NEMICO_SHEET_H',
        frames='NEMICO_FRAMES', bande='NEMICO_BANDE',
        fondo='scuro', respiro=False, verso=False, seq=None)),
])
# I fogli del PLAYER, quelli che `--tutti` rifa'. Non e' piu' "quelli con le
# bande per verso": l'armatura e' del player e ha gli ottanti. Si riconoscono
# dall'etichetta, che e' il numero della sequenza.
PLAYER = [n for n in SHEET if SHEET[n]['seq'] is not None]

# Lo scostamento verticale del respiro, per fotogramma. Si ripete ciclicamente
# se i fotogrammi sono piu' di quattro, e si taglia se sono meno: in entrambi i
# casi il foglio esce, invece di fermarsi per un elenco troppo corto.
RESPIRO = (0, 1, 2, 1)


def direzioni():
    """(dx, dy) per banda, LETTI da DirectionDeltas nel sorgente."""
    testo = '\n'.join(valori._espandi(valori.SORGENTE))
    m = re.search(r'^DirectionDeltas:\s*$(.*?)(?=^\s*EVEN\b)', testo,
                  re.M | re.S | re.I)
    if not m:
        raise SystemExit("non trovo DirectionDeltas nel sorgente. La tabella "
                         "delle direzioni e' la', non qui: senza, le frecce "
                         "sarebbero inventate e il foglio non direbbe piu' "
                         "niente.")
    fuori = []
    for riga in m.group(1).split('\n'):
        c = riga.split(';')[0]
        d = re.search(r'\bdc\.w\s+(-?\d+)\s*,\s*(-?\d+)', c, re.I)
        if d:
            fuori.append((int(d.group(1)), int(d.group(2))))
    return fuori


def versi(tab, bande):
    """(dx, dy) per banda sui fogli del player, LETTI dalle EQU BANDA_*.

    L'ordine delle bande e' una decisione che sta nel sorgente, non qui: se un
    giorno BANDA_SX e BANDA_GIU si scambiassero, il foglio deve seguire. Le
    bande oltre quelle nominate (la quarta dell'idle, tenuta per la posa di
    colpito) prendono una freccia IN SU, che nel gioco non seleziona nessuno:
    se a schermo compare una freccia in su, qualcuno sta scegliendo una banda
    che non dovrebbe esistere."""
    quale = {tab['BANDA_DX']: (1, 0), tab['BANDA_SX']: (-1, 0),
             tab['BANDA_GIU']: (0, 1)}
    manca = [n for n in ('BANDA_DX', 'BANDA_SX', 'BANDA_GIU') if n not in tab]
    if manca:
        raise SystemExit('mancano le EQU %s nel sorgente: le bande dei fogli '
                         'del player si leggono da li\'.' % ', '.join(manca))
    return [quale.get(b, (0, -1)) for b in range(bande)]


def freccia(dx, dy):
    """Una freccia 7x7 che punta in (dx, dy), disegnata dal vettore.

    Non c'e' una tabella di sagome: la punta sta dove porta il vettore e la
    coda dalla parte opposta, quindi una direzione nuova in DirectionDeltas
    avrebbe la sua freccia senza che nessuno la disegni."""
    L = 7
    c = L // 2
    g = [[0] * L for _ in range(L)]
    # l'asta, dal centro verso la punta e indietro di altrettanto
    for k in range(-c, c + 1):
        x, y = c + dx * k, c + dy * k
        if 0 <= x < L and 0 <= y < L:
            g[y][x] = 1
    px, py = c + dx * c, c + dy * c          # la punta
    # le due barbe: si staccano dalla punta tornando indietro e aprendosi
    for segno in (1, -1):
        # perpendicolare al verso di marcia
        ox, oy = -dy * segno, dx * segno
        for k in (1, 2):
            x, y = px - dx * k + ox * k, py - dy * k + oy * k
            if 0 <= x < L and 0 <= y < L:
                g[y][x] = 1
    return g


def cella(numero, dx, dy, fondo, segno, giu=0):
    """Una cella CELLAxCELLA: fondo pieno, numero a sinistra, freccia a destra.

    `giu` sposta il CONTENUTO verso il basso di tanti pixel, lasciando fondo
    sopra: e' il respiro dell'idle. Quello che esce dal bordo basso si perde,
    che e' il comportamento voluto per un segnaposto."""
    c = [[fondo] * CELLA for _ in range(CELLA)]
    testo = str(numero)
    larg_n = len(testo) * 4 - 1
    fr = freccia(dx, dy)
    larg = larg_n + 2 + len(fr[0])
    x0 = max(0, (CELLA - larg) // 2)
    y0 = (CELLA - 5) // 2 + giu
    for k, ch in enumerate(testo):
        g = segnaposto.CIFRE.get(ch)
        if not g:
            continue
        for y in range(5):
            for x in range(3):
                if g[y][x] == '1' and 0 <= y0 + y < CELLA:
                    c[y0 + y][x0 + k * 4 + x] = segno
    fx = x0 + larg_n + 2
    fy = (CELLA - len(fr)) // 2 + giu
    for y, riga in enumerate(fr):
        for x, v in enumerate(riga):
            if v and 0 <= fy + y < CELLA and 0 <= fx + x < CELLA:
                c[fy + y][fx + x] = segno
    return c


def indici_colore(pal):
    """(nero, bianco) come INDICI, cercati nella palette vera."""
    nero = min(range(len(pal)), key=lambda i: sum(pal[i]))
    bianco = max(range(len(pal)), key=lambda i: sum(pal[i]))
    if nero == bianco:
        raise SystemExit('la palette ha un colore solo: non ci disegno sopra.')
    return nero, bianco


def indice_fondo(pal, quale):
    """(indice del fondo, descrizione da stampare).

    Per 'arancio' lo trova genera-foglio-numerato.indice_arancione, che
    restituisce (punteggio, indice, gradi, saturazione, luminosita') e si FERMA
    da sola se in palette non c'e' nessuna tonalita' arancione. Quel suo
    fermarsi e' voluto e qui NON si ripiega sul nero: un foglio idle col fondo
    nero e' indistinguibile da quello del cammino, cioe' non prova piu'
    niente."""
    if quale == 'arancio':
        _, i, gradi, sat, lum = numerato.indice_arancione(pal)
        return i, 'arancione (tono %.0f gradi, sat %.2f, lum %.2f)' % (gradi, sat, lum)
    return indici_colore(pal)[0], 'il piu' + "'" + ' scuro'


def indici_presenti(path, piani, limite):
    """Gli indici di palette che compaiono nel .raw, al piu' `limite`+1.

    Si ferma appena ne ha trovati uno di troppo: a questa funzione non serve
    l'elenco completo, le serve rispondere a "sono piu' di tanti?"."""
    d = open(path, 'rb').read()
    if not d or len(d) % piani:
        return None
    psz = len(d) // piani
    visti = set()
    for o in range(psz):
        b = [d[k * psz + o] for k in range(piani)]
        if not any(b):
            visti.add(0)
            continue
        for j in range(8):
            m = 0x80 >> j
            v = 0
            for k in range(piani):
                if b[k] & m:
                    v |= 1 << k
            visti.add(v)
        if len(visti) > limite:
            break
    return visti


def e_mio(path):
    """Il foglio che c'e' adesso e' un segnaposto di questo script?

    LA TRAPPOLA CHE QUESTO CHIUDE: dal 13 dicembre 2026 quattro dei sei fogli
    del player sono ARTE, fatta da tools/omino-da-gif.py. Un `--tutti` dato
    per abitudine li riscriveva tutti col segnaposto numerato, e la copia di
    sicurezza della regola 15 e' l'unica cosa che avrebbe evitato il danno.
    Non e' una cosa da affidare a chi si ricorda: un segnaposto si RICONOSCE,
    perche' ha tre tinte in croce, e l'arte no. Il controllo guarda il file,
    non un elenco di nomi da tenere aggiornato - cosi' vale anche per lancio e
    armatura il giorno che avranno arte loro."""
    if not os.path.exists(path):
        return True, 'non c\'e\' ancora'
    visti = indici_presenti(path, PIANI, MAX_SEGNAPOSTO)
    if visti is None:
        return True, ('e\' lungo %d byte, che non si dividono in %d piani: '
                      'non lo riconosco' % (os.path.getsize(path), PIANI))
    if len(visti) > MAX_SEGNAPOSTO:
        return False, ('usa piu\' di %d tinte, quindi e\' arte'
                       % MAX_SEGNAPOSTO)
    return True, 'usa %d tinte, quindi e\' un segnaposto' % len(visti)


def main():
    arg = sys.argv[1:]
    forza = '--forza' in arg
    guarda = '--guarda' in arg
    if '--tutti' in arg:
        for n in PLAYER:
            path = os.path.join(RADICE, 'grafica', n)
            mio, perche = e_mio(path)
            if not mio and not forza:
                print('%s: NON lo tocco, %s. Lo fa tools\\omino-da-gif.py. '
                      '(--forza per rimetterci il segnaposto)' % (n, perche))
                print()
                continue
            if uno(n, guarda):
                return 1
            print()
        return 0
    nome = next((a for a in arg if a.endswith('.raw')), 'OminoIdle.raw')
    mio, perche = e_mio(os.path.join(RADICE, 'grafica', nome))
    if not mio and not forza:
        raise SystemExit(
            '%s %s: questo script lo riscriverebbe col segnaposto numerato e '
            'il disegno andrebbe perso. Lo fa tools\\omino-da-gif.py, dalle '
            'GIF in risorse/grafica/. Se il segnaposto lo vuoi davvero - per '
            'provare l\'accoppiamento banda/direzione, per esempio - ridallo '
            'con --forza: la copia di sicurezza la fa comunque.'
            % (nome, perche))
    return uno(nome, guarda)


def uno(nome, guarda):
    if nome not in SHEET:
        raise SystemExit('non so con quali EQU e\' descritto %s. I fogli che '
                         'conosco: %s' % (nome, ', '.join(sorted(SHEET))))

    tab = valori.leggi()
    spec = SHEET[nome]
    W, H = tab[spec['w']], tab[spec['h']]
    SW, SH = tab[spec['sw']], tab[spec['sh']]
    FRAMES, BANDE = tab[spec['frames']], tab[spec['bande']]
    if W % CELLA or H % CELLA:
        raise SystemExit('%s=%d e %s=%d devono essere multipli di %d: il '
                         'segnaposto si conta a celle da una tile.'
                         % (spec['w'], W, spec['h'], H, CELLA))
    slot = SW // FRAMES                       # larghezza dello slot nello sheet
    if SH != H * BANDE:
        raise SystemExit('%s=%d non torna con %s*%s=%d'
                         % (spec['sh'], SH, spec['h'], spec['bande'], H * BANDE))
    # Il respiro per fotogramma: ciclico, cosi' regge qualunque FRAMES.
    # `respiro_primi`, se c'e', lo limita ai primi N fotogrammi - il numero si
    # legge dalla EQU che nomina, non si scrive qui.
    limite = FRAMES
    if spec.get('respiro_primi'):
        limite = tab[spec['respiro_primi']]
        if limite > FRAMES:
            raise SystemExit('%s vale %d ma il foglio ha %d fotogrammi: la '
                             'divisione non ci sta.'
                             % (spec['respiro_primi'], limite, FRAMES))
    giu = [RESPIRO[f % len(RESPIRO)] if (spec['respiro'] and f < limite) else 0
           for f in range(FRAMES)]
    if spec['verso']:
        dirs = versi(tab, BANDE)
        fonte = 'EQU BANDA_* (DX, SX, GIU)'
    else:
        dirs = direzioni()
        fonte = 'DirectionDeltas'
        if len(dirs) != BANDE:
            raise SystemExit('DirectionDeltas ha %d righe ma %s dice %d. Per '
                             'questo foglio le bande e le direzioni sono la '
                             'stessa cosa contata due volte.'
                             % (len(dirs), spec['bande'], BANDE))

    pal = mappa.palette_gioco(tab)
    segno = indici_colore(pal)[1]
    fondo, come = indice_fondo(pal, spec['fondo'])
    print('%s: %dx%d px per frame = %d x %d celle, %d fotogrammi x %d bande'
          % (nome, W, H, W // CELLA, H // CELLA, FRAMES, BANDE))
    print('foglio %dx%d px, slot largo %d px (arte %d + %d di stacco)'
          % (SW, SH, slot, W, slot - W))
    print('fondo = indice %d rgb%s, %s' % (fondo, pal[fondo], come))
    print('segno = indice %d rgb%s (il piu%s chiaro)' % (segno, pal[segno], "'"))
    print('respiro per fotogramma (px verso il basso): %s'
          % (', '.join(str(v) for v in giu) if spec['respiro'] else 'nessuno'))
    if spec.get('respiro_primi'):
        print('   (solo i primi %d, letti da %s: sono la meta\' FERMA)'
              % (limite, spec['respiro_primi']))
    print('bande lette da %s: %s'
          % (fonte, ', '.join('%d=(%+d,%+d)' % (i, dx, dy)
                              for i, (dx, dy) in enumerate(dirs))))
    if spec['seq'] is not None:
        print('etichetta del foglio (cella in alto a sinistra): %d' % spec['seq'])
    if max(fondo, segno) >= 1 << PIANI:
        raise SystemExit('indice %d fuori dai %d piani dello sheet'
                         % (max(fondo, segno), PIANI))

    celle = [[0] * SW for _ in range(SH)]     # 0 = sfondo, lo stacco resta cosi'
    for banda in range(BANDE):
        dx, dy = dirs[banda]
        for f in range(FRAMES):
            c = cella(f, dx, dy, fondo, segno, giu[f])
            # La cella in alto a sinistra porta il NUMERO DELLA SEQUENZA al
            # posto di quello del fotogramma: e' l'etichetta del foglio.
            c_seq = c if spec['seq'] is None else \
                cella(spec['seq'], dx, dy, fondo, segno, giu[f])
            for cy in range(H // CELLA):
                for cx in range(W // CELLA):
                    oy = banda * H + cy * CELLA
                    ox = f * slot + cx * CELLA
                    sorgente = c_seq if (cx == 0 and cy == 0) else c
                    for y in range(CELLA):
                        riga = celle[oy + y]
                        for x in range(CELLA):
                            riga[ox + x] = sorgente[y][x]

    path = os.path.join(RADICE, 'grafica', nome)
    if guarda:
        print('\n--guarda: non scrivo. Verrebbero %d byte.'
              % ((SW // 8) * SH * PIANI))
        return 0
    vecchio = copie.metti_da_parte(path, sposta=True, numera=True)
    if vecchio:
        print('il %s di prima e\' in %s' % (nome, os.path.relpath(vecchio, RADICE)))
    n_raw, n_iff, p_iff = grafica.salva(path, celle, SW, SH, PIANI, pal)
    print('scritti: grafica/%s (%d byte) e %s (%d byte)'
          % (nome, n_raw, os.path.relpath(p_iff, RADICE), n_iff))
    atteso = (SW // 8) * SH * PIANI
    if n_raw != atteso:
        raise SystemExit('ERRORE: %d byte invece di %d' % (n_raw, atteso))
    print('corrisponde a %s/8 * %s * %d piani: la guardia in Chip.i torna.'
          % (spec['sw'], spec['sh'], PIANI))
    return 0


if __name__ == '__main__':
    sys.exit(main())
