; Collisioni.i - Centro camera, collisioni con tile e BOB
; Incluso da Gioco.s: contiene solo codice/dati, la SECTION la dichiara Gioco.s.


* RettangoloScrollNelCentro
*   Decide se la camera deve scrollare in questo frame.
*   Regola: la camera scrolla solo se il player e' al centro dello schermo
*           (bob_X==CENTER_X per X, bob_Y==CENTER_Y per Y, indipendenti).
*   Se il player NON e' al centro su un asse, ScrllX/Y di quell'asse
*   viene azzerato -> camera ferma su quell'asse fino a che il player
*   non torna al centro.
*   Nota: bob_X/Y devono essere stati calcolati prima (AggiornaPlayerScreenPos),
*         altrimenti usiamo la posizione del frame precedente, che e' OK
*         perche' la transizione e' incrementale (1 pixel per frame).
; Centro dello SCHERMO per il BOB, derivato invece che cablato: dipende dalla
; finestra visibile e dalla dimensione del BOB, ed entrambe sono cambiate.
; CENTER_X restava giusto per caso (144 = (320-32)/2), CENTER_Y no: 120 era
; (256-16)/2, cioe' tarato su uno schermo alto 256 righe e un BOB 16x16.
; Con BG_VIS_ROWS=176 e un player di 32 px il valore era 72: erano 48 px di
; errore sul punto in cui la camera decide di seguire il player.
; CENTRANO IL BOX DEL PLAYER, quindi seguono OMINO_W/OMINO_H e non una
; taglia generica: col player alto 48 px CENTER_Y scende da 72 a 64, cioe' la
; camera lo tiene 8 px piu' in alto sullo schermo. Non e' un effetto
; collaterale da correggere: e' il centro del CORPO che resta al centro, e il
; corpo e' cresciuto verso l'alto.
CENTER_X        EQU     (VIS_COLS*16-OMINO_W)/2   ; = 144
CENTER_Y        EQU     (BG_VIS_ROWS-OMINO_H)/2   ; = 64 (era 72 col player di 32)

RettangoloScrollNelCentro:
	MOVEM.L	D0/A0,-(SP)
	LEA		Player,A0

	; Asse X: la camera scrolla se il player sta nella FINESTRA attorno a
	; CENTER_X. Era un'uguaglianza esatta, e andava bene finche' il passo era
	; 1, perche' con passo 1 il player passa su CENTER_X per forza. Dal 6
	; dicembre 2026 il passo e' 1 o 2 e l'uguaglianza non basta piu': il perche'
	; sta accanto a CAM_FINESTRA_X in CostGioco.i, col conto della parita'.
	; L'ASSE Y QUI SOTTO NON HA LA STESSA CURA E NON GLI SERVE: in platform
	; ScrllY lo riscrive CalcolaInseguimentoCameraY DOPO questa routine, e
	; quello ha la sua tolleranza (CAM_DEADZONE_Y) piu' il passo da 1 px per
	; riallinearsi. L'uguaglianza su Y conta solo in 8 direzioni, dove il passo
	; verticale e' 1. Non copiare qui la finestra "per simmetria".
	MOVE.W	bob_X(A0),D0
	SUB.W	#CENTER_X,D0
	BPL.S	.x_dist
	NEG.W	D0						; D0 = |bob_X - CENTER_X|
.x_dist:
	CMP.W	#CAM_FINESTRA_X,D0
	BLT.S	.x_centered
	CLR.W	ScrllX
.x_centered:

	; Asse Y: se bob_Y != CENTER_Y, azzera ScrllY
	MOVE.W	bob_Y(A0),D0
	CMP.W	#CENTER_Y,D0
	BEQ.S	.y_centered
	CLR.W	ScrllY
.y_centered:

	MOVEM.L	(SP)+,D0/A0
	RTS

