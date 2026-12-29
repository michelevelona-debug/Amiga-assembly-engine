; CostGioco.i - Costanti: pietra, player, fisica, tasti, luce, falo', suoni
; Incluso da Gioco.s: contiene solo codice/dati, la SECTION la dichiara Gioco.s.

; pietra.i - generato da png2amiga.py
; ATTENZIONE: PIETRA_PLANE_SIZE generato dallo script valeva 4096, che sono i
; BIT di un piano (512 byte x 8), non i byte. Il file vero e' 2560 byte =
; 5 piani x 512, quindi il valore corretto e' 512. Lasciarlo a 4096 faceva
; avanzare il puntatore di piano di 8 volte troppo e leggere fuori dal file.
; VERIFICATO decodificando Pietra.raw: 256x16 px, 5 bitplane contigui,
; 8 frame da 32 px di slot, arte nei primi 16 px di ogni slot, padding
; destro completamente vuoto (stessa convenzione di Omino32/Nemico32),
; UNA sola banda (nessuna direzione), indici di palette usati 24/25/27
; (grigi $0777/$0888/$0aaa della rampa 20-31 in Tiles.cop).
; --- Descrizione dell'ASSET: e' da qui che InitPietra riempie la struct ---
; L'arte occupa i primi 16 px dello slot; il resto e' lo stacco che serve
; allo shift orizzontale, esattamente come per OMINO_W nello sheet dell'omino.
; PIETRA_H e l'altezza del FOTOGRAMMA: coincide con l'altezza del file solo
; perche' lo sheet ha una banda sola, e questo e' un caso, non una regola.
PIETRA_W			EQU		16				; larghezza arte (px)
PIETRA_H			EQU		16				; altezza arte (px)
PIETRA_FRAMES		EQU		8				; frame di animazione (potenza di 2)
PIETRA_BANDE		EQU		1				; una sola banda: nessuna direzione

; Le misure REALI del file non sono numeri da tenere allineati a mano con
; l'asset: DISCENDONO dall'asset. Una riga di sheet porta un frame per ogni
; fotogramma e un frame occupa (larghezza/16+1) word, perche' la word in piu'
; e' lo stacco su cui si spalma lo shift. L'altezza e' una banda per ogni
; direzione. Prima erano dichiarate a parte e una guardia verificava che le
; due strade si incontrassero; adesso la strada e' una.
PIETRA_SHEET_W        EQU     (PIETRA_W/16+1)*2*PIETRA_FRAMES*8	; px, larghezza del file
PIETRA_SHEET_H        EQU     PIETRA_H*PIETRA_BANDE				; righe del file
PIETRA_BYTES_PER_ROW  EQU     PIETRA_SHEET_W/8			; 32 byte per riga
PIETRA_PLANE_SIZE     EQU     PIETRA_BYTES_PER_ROW*PIETRA_SHEET_H	; 512 byte/piano

; IL LASER DELL'ARMATURA (29 dicembre 2026): 16x16 come la pietra, che e' il
; massimo che Michele vuole per un colpo. I primi LASER_N_CARICA fotogrammi
; sono la carica di energia sulla punta della mano, gli altri il raggio, che
; cicla. Due bande, BANDA_DX e BANDA_SX: il raggio va solo di lato, e la
; banda vuol dire quello che vuol dire nei fogli dell'omino. L'arte la fa
; tools/laser.py, la geometria DISCENDE da qui come per la pietra.
; Non cicla con il wrap di DisegnaBOB - la carica scorre una volta, il raggio
; cicla da LASER_N_CARICA in su - quindi il fotogramma lo guida Laser.i
; (ANIM_ESTERNA) e i fotogrammi non devono essere potenza di 2.
LASER_W				EQU		16
LASER_H				EQU		16
LASER_FRAMES		EQU		6				; 2 di carica + 4 di raggio
LASER_BANDE			EQU		2
LASER_SHEET_W		EQU		(LASER_W/16+1)*2*LASER_FRAMES*8
LASER_SHEET_H		EQU		LASER_H*LASER_BANDE
LASER_PLANE_SIZE	EQU		(LASER_SHEET_W/8)*LASER_SHEET_H	; 768 byte/piano
	IFNE	16-(16/LASER_BANDE)*LASER_BANDE
ERRORE_LASER_BANDE_NON_POT2		EQU		1/0
	ENDC
	IFLE	LASER_BANDE-BANDA_SX
ERRORE_LASER_SENZA_BANDA_SX		EQU		1/0
	ENDC

; MAPPA_COLS / MAPPA_ROWS sono definite PIU' SU (prima di SFONDO_PITCH, che
; ora ne discende). Qui restano solo le costanti che dipendono da loro.
BUFFER_COLS			EQU		MAPPA_COLS		; Path B: il buffer contiene TUTTA la mappa
; Finestra orizzontale di display. I VALORI VERI, letti dalle EQU e non da
; questo commento: DIW_H_START $81 = 129, DIW_H_STOP $C1, DIW_WIDTH 320 px,
; VIS_COLS 20. Se qui sotto leggi altri numeri, e' questo commento a essere
; vecchio: li stampa tools/valori.py, che valuta anche i rami condizionali.
; IL VINCOLO A SINISTRA: quando la finestra apre, il dato del primo pixel deve
; essere gia' arrivato. Arriva a DDFSTRT*2 + LATENZA + D, con D il ritardo
; BPLCON1, che copre 0..SCROLL_BLOCCO_PX-1. Nella configurazione di oggi
; (prelievo a 16 bit) DDFSTRT vale 96 px e D arriva a 15, quindi con la
; finestra a 129 la latenza di pipeline ha 18 px di spazio.
; ATTENZIONE: la LATENZA di 48 px misurata col monitor apparteneva alla
; configurazione a 64 bit, dove il prelievo e' largo un blocco intero e la
; pipeline e' piu' lunga. NON e' un numero valido qui, e per il prelievo a 16
; bit una misura non c'e': quello che si sa e' che a schermo funziona.
; IL VINCOLO A DESTRA: la finestra deve stare dentro il dato prelevato, cioe'
; DDFSTRT*2 + SCROLL_FETCHES*SCROLL_BLOCCO_PX.
; SINTOMO da riconoscere: px vuoti sul bordo sinistro che compaiono solo a
; ritardo BPLCON1 grande, cioe' in certe posizioni di camera e non in altre.

; FINESTRA ORIZZONTALE. Valori trovati SUL FERRO, non da un modello: sono gli
; stessi della schermata del titolo, e con BRDRBLNK acceso danno bordi neri
; stretti e nessuna colonna sporca a sinistra all'innesco dello scroll.
; Storia, per non ripetere il giro: avevo costruito un modello
;     banda = ritardoBPLCON1 - (DIW_H_START - DDFSTRT*2 - LATENZA)
; tarato su una misura col monitor (DL=62, PO=191, banda 7 px -> LATENZA 48).
; Tornava su tutte le misure passate ma ha PREDETTO MALE questo caso: dava
; fino a 30 px di banda a $81, e invece $81 e' pulito. Era un modello adattato
; ai dati, non verificato. Se il difetto tornasse, ripartire da una misura
; nuova col monitor, non da quella formula.
; Riga raster in cui apre la finestra. Gli sprite ci si agganciano: VSTART
; e HSTART si misurano da qui, non da valori cablati.
DIW_V_START			EQU		$2C
; DERIVATA dalla finestra, non piu' cablata: e' la larghezza visibile in tile.
; Non dice quanto si DISEGNA (il mondo e' disegnato tutto e il fetch porta 448
; px per riga): dice alla logica quanto si VEDE, e da qui dipendono TILEXMAX,
; CENTER_X e il cull dei BOB. Se non combacia con la finestra vera, la camera
; scorre oltre il bordo mappa e il cull sbaglia.
VIS_COLS			EQU		(DIW_H_STOP+256-DIW_H_START)/16

; TILEXMAX / TILEYMAX = numero massimo che TileX/TileY puo' raggiungere.
; Il buffer carica MAPPA[TileY..TileY+BUFFER_ROWS-1][TileX..TileX+BUFFER_COLS-1],
; quindi TileX+BUFFER_COLS-1 <= MAPPA_COLS-1  =>  TileX <= MAPPA_COLS-BUFFER_COLS.
; Con mappa 18x24 e buffer 18x22 => TILEXMAX=2, TILEYMAX=0 (no scroll Y di tile).
; Per abilitare lo scroll Y di tile: estendi MAPPA a >=20 righe e aggiorna MAPPA_ROWS.

; Path B: il buffer contiene tutta la mappa, quindi il limite non e' piu'
; il buffer ma quanto se ne vede a schermo.
TILEXMAX			EQU		MAPPA_COLS-VIS_COLS
TILEYMAX			EQU		MAPPA_ROWS-(BG_VIS_ROWS/16)
; Limiti in coordinate MONDO: il bordo VERO della mappa. Il player si ferma
; quando il suo box tocca il confine, non prima. C'era un -32 cablato che lo
; bloccava due tile prima: a fermarlo dove serve ci pensano gia' IsBoxBlocked
; (tile) e IsOverlapEnemies (nemici), controllati subito dopo questo clamp.
PLAYER_MAX_X    	EQU		(MAPPA_COLS*16)-OMINO_COLL_W
PLAYER_MAX_Y    	EQU		(MAPPA_ROWS*16)-OMINO_COLL_H
PLAYER_SPAWN_X  	EQU		48					; spawn in coordinate MONDO: tile (3,3), libera
PLAYER_SPAWN_Y  	EQU		48

