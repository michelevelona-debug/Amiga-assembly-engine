; Init.i - Inizializzazioni: player, nemici, pietra, maschere BOB
; Incluso da Gioco.s: contiene solo codice/dati, la SECTION la dichiara Gioco.s.


* InitPlayer - inizializza la struttura Player con i valori iniziali
InitPlayer:
	MOVEM.L	A0,-(SP)

	LEA	 	Player,A0
	MOVE.W	#PASSO_LENTO,bob_Speed(A0)	; si parte sempre da fermi, quindi lenti
	MOVE.W	#0,bob_RampaCont(A0)
	MOVE.W	#0,bob_RampaDir(A0)
	MOVE.W	#2,bob_Direzione(A0)		; 2 = guarda a sud
	; IL PLAYER NASCE FERMO E RIVOLTO ALLO SCHERMO, che e' quello che chiede
	; la posa di partenza. La banda del player e' SEMPRE esplicita da qui in
	; poi: BANDA_DA_DIREZIONE resta ai bob che hanno un foglio a otto bande in
	; ordine di ottante, cioe' nemici, pietra e falo'.
	MOVE.W	#BANDA_GIU,bob_Banda(A0)
	; IL FOGLIO NON SI SCRIVE PIU' QUI. Gfx, maschera, fotogrammi, bande e passo
	; dell'animazione erano scritti a mano in questa routine E in altri due
	; punti dentro LeggiJoystick: tre copie degli stessi cinque valori. Adesso
	; stanno in TabPose e li applica ApplicaPosa, che azzera anche fotogramma e
	; contatore. Larghezza, altezza e box restano qui: non dipendono dalla posa.
	; La struct e' in BSS, quindi bob_Gfx parte da zero e la posa si applica
	; sempre: il confronto dentro ApplicaPosa non puo' farla saltare.
	MOVEQ	#POSA_IDLE,D0
	BSR.W	ApplicaPosa
	MOVE.W	#OMINO_W,bob_Larghezza(A0)
	MOVE.W	#OMINO_H,bob_Altezza(A0)
	MOVE.W	#OMINO_COLL_W,bob_CollW(A0)
	MOVE.W	#OMINO_COLL_H,bob_CollH(A0)
	; bob_IsMoving non si scrive piu' qui: lo scrive ApplicaPosa dal modo della
	; posa, ed e' l'unico posto in cui si scrive per il player.
	MOVE.W	#1,bob_Active(A0)
	; Posizione di RIPIEGO. La posizione vera la decide la mappa, con la tile
	; TILE_VIA che cerca TrovaPartenza in coda a questa routine: questi due
	; valori restano solo per una mappa che non ne abbia nessuna, cosi' il
	; gioco parte lo stesso. Chi li guarda per sapere dove nasce il player
	; guarda il posto sbagliato: e' risorse/mappa1.txt.
	MOVE.W	#PLAYER_SPAWN_X,bob_WorldX(A0)
	MOVE.W	#PLAYER_SPAWN_Y,bob_WorldY(A0)
	MOVE.W	#0,bob_AI(A0)
	; --- Hit Points ---
	MOVE.W	#PLAYER_PF_MAX,bob_PF(A0)	; punti ferita iniziali: la stessa EQU da
	; cui l'indicatore ricava il fondo scala
	MOVE.W	#PLAYER_DANNO,bob_Damage(A0)		; quanto toglie al nemico al contatto
	MOVE.W	#0,bob_Invuln(A0)					; vulnerabile all'inizio
	MOVE.W	#PLAYER_INVULN_MAX,bob_InvulnMax(A0)	; recupero dopo un colpo subito
	; SENZA questa riga InvulnMax resta 0 (la
	; struct sta in BSS): il player verrebbe
	; colpito a ogni frame di contatto e i
	; suoi punti ferita sparirebbero in mezzo
	; secondo. I nemici ce l'hanno dalla loro
	; tabella, il player no e nessuno se n'era
	; accorto perche' non c'era la barra.

	; --- stato per-entita' che prima erano variabili globali ---
	MOVE.W	#0,bob_VelY(A0)				; fermo in verticale
	MOVE.W	#0,bob_FracY(A0)
	MOVE.W	#0,bob_Grounded(A0)			; nasce in aria e cade sul primo tile
	MOVE.W	#0,bob_GroundedPrev(A0)		; nessun fronte al primo frame
	; La X di riferimento dei passi parte dallo spawn e non da zero: partendo
	; da zero il primo confronto vedrebbe uno spostamento di 48 px inesistente
	; e farebbe suonare un passo all'avvio.
	MOVE.W	#PLAYER_SPAWN_X,bob_PrevX(A0)
	MOVE.W	#1,bob_PassoTimer(A0)		; a 1 il primo passo parte appena cammina
	MOVE.W	#1,bob_UltimaDirX(A0)		; guarda a destra
	MOVE.W	#0,bob_Cooldown(A0)			; puo' sparare subito

	MOVEM.L	(SP)+,A0
	BRA.W	TrovaPartenza			; la posizione la decide la mappa

