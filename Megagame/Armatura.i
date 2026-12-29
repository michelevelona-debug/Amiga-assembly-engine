; Armatura.i - L'armatura: dove sta, quando la si prende, quando la si lascia
; Incluso da Gioco.s: contiene solo codice/dati, la SECTION la dichiara Gioco.s.
;
; L'ARMATURA E' UN OGGETTO SOLO CHE VIVE IN DUE BOB, e mai in tutti e due nello
; stesso quadro:
;   - POSATA e' BobArma, un bob suo, fermo dove l'hanno lasciata, con luci e
;     visiera spente e i piedi sul fondo della cella;
;   - INDOSSATA e' il Player stesso, con POSA_ARMATURA e la gravita' spenta. Il
;     player non sparisce: DIVENTA l'armatura, e camera, collisioni, porte e
;     pannello continuano a seguire lui senza saperne niente.
; DOVE STA lo dicono due cose: ArmaMappa (in quale mappa, oppure
; ARMA_INDOSSATA) e bob_WorldX/Y di BobArma (dove, dentro quella mappa). Sono
; coordinate GLOBALI nel senso che sopravvivono al cambio di mappa: la si lascia
; in mappa3, si va in mappa1, si torna, ed e' ancora li'.


* InitArmatura - l'armatura posata al suo posto di partenza
*   Stesso schema di InitPietra e InitFalo. La geometria dello sheet la deriva
*   DisegnaBOB da larghezza, altezza, fotogrammi e bande.
*   LA PARTENZA STA NELLE EQU ARMA_PARTENZA_* e non in una tile della mappa
*   come quella del falo': l'armatura si sposta, e una tile la direbbe ancora
*   sul piedistallo dopo che qualcuno l'ha portata via. Che la cella sia
*   libera e abbia il pavimento sotto lo controlla tools/armatura.py sulla
*   mappa vera.
*   VA CHIAMATA DOPO ImpostaBlocco: PosaArmatura confronta con MappaCorrente.
*   DISTRUGGE: nulla.
InitArmatura:
	MOVEM.L	A0,-(SP)
	LEA		BobArma,A0
	MOVE.L	#ARMA_POSATA,bob_Gfx(A0)
	MOVE.L	#ARMA_POSATA_MASK,bob_Mask(A0)
	MOVE.W	#ARMA_POSATA_W,bob_Larghezza(A0)
	MOVE.W	#ARMA_POSATA_H,bob_Altezza(A0)
	; Box = arte. L'armatura posata non collide con nessuno - chi le passa
	; davanti la copre e basta - ma un campo a zero in una struct e' una
	; trappola per il giorno in cui qualcuno la fa collidere davvero.
	MOVE.W	#ARMA_POSATA_W,bob_CollW(A0)
	MOVE.W	#ARMA_POSATA_H,bob_CollH(A0)
	MOVE.W	#ARMA_POSATA_FRAMES,bob_Frames(A0)
	MOVE.W	#ARMA_POSATA_BANDE,bob_Bande(A0)
	MOVE.W	#0,bob_IsMoving(A0)		; 0 = DisegnaBOB disegna sempre il fotogramma 0
	MOVE.W	#0,bob_AnimFrame(A0)
	MOVE.W	#0,bob_FrameCont(A0)
	MOVE.W	#0,bob_Direzione(A0)
	MOVE.W	#BANDA_DA_DIREZIONE,bob_Banda(A0)	; una banda sola: la maschera e' 0
	MOVE.W	#0,bob_Damage(A0)		; posata non fa male a nessuno
	MOVE.W	#0,bob_X(A0)			; li ricalcola DisegnaBOBs dalla camera
	MOVE.W	#0,bob_Y(A0)
	MOVE.W	#ARMA_PARTENZA_X,bob_WorldX(A0)
	MOVE.W	#ARMA_PARTENZA_Y,bob_WorldY(A0)
	MOVE.W	#ARMA_PARTENZA_MAPPA,ArmaMappa
	MOVEM.L	(SP)+,A0
	BRA.W	PosaArmatura			; accesa solo se la mappa e' la sua