; --- Fisica platform (visto di lato) ---
; La verticale del player e' in VIRGOLA FISSA 8.8 (256 = un pixel per frame),
; come la parabola della pietra. Serviva per poter chiedere due cose insieme:
; un salto PIU' BASSO e PIU' LENTO. A gravita' intera non si puo': con
; accelerazione fissa l'apice vale v^2/(2g) e la durata v/g, quindi abbassando
; l'apice si accorcia per forza anche il tempo. Con la gravita' frazionaria i
; due parametri tornano indipendenti.
; Storia dei valori: si era partiti da -8 interi (apice 28 px, poco piu' di una
; tile), poi -14 (91 px). Poi -1792 (7,0 px/quadro), e dal 24 settembre 2026
; -1920 (7,5) per un salto piu' alto e un po' piu' lungo.
;
; LA TARATURA NON SI FA CON LA FORMULA. `apice = v^2/(2g)` e' il caso continuo e
; qui SBAGLIA: a 1792 da' 73 px mentre il salto vero ne fa 77, perche' la somma
; discreta dei passi non e' l'integrale. I numeri qui sotto vengono da una
; simulazione con la STESSA aritmetica del 68000 - word, 8.8, `ASR.W #8` che
; arrotonda verso il basso anche sui negativi - sullo stesso codice di
; AggiornaFisicaPlayer. Il commento vecchio diceva "70 px in 21 frame": era la
; formula, non il salto.
;
;   g    v      px/qd |  apice        salita  volo  |  lunghezza (PASSO_LENTO)
;   86  1792    7,00  |  77 px (4,8 t)  20 qd  43 qd |  43 px (2,7 tile)
;   86  1856    7,25  |  82 px (5,1 t)  20 qd  45 qd |  45 px (2,8 tile)
;   86  1920    7,50  |  88 px (5,5 t)  22 qd  46 qd |  46 px (2,9 tile)
;   86  1984    7,75  |  94 px (5,9 t)  23 qd  48 qd |  48 px (3,0 tile)
;   86  2048    8,00  | 100 px (6,2 t)  23 qd  49 qd |  49 px (3,1 tile)
;   80  1792    7,00  |  82 px (5,1 t)  21 qd  46 qd |  46 px (2,9 tile)
;   80  1920    7,50  |  94 px (5,9 t)  23 qd  49 qd |  49 px (3,1 tile)  <- ADESSO
; IL MARCATORE STAVA SULLA RIGA 86/1920 E MENTIVA da quando la gravita' e'
; passata a 80, cioe' dal 30 settembre 2026. Corretto il 6 dicembre 2026.
; La colonna lunghezza e' quella a PASSO_LENTO: a PASSO_VELOCE raddoppia,
; quindi oggi i due salti sono 49 px (3,1 tile) e 98 px (6,1 tile).
;   72  1792    7,00  |  91 px (5,7 t)  24 qd  51 qd |  51 px (3,2 tile)
;
; **LUNGHEZZA E ALTEZZA NON SONO INDIPENDENTI**, e va saputo prima di chiedere
; un salto "piu' lungo ma non piu' alto": la lunghezza e' il TEMPO DI VOLO per
; la velocita' orizzontale, e con questi due soli parametri l'apice cresce come
; v^2 mentre il volo cresce come v. Allungare di poco vuol dire alzare di
; parecchio. L'unico modo di appiattire l'arco e' una terza manopola: una
; velocita' orizzontale IN ARIA diversa da quella a terra. QUELLA MANOPOLA
; ANCORA NON C'E', e il 6 dicembre 2026 non e' stata aggiunta: in aria il passo
; e' quello con cui si e' staccati, non uno suo. Quello che e' cambiato e' che
; i passi a terra sono DUE (PASSO_LENTO e PASSO_VELOCE, qui sotto), quindi i
; salti sono due, lungo l'uno il doppio dell'altro - due archi della STESSA
; forma percorsi a due velocita', non un arco appiattito. La tabella qui sopra
; resta valida: le sue lunghezze sono quelle a passo 1, da raddoppiare per il
; salto veloce.
GRAVITA_88		EQU		80		; 0,312 px/quadro^2 in 8.8
MAX_FALL_88		EQU		8*256	; 8 px/quadro di caduta massima (invariata)
JUMP_VEL_88		EQU		-1920	; 7,5 px/quadro verso l'alto (negativa = su)
; PRIMO TETTO: il movimento verticale si applica in UN passo solo, e
; IsBoxBlocked sonda la posizione di ARRIVO. Uno spostamento di 16 px o piu'
; scavalca un soffitto o un pavimento spesso una tile senza vederlo. Vale per
; la salita e per la caduta, quindi la guardia e' doppia.
	IFGT	(-JUMP_VEL_88)-15*256
GUARDIA_SALTO_TUNNEL	EQU		1/0
	ENDC
	IFGT	MAX_FALL_88-15*256
GUARDIA_CADUTA_TUNNEL	EQU		1/0
	ENDC
; ===================== LE DUE VELOCITA' DEL PLAYER =====================
; Il passo orizzontale era un +-1 LETTERALE dentro il gestore della tastiera,
; e bob_Speed - che pure c'era - lo leggevano solo i nemici. Dal 6 dicembre
; 2026 bob_Speed vuol dire la stessa cosa per tutti: quanti pixel sposta
; QUESTO bob in un quadro. Per il player lo scrive la rampa, quadro per
; quadro; per i nemici resta 1 come prima.
PASSO_LENTO		EQU		1		; px/quadro appena si comincia a camminare
PASSO_VELOCE	EQU		2		; px/quadro dopo che la rampa e' matura
; Quanti quadri di movimento CONTINUO servono per passare al passo veloce.
; A passo lento sono anche i PIXEL percorsi, quindi dice anche quante tile di
; cammino. E' la taratura: si cambia questo numero e basta.
;
; RADDOPPIATO IL 13 DICEMBRE 2026, da 16 a 32. Il motivo e' l'arte nuova: con
; 16 la corsa partiva prima che una falcata finisse, perche' il ciclo del
; cammino e' OMINO_CAMM_FRAMES*CAMM_DELAY = 8*3 = 24 quadri e 16 ne sono due
; terzi. Adesso sono 32, cioe' una falcata e un terzo, e due tile di cammino
; invece di una.
; IL NUMERO NON SI DERIVA DAL CICLO, e non e' una dimenticanza: e' taratura di
; come si sente il comando, non geometria dell'animazione, e legarlo a
; CAMM_DELAY vorrebbe dire che ritoccare la velocita' del disegno cambia anche
; quando parte la corsa. Il conto con 24 sta qui sopra per chi deve rifarlo.
RAMPA_QUADRI	EQU		32
; IL PASSO DEVE DIVIDERE 16, come CAM_STEP_Y. ControllaBordi fa
; PixelOffX += ScrllX e poi UNA sola sottrazione di 16: con un passo che non
; divide 16 l'offset non torna mai a zero sul confine della tile.
	IFNE	16-(16/PASSO_VELOCE)*PASSO_VELOCE
ERRORE_PASSO_NON_DIVIDE_16	EQU		1/0
	ENDC
	IFLE	PASSO_VELOCE-PASSO_LENTO
ERRORE_PASSI_NON_CRESCENTI	EQU		1/0
	ENDC

CAM_STEP_Y		EQU		8		; passo scroll verticale camera (px/frame, DEVE dividere 16: 1/2/4/8)
CAM_DEADZONE_Y	EQU		8		; tolleranza verticale camera (>= CAM_STEP_Y per evitare oscillazione)
; LA FINESTRA DI AGGANCIO DELLA CAMERA SULLA X, e non c'era perche' il passo
; era sempre 1. RettangoloScrollNelCentro aggancia la camera al player solo se
; bob_X e' uguale a CENTER_X, e con passo 1 il player ci passa sopra per forza.
; Con passo 2 no: bob_X = WorldX - CameraX, e finche' la camera e' ferma bob_X
; cambia di PASSO per quadro, quindi la sua PARITA' non cambia mai. Basta un
; quadro camminato a passo 1 per renderla incompatibile con un CENTER_X pari e
; il player scavalca il centro all'infinito (143 -> 145) senza mai agganciare
; la camera: va a finire contro il bordo dello schermo e li' resta.
; NON E' IL GEMELLO DI CAM_DEADZONE_Y, anche se il nome ci somiglierebbe: quella
; e' la tolleranza dell'inseguimento in CalcolaInseguimentoCameraY, questa e' la
; larghezza della finestra dentro RettangoloScrollNelCentro. Due meccanismi
; diversi, due routine diverse; il nome lo dice per non far perdere tempo.
CAM_FINESTRA_X	EQU		PASSO_VELOCE
; La finestra |bob_X - CENTER_X| < F copre 2F-1 valori consecutivi, e un passo
; S li scavalca tutti se S > 2F-1. Questa e' la condizione vera, non "F >= S".
	IFGT	PASSO_VELOCE-(CAM_FINESTRA_X*2-1)
ERRORE_FINESTRA_X_SCAVALCABILE	EQU		1/0
	ENDC