* InitEnemies
*   Inizializza l'array Enemies con ENEMY_COUNT nemici, posizionati a
*   coordinate mondo predefinite.
*   bob_Active = 1 -> nemico attivo (da renderizzare)
*   bob_Active = 0 -> slot vuoto (skippato dal rendering)
InitEnemies:
	MOVEM.L	D0/A0/A1,-(SP)

	LEA		Enemies,A0
	LEA		EnemyInitTable,A1
	MOVEQ	#ENEMY_COUNT-1,D0
.loop:
	; A0 = struct del nemico corrente
	; A1 = puntatore alla riga della tabella init
	;			(8 word: WorldX, WorldY, Direzione, Active, AI, PF,
	;					 Damage, InvulnMax)
	MOVE.W	(A1)+,bob_WorldX(A0)			; posizione mondo X
	MOVE.W	(A1)+,bob_WorldY(A0)			; posizione mondo Y
	MOVE.W	(A1)+,bob_Direzione(A0)
	MOVE.W	#BANDA_DA_DIREZIONE,bob_Banda(A0)	; il nemico non la cambia mai
	MOVE.W	(A1)+,bob_Active(A0)
	MOVE.W	(A1)+,bob_AI(A0)
	MOVE.W	(A1)+,bob_PF(A0)				; punti ferita iniziali
	MOVE.W	(A1)+,bob_Damage(A0)			; danno inflitto
	MOVE.W	(A1)+,bob_InvulnMax(A0)			; frame di invuln dopo hit
	MOVE.W	#0,bob_Invuln(A0)				; vulnerabile all'inizio
	MOVE.W	#1,bob_Speed(A0)
	MOVE.W	#0,bob_X(A0)
	MOVE.W	#0,bob_Y(A0)
	MOVE.W	#0,bob_AnimFrame(A0)
	MOVE.W	#0,bob_FrameCont(A0)
	MOVE.W	#0,bob_IsMoving(A0)
	MOVE.L	#NEMICO,bob_Gfx(A0)				; spritesheet del nemico
	MOVE.L	#NEMICO_MASK,bob_Mask(A0)		; maschera per-frame del nemico
	MOVE.W	#NEMICO_W,bob_Larghezza(A0)
	MOVE.W	#NEMICO_H,bob_Altezza(A0)
	MOVE.W	#NEMICO_COLL_W,bob_CollW(A0)
	MOVE.W	#NEMICO_COLL_H,bob_CollH(A0)
	; Il nemico ha lo stesso LAYOUT dell'omino (fotogrammi e bande) ma non la
	; stessa TAGLIA: dal 15 novembre il player e' alto tre tile e lui due.
	MOVE.W	#NEMICO_FRAMES,bob_Frames(A0)
	MOVE.W	#NEMICO_BANDE,bob_Bande(A0)
	MOVE.W	#ANIM_DELAY,bob_AnimDelay(A0)
	; bob_X, bob_Y verranno calcolati al rendering da World - Camera

	LEA		bob_Length(A0),A0				; prossimo nemico
	DBRA	D0,.loop

	MOVEM.L	(SP)+,D0/A0/A1
	RTS

