; Laser.i - Il laser dell'armatura: carica sulla mano, poi raggio
; Incluso da Gioco.s: contiene solo codice/dati, la SECTION la dichiara Gioco.s.
;
; COSA HA CHIESTO MICHELE (29 dicembre 2026): con l'armatura il pulsante del
; joystick, o la barra spaziatrice, spara un laser nel verso di marcia. Prima un
; paio di fotogrammi di carica di energia, poi il raggio, animato. Il colpo e'
; 16x16 al massimo, come la pietra. Le scelte, sue: la carica si vede NEL
; COLPO, sulla punta della mano, e l'armatura non ha una posa di tiro; il
; raggio va solo a destra o a sinistra, l'ultimo verso orizzontale come la
; pietra, anche volando in su o in giu'; rosso-arancio, con voci di palette
; che ci sono gia'; un colpo per pressione, e uno solo alla volta.
; L'arte la fa tools/laser.py, le regole stanno in CostGioco.i (LASER_*).


* InitLaser - il BOB del laser, spento
*   Stessa struct e stesse routine di disegno di tutti gli altri bob. Cambiano
*   la geometria e chi decide il fotogramma: lo decide AggiornaLaser
*   (ANIM_ESTERNA), perche' la carica scorre una volta sola e il raggio cicla da
*   LASER_N_CARICA in su, e il wrap di DisegnaBOB sa solo ripartire da zero.
*   Nasce spento: lo accende AggiornaLaser quando l'armatura spara.
*   DISTRUGGE: nulla.
InitLaser:
	MOVEM.L	A0,-(SP)

	LEA		BobLaser,A0
	MOVE.W	#0,bob_Active(A0)			; spento finche' non si spara
	MOVE.L	#LASER,bob_Gfx(A0)
	MOVE.L	#LASER_MASK,bob_Mask(A0)	; maschera costruita da BuildBobMasks
	MOVE.W	#LASER_W,bob_Larghezza(A0)
	MOVE.W	#LASER_H,bob_Altezza(A0)
	; Il laser non passa da IsBoxBlocked, come la pietra: il box si riempie lo
	; stesso con l'arte, che e' il valore di riposo giusto.
	MOVE.W	#LASER_W,bob_CollW(A0)
	MOVE.W	#LASER_H,bob_CollH(A0)
	MOVE.W	#LASER_FRAMES,bob_Frames(A0)
	MOVE.W	#LASER_BANDE,bob_Bande(A0)
	MOVE.W	#ANIM_ESTERNA,bob_IsMoving(A0)	; il fotogramma lo guida AggiornaLaser
	MOVE.W	#LASER_DELAY_CARICA,bob_AnimDelay(A0)
	; danno e passo nei campi che esistono per questo, come per la pietra:
	; la logica legge la struct, non le EQU
	MOVE.W	#LASER_DANNO,bob_Damage(A0)
	MOVE.W	#LASER_PASSO,bob_Speed(A0)
	MOVE.W	#BANDA_DX,bob_Banda(A0)		; la banda e' il verso, come per l'omino
	MOVE.W	#1,bob_UltimaDirX(A0)
	MOVE.W	#0,bob_Direzione(A0)
	MOVE.W	#0,bob_TTL(A0)
	MOVE.W	#0,bob_AnimFrame(A0)
	MOVE.W	#0,bob_FrameCont(A0)
	MOVE.W	#0,bob_X(A0)
	MOVE.W	#0,bob_Y(A0)
	MOVE.W	#0,bob_WorldX(A0)
	MOVE.W	#0,bob_WorldY(A0)

	MOVEM.L	(SP)+,A0
	RTS