; SECONDO TETTO DEL SALTO, e sta QUI e non accanto a JUMP_VEL_88 perche' Devpac
; valuta una IFxx dove la incontra e CAM_STEP_Y e' definita due righe sopra.
; La camera insegue a CAM_STEP_Y px per quadro: se il player sale piu' in fretta
; le scappa, si arrampica verso il bordo alto dello schermo e a -OMINO_H
; DisegnaBOB lo culla, cioe' sparisce a meta' salto. Oggi 7,5 contro 8: il
; margine e' mezzo pixel per quadro, quindi alzando ancora il salto va alzato
; anche il passo della camera.
	IFGT	(-JUMP_VEL_88)-CAM_STEP_Y*256
GUARDIA_SALTO_CAMERA	EQU		1/0
	ENDC

; Costanti tasti freccia (identici ai rawkey Intuition)
RAWKEY_UP			EQU 	$4C
RAWKEY_DOWN			EQU 	$4D
RAWKEY_RIGHT		EQU 	$4E
RAWKEY_LEFT		 	EQU 	$4F
RAWKEY_SPACE		EQU 	$40
RAWKEY_N			EQU 	$36			; rawkey del tasto N (toggle giorno/notte)
RAWKEY_M			EQU 	$37			; rawkey del tasto M (toggle musica)
RAWKEY_G			EQU 	$24			; rawkey del tasto G (toggle gravita' / 8-direzioni)
RAWKEY_P			EQU 	$19			; rawkey del tasto P (mostra/nascondi i numeri del profilo)
RAWKEY_R			EQU 	$13			; rawkey del tasto R (azzera gli high-water del profilo)
RAWKEY_6			EQU 	$06			; rawkey del tasto 6 (scroll automatico del profilo)
RAWKEY_Q			EQU 	$10			; rawkey del tasto Q (posizione della lancetta)
RAWKEY_S			EQU 	$21			; rawkey del tasto S (cosa mostra lo schermo)
RAWKEY_L			EQU 	$28			; rawkey del tasto L (quante spie accese)
RAWKEY_A			EQU 	$20			; rawkey del tasto A (lettera nel quadrato)

KEY_RELEASE_BIT 	EQU 	7	   		; bit 7 del keycode decodificato
; Passo di animazione di DEFAULT, copiato in bob_AnimDelay dalle Init. Non e'
; piu' la legge per tutti: ogni bob puo' avere il suo.
ANIM_DELAY			EQU 	3
; Il respiro va piu' piano del cammino, se no non e' un respiro. 4 fotogrammi
; per 12 quadri fa un giro ogni 48 quadri, poco meno di un secondo a 50 Hz.
; Lo scrive in bob_AnimDelay il blocco della posa in fondo a LeggiJoystick, che
; rimette ANIM_DELAY quando si riprende a camminare: sono due EQU, quindi non
; c'e' nessun valore da salvare e rimettere.
IDLE_DELAY			EQU		12
CAMM_DELAY			EQU		ANIM_DELAY	; il cammino tiene il passo di sempre
CORSA_DELAY			EQU		2			; la corsa gira piu' in fretta del cammino
; ---- LA FRENATA: mollando il tasto a tutta velocita' non ci si ferma secco ----
; STA QUI E NON ACCANTO A RAMPA_QUADRI, dove sarebbe il suo posto, perche'
; Devpac risolve le EQU a una passata e CAMM_DELAY e' definita qui sopra:
; piu' in alto il prodotto non si calcolerebbe. Stessa ragione per cui la
; guardia del lancio sta sotto BULLET_COOLDOWNC.
; Dura UN GIRO DI CAMMINATA, e il numero si DERIVA invece di scriverlo: il
; ciclo del cammino e' OMINO_CAMM_FRAMES*CAMM_DELAY quadri, e a passo lento i
; quadri sono anche i pixel, quindi sono anche 24 px di scivolata. Il giorno
; che il cammino cambia fotogrammi o passo, la frenata segue.
FRENATA_QUADRI	EQU		OMINO_CAMM_FRAMES*CAMM_DELAY
; SI FRENA SOLO DOPO LA CORSA, cioe' con la rampa matura: chi camminava si
; ferma secco, se no non ci si piazza piu' su una piattaforma.
; COME E' TENUTO LO STATO, e perche' non c'e' un campo nuovo: bob_RampaCont
; NEGATIVO vuol dire "sta frenando", e il valore assoluto sono i quadri che
; mancano. Il segno basta a distinguere i due versi del contatore, e la scelta
; del passo non cambia di una riga, perche' un numero negativo e' comunque
; minore di RAMPA_QUADRI e quindi da' PASSO_LENTO.
; Riprendendo a correre si riparte dalla frenata e non da zero: al contatore si
; somma RAMPA_QUADRI, quindi si perde tanta rampa quanta se n'e' spesa a
; frenare. Perche' quella somma non vada sotto zero la frenata non puo' essere
; piu' lunga della rampa.
	IFGT	FRENATA_QUADRI-RAMPA_QUADRI
ERRORE_FRENATA_PIU_LUNGA_DELLA_RAMPA	EQU		1/0
	ENDC
	IFLE	FRENATA_QUADRI
ERRORE_FRENATA_NULLA					EQU		1/0
	ENDC
; IL PASSO DELL'ANIMAZIONE SI DERIVA dalla durata della frenata: i fotogrammi
; del foglio devono coprirla tutta, ne' di piu' ne' di meno. Scriverlo a mano
; vorrebbe dire che cambiando FRENATA_QUADRI - che a sua volta si deriva dal
; ciclo del cammino - l'animazione finirebbe prima o resterebbe a meta'.
FRENATA_DELAY	EQU		FRENATA_QUADRI/OMINO_FRENATA_FRAMES
; La divisione dev'essere ESATTA: se avanzasse un resto, gli ultimi quadri di
; scivolata resterebbero sull'ultimo fotogramma e il gesto finirebbe prima
; della frenata. Oggi 24/4 = 6.
	IFNE	FRENATA_QUADRI-FRENATA_DELAY*OMINO_FRENATA_FRAMES
ERRORE_FRENATA_NON_DIVISIBILE			EQU		1/0
	ENDC
	IFLE	FRENATA_DELAY
ERRORE_FRENATA_DELAY_NULLO				EQU		1/0
	ENDC
; ---- IL GIRO: cambiare verso non e' piu' un ribaltamento istantaneo ----
; OMINO_GIRO_FRAMES fotogrammi a GIRO_DELAY quadri l'uno, e per tutta la loro
; durata IL PLAYER STA FERMO - lo fa il blocco in fondo a LeggiJoystick, lo
; stesso che inchioda l'atterraggio della caduta. Se scivolasse mentre e'
; ancora di profilo pattinerebbe, che e' esattamente il difetto che la frenata
; ha appena tolto.
; DUE QUADRI E NON TRE, e la ragione e' che questo e' costo di reattivita'
; puro: sono quadri in cui il comando non risponde. 4*2 = 8 quadri, 0,16 s;
; dopo la corsa il conto diventa FRENATA_QUADRI di scivolata piu' 8 di giro.
; A tre quadri l'animazione si legge meglio, ma un quarto di secondo fermi
; mentre scappi da un nemico si sente. E' la prima manopola da toccare se il
; comando risultasse molle.
GIRO_DELAY			EQU		2
	IFLE	GIRO_DELAY
ERRORE_GIRO_DELAY_NULLO					EQU		1/0
	ENDC
; IL SALTO HA TRE PASSI, UNO PER GRUPPO, e non e' un vezzo: con un passo solo
; o lo stacco e' lento o il volo e' frenetico. Con l'arte vera si e' visto:
; a passo 2 i sette fotogrammi di volo giravano quasi TRE volte dentro un
; salto. I tre gruppi non sono un ciclo, sono una progressione - esteso in
; salita, raccolto all'apice, disteso in discesa - e vanno percorsi UNA volta
; sola, sincronizzati con l'arco. Lo scrive AvanzaSalto in bob_AnimDelay a
; ogni quadro, come fa AvanzaArmatura per le sue due meta'.
SALTO_DELAY_STACCO	EQU		3			; 3 fotogrammi: finisce al 39% della salita
SALTO_DELAY_VOLO	EQU		6			; 7 fotogrammi: coprono l'arco senza ripartire
SALTO_DELAY_ATTER	EQU		3			; 3 fotogrammi: l'atterraggio resta svelto
	IFLT	SALTO_DELAY_VOLO-SALTO_DELAY_STACCO
ERRORE_VOLO_PIU_SVELTO_DELLO_STACCO		EQU		1/0
	ENDC
; ---- IL LANCIO: otto fotogrammi, poi tiene l'ultimo fino al cooldown ----
; TRE PASSI, UNO PER FASE, come il salto e per lo stesso motivo: con un passo
; solo o la carica e' frettolosa o il finale e' interminabile. I fotogrammi
; vengono dalle fasi del diagramma biomeccanico e si raggruppano cosi':
;   0..3   carica   wind-up, early cocking, late cocking, massima rotazione
;   4..5   scatto   accelerazione e rilascio, il tratto breve e brutale
;   6..7   finale   decelerazione e follow through, il peso che si ferma
; PERCHE' NON BASTAVANO DUE QUADRI UGUALI PER TUTTI: non e' la fluidita' che
; mancava, e' il tempo. Fra un fotogramma e il successivo cambiano in media 109
; px di disegno, e fra accelerazione e rilascio 304 su ~450 accesi: a due quadri
; l'uno il gesto passa come un lampo. I fotogrammi del salto da cui viene l'arte
; sono momenti distanti, non intermedi, e aggiungerne altri non li avvicina -
; quello che li rende leggibili e' lasciarli in piedi piu' a lungo.
; Lo scrive AvanzaLancio in bob_AnimDelay a ogni quadro, come fa AvanzaSalto.
LANCIO_DA_SCATTO	EQU		4
LANCIO_DA_FINALE	EQU		6
LANCIO_DELAY_CARICA	EQU		3		; 4 fotogrammi: 12 quadri, il tiro si carica
LANCIO_DELAY_SCATTO	EQU		2		; 2 fotogrammi: 4 quadri, svelto ma non un lampo
LANCIO_DELAY_FINALE	EQU		3		; 2 fotogrammi: il peso si ferma, non si inchioda
; LA DURATA SI DERIVA, non si ricopia: la vuole la guardia del cooldown, che
; sta in fondo a questo file perche' qui BULLET_COOLDOWNC non esiste ancora.
; Conta anche il passo dell'ULTIMO fotogramma, che in realta' viene tenuto e non
; scorre: e' il margine che rende la guardia un po' larga invece che un po'
; stretta, ed era gia' cosi' quando il passo era uno solo.
LANCIO_QUADRI		EQU		LANCIO_DA_SCATTO*LANCIO_DELAY_CARICA+(LANCIO_DA_FINALE-LANCIO_DA_SCATTO)*LANCIO_DELAY_SCATTO+(OMINO_LANCIO_FRAMES-LANCIO_DA_FINALE)*LANCIO_DELAY_FINALE
	IFGT	LANCIO_DA_SCATTO-LANCIO_DA_FINALE
ERRORE_LANCIO_FASI_FUORI_ORDINE				EQU		1/0
	ENDC
	IFGE	LANCIO_DA_FINALE-OMINO_LANCIO_FRAMES
ERRORE_LANCIO_FINALE_OLTRE_I_FOTOGRAMMI		EQU		1/0
	ENDC
	IFLE	LANCIO_DELAY_SCATTO
ERRORE_LANCIO_DELAY_SCATTO_NULLO			EQU		1/0
	ENDC
	IFLT	LANCIO_DELAY_CARICA-LANCIO_DELAY_SCATTO
ERRORE_SCATTO_PIU_LENTO_DELLA_CARICA		EQU		1/0
	ENDC
; IL PASSO DEL LANCIO. Chi tira una pietra sposta il peso in avanti, e si vede:
; per questi fotogrammi il player avanza di LANCIO_PASSO px per quadro nel
; verso in cui guarda, anche senza che il giocatore prema niente. Lo fa il
; blocco in fondo a LeggiJoystick, lo stesso che inchioda il giro e
; l'atterraggio - li' mette la velocita' a zero, qui la mette a uno.
; DAL 2 AL 5, cioe' dalla fine della carica al rilascio: sono le quattro fasi in
; cui il peso passa davvero sulla gamba avanti. Con i tre passi di fase la
; finestra dura 2*LANCIO_DELAY_CARICA + 2*LANCIO_DELAY_SCATTO = 10 quadri, e a
; un px per quadro sono 10 px: due in piu' degli 8 di quando il passo era unico,
; perche' adesso la carica e' piu' lenta. Se mai desse fastidio, il posto dove
; sistemarlo e' qui, stringendo la finestra, non la' allungando il passo.
; GLI ULTIMI DUE NON AVANZANO, ed e' il punto: il 7 si TIENE fino alla fine del
; cooldown, e facendolo avanzare il player scivolerebbe per tutti i quadri che
; restano.
LANCIO_PASSO_DA		EQU		2
LANCIO_PASSO_A		EQU		5
LANCIO_PASSO		EQU		PASSO_LENTO
	IFGT	LANCIO_PASSO_DA-LANCIO_PASSO_A
ERRORE_LANCIO_PASSO_ALL_INDIETRO		EQU		1/0
	ENDC
	IFGE	LANCIO_PASSO_A-OMINO_LANCIO_FRAMES
ERRORE_LANCIO_PASSO_OLTRE_I_FOTOGRAMMI	EQU		1/0
	ENDC
; L'ARMATURA DIVIDE I SUOI OTTO FOTOGRAMMI IN DUE META': i primi sono
; l'armatura ferma che si tiene su, gli altri i propulsori che spingono. E'
; gratis in byte - un foglio solo invece di due - e costa meta' dei fotogrammi
; di volo, che per dei propulsori bastano: non e' un ciclo di camminata.
;
; **NON SI PUO' FARE COL WRAP AUTOMATICO**, e il motivo e' che `bob_Frames` fa
; DUE mestieri dentro DisegnaBOB: il passo di riga del foglio (fotogrammi per
; slot) e la maschera del wrap. Dargli 4 su un foglio largo 8 dimezzerebbe anche
; il passo e tutte le bande cadrebbero sbagliate; e il wrap `AND (frames-1)`
; riparte sempre da 0, quindi non sa ciclare 4..7. Percio' questa posa e'
; ANIM_ESTERNA e il fotogramma lo guida AvanzaArmatura, come il salto e il
; lancio. Ed e' anche il motivo per cui qui la potenza di 2 non serve piu': il
; giorno che i fotogrammi di volo tornano otto, 4+8 = 12 va benissimo.
ARMA_N_FERMO		EQU		4			; fotogrammi dell'armatura che sta su
ARMA_N_VOLO			EQU		4			; fotogrammi dei propulsori
ARMA_DA_VOLO		EQU		ARMA_N_FERMO	; DERIVATO: dove comincia la seconda meta'
	IFNE	OMINO_ARMA_FRAMES-(ARMA_N_FERMO+ARMA_N_VOLO)
ERRORE_ARMA_META_NON_TORNANO	EQU		1/0
	ENDC
; Due passi, uno per meta': con ANIM_ESTERNA il tempo e' nostro, quindi il
; fermo puo' respirare piu' piano di quanto spingano i propulsori. Con la posa
; a ciclo automatico sarebbero stati per forza lo stesso numero.
ARMA_DELAY_VOLO		EQU		3			; i propulsori, svelti
ARMA_DELAY_FERMO	EQU		8			; l'armatura che si tiene su, piu' calma
	IFLT	ARMA_DELAY_FERMO-ARMA_DELAY_VOLO
ERRORE_ARMA_FERMO_PIU_SVELTO_DEL_VOLO	EQU		1/0
	ENDC
; IL GIRO DELL'ARMATURA: OMINO_ARMAGIRO_FRAMES fotogrammi a ARMA_GIRO_DELAY
; quadri l'uno, e per tutta la loro durata l'armatura NON SI SPOSTA IN
; ORIZZONTALE - stessa scelta e stesso blocco di LeggiJoystick del giro
; dell'omino (Michele, 20 dicembre): se volasse mentre mostra ancora il
; profilo vecchio andrebbe all'indietro. Su e giu' restano liberi.
; DUE QUADRI come il giro dell'omino, e per lo stesso motivo: sono quadri in
; cui il comando orizzontale non risponde. Il giro intero sono 5*2 = 10
; quadri, il mezzo giro fra profilo e fronte 3*2 = 6. E' la manopola da
; toccare se l'armatura risultasse lenta a girarsi.
ARMA_GIRO_DELAY		EQU		2
	IFLE	ARMA_GIRO_DELAY
ERRORE_ARMA_GIRO_DELAY_NULLO		EQU		1/0
	ENDC
	IFGE	CORSA_DELAY-CAMM_DELAY
ERRORE_CORSA_NON_PIU_VELOCE_DEL_CAMMINO		EQU		1/0
	ENDC
; LA DIVISIONE DEI TREDICI FOTOGRAMMI DEL SALTO. Lo stacco scorre una volta in
; salita, il volo e' un ciclo che gira finche' si e' per aria, l'atterraggio
; scorre una volta al contatto e poi tiene l'ultimo fotogramma finche' la posa
; non viene lasciata. I due indici di partenza si DERIVANO dalle lunghezze: il
; giorno che si sposta un fotogramma da un gruppo all'altro si cambia un numero
; solo, non tre.
SALTO_N_STACCO		EQU		3
SALTO_N_VOLO		EQU		7
SALTO_N_ATTER		EQU		3
SALTO_DA_VOLO		EQU		SALTO_N_STACCO
SALTO_DA_ATTER		EQU		SALTO_N_STACCO+SALTO_N_VOLO
	IFNE	OMINO_SALTO_FRAMES-(SALTO_N_STACCO+SALTO_N_VOLO+SALTO_N_ATTER)
ERRORE_SALTO_GRUPPI_NON_TORNANO		EQU		1/0
	ENDC
; QUANTO DURA UN SALTO, derivato dalla fisica invece che cronometrato: la
; parabola sale e scende in 2*v0/g quadri. Con GRAVITA_88=80 e JUMP_VEL_88=-1920
; fa 48, e la simulazione intera ne conta 47: la formula e' per eccesso di un
; quadro, che e' il verso giusto per una guardia.
SALTO_QUADRI_ARCO	EQU		2*(-JUMP_VEL_88)/GRAVITA_88
; LA GUARDIA CHE LEGA L'ARTE ALLA FISICA. Stacco piu' volo devono coprire
; l'arco: se non lo coprono il volo RIPARTE da capo a mezz'aria, cioe' le gambe
; si riraccolgono in discesa. Oggi 3*3 + 7*6 = 51 contro 48. Se un giorno si
; ritocca la gravita' o la spinta del salto, questa si accorge che l'animazione
; non segue piu'.
	IFLT	(SALTO_N_STACCO*SALTO_DELAY_STACCO+SALTO_N_VOLO*SALTO_DELAY_VOLO)-SALTO_QUADRI_ARCO
ERRORE_VOLO_PIU_CORTO_DELL_ARCO		EQU		1/0
	ENDC

; ---- LA CADUTA HA UN FOGLIO SUO E DUE GRUPPI ----
; Fino al 13 dicembre chi cadeva da un bordo restava in posa IDLE rivolta allo
; schermo e toccava terra gia' in piedi. Il primo rimedio e' stato riusare il
; foglio del salto, e non reggeva: il volo del salto e' un BALZO - corpo
; raccolto, gambe piegate sotto - e per di piu' CICLA, quindi su una caduta
; lunga il corpo si riraggomitolava a mezz'aria. Adesso la caduta ha
; OminoCaduta.raw, che prende dalla stessa GIF solo le pose che scendono dritte
; e le tre dell'atterraggio.
;
; DUE GRUPPI E NESSUN CICLO, che e' la differenza con il salto: la discesa e'
; una posa sola e la si TIENE finche' si e' per aria - una caduta di cento
; pixel mostra sempre quella, che e' quello che fa un corpo che cade - e
; l'atterraggio scorre una volta e tiene l'ultimo.
CADUTA_N_VOLO		EQU		1			; scende dritto, e basta: un corpo che
									; cade non sbraccia, e le altre pose di volo
									; della GIF sono balzi
CADUTA_N_ATTER		EQU		3			; accovacciato, risale, in piedi
CADUTA_DA_ATTER		EQU		CADUTA_N_VOLO	; DERIVATO: dove comincia l'atterraggio
	IFNE	OMINO_CADUTA_FRAMES-(CADUTA_N_VOLO+CADUTA_N_ATTER)
ERRORE_CADUTA_GRUPPI_NON_TORNANO	EQU		1/0
	ENDC
; Un passo solo: i due gruppi sono corti e nessuno dei due deve inseguire un
; arco, al contrario del salto.
CADUTA_DELAY		EQU		3
	IFLE	CADUTA_DELAY
ERRORE_CADUTA_DELAY_NULLO		EQU		1/0
	ENDC
; SOTTO QUESTA VELOCITA' NON E' UNA CADUTA, E' UNO SCALINO. Senza la soglia,
; scendere da un gradino di due pixel farebbe scattare la posa del salto e poi i
; dodici quadri dell'atterraggio: l'omino si accovaccerebbe a ogni dislivello
; del terreno. La soglia si esprime in QUADRI di gravita' perche' quello e' il
; valore che la posa confronta, ma il numero che conta e' quanto si e' caduti
; quando scatta, e quello si DERIVA: g*n*(n+1)/2 ottavi di pixel.
; Con sei quadri sono 6 px, cioe' poco piu' di un terzo di tile. Se camminare
; sul terriccio dovesse diventare appiccicoso si alza questo numero e basta.
CADUTA_QUADRI_MIN	EQU		6
CADUTA_VY_MIN		EQU		GRAVITA_88*CADUTA_QUADRI_MIN
CADUTA_PX_MIN		EQU		GRAVITA_88*CADUTA_QUADRI_MIN*(CADUTA_QUADRI_MIN+1)/2/256
	IFGE	CADUTA_VY_MIN-MAX_FALL_88
ERRORE_SOGLIA_CADUTA_IRRAGGIUNGIBILE	EQU		1/0
	ENDC
; Una caduta di una TILE INTERA deve sempre animarsi: se la soglia la
; scavalcasse, scendere da una piattaforma non mostrerebbe l'atterraggio.
; Il 16 e' il lato della tile, che in questo sorgente e' scritto a numero
; dappertutto (ControllaBordi, IsTileBlocked, la camera): non c'e' una EQU da
; cui derivarlo e inventarne una qui vorrebbe dire darne un secondo nome.
	IFGE	CADUTA_PX_MIN-16
ERRORE_SOGLIA_CADUTA_OLTRE_UNA_TILE		EQU		1/0
	ENDC
; Terza posizione di bob_IsMoving: il fotogramma lo decide il proprietario
; del bob e DisegnaBOB non lo tocca. Vedi il blocco Animazione in DisegnaBOB.
ANIM_ESTERNA	EQU		-1
; Stessa idea per la BANDA dello sheet, e sta qui accanto apposta perche' e' lo
; stesso meccanismo letto cinque righe piu' in la' nella stessa routine.
; bob_Banda dice QUALE RIGA del foglio disegnare. Finche' vale questo valore la
; riga la detta bob_Direzione, cioe' l'ottante, ed e' il comportamento di
; sempre: nemici, pietra e falo' non lo cambieranno mai.
; SERVE PERCHE' I DUE CONCETTI NON SONO LO STESSO. bob_Direzione e' un fatto di
; GIOCO (dove guarda l'entita', 0=E ... 7=NE) e lo leggono l'AI e il
; combattimento; la banda e' un fatto di ARTE (quale riga ha il foglio in uso).
; Coincidono solo finche' ogni foglio ha otto bande in ordine di ottante. Un
; foglio a due bande destra/sinistra non ci sta: la maschera AND (bande-1) vale
; 1 e butta via il bit 2, quello che distingue E=0 da W=4.
BANDA_DA_DIREZIONE	EQU		-1

; ----- Bullet (proiettile sprite hardware) -----
; QUADRI DI COOLDOWN FRA DUE TIRI. Era 10, poi 18, e sale a 24 perche' il
; lancio ha preso i suoi tre passi di fase: LANCIO_QUADRI vale 22 e la guardia
; qui sotto vuole che ci stia dentro. Restano due quadri di respiro, come prima.
; Dove si ferma davvero: i primi sette fotogrammi consumano 19 quadri (3+3+3+3
; +2+2+3), l'ottavo comincia al 20 e viene TENUTO per i 5 che restano, perche'
; AvanzaLancio sull'ultimo non scorre piu'.
; NON SI DERIVA da LANCIO_QUADRI, ed e' la stessa scelta di RAMPA_QUADRI:
; quanto spesso si puo' tirare e' taratura di gioco, non geometria
; dell'animazione. Legarli vorrebbe dire che ritoccare la velocita' del disegno
; cambia il ritmo del combattimento.
BULLET_COOLDOWNC	EQU		24
; LA GUARDIA DEL LANCIO STA QUI E NON ACCANTO AI PASSI DI FASE, ed e' lo stesso
; motivo per cui il secondo tetto del salto sta accanto a CAM_STEP_Y: Devpac
; valuta una IFxx DOVE LA INCONTRA, in una passata sola, e piu' in su
; BULLET_COOLDOWNC non esiste ancora. Messa la', l'assemblatore si ferma con
; "expression must be constant" su una riga che sembra giusta.
; Il vincolo: i quadri di animazione del lancio non devono superare il
; cooldown, se no la sequenza viene tagliata a meta'. Non e' stretto - l'ultimo
; fotogramma si tiene comunque - ma oltre il cooldown la posa finisce prima di
; essere stata mostrata tutta.
	IFGT	LANCIO_QUADRI-BULLET_COOLDOWNC
ERRORE_LANCIO_PIU_LUNGO_DEL_COOLDOWN		EQU		1/0
	ENDC

; ----- PARABOLA DELLA PIETRA -----
; La pietra e' LANCIATA a 30 gradi, non sparata. Le velocita' sono in VIRGOLA
; FISSA 8.8 (256 = un pixel per quadro) perche' a 30 gradi servono 4,57 px/quadro
; in verticale contro 7,91 in orizzontale: coi soli interi 5 e 8 l'angolo
; diventerebbe 32 gradi e la gittata sbaglierebbe.
; I conti, per rifarli se cambia la gittata:
;   T = 2*vy/g          R = vx*T = 2*vx*vy/g          vy = vx*tan(30)
; TARATURA, il dettaglio che sballa i conti: la pietra NON parte da terra, parte
; dal CENTRO del player, quindi per toccare il suolo deve scendere anche i 16 px
; che la separano dai piedi. La formula da' la gittata da pari a pari e
; sottostima quella vera: i valori qui sotto sono tarati sul volo COMPLETO.
; FORMA: a 30 gradi l'apice sta a circa un settimo della gittata, qui 32 px su
; 256. E' un lancio TESO: allungare la gittata alza l'apice in proporzione ma
; non cambia la forma. Per una campana serve alzare l'ANGOLO.
PIETRA_RAGGIO		EQU		16*16		; 16 word = 256 px di gittata massima
PIETRA_GRAVITA		EQU		42			; 0,164 px/frame^2 in 8.8
PIETRA_VEL_X		EQU		1456		; 5,69 px/frame in 8.8
PIETRA_VEL_Y		EQU		841			; 3,29 px/frame in 8.8, verso l'ALTO
; verifica dell'angolo: vy/vx = 841/1456 = 0,5776 contro tan(30) = 0,5774,
; cioe' 30,01 gradi. Simulato con la stessa aritmetica intera del 68000:
; apice 32 px, suolo (16 px sotto il lancio) al frame 44 a 250 px, tetto della
; gittata piu' in la'. E' la tile a fermarla, come deve essere.
; RALLENTATA su richiesta: velocita' da 7,91 a 5,69 px/frame (0,72x) e gravita'
; abbassata in proporzione per tenere la stessa gittata di 16 word. Il volo
; passa da 32 a 44 frame, cioe' da 0,64 a 0,88 secondi. La FORMA dell'arco non
; cambia: a 30 gradi dipende solo dall'angolo, non dalla velocita'.

; GUARDIA: l'arco che sale e torna alla QUOTA DI PARTENZA deve gia' stare
; dentro la gittata. Se non ci sta, la pietra viene tagliata dal tetto mentre
; e' ancora in aria e sembra sparita per un difetto di disegno.
PIETRA_VOLO_FRAMES	EQU		(2*PIETRA_VEL_Y)/PIETRA_GRAVITA		; frame per tornare a quota
PIETRA_GITTATA		EQU		(PIETRA_VEL_X*PIETRA_VOLO_FRAMES)/256	; px percorsi
	IFGT	PIETRA_GITTATA-PIETRA_RAGGIO
GUARDIA_PIETRA_GITTATA	EQU	1/0
	ENDC
BULLET_DAMAGE		EQU		2			; danno inflitto al nemico
; Distanza massima fra il CENTRO del proiettile e quello del nemico perche' il
; colpo conti. Prima era il letterale 10 ripetuto due volte dentro il ciclo di
; collisione, e i centri erano cablati a +8, cioe' il centro di un bob 16x16:
; ora i centri vengono da bob_Larghezza/bob_Altezza e questa e' l'unica
; manopola. NB: il centro del nemico si e' spostato da +8 a +16 (il suo centro
; VERO a 32x32), quindi la zona utile del colpo e' cambiata: se il tiro
; sembra troppo facile o troppo severo, e' questo il numero da toccare.
BULLET_HIT_DIST		EQU		10			; px fra i centri perche' il colpo conti