* InitPietra - inizializza il BOB del proiettile
*   La pietra usa la STESSA struct e le STESSE routine di disegno di player e
*   nemici: cambia solo la geometria, che ora vive nella struct invece che
*   nelle EQU globali. Sheet 256x16 a 5 piani, 8 frame da 16 px di arte in
*   slot da 32, UNA sola banda (nessuna direzione).
*   Nasce spento: lo accende, lo posiziona e lo muove Proiettile.
InitPietra:
	MOVEM.L	A0,-(SP)

	LEA	 	BobPietra,A0
	MOVE.W	#0,bob_Active(A0)			; spento finche' non si spara
	MOVE.L	#PIETRA,bob_Gfx(A0)			; sheet della pietra
	MOVE.L	#PIETRA_MASK,bob_Mask(A0)	; maschera costruita da BuildBobMasks
	MOVE.W	#PIETRA_W,bob_Larghezza(A0)
	MOVE.W	#PIETRA_H,bob_Altezza(A0)
	; La pietra non passa da IsBoxBlocked - sonda la tile sotto il proprio
	; centro - ma il box si riempie lo stesso: un campo a zero in una struct
	; e' una trappola per il giorno in cui qualcuno la fa collidere davvero.
	; Box = arte, che e' il valore di riposo giusto.
	MOVE.W	#PIETRA_W,bob_CollW(A0)
	MOVE.W	#PIETRA_H,bob_CollH(A0)
	; geometria dello sheet: e' QUESTO che permette di riusare DisegnaBOB.
	; Derivati a runtime: blitW 2, slot 4, pitch 32, piano 512 = PIETRA_PLANE_SIZE
	MOVE.W	#PIETRA_FRAMES,bob_Frames(A0)
	MOVE.W	#PIETRA_BANDE,bob_Bande(A0)
	; passo dell'animazione: alza o abbassa QUI per far girare la pietra
	; piu' o meno in fretta, senza toccare omino e nemici
	MOVE.W	#ANIM_DELAY,bob_AnimDelay(A0)
	; danno inflitto: era la EQU BULLET_DAMAGE letta direttamente dalla logica,
	; ora e' il campo che gia' esisteva. bob_Speed NON si usa: la pietra si
	; muove per velocita' (bob_VelX/Y), non per ottante x scalare.
	MOVE.W	#BULLET_DAMAGE,bob_Damage(A0)
	MOVE.W	#0,bob_TTL(A0)
	MOVE.W	#0,bob_VelX(A0)
	MOVE.W	#0,bob_VelY(A0)
	MOVE.W	#0,bob_FracX(A0)
	MOVE.W	#0,bob_FracY(A0)
	; stato di animazione: la pietra ruota sempre mentre vola
	MOVE.W	#0,bob_Direzione(A0)		; resta 0: lo sheet ha una banda sola
	MOVE.W	#BANDA_DA_DIREZIONE,bob_Banda(A0)	; e con una banda sola la maschera e' 0
	MOVE.W	#0,bob_AnimFrame(A0)
	MOVE.W	#0,bob_FrameCont(A0)
	MOVE.W	#1,bob_IsMoving(A0)			; 1 = DisegnaBOB fa avanzare i frame
	MOVE.W	#0,bob_X(A0)
	MOVE.W	#0,bob_Y(A0)
	MOVE.W	#0,bob_WorldX(A0)
	MOVE.W	#0,bob_WorldY(A0)

	MOVEM.L	(SP)+,A0
	RTS