* PosaArmatura - il bob dell'armatura posata si vede solo nella sua mappa
*   bob_Active = (ArmaMappa == MappaCorrente). Indossata, ArmaMappa vale
*   ARMA_INDOSSATA, che non e' l'indice di nessuna mappa: spenta senza un caso
*   a parte.
*   La chiamano InitArmatura al boot, EseguiPassaggio dopo il cambio di mappa
*   e ControllaArmatura quando la si prende o la si lascia: sono gli unici tre
*   momenti in cui una delle due variabili cambia.
*   DISTRUGGE: nulla.
PosaArmatura:
	MOVEM.L	D0/A0,-(SP)
	LEA		BobArma,A0
	MOVE.W	#0,bob_Active(A0)
	MOVE.W	ArmaMappa,D0
	CMP.W	MappaCorrente,D0
	BNE.S	.fine					; e' in un'altra mappa, o la indossa il player
	MOVE.W	#1,bob_Active(A0)
.fine:
	MOVEM.L	(SP)+,D0/A0
	RTS

* ControllaArmatura - prendere e lasciare l'armatura, col tasto GIU'
*   Gira a ogni quadro subito dopo AggPosizioneGlobalePlayer: la posizione del
*   quadro e' gia' decisa, e porte, camera e scelta della posa vedono gia' il
*   player com'e' dopo la presa o l'uscita.
*
*   SERVE IL FRONTE DEL TASTO, non lo stato, per tutte e due le cose: lasciata
*   l'armatura il tasto e' ancora giu', e con lo stato la si riprenderebbe al
*   quadro dopo. Per questo c'e' DownPrev, e lo aggiorna questa routine, che e'
*   quella che lo legge - come AggiornaFisicaPlayer fa con UpPrev. Lo aggiorna
*   su ogni percorso: l'uscita e' una sola.
*
*   PRESA: l'armatura posata e' in questa mappa, il player e' a terra e ci sta
*   sopra entro ARMA_PRESA_DX/DY. Il player prende la X/Y dell'armatura, la
*   gravita' si spegne e il bob posato pure: da qui in poi l'armatura e' il
*   player, e ScegliPosaPlayer gli da' POSA_ARMATURA.
*   USCITA: l'armatura e' indossata, e' ferma in orizzontale e poggia su
*   qualcosa (il box un pixel piu' in basso tocca una tile solida). Il bob
*   posato prende la X/Y del player e si riaccende, la gravita' torna e il
*   player e' a terra: nello stesso quadro ScegliPosaPlayer gli rida' l'omino,
*   rivolto allo schermo perche' GIU' e' premuto.
*   LO STATO FISICO SI RIMETTE COME LO RIMETTE IL TASTO G (Input.i), che fa la
*   stessa cosa - passare fra platform e 8 direzioni - per prova. Dove fa
*   diversamente lo dice accanto: bob_Grounded alla presa e all'uscita, UpPrev
*   e bob_Banda all'uscita.
*   DISTRUGGE: nulla.
ControllaArmatura:
	MOVEM.L	D0-D2/A0-A2,-(SP)
	TST.W	DownNow
	BEQ.W	.fine
	TST.W	DownPrev
	BNE.W	.fine					; era gia' giu': non e' un fronte
	LEA		Player,A2
	LEA		BobArma,A0
	MOVE.W	ArmaMappa,D0
	CMP.W	#ARMA_INDOSSATA,D0
	BEQ.S	.indossata

	; =============================== PRESA ===============================
	; I QUATTRO SALTI VERSO .fine QUI SOTTO SONO .W: la presa e l'uscita stanno
	; in mezzo, e tools/misura-salti.py li stima fra +144 e +186 su un limite
	; di 127.
	CMP.W	MappaCorrente,D0
	BNE.W	.fine					; e' in un'altra mappa
	TST.W	bob_Grounded(A2)
	BEQ.W	.fine					; per aria non la si prende
	MOVE.W	bob_WorldX(A2),D1
	SUB.W	bob_WorldX(A0),D1
	BPL.S	.dxPositivo
	NEG.W	D1
.dxPositivo:
	CMP.W	#ARMA_PRESA_DX,D1
	BGT.W	.fine					; troppo di lato
	MOVE.W	bob_WorldY(A2),D1
	SUB.W	bob_WorldY(A0),D1
	BPL.S	.dyPositivo
	NEG.W	D1
.dyPositivo:
	CMP.W	#ARMA_PRESA_DY,D1
	BGT.W	.fine					; troppo sopra o sotto
	; L'ARMATURA NON SI SPOSTA: e' il player che entra. Le due celle hanno la
	; stessa misura, quindi il box del player finisce esattamente dove sta
	; l'arte, che e' gia' una posizione libera.
	MOVE.W	bob_WorldX(A0),bob_WorldX(A2)
	MOVE.W	bob_WorldY(A0),bob_WorldY(A2)
	MOVE.W	#ARMA_INDOSSATA,ArmaMappa
	CLR.W	GravityOn
	CLR.W	bob_VelY(A2)
	CLR.W	bob_FracY(A2)
	CLR.W	bob_RampaCont(A2)
	; bob_Grounded NON si azzera, a differenza del tasto G:
	; l'armatura e' appena stata presa da terra, quindi poggia, ed e' vero.
	; Azzerato, col tasto ancora giu' AggPosizioneGlobalePlayer lo rimetterebbe
	; a 1 al quadro dopo, e SuonoPassi suonerebbe un appoggio che non c'e'.
	; Accesa guarda dove guardava spenta, cioe' di fronte. Da qui in poi la
	; direzione la cambia LeggiJoystick, ma solo quando ci si muove.
	MOVE.W	#ARMA_DIREZIONE_PRESA,bob_Direzione(A2)
	BSR.W	PosaArmatura			; il bob posato si spegne
	BRA.S	.fine

	; =============================== USCITA ==============================
.indossata:
	TST.W	IntentX
	BNE.S	.fine					; la si lascia da fermi
	MOVE.W	bob_WorldX(A2),D0
	MOVE.W	bob_WorldY(A2),D1
	ADDQ.W	#1,D1
	BSR.W	IsBoxBlocked			; A2 = il player: il box e' il suo
	BEQ.S	.fine					; sotto e' vuoto: a mezz'aria non si esce
	MOVE.W	bob_WorldX(A2),bob_WorldX(A0)
	MOVE.W	bob_WorldY(A2),bob_WorldY(A0)
	MOVE.W	MappaCorrente,ArmaMappa
	MOVE.W	#1,GravityOn
	CLR.W	bob_VelY(A2)
	CLR.W	bob_FracY(A2)
	MOVE.W	#1,bob_Grounded(A2)		; poggia: lo ha appena detto IsBoxBlocked
	CLR.W	bob_RampaCont(A2)
	; In volo AggiornaFisicaPlayer non aggiorna UpPrev, quindi e' vecchio. Gli
	; si da' il valore vero di questo quadro: SU tenuto nel momento in cui si
	; esce non deve diventare un salto al quadro dopo.
	MOVE.W	UpNow,UpPrev
	; LA BANDA TORNA AL SENTINELLA. In volo bob_Banda porta un ottante, o la
	; banda del giro dell'armatura, e il giro dell'omino la legge come DX=0 e
	; SX=1: un 0 o un 1 rimasti li' gli farebbero cominciare un giro appena
	; uscito. BANDA_DA_DIREZIONE e' negativa, e il giro dell'omino la esclude.
	MOVE.W	#BANDA_DA_DIREZIONE,bob_Banda(A2)
	; L'ATTESA DEL LASER NON SOPRAVVIVE ALL'ARMATURA. bob_Cooldown e' anche il
	; tempo per cui l'omino tiene la posa del lancio (ScegliPosaPlayer): uscito
	; subito dopo uno sparo, l'omino resterebbe in posa di tiro senza aver
	; tirato niente.
	CLR.W	bob_Cooldown(A2)
	BSR.W	PosaArmatura			; il bob posato si riaccende

.fine:
	MOVE.W	DownNow,DownPrev
	MOVEM.L	(SP)+,D0-D2/A0-A2
	RTS