; PROVA: a 1 la pietra e' sempre accesa e inchiodata a meta' schermo,
; ignorando lo stato reale del proiettile. Serve a validare il percorso
; di DISEGNO (blit, maschera, rettangolo sporco, restore) separatamente dalla
; traiettoria: se la pietra si vede, il difetto e' nella logica; se non si
; vede, e' nel disegno. Validata cosi' il 19 agosto 2026.
BULLET_DEBUG		EQU		0

; Posizione fissa della prova con BULLET_DEBUG (coordinate SCHERMO).
BULLET_DEBUG_X		EQU		160
BULLET_DEBUG_Y		EQU		80

; ===================== IL LASER DELL'ARMATURA =====================
; Le scelte sono di Michele (29 dicembre 2026): con l'armatura il pulsante del
; joystick o la barra spaziatrice sparano un laser; prima un paio di
; fotogrammi di carica sulla punta della mano, poi il raggio, animato, solo a
; destra o a sinistra (l'ultimo verso orizzontale, come la pietra); un colpo
; per pressione, e uno solo alla volta. Lo fa Laser.i.
; LA CARICA: LASER_N_CARICA fotogrammi a LASER_DELAY_CARICA quadri l'uno,
; cioe' 6 quadri fra il tasto e il raggio. Durante la carica il colpo resta
; sulla mano e segue l'armatura; il verso e' quello del momento del tasto.
LASER_N_CARICA		EQU		2
LASER_DELAY_CARICA	EQU		3
LASER_DELAY_RAGGIO	EQU		2			; i fotogrammi del raggio, che cicla
; IL VOLO: LASER_PASSO px per quadro, dritto. SOTTO I 16 e non per gusto: la
; fine del volo si decide sondando UNA tile sotto il centro del colpo a ogni
; quadro, e con un passo da 16 in su il colpo potrebbe scavalcare un muro largo
; una tile senza mai averci il centro dentro. La gittata e' la stessa della
; pietra, 16 tile.
LASER_PASSO			EQU		8
LASER_GITTATA		EQU		16*16		; px
LASER_DANNO			EQU		2			; come la pietra; e' una manopola sua
; I quadri prima di poter sparare di nuovo, contati dal tasto. Il colpo e' uno
; alla volta comunque: questa attesa conta solo quando il raggio prende
; qualcosa subito.
LASER_ATTESA		EQU		12
; LA BOCCA: il punto da cui esce il colpo, nella cella dell'armatura RIVOLTA A
; DESTRA. Di profilo e' un pixel oltre la punta della mano, di fronte cade
; sulla mano destra; a sinistra si specchia con OMINO_W, perche' l'asse
; dell'armatura e' OMINO_W-1. Sono numeri dell'ARTE: tools/laser.py li
; controlla sui fotogrammi C64 e si ferma se la mano non e' li'.
LASER_BOCCA_X		EQU		25
LASER_BOCCA_Y		EQU		21
; Gli spostamenti del colpo rispetto all'angolo dell'armatura, DERIVATI: il
; centro del colpo sulla bocca, e lo specchio per il verso sinistro.
LASER_DX_DESTRA		EQU		LASER_BOCCA_X-LASER_W/2
LASER_DX_SINISTRA	EQU		OMINO_W-LASER_W-LASER_DX_DESTRA
LASER_DY			EQU		LASER_BOCCA_Y-LASER_H/2
; LA FINESTRA D'IMPATTO: il raggio prende un nemico quando la sua parte
; VISIBILE ne tocca il riquadro. Non e' quella della pietra (BULLET_HIT_DIST,
; 10 px fra i centri) e non per gusto: in piedi sullo stesso pavimento il
; centro del raggio sta 11 px sopra quello di un nemico alto due tile, e con la
; soglia della pietra il colpo gli passerebbe sopra la testa. ColpisciNemici
; misura la distanza fra i CENTRI, quindi la soglia e' la somma delle due
; meta': il riquadro del nemico e, del raggio, tutta la cella in larghezza e
; LASER_SPESSORE righe a meta' altezza. Questi due sono numeri dell'ARTE, e
; tools/laser.py li controlla sui fotogrammi.
LASER_SPESSORE		EQU		6
LASER_COLPO_DX		EQU		(NEMICO_COLL_W+LASER_W)/2
LASER_COLPO_DY		EQU		(NEMICO_COLL_H+LASER_SPESSORE)/2
	IFLE	LASER_N_CARICA