* IsTileBlocked
*   Controlla se la tile a (worldX, worldY) e' bloccata.
*   Input:  D0 = worldX (pixel)
*           D1 = worldY (pixel)
*   Output: D2.b = la TileFlags del foglio in uso (0 = libera, !=0 = bloccata)
*           Z flag aggiornato (BEQ = libera, BNE = bloccata)
*   Modifica: D0, D1, D2
*   Tile fuori dai bounds della mappa sono considerate bloccate.
IsTileBlocked:
	; Se worldX o worldY < 0 -> bloccato (fuori mappa)
	TST.W	D0
	BMI.S	.blocked
	TST.W	D1
	BMI.S	.blocked

	; tileX = worldX / 16, tileY = worldY / 16
	LSR.W	#4,D0					; D0 = tileX
	LSR.W	#4,D1					; D1 = tileY

	; Bounds check su mappa
	CMP.W	#MAPPA_COLS,D0
	BGE.S	.blocked
	CMP.W	#MAPPA_ROWS,D1
	BGE.S	.blocked

	; Calcolo offset nella mappa: (tileY * MAPPA_COLS + tileX) * 2  (word)
	MULU.W	#MAPPA_COLS,D1
	ADD.W	D0,D1
	ADD.W	D1,D1					; *2 perche' dc.w (word per ogni tile)

	; Recupero il numero di tile
	MOVEA.L	MappaPtr,A1			; la mappa viva
	MOVE.W	(A1,D1.W),D2			; D2 = numero della tile

	; Lookup nella TileFlags DEL FOGLIO IN USO (indicizzata come byte).
	; Non e' piu' una LEA su un'etichetta fissa: con piu' fogli la tabella
	; dipende dal blocco, e il puntatore lo tiene in pari ImpostaBlocco, che
	; e' l'unico posto che cambia blocco. Stessa lunghezza della LEA.
	MOVEA.L	FlagsPtr,A1
	MOVE.B	(A1,D2.W),D2			; D2.b = flag (0 = libera)
	; Z aggiornato dal MOVE
	RTS

.blocked:
	MOVEQ	#TF_BLOCK,D2			; non zero
	RTS

* IsBoxBlocked
*   Il box (BOB_COLL_W x BOB_COLL_H) a (worldX, worldY) tocca tile bloccate?
*   Input:  D0 = worldX (bordo sinistro), D1 = worldY (bordo alto)
*   Output: Z flag (BEQ = libero, BNE = collide), D0/D1 preservati
*   NON bastano i 4 angoli: su un box piu' largo di una tile due angoli
*   opposti possono essere liberi mentre la tile IN MEZZO e' un muro, e il
*   BOB ci passa attraverso. Qui si sonda una griglia a passo 16 px (la
*   dimensione della tile) piu' sempre il bordo opposto, cosi' nessuna
*   colonna o riga di tile toccata dal box puo' sfuggire.
*   A 16x16 degenera nei soliti 4 angoli: stesso costo di prima.
*   NIENTE COMPENSAZIONE: il BOB e' disegnato alla SUA posizione mondo (X,Y),
*   cioe' sulle stesse tile che qui vengono controllate.
*   **A2 = IL BOB CHE SI STA MUOVENDO**, e il box si legge da li'.
*   Fino al 15 novembre 2026 la taglia era una EQU globale: andava bene finche'
*   tutti i bob erano uguali. Per una mezza giornata sono state due EQU e due
*   porte d'ingresso, una per il player e una per il nemico; adesso e' una
*   porta sola e la taglia e' STATO DELL'ENTITA' (bob_CollW/bob_CollH). Il
*   giorno che un terzo bob collide non c'e' una terza porta da scrivere, e non
*   c'e' nessun punto in cui si possa nominare la taglia sbagliata.
*   A2 NON PUO' ESSERE ZERO: prima lo era, per dire "non escludere nessuno" a
*   IsOverlapEnemies. Adesso dice CHI si muove, e chi si muove esiste sempre -
*   l'esclusione di se stesso ne discende invece di essere un caso a parte.
IsBoxBlocked:
	MOVE.W	D3,-(SP)				; D3 e' ingresso del ciclo: salvo quello di chi chiama
	MOVE.W	bob_CollW(A2),D2
	MOVE.W	bob_CollH(A2),D3
	BSR.S	IsBoxBlockedWH
	MOVE.W	(SP)+,D3
	TST.B	D2						; riapplico Z dopo la MOVE
	RTS