* AggiornaLaser - il colpo dell'armatura
*   (Non si chiama Laser e basta perche' LASER e' gia' l'etichetta del foglio in
*   Chip.i: se l'assemblatore girasse senza distinguere maiuscole e minuscole,
*   sarebbero lo stesso simbolo.)
*   Gira una volta per quadro, SUBITO DOPO Proiettile: gli servono il
*   FuocoFronte di questo quadro, che calcola Proiettile, e il bob_Cooldown del
*   player gia' scalato.
*   Tre stati, e li dice il colpo stesso:
*     SPENTO   bob_Active = 0. Si accende sul fronte del fuoco, se l'armatura e'
*              indossata e il player non e' in attesa. Il verso e' quello del
*              momento del tasto, e non cambia piu'.
*     CARICA   bob_AnimFrame < LASER_N_CARICA. Il colpo sta sulla punta della
*              mano e la segue. Se l'armatura viene lasciata si spegne: la mano
*              non c'e' piu'. Finita la carica il raggio parte, col suono.
*     RAGGIO   dritto di lato, bob_Speed px per quadro, coi fotogrammi da
*              LASER_N_CARICA in su a ciclo. Si spegne contro un muro, al bordo
*              della mappa, su un nemico o finita la gittata. Lasciare
*              l'armatura NON lo spegne: il colpo e' gia' partito.
*   COSA NON FA: non si spegne passando una porta, perche' la porta la passa
*   EseguiPassaggio, che lo spegne lei (Mondo.i).
*   DISTRUGGE: nulla.
AggiornaLaser:
	MOVEM.L	D0-D3/A0-A2,-(SP)		; A1 perche' la distrugge IsTileBlocked

	LEA		BobLaser,A2				; A2 = il colpo per tutta la routine, come in
	LEA		Player,A0				; Proiettile; A0 = chi spara
	TST.W	bob_Active(A2)
	BNE.S	.acceso

	; =============================== SPENTO ==============================
	TST.W	FuocoFronte
	BEQ.W	.fine
	CMP.W	#ARMA_INDOSSATA,ArmaMappa
	BNE.W	.fine					; senza armatura il fuoco e' della pietra
	TST.W	bob_Cooldown(A0)
	BNE.W	.fine
	MOVE.W	bob_UltimaDirX(A0),bob_UltimaDirX(A2)	; il verso del tasto
	MOVE.W	#BANDA_DX,bob_Banda(A2)
	TST.W	bob_UltimaDirX(A2)
	BPL.S	.banda_fatta
	MOVE.W	#BANDA_SX,bob_Banda(A2)
.banda_fatta:
	; Il quadro del tasto mostra gia' il primo fotogramma, e il contatore parte
	; da zero: ogni fotogramma della carica dura LASER_DELAY_CARICA quadri, il
	; primo compreso, e fra il tasto e il raggio ne passano
	; LASER_N_CARICA*LASER_DELAY_CARICA.
	CLR.W	bob_AnimFrame(A2)
	CLR.W	bob_FrameCont(A2)
	MOVE.W	#LASER_DELAY_CARICA,bob_AnimDelay(A2)
	MOVE.W	#LASER_GITTATA,bob_TTL(A2)
	MOVE.W	#LASER_ATTESA,bob_Cooldown(A0)	; l'attesa e' di chi spara
	MOVE.W	#1,bob_Active(A2)
	BSR.W	LaserSullaMano
	BRA.W	.fine

.acceso:
	MOVE.W	bob_AnimFrame(A2),D0
	CMP.W	#LASER_N_CARICA,D0
	BGE.S	.raggio

	; =============================== CARICA ==============================
	CMP.W	#ARMA_INDOSSATA,ArmaMappa
	BEQ.S	.sulla_mano
	CLR.W	bob_Active(A2)			; armatura lasciata: la carica si spegne
	BRA.W	.fine
.sulla_mano:
	BSR.W	LaserSullaMano
	ADDQ.W	#1,bob_FrameCont(A2)
	MOVE.W	bob_FrameCont(A2),D0
	CMP.W	bob_AnimDelay(A2),D0
	BLT.W	.fine
	CLR.W	bob_FrameCont(A2)
	ADDQ.W	#1,bob_AnimFrame(A2)
	MOVE.W	bob_AnimFrame(A2),D0
	CMP.W	#LASER_N_CARICA,D0
	BLT.W	.fine
	; La carica e' finita: questo quadro mostra il primo fotogramma del raggio,
	; ancora sulla mano, e il raggio si muove dal quadro dopo.
	MOVE.W	#LASER_DELAY_RAGGIO,bob_AnimDelay(A2)
	LEA		SfxSparo,A0				; A0 non serve piu': da qui si esce
	BSR.W	PlaySfx
	BRA.W	.fine

	; =============================== RAGGIO ==============================
.raggio:
	MOVE.W	bob_Speed(A2),D0
	TST.W	bob_UltimaDirX(A2)
	BPL.S	.verso_fatto
	NEG.W	D0