ERRORE_LASER_SENZA_CARICA			EQU		1/0
	ENDC
	IFGE	LASER_N_CARICA-LASER_FRAMES
ERRORE_LASER_SENZA_RAGGIO			EQU		1/0
	ENDC
	IFLE	LASER_DELAY_CARICA
ERRORE_LASER_DELAY_CARICA_NULLO		EQU		1/0
	ENDC
	IFLE	LASER_DELAY_RAGGIO
ERRORE_LASER_DELAY_RAGGIO_NULLO		EQU		1/0
	ENDC
	IFGE	LASER_PASSO-16
ERRORE_LASER_SCAVALCA_LE_TILE		EQU		1/0
	ENDC
	IFLT	LASER_GITTATA-LASER_PASSO
ERRORE_LASER_GITTATA_SOTTO_UN_PASSO	EQU		1/0
	ENDC
	IFLE	LASER_COLPO_DX*2-LASER_PASSO
ERRORE_LASER_SCAVALCA_I_NEMICI		EQU		1/0
	ENDC

; ----- Illuminazione (EHB) -----
TILE_LUCE			EQU		50			; numero tile = sorgente di luce
RAGGIO_LUCE			EQU		64			; raggio in pixel della luce (vedi TILE_LUCE)

; ----- Tile SEGNAPOSTO: marcano un punto, non disegnano niente -----
; Lo slot nel foglio resta VUOTO apposta, cosi' nel gioco non si vede niente:
; a leggerle e' il codice, non il display. Vanno da 64 in su perche' da 43 a 63
; TileFlags le dichiara tutte bloccate, e un segnaposto si calpesta.
; Chi ne aggiunge una allunghi TileFlags e la metta qui: tools/mappa.py legge
; OGNI EQU TILE_*, quindi da quel momento si puo' scrivere per nome nella
; mappa (nel .txt "VIA" e "TILE_VIA" valgono tutti e due 64).
TILE_VIA			EQU		64			; dove parte il player (vedi TrovaPartenza)