* IsBoxBlockedWH - il ciclo di sonde, con la taglia del box in ingresso.
*   INPUT:  D0 = WorldX, D1 = WorldY (angolo alto-sinistro)
*           D2.W = larghezza del box, D3.W = altezza del box
*   OUTPUT: D2 = 0 libero, !=0 bloccato; Z aggiornato
*           D0/D1 e tutti gli altri registri preservati (D3 lo rimette la
*           MOVEM, quindi chi chiama se lo era salvato lo ritrova com'era).
IsBoxBlockedWH:
	MOVEM.L	D3-D7,-(SP)
	MOVE.W	D0,D6					; X base
	MOVE.W	D1,D7					; Y base
	; I DUE LIMITI IN UN REGISTRO SOLO, impacchettati. Dentro il ciclo servono
	; sei valori vivi (base X e Y, dx, dy, ultima colonna, ultima riga) e i
	; registri liberi sono cinque. In basso l'ultima COLONNA, in alto l'ultima
	; RIGA: lo SWAP costa quattro cicli e si paga una volta per RIGA di sonde,
	; non per sonda.
	SUBQ.W	#1,D3					; ultima riga del box
	SWAP	D3
	MOVE.W	D2,D3
	SUBQ.W	#1,D3					; ultima colonna, nella meta' bassa
	MOVEQ	#0,D5					; dy
.loopY:
	MOVEQ	#0,D4					; dx
.loopX:
	MOVE.W	D6,D0
	ADD.W	D4,D0
	MOVE.W	D7,D1
	ADD.W	D5,D1
	BSR.W	IsTileBlocked			; tocca solo D0/D1/D2/A1
	TST.B	D2
	BNE.S	.fine					; una sonda bloccata basta
	CMP.W	D3,D4
	BEQ.S	.nextY					; era gia' il bordo destro
	ADD.W	#16,D4
	CMP.W	D3,D4
	BLS.S	.loopX
	MOVE.W	D3,D4					; ultima sonda = bordo destro
	BRA.S	.loopX
.nextY:
	SWAP	D3						; adesso in basso c'e' l'ultima RIGA
	CMP.W	D3,D5
	BEQ.S	.fine					; era gia' il bordo basso
	ADD.W	#16,D5
	CMP.W	D3,D5
	BLS.S	.riprendi
	MOVE.W	D3,D5					; ultima sonda = bordo basso
.riprendi:
	SWAP	D3						; rimetto l'ultima colonna in basso
	BRA.S	.loopY
.fine:
	; D2 porta gia' l'esito dell'ultima sonda: zero se si e' usciti per
	; esaurimento, non zero se una sonda ha trovato muro. Non si ricalcola.
	MOVE.W	D6,D0					; ripristino gli input
	MOVE.W	D7,D1
	MOVEM.L	(SP)+,D3-D7
	TST.B	D2						; riapplico Z
	RTS
* IsOverlapEnemies
*   Controlla se un BOB 16x16 a posizione (D0, D1) si sovrappone con
*   uno qualunque dei nemici attivi.
*   Due BOB 16x16 a (Xa, Ya) e (Xb, Yb) si sovrappongono se:
*     |Xa - Xb| < 16 AND |Ya - Yb| < 16
*   equivalente a:
*     (Xa - Xb) >= -15 AND (Xa - Xb) <= 15
*     (Ya - Yb) >= -15 AND (Ya - Yb) <= 15
*   INPUT:  D0 = WorldX candidata, D1 = WorldY candidata
*           A2 = IL BOB CHE SI MUOVE, mai zero. Da lui vengono due cose: il
*            box del candidato, e l'esclusione di se stesso dal confronto.
*            Prima A2 era "chi escludere, 0 = nessuno", e il player ci passava
*            zero; adesso il player ci passa se stesso, il che esclude un bob
*            che nell'array Enemies non c'e' comunque - stesso effetto, ma il
*            puntatore e' sempre buono e ci si puo' leggere il box.
*   OUTPUT: Z=1 se NESSUN overlap (libero), Z=0 se overlap rilevato
*           D0/D1 preservati
*           D2 = 0 se libero, !=0 se overlap (per coerenza con IsBoxBlocked)
*           Tutti gli altri registri preservati.
IsOverlapEnemies:
	MOVEM.L	D3-D7/A0,-(SP)
	MOVE.W	bob_CollW(A2),D6		; il box di CHI SI MUOVE, una volta sola
	MOVE.W	bob_CollH(A2),D7		; fuori dal ciclo: non cambia per nessuno

	LEA		Enemies,A0
	MOVEQ	#ENEMY_COUNT-1,D5
	MOVEQ	#0,D2					; default: nessun overlap
.loop:
	; Skip se nemico non attivo
	TST.W	bob_Active(A0)
	BEQ.S	.next
	; Skip se questo nemico e' quello da escludere
	CMPA.L	A2,A0
	BEQ.S	.next

	; Test X, a DUE LATI perche' i due box possono avere taglie diverse.
	; Due intervalli [Xc, Xc+Wc) e [Xa, Xa+Wa) si toccano se e solo se
	;   Xc < Xa+Wa  E  Xa < Xc+Wc , cioe', con d = Xc - Xa:
	;   -(Wcand-1) <= d <= Waltro-1
	; ATTENZIONE ALL'ORDINE: il limite BASSO vuole la larghezza del CANDIDATO
	; e quello ALTO quella dell'ALTRO, non viceversa. Invertirli da' la
	; risposta giusta solo finche' i due box sono uguali - cioe' sbaglia
	; esattamente nel caso per cui questo codice e' stato riscritto.
	; Con due taglie uguali degenera nei vecchi [-15,15].
	MOVE.W	D0,D3
	SUB.W	bob_WorldX(A0),D3		; D3 = Xcandidata - Xaltro
	MOVE.W	D6,D4
	SUBQ.W	#1,D4
	NEG.W	D4						; D4 = -(Wcandidato-1)
	CMP.W	D4,D3
	BLT.S	.next					; troppo a sinistra -> non sovrappone
	CMP.W	bob_CollW(A0),D3
	BGE.S	.next					; troppo a destra -> non sovrappone

	; Test Y, stessa forma e stesso ordine
	MOVE.W	D1,D3
	SUB.W	bob_WorldY(A0),D3		; D3 = Ycandidata - Yaltro
	MOVE.W	D7,D4
	SUBQ.W	#1,D4
	NEG.W	D4						; D4 = -(Hcandidato-1)
	CMP.W	D4,D3
	BLT.S	.next
	CMP.W	bob_CollH(A0),D3
	BGE.S	.next

	; Sia X che Y sovrapposti -> COLLISIONE
	MOVEQ	#1,D2					; segnala overlap
	BRA.S	.done					; esci dal loop appena trovo

.next:
	LEA		bob_Length(A0),A0		; prossimo nemico
	DBRA	D5,.loop

.done:
	MOVEM.L	(SP)+,D3-D7/A0
	TST.B	D2						; setta Z in base al risultato
	RTS

* IsOverlapPlayer
*   Controlla se un BOB del NEMICO a posizione (D0, D1) si sovrappone col
*   Player. I due box non hanno piu' la stessa altezza, quindi il confronto
*   non e' piu' simmetrico: da un lato si misura col box del nemico, dall'altro
*   con quello del player. Con due taglie uguali degenera nei vecchi numeri.
*   Usato dai nemici per evitare di camminare sul player.
*   INPUT:  D0 = WorldX candidata, D1 = WorldY candidata
*           A2 = il bob che si muove: da li' viene il box del candidato
*   OUTPUT: Z=1 se NO overlap, Z=0 se overlap
*           D2 = 0 libero, !=0 overlap
*           D0/D1 preservati
IsOverlapPlayer:
	MOVEM.L	D3-D4,-(SP)
	MOVEQ	#0,D2					; default libero

	; Test X: -(Wcand-1) <= (Xcand - Xplayer) <= Wplayer-1
	MOVE.W	D0,D3
	SUB.W	Player+bob_WorldX,D3	; D3 = Xcandidata - Xplayer
	MOVE.W	bob_CollW(A2),D4
	SUBQ.W	#1,D4
	NEG.W	D4						; D4 = -(Wcand-1)
	CMP.W	D4,D3
	BLT.S	.done					; il candidato tutto a sinistra del player
	CMP.W	Player+bob_CollW,D3
	BGE.S	.done					; tutto a destra

	; Test Y, stessa forma
	MOVE.W	D1,D3
	SUB.W	Player+bob_WorldY,D3	; D3 = Ycandidata - Yplayer
	MOVE.W	bob_CollH(A2),D4
	SUBQ.W	#1,D4
	NEG.W	D4
	CMP.W	D4,D3
	BLT.S	.done					; tutto SOPRA il player
	CMP.W	Player+bob_CollH,D3
	BGE.S	.done					; tutto sotto

	MOVEQ	#1,D2					; overlap
.done:
	MOVEM.L	(SP)+,D3-D4
	TST.B	D2
	RTS

* IsEnemyBlocked
*   Controlla se un nemico puo' muoversi a (D0, D1):
*   - tile bloccata?
*   - sovrapposizione col player?
*   - sovrapposizione con un ALTRO nemico (escluso A2 = se stesso)?
*   INPUT:  D0 = WorldX candidata, D1 = WorldY candidata
*           A2 = puntatore al nemico stesso (per escluderlo da IsOverlapEnemies)
*   OUTPUT: Z=1 libero, Z=0 bloccato
*           D2 = 0 libero, !=0 bloccato
*           D0/D1 preservati
IsEnemyBlocked:
	BSR.W	IsBoxBlocked			; tile? col box di A2, che e' questo nemico
	BNE.S	.blocked
	BSR.W	IsOverlapPlayer			; player?
	BNE.S	.blocked
	BSR.W	IsOverlapEnemies		; altri nemici (A2 escluso)?
	BNE.S	.blocked
	; libero
	MOVEQ	#0,D2
	RTS
.blocked:
	MOVEQ	#1,D2
	RTS