* BuildBobMasks / BuildBobMask
*   Genera la maschera per-frame di uno spritesheet come OR dei suoi 5
*   bitplane: dove almeno un piano ha un bit, li' c'e' il BOB.
*   Da chiamare UNA SOLA VOLTA al boot (i dati sono statici).
*   La maschera esce gia' corretta anche nel margine dello shift: la word
*   di stacco fra un frame e l'altro e' nera su tutti i piani, quindi l'OR
*   la lascia a zero. E' il padding da 16 px nello sheet a garantirlo.
*   BuildBobMask:  IN A1 = sheet (plane 0), A0 = destinazione maschera,
*                     D2.l = byte di UN bitplane di QUESTO sheet.
*   La dimensione del piano era la EQU globale PLANE_SIZE, cioe' quella
*   dell'omino: andava bene finche' tutti gli sheet erano fatti uguali. La
*   pietra ha un piano da PIETRA_PLANE_SIZE byte, quindi e' un parametro - e
*   dal 15 novembre lo e' anche fra omino e nemico, che hanno altezze diverse.
BuildBobMasks:
	MOVEM.L	D2/A0-A1,-(SP)
	; QUATTORDICI FOGLI, e le chiamate sono BSR.W e non piu' BSR.S: ogni voce e' una
	; ventina di byte e con sette la prima disterebbe oltre 120 dal bersaglio,
	; cioe' a un soffio dai 127 di un salto corto. Qui si gira una volta al
	; boot: due byte in piu' per chiamata non li sente nessuno, un
	; `branch out of range` fra due consegne si'.
	LEA		OMINO_IDLE,A1
	LEA		OMINO_IDLE_MASK,A0
	MOVE.L	#OMINO_IDLE_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_CAMM,A1
	LEA		OMINO_CAMM_MASK,A0
	MOVE.L	#OMINO_CAMM_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_CORSA,A1
	LEA		OMINO_CORSA_MASK,A0
	MOVE.L	#OMINO_CORSA_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_SALTO,A1
	LEA		OMINO_SALTO_MASK,A0
	MOVE.L	#OMINO_SALTO_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_LANCIO,A1
	LEA		OMINO_LANCIO_MASK,A0
	MOVE.L	#OMINO_LANCIO_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_CADUTA,A1
	LEA		OMINO_CADUTA_MASK,A0
	MOVE.L	#OMINO_CADUTA_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_GIRO,A1
	LEA		OMINO_GIRO_MASK,A0
	MOVE.L	#OMINO_GIRO_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_FRENATA,A1
	LEA		OMINO_FRENATA_MASK,A0
	MOVE.L	#OMINO_FRENATA_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_ARMA,A1
	LEA		OMINO_ARMA_MASK,A0
	MOVE.L	#OMINO_ARMA_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		OMINO_ARMAGIRO,A1
	LEA		OMINO_ARMAGIRO_MASK,A0
	MOVE.L	#OMINO_ARMAGIRO_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		ARMA_POSATA,A1
	LEA		ARMA_POSATA_MASK,A0
	MOVE.L	#ARMA_POSATA_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		NEMICO,A1
	LEA		NEMICO_MASK,A0
	MOVE.L	#NEMICO_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		PIETRA,A1
	LEA		PIETRA_MASK,A0
	MOVE.L	#PIETRA_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	LEA		LASER,A1
	LEA		LASER_MASK,A0
	MOVE.L	#LASER_PLANE_SIZE,D2
	BSR.W	BuildBobMask
	; Il falo' NON e' qui: il suo sheet non esiste su disco, lo costruisce
	; BuildFaloSheet al boot, e la sua maschera si fa li' subito dopo. Vedi il
	; commento in quella routine per il perche' l'ordine non e' un dettaglio.
	MOVEM.L	(SP)+,D2/A0-A1
	RTS

BuildBobMask:
	MOVEM.L	D0-D2/A0-A5,-(SP)

	; i cinque piani sono contigui: ognuno dista D2 byte dal precedente.
	; Con un valore in registro non si puo' piu' usare il displacement della
	; LEA (d16), che accetta solo una costante.
	MOVEA.L	A1,A2
	ADDA.L	D2,A2						; A2 = plane 1
	MOVEA.L	A2,A3
	ADDA.L	D2,A3						; A3 = plane 2
	MOVEA.L	A3,A4
	ADDA.L	D2,A4						; A4 = plane 3
	MOVEA.L	A4,A5
	ADDA.L	D2,A5						; A5 = plane 4

	; Loop a long: (byte del piano)/4 iterazioni
	MOVE.L	D2,D0
	LSR.L	#2,D0
	SUBQ.W	#1,D0
.loop:
	MOVE.L	(A1)+,D1
	OR.L	(A2)+,D1
	OR.L	(A3)+,D1
	OR.L	(A4)+,D1
	OR.L	(A5)+,D1
	MOVE.L	D1,(A0)+
	DBRA	D0,.loop

	MOVEM.L	(SP)+,D0-D2/A0-A5
	RTS