; Maschera statica del disco di luce per il blit del cerchio (vedi
; BuildLightMask / DisegnaCerchioLuceBlitter). Larga 8 word (128px) + 1 word
; di "spillover" per lo shift orizzontale = 9 word. Alta 128 righe (dy -64..63).
; Bit=1 dentro il cerchio. Costruita una volta al boot riusando LightHalfWidthTable.
LIGHT_MASK_W		EQU		9			; word per riga (8 disco + 1 per lo shift)
LIGHT_MASK_H		EQU		128			; righe
LIGHT_MASK_BANDA	EQU		LIGHT_MASK_W*2	; 18 byte per riga

; Limiti del buffer darkplane, che in Path B e' grande come la mappa e non
; come lo schermo. Stanno QUI e non fra le EQU dello sfondo perche'
; DARK_MAX_WORDX ha bisogno di LIGHT_MASK_W (due righe sopra) e DARK_MAX_ROWS
; di SFONDO_HEIGHT: Devpac non accetta riferimenti in avanti in una EQU.
; Limiti del buffer darkplane, che in Path B e' grande come la mappa e
; non come lo schermo. Erano 11 e 256 scritti a mano.
; I limiti sono relativi a CurrentDarkDraw, che punta gia' oltre la guardia
; (PathBDarkPlane + DELTA_MAPPAVERA + BG_ORIGIN_OFS): la riga utile e' quindi
; lunga AUX_PITCH-DELTA_MAPPAVERA-BG_ORIGIN_X byte, non AUX_PITCH.
; Ultima word in cui la maschera (LIGHT_MASK_W word) ci sta per intero.
; Prima era calcolata su AUX_PITCH intero e ignorava la guardia: con la
; sorgente di luce all'estremo destro il blit sarebbe finito 6 byte dentro
; la riga successiva. Nella mappa attuale il caso non si presenta.
DARK_ROW_BYTES		EQU		AUX_PITCH-DELTA_MAPPAVERA-BG_ORIGIN_X
DARK_MAX_WORDX		EQU		(DARK_ROW_BYTES/2)-LIGHT_MASK_W
DARK_MAX_X			EQU		DARK_ROW_BYTES*8-1
DARK_MAX_ROWS		EQU		SFONDO_HEIGHT