.verso_fatto:
	ADD.W	D0,bob_WorldX(A2)
	; La gittata si consuma in pixel, come quella della pietra.
	MOVE.W	bob_Speed(A2),D0
	SUB.W	D0,bob_TTL(A2)
	BLE.W	.spegni

	; I limiti della mappa: gli stessi del cull di DisegnaBOB, e prima della
	; sonda del muro, cosi' IsTileBlocked non riceve mai una casella fuori
	; mappa. In Y il raggio non si muove, ma un colpo nato a cavallo di una
	; porta potrebbe essere fuori: il controllo costa poco e si fa.
	MOVE.W	bob_WorldX(A2),D2
	BMI.W	.spegni
	MOVE.W	#MAPPA_COLS*16,D3
	SUB.W	bob_Larghezza(A2),D3
	CMP.W	D3,D2
	BGT.W	.spegni
	MOVE.W	bob_WorldY(A2),D2
	BMI.W	.spegni
	MOVE.W	#MAPPA_ROWS*16,D3
	SUB.W	bob_Altezza(A2),D3
	CMP.W	D3,D2
	BGT.W	.spegni

	; IL MURO SI SONDA SULLA PUNTA, non al centro come fa la pietra: il raggio
	; e' largo quanto la cella, e col centro la punta entrerebbe nel muro fino
	; a 7 pixel prima di sparire. Sulla punta il raggio nel muro non entra mai:
	; il quadro in cui ci entrerebbe non viene disegnato, quindi sparisce fra 0
	; e LASER_PASSO-1 pixel prima della parete. Con un passo sotto i 16 (lo
	; controlla CostGioco.i) nessun muro largo una tile viene scavalcato.
	MOVE.W	bob_WorldX(A2),D0
	TST.W	bob_UltimaDirX(A2)
	BMI.S	.punta_fatta			; a sinistra la punta e' il bordo sinistro
	ADD.W	bob_Larghezza(A2),D0
	SUBQ.W	#1,D0					; a destra e' l'ultima colonna
.punta_fatta:
	MOVE.W	bob_WorldY(A2),D1
	MOVE.W	bob_Altezza(A2),D2
	LSR.W	#1,D2
	ADD.W	D2,D1					; a meta' altezza, dove c'e' il raggio
	BSR.W	IsTileBlocked			; NB: distrugge D0/D1/D2 e A1
	TST.B	D2						; si ricontrolla D2, come in Proiettile
	BNE.S	.spegni

	; I nemici, con la finestra del laser (CostGioco.i dice perche' non e'
	; quella della pietra). Se ne prende uno il colpo si spegne da se'.
	MOVE.W	#LASER_COLPO_DX,ColpoSogliaX
	MOVE.W	#LASER_COLPO_DY,ColpoSogliaY
	BSR.W	ColpisciNemici
	TST.W	bob_Active(A2)
	BEQ.S	.fine

	; L'animazione del raggio, a ciclo da LASER_N_CARICA a LASER_FRAMES-1.
	ADDQ.W	#1,bob_FrameCont(A2)
	MOVE.W	bob_FrameCont(A2),D0
	CMP.W	bob_AnimDelay(A2),D0
	BLT.S	.fine
	CLR.W	bob_FrameCont(A2)
	ADDQ.W	#1,bob_AnimFrame(A2)
	MOVE.W	bob_AnimFrame(A2),D0
	CMP.W	#LASER_FRAMES,D0
	BLT.S	.fine
	MOVE.W	#LASER_N_CARICA,bob_AnimFrame(A2)
	BRA.S	.fine

.spegni:
	CLR.W	bob_Active(A2)
.fine:
	MOVEM.L	(SP)+,D0-D3/A0-A2
	RTS

* LaserSullaMano - il colpo sulla punta della mano dell'armatura
*   La bocca e' (LASER_BOCCA_X, LASER_BOCCA_Y) nella cella rivolta a destra, e
*   a sinistra si specchia: gli spostamenti sono derivati in CostGioco.i e
*   tools/laser.py li controlla sull'arte. Il lato lo dice il verso del COLPO,
*   non quello che l'armatura mostra adesso: durante la carica il colpo resta
*   dalla parte da cui e' partito.
*   IN: A0 = Player, A2 = il laser.  DISTRUGGE: D0.
LaserSullaMano:
	MOVE.W	#LASER_DX_DESTRA,D0
	TST.W	bob_UltimaDirX(A2)
	BPL.S	.lato_fatto
	MOVE.W	#LASER_DX_SINISTRA,D0
.lato_fatto:
	ADD.W	bob_WorldX(A0),D0
	MOVE.W	D0,bob_WorldX(A2)
	MOVE.W	bob_WorldY(A0),D0
	ADD.W	#LASER_DY,D0
	MOVE.W	D0,bob_WorldY(A2)
	RTS
