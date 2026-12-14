#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================================
# ordine-equ.py - i simboli che una IFxx nomina sono gia' definiti QUANDO
#   l'assemblatore ci arriva?
#
# USO (dalla cartella Megagame):
#   py tools\ordine-equ.py          controlla Gioco.s e tutti i suoi include
#   py tools\ordine-equ.py ALTRO.s  un altro file di partenza
#
# PERCHE' ESISTE. Devpac e' a PASSATA SINGOLA sulle espressioni condizionali:
# valuta una IFxx dove la incontra, e se dentro c'e' un simbolo definito piu'
# sotto si ferma con "expression must be constant". L'errore esce su una riga
# che, letta da sola, e' giusta: il difetto e' l'ORDINE, non l'espressione.
#
# E' SUCCESSO il 6 dicembre 2026 con
#   IFGT OMINO_LANCIO_FRAMES*LANCIO_DELAY-BULLET_COOLDOWNC
# in CostGioco.i: BULLET_COOLDOWNC e' definita venti righe piu' sotto, nello
# stesso file. (Quella riga oggi e' `IFGT LANCIO_QUADRI-BULLET_COOLDOWNC`, da
# quando il lancio ha tre passi di fase: la trappola e' identica.) Il commento accanto a GUARDIA_SALTO_CAMERA descriveva gia' la
# trappola per esteso, e non e' bastato: una regola scritta in un commento la
# ricorda chi legge quel commento.
#
# PERCHE' NON BASTA tools/valori.py. Quello risolve le EQU con un ciclo a otto
# passate apposta per non dipendere dall'ordine, e quindi NON PUO' vedere
# questo difetto: dice che tutte le guardie tornano, e l'assemblatore no. Due
# strumenti che rispondono a due domande diverse.
#
# NON SOSTITUISCE L'ASSEMBLATORE. Qui non si valuta niente: si guarda solo se
# un nome e' gia' comparso a sinistra di una EQU, di un SET o di un rs. prima
# della riga che lo usa.
#
# UN CASO CHE NON E' UN DIFETTO, e va riconosciuto o lo strumento grida al
# lupo: una IFxx ANNIDATA DENTRO UNA `ifd SIMBOLO` e' protetta, perche' ci si
# arriva solo se quel simbolo esiste. ptplayer.i lo fa apposta con
# VBLANK_MUSIC. Dentro quel blocco il simbolo si considera noto.
# ============================================================================
import os, re, sys

RADICE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

INCLUDE = re.compile(r'^\s+include\s+"?([^"\s;]+)"?', re.I)
COND    = re.compile(r'^\s+IF(NE|EQ|GE|GT|LE|LT)\s+(.+)$', re.I)
IFD     = re.compile(r'^\s+IF(N?)D\s+([A-Za-z_][\w]*)', re.I)
ENDC    = re.compile(r'^\s+ENDC\b', re.I)
ELSE    = re.compile(r'^\s+ELSE\b', re.I)
DEF     = re.compile(r'^([A-Za-z_][\w]*)\s+(?:EQU|SET|=|rs\.[bwl])\b', re.I)
ETIC    = re.compile(r'^([A-Za-z_][\w]*)\s*:')
# nomi che non sono simboli: registri, suffissi, numeri in base diversa
NONSIMBOLO = re.compile(r'^(?:[dDaA][0-7]|[sS][pP]|[pP][cC]|[bBwWlL])$')


def espandi(nome, visti=None, radice=None):
    """[(file, numero di riga, testo)] nell'ordine in cui l'assemblatore legge."""
    if visti is None:
        visti = set()
    radice = radice or RADICE
    percorso = nome if os.path.isabs(nome) else os.path.join(radice, nome)
    fuori = []
    with open(percorso, encoding='utf-8', errors='replace') as f:
        for n, riga in enumerate(f.read().split('\n'), 1):
            m = INCLUDE.match(riga.split(';')[0])
            if m:
                base = os.path.basename(m.group(1))
                dentro = os.path.join(radice, base)
                if os.path.isfile(dentro) and base not in visti:
                    visti.add(base)
                    fuori.extend(espandi(dentro, visti, radice))
                    continue
            fuori.append((os.path.basename(percorso), n, riga))
    return fuori


def simboli(espressione):
    """I nomi che l'espressione cita, senza numeri, registri e suffissi."""
    testo = re.sub(r'\$[0-9A-Fa-f]+|%[01]+|\b\d+\b', ' ', espressione)
    return [s for s in re.findall(r'[A-Za-z_][\w]*', testo)
            if not NONSIMBOLO.match(s)]


def main():
    partenza = sys.argv[1] if len(sys.argv) > 1 else 'Gioco.s'
    righe = espandi(partenza)
    noti = set()
    guai = []
    n_cond = 0
    pila = []           # un elemento per IF aperta: il simbolo che protegge, o None
    for file, numero, riga in righe:
        codice = riga.split(';')[0]
        m = IFD.match(codice)
        if m:
            # `ifd X` protegge quello che c'e' dentro; `ifnd X` no.
            pila.append(m.group(2) if not m.group(1) else None)
            continue
        if COND.match(codice):
            pila.append(None)
        elif ENDC.match(codice):
            if pila:
                pila.pop()
        m = COND.match(codice)
        if m:
            n_cond += 1
            protetti = set(x for x in pila if x)
            for s in simboli(m.group(2)):
                if s not in noti and s not in protetti:
                    guai.append((file, numero, s, codice.strip()))
        m = DEF.match(codice) or ETIC.match(codice)
        if m:
            noti.add(m.group(1))
    if pila:
        print('ATTENZIONE: %d IF restano aperte a fine sorgente' % len(pila))
    print('%d righe espanse, %d condizionali' % (len(righe), n_cond))
    if not guai:
        print('OK: ogni IFxx nomina solo simboli gia' + "'" + ' definiti sopra di lei.')
        return 0
    print('%d simboli usati PRIMA di essere definiti:' % len(guai))
    for file, numero, s, codice in guai:
        print('  %-18s riga %4d  %-28s  %s' % (file, numero, s, codice))
    print('\nUna IFxx cosi\' fa fermare Devpac con "expression must be '
          'constant". Il rimedio e\' spostare la guardia SOTTO la definizione '
          'che le manca, non cambiare l\'espressione.')
    return 1


if __name__ == '__main__':
    sys.exit(main())