; DARK_PAD_ROWS e DARK_ROWS stavano qui: righe di padding sotto le 256 visibili
; del dark plane, contro l'over-fetch in fondo. Servivano solo a dimensionare
; PathBVuoto, che non c'e' piu'. Il darkplane vero e' alto SFONDO_HEIGHT (368
; righe) come i piani del mondo, quindi quel margine ce l'ha gia'.

; Righe di "padding" tra un piano e l'altro di BPSFONDO. Con FMODE=3 (fetch
; AGA a 64 bit) il prefetch in fondo allo schermo legge righe oltre 255 di
; ciascun piano. Con i 5 piani contigui (passo = 40*256), il piano N pesca
; nei dati del piano N+1 -> mosaico "a trattini" sull'ultima riga, visibile
; solo dove la luce notturna lo illumina (assente in OCS perche' senza
; FMODE non c'e' prefetch). Distanziando i piani con BG_PAD_ROWS righe
; blank (mai scritte da CopiaVideo/BOB, restano a 0 = colore 0 del bordo),
; il prefetch legge righe nere consistenti invece dei dati del piano dopo.
; 16 righe coprono anche eventuali BOB sul fondo che debordano oltre 255.
BG_PAD_ROWS			EQU		16
BG_PLANE_BANDA		EQU		BPSF_PITCH*(256+BG_PAD_ROWS)	; 13056 byte = passo di piano BPSFONDO (pitch 48)

; Passo di piano dei buffer PARALLASSE (piani 7-8). NON e' BG_PLANE_BANDA:
; quelli usano AUX_PITCH, che in Path A vale BPSF_PITCH (48) ma in Path B
; vale SFONDO_PITCH (64). Con BG_PLANE_BANDA il copper puntava il piano 8
; a +13056 mentre il blitter lo scriveva a +17408: 4352 byte = 68 righe di
; disallineamento, e il secondo piano mostrava una copia sfasata del primo.
; Allocazione, scrittura e copper devono usare TUTTI questa costante.
; PAR_PLANE_BANDA (la banda fra i due piani della parallasse) e' sparita col
; suo unico cliente, i buffer PARALLASSE_A/B.

; Numero di righe in fondo allo schermo da NON disegnare (border invisibile).
; STORIA: era un cerotto (=12) contro lo sfarfallio AGA sulle ultime ~12
; scanline. Causa vera individuata: il fill del dark plane su CPU (~2.5ms di
; MOVE.L) ritardava i blit dei BOB, che finivano mentre il pennello era gia'
; sul fondo schermo -> contesa DMA blitter/bitplane -> sfarfallio. Spostato il
; fill sul blitter (vedi UpdateDarkPlane STEP 1), tutto finisce ~2ms prima e
; la contesa sparisce. Quindi ora dovrebbe bastare 0 (schermo pieno 256 righe).
; >>> Se reimpostando 0 lo sfarfallio NON torna, lascialo a 0 (recuperi 12px).
; >>> Se dovesse tornare un filo, alza al minimo che lo elimina (prova 4, 8...).
; Muove insieme: BLTSIZE in CopiaVideo, cull cerchio in DisegnaCerchioLuce,
; DIWSTOP nella copperlist di gioco, e l'altezza di SFONDOGRANDE.
; >>> L'EQU e' DEFINITA IN TESTA AL FILE (blocco "ALTEZZA DI SFONDOGRANDE"),
; >>> perche' BUFFER_ROWS/SFONDO_HEIGHT/SFONDO_PLANE_SIZE derivano da lei e
; >>> vanno risolte prima. Qui resta solo la documentazione del perche'.

; FALO' - striscia 512x16 a 2 piani, da grafica/falo_16x16_3col.raw
; L'arte e' 16 frame di 16x16, ma nella striscia ogni frame occupa 32 px:
; i 16 di destra sono vuoti. Il .raw e' la conversione DIRETTA del PNG
; (verificata pixel per pixel), quindi ha il layout dell'immagine e non
; quello dello sprite:
;   - i piani sono SEPARATI: prima tutto il piano 0, poi tutto il piano 1
;   - una riga e' larga quanto la STRISCIA (64 byte), non quanto un frame
; Lo sprite hardware vuole l'opposto: per ogni riga una word di piano 0 e
; una di piano 1, di seguito. La conversione la fa BuildFaloSheet al boot,
; cosi' la fonte di verita' resta il file che esce dal tuo editor: ridisegni
; il PNG, riesporti il .raw, e non c'e' nessun passo intermedio da ricordare.
FALO_FRAMES			EQU		16
FALO_W				EQU		16			; pixel davvero usati per frame
FALO_H				EQU		16
FALO_PIANI			EQU		2

; La cella di un frame nella striscia NON e' un numero a parte: e' lo slot che
; DisegnaBOB si aspetta. Per un'arte da 16 px lo slot e' 2 word, cioe' 32 px:
; 16 di arte e 16 di stacco, che e' dove si spalma lo shift orizzontale. Il
; PNG e' esportato cosi', e derivandolo qui il pitch della striscia e quello
; che DisegnaBOB calcola a runtime non possono piu' divergere. Prima erano due
; strade separate con una guardia in mezzo.
FALO_BLITW			EQU		FALO_W/16+1		; word per riga che il blit legge
FALO_SLOT			EQU		FALO_BLITW*2	; byte di uno slot (arte + stacco)
FALO_CELL_W			EQU		FALO_SLOT*8		; passo orizzontale di un frame (px)
FALO_STRIP_W		EQU		FALO_CELL_W*FALO_FRAMES
FALO_ROWB			EQU		FALO_STRIP_W/8	; byte per riga PER PIANO
FALO_PLANE_SZ		EQU		FALO_ROWB*FALO_H	; distanza fra piano 0 e piano 1
FALO_CELL_B			EQU		FALO_CELL_W/8	; byte di un frame dentro una riga

; Due vincoli del codice, non del formato, quindi non c'e' niente da derivare:
; BuildFaloSheet copia UNA word per riga e per piano, quindi l'arte deve essere
; larga 16 px; e DisegnaBOB fa il wrap del fotogramma con un AND, quindi
; FALO_FRAMES deve essere una potenza di due. Se cambi l'arte, cambia anche il
; codice che la legge.

; ---- I colori: tre voci di palette prese fra quelle LIBERE ----
; Misurato sull'arte a 5 piani che esiste (Tiles, Omino32, Nemico32, Pietra):
; gli indici 9-15, 21-23, 26 e 28-31 non compaiono in NESSUN pixel. Il falo'
; si prende 13, 14, 15, che erano tre viola mai usati.
; La scelta di 12 come base non e' estetica, e' quello che rende la
; conversione quasi gratis: l'indice vale 12+v, cioe' in binario %011vv, e
; quindi il piano 0 e il piano 1 dello sheet sono COPIE dei due piani
; dell'arte, i piani 2 e 3 sono la sagoma (piano0 OR piano1) e il piano 4 e'
; sempre spento. Nessuna mappa di colori da percorrere pixel per pixel.
FALO_PAL_BASE		EQU		12
; Colori a 24 bit, uguali a quelli del PNG. La palette del gioco e' scritta
; in due blocchi copper (nibble alti e bassi): le due word si derivano da qui,
; cosi' il colore compare UNA volta sola nel sorgente.
FALO_C1_RGB			EQU		$fff7c2		; nucleo chiaro   -> indice 13
FALO_C2_RGB			EQU		$ffb347		; mezzatinta      -> indice 14
FALO_C3_RGB			EQU		$b23a1a		; bordo scuro     -> indice 15
; nibble alti e bassi, derivati: il colore non va ricopiato a mano in due posti
FALO_C1_HI	EQU	((((FALO_C1_RGB>>20)&15)<<8)|(((FALO_C1_RGB>>12)&15)<<4)|((FALO_C1_RGB>>4)&15))
FALO_C1_LO	EQU	((((FALO_C1_RGB>>16)&15)<<8)|(((FALO_C1_RGB>>8)&15)<<4)|(FALO_C1_RGB&15))
FALO_C2_HI	EQU	((((FALO_C2_RGB>>20)&15)<<8)|(((FALO_C2_RGB>>12)&15)<<4)|((FALO_C2_RGB>>4)&15))
FALO_C2_LO	EQU	((((FALO_C2_RGB>>16)&15)<<8)|(((FALO_C2_RGB>>8)&15)<<4)|(FALO_C2_RGB&15))
FALO_C3_HI	EQU	((((FALO_C3_RGB>>20)&15)<<8)|(((FALO_C3_RGB>>12)&15)<<4)|((FALO_C3_RGB>>4)&15))
FALO_C3_LO	EQU	((((FALO_C3_RGB>>16)&15)<<8)|(((FALO_C3_RGB>>8)&15)<<4)|(FALO_C3_RGB&15))

; I COLORI DEL LASER: le tinte del falo' piu' la luce rossa dell'armatura,
; cioe' voci di palette che ci sono gia' (13, 14, 15 e 30). Derivate e non
; ricopiate: sono gli STESSI registri colore, quindi cambiando il falo'
; cambia anche il laser, e qui lo si legge. tools/laser.py non conosce gli
; indici: li ritrova cercando questi colori nella palette del gioco.
LASER_C1_RGB		EQU		FALO_C3_RGB		; bordo scuro
LASER_C2_RGB		EQU		ARMA_ROSSA_RGB	; bordo
LASER_C3_RGB		EQU		FALO_C2_RGB		; mezzatinta
LASER_C4_RGB		EQU		FALO_C1_RGB		; nucleo

; ORDINE DEI FRAME: nel file il frame 1 e' la fiamma piena e il 16 la brace.
; L'animazione li percorre quindi A RITROSO: parte dalla brace e sale, che e'
; l'accensione, poi cicla sui frame di regime. I numeri qui sono quelli
; dell'arte (1..FALO_FRAMES), non gli indici interni.
FALO_INTRO_PRIMO	EQU		16			; da dove parte l'accensione
FALO_LOOP_PRIMO		EQU		10			; da dove riparte il ciclo, per sempre
; Entrambi vanno tenuti in 1..FALO_FRAMES: sono numeri dell'arte.
; indici interni, 0-based
FALO_INTRO_IDX		EQU		FALO_INTRO_PRIMO-1
FALO_LOOP_IDX		EQU		FALO_LOOP_PRIMO-1

; La POSIZIONE del falo' non e' una EQU: viene dalla mappa. La mette TrovaFalo
; cercando TILE_LUCE, che e' la stessa tile su cui PathBBuildDark accende il
; cerchio di luce. Prima erano due cose scollegate - la luce dalla mappa, il
; fuoco da due numeri cablati - e bastava spostare la tile per vedere il
; cerchio da una parte e il falo' dall'altra.

FaloAnimSpeed		EQU		5			; ogni N frame avanza animazione
ENEMY_COUNT			EQU		4			; numero massimo di nemici
; Quanti bob percorre il ciclo di disegno: i nemici, il player, la pietra.
; Vive qui e non nella SECTION Entities perche' le EQU vanno definite prima
; dell'uso, e DisegnaBOBs sta molto piu' su nel file.
; Dal 20 dicembre 2026 c'e' anche l'ARMATURA POSATA, che e' un bob suo: costa
; dieci blit per quadro quando e' in vista (cinque di disegno, cinque di
; restore) e zero quando e' indossata o fuori camera, perche' allora e'
; spenta o la scarta il cull. PATHB_DIRTY_MAX ne discende e cresce da solo.
; Dal 29 dicembre anche il LASER dell'armatura: dieci blit per quadro solo
; mentre il colpo esiste, zero quando e' spento.
BOB_TOTALI			EQU		ENEMY_COUNT+5	; nemici + player + pietra + falo' + armatura posata + laser

; ===================== L'ARMATURA =====================
; DOVE STA ALL'INIZIO DEL GIOCO: sul piedistallo di mappa3, le tile 95/96 alle
; colonne 4-5 righe 15-16. La cella 2x3 tile ha l'angolo alto-sinistro in
; (4,12) e poggia sul piedistallo. In (5,12), la prima coordinata data, la
; meta' destra finiva nel pilastro delle colonne 6-7.
; L'INDICE DELLA MAPPA E' UN NUMERO, e il nome sta solo qui nel commento:
; tools/mappe.py assegna gli indici nell'ordine di risorse/mappe.txt, e
; l'assemblatore non sa leggere un nome. Chi riordina quel file deve guardare
; qui. tools/armatura.py stampa il nome del blocco che questo numero indica e
; controlla sulla mappa vera che la cella sia libera e abbia il pavimento
; sotto: l'assemblatore non lo puo' sapere.
ARMA_PARTENZA_MAPPA		EQU		2			; mappa3
ARMA_PARTENZA_COL		EQU		4
ARMA_PARTENZA_RIGA		EQU		12
ARMA_PARTENZA_X			EQU		ARMA_PARTENZA_COL*16	; DERIVATE: la cella si
ARMA_PARTENZA_Y			EQU		ARMA_PARTENZA_RIGA*16	; misura a tile
; La cella deve stare tutta dentro la mappa: sono gli stessi limiti del player,
; perche' quando la si prende il player ne prende la X/Y.
	IFGT	ARMA_PARTENZA_X-PLAYER_MAX_X
ERRORE_ARMA_PARTENZA_FUORI_A_DESTRA	EQU		1/0
	ENDC
	IFGT	ARMA_PARTENZA_Y-PLAYER_MAX_Y
ERRORE_ARMA_PARTENZA_FUORI_IN_BASSO	EQU		1/0
	ENDC

; ArmaMappa vale questo quando l'armatura la indossa il player: non sta in
; nessuna mappa. Negativo apposta, cosi' non coincide mai con un indice.
ARMA_INDOSSATA			EQU		-1

; LA PRESA: quanto il player deve stare sopra l'armatura perche' GIU' la
; prenda. Sono distanze fra gli angoli delle due celle, che hanno la stessa
; misura. Sul piedistallo il player ha la Y dell'armatura esatta, quindi la
; tolleranza in Y serve solo ad assorbire un appoggio a mezzo pixel; quella in
; X decide quanto ci si deve centrare.
ARMA_PRESA_DX			EQU		12
ARMA_PRESA_DY			EQU		8

; LA DIREZIONE APPENA PRESA: SUD, cioe' di fronte, come quella posata, cosi'
; accendendosi l'armatura non si gira di colpo. E' un indice di
; DirectionDeltas (Variabili.i), e la banda che gli corrisponde nel foglio la
; disegna tools/armatura.py leggendo la stessa tabella: lo script si ferma se
; la riga di questo indice ha una dx diversa da zero, cioe' se non e' una
; vista di fronte.
ARMA_DIREZIONE_PRESA	EQU		2

; PT Player: modalita' standard (VBLANK_MUSIC=0, default).
; Timer A gestisce il tick musicale automaticamente via interrupt CIA-B.
; Timer B gestisce il DMA delay automaticamente.
; Gli SFX funzionano sempre, anche a musica spenta.

; ----- Sound effects (PT Player _mt_playfx) -----
; sfx_per: period Paula. Valori indicativi:
;   124  -> ~28.8 kHz (sample HQ)
;   214  -> ~16.6 kHz
;   280  -> ~12.7 kHz (default tutti gli SFX qui)
;   428  -> ~8.3  kHz (C-3 PT standard)
; sfx_vol: 0..64 (64 = max). Indipendente dal master volume musica.
; sfx_cha: -1 = scelta automatica del canale meno usato.
; sfx_pri: 1..127. Priorita' piu' alta vince se il canale e' occupato.
SFX_PER_DEFAULT			EQU		280
SFX_VOL_DEFAULT			EQU		64
SFX_PRI_SPARO			EQU		64
SFX_PRI_PASSO			EQU		40			; il piu' basso: un passo non deve mai
	; rubare il canale a un colpo
SFX_PRI_HITENEMY		EQU		90
SFX_PRI_HITPLAYER		EQU		100
SFX_PRI_DEATH			EQU		110

; Period per i tre suoni veri (gli altri due sono ancora segnaposto da 16 byte).
; SE IL SUONO ESCE ACUTO O GRAVE, il numero da toccare e' questo: dipende dalla
; frequenza a cui hai esportato il .raw, non dal file.
;   period = 3546895 / frequenza     (clock PAL)
;    8000 Hz -> 443     16000 Hz -> 222
;   11025 Hz -> 322     22050 Hz -> 161
;   12500 Hz -> 284     28000 Hz -> 127
SFX_PER_PASSO			EQU		SFX_PER_DEFAULT
SFX_PER_NEMICO_COLPITO	EQU		SFX_PER_DEFAULT
SFX_PER_NEMICO_MORTO	EQU		SFX_PER_DEFAULT

; Frame fra un passo e il successivo mentre il player cammina. A 50 fps 12
; frame sono circa un quarto di secondo, cioe' un'andatura di camminata.
; passo.raw dura circa 8 frame al period corrente, quindi non si accavalla.
PASSO_INTERVALLO		EQU		12
