; Player.i - Fisica e posizione del player
; Incluso da Gioco.s: contiene solo codice/dati, la SECTION la dichiara Gioco.s.


* AggiornaFisicaPlayer
*   Genera IntentY dalla fisica del platform, al posto dell'input verticale.
*   - Gravita': bob_VelY += GRAVITA_88 ogni frame, con cap a MAX_FALL_88.
*   - Salto: solo sul FRONTE di salita di UpNow (tasto appena premuto) E se il
*     player e' a terra -> bob_VelY = JUMP_VEL_88 (negativa = su), grounded = 0.
*     Cosi' si salta una volta per pressione e solo da terra.
*   - IntentY = i pixel INTERI che escono dall'accumulatore 8.8 (puo' essere 0).
*   bob_Grounded viene aggiornato da AggPosizioneGlobalePlayer in base alle
*   collisioni verticali (giu' bloccato = a terra; su bloccato = testata).
AggiornaFisicaPlayer:
	MOVEM.L	D0-D1,-(SP)
	TST.W	GravityOn
	BEQ.S	.skipGrav			; gravita' OFF (8 direzioni): IntentY viene gia' dall'input (lockstep)
	; --- Gravita' (applicata solo in platform) ---
	MOVE.W	Player+bob_VelY,D0
	ADD.W	#GRAVITA_88,D0
	CMP.W	#MAX_FALL_88,D0
	BLE.S	.noCap
	MOVE.W	#MAX_FALL_88,D0			; set alla velocita' terminale
.noCap:
	MOVE.W	D0,Player+bob_VelY
	; --- Salto: fronte di salita di UpNow + player a terra ---
	TST.W	UpNow
	BEQ.S	.noJump					; tasto su non premuto
	TST.W	UpPrev
	BNE.S	.noJump					; era gia' premuto -> non e' un fronte
	TST.W	Player+bob_Grounded
	BEQ.S	.noJump					; in aria -> niente salto
	MOVE.W	#JUMP_VEL_88,Player+bob_VelY	; SALTO! (sovrascrive la gravita' di questo frame)
	CLR.W	Player+bob_FracY				; lo slancio riparte da un pixel netto
	CLR.W	Player+bob_Grounded
.noJump:
	MOVE.W	UpNow,UpPrev			; memorizza stato per il prossimo fronte
	; IntentY = i PIXEL INTERI che escono dall'accumulatore in questo frame.
	; Con la gravita' frazionaria ci sono frame in cui non ne esce nessuno e
	; IntentY vale 0: AggPosizioneGlobalePlayer lo intercetta con il suo
	; "BEQ .skipY" e salta tutto il blocco Y, quindi il player non viene
	; scambiato per atterrato restando a mezz'aria.
	MOVE.W	Player+bob_FracY,D0
	ADD.W	Player+bob_VelY,D0
	MOVE.W	D0,D1
	ASR.W	#8,D1					; pixel interi, con segno
	MOVE.W	D1,IntentY
	AND.W	#$00FF,D0				; resta la frazione per il frame dopo
	MOVE.W	D0,Player+bob_FracY
.skipGrav:
	MOVEM.L	(SP)+,D0-D1
	RTS
* AggPosizioneGlobalePlayer (Fase 2 + Fase 4)
*   Aggiorna bob_WorldX/Y in base a ScrllX/Y (intent dell'utente).
*   setta il risultato in modo che il BOB (16x16, blittato come 2 word)
*   non esca mai dal bitplane visibile.
*   Limiti calcolati per evitare wrap-around del blit:
*     bob_X max = (viewport_width - BOB_width) = 320 - 16 = 304
*     bob_Y max = (viewport_height - BOB_height) = 256 - 16 = 240
*   bob_WorldX max = bob_X_max + CameraX_max = 304 + (TILEXMAX*16) = 304 + 32 = 336
*   bob_WorldY max = bob_Y_max + CameraY_max = 240 + (TILEYMAX*16) = 240 + 64 = 304
* AggPosizioneGlobalePlayer (Fase 2 + Fase 4 + Collisioni)
*   Aggiorna bob_WorldX/Y in base a IntentX/IntentY, applicando:
*   1) Collision detection contro le tile bloccate (sliding X poi Y)
*   2) Fissa ai bordi della mappa
AggPosizioneGlobalePlayer:
	MOVEM.L	D0-D2/A2,-(SP)
	; A2 = CHI SI MUOVE, e qui chi si muove e' il player. Lo vogliono tutte
	; e quattro le chiamate qui sotto: IsBoxBlocked ci legge il box, e
	; IsOverlapEnemies lo usa anche per escludere se stesso dal confronto -
	; che per il player e' gratis, perche' nell'array Enemies non c'e'.
	; Prima qui c'erano due `MOVE.L #0,A2` ("non escludere nessuno"): con un
	; puntatore nullo non si poteva leggere nessun box, ed e' il motivo per
	; cui la taglia era una EQU.
	LEA		Player,A2

	; ASSE X: tenta di muovere solo X (Y invariato)
	MOVE.W	IntentX,D0
	BEQ.S	.skipX					; se intent=0, salta
	ADD.W	Player+bob_WorldX,D0			; D0 = nuova X candidata
	; Fissa ai bordi mappa
	BPL.S	.x_setHi
	MOVEQ	#0,D0					; X<0 -> 0
	BRA.S	.x_check
.x_setHi:
	CMP.W	#PLAYER_MAX_X,D0
	BLE.S	.x_check
	MOVE.W	#PLAYER_MAX_X,D0		; X>max -> max
.x_check:
	; D0 = nuova X candidata, controllo collisioni
	MOVE.W	Player+bob_WorldY,D1			; Y attuale (non ancora cambiato)
	BSR.W	IsBoxBlocked
	BNE.S	.x_blocked				; collide con tile, rifiuta movimento X
	; Controllo collision con i nemici (player NON puo' entrare in un nemico)
	BSR.W	IsOverlapEnemies
	BNE.S	.x_blocked				; overlap con nemico -> rifiuta
	; Movimento X accettato.
	CMP.W	Player+bob_WorldX,D0
	BEQ.S	.x_blocked				; non si e' mosso (set) -> azzera ScrllX
	MOVE.W	D0,Player+bob_WorldX
	BRA.S	.skipX
.x_blocked:
	CLR.W	ScrllX					; sincronizza camera: niente scroll su X

.skipX:

	; ASSE Y: tenta di muovere solo Y (X eventualmente gia' aggiornata)
	MOVE.W	IntentY,D1
	BEQ.S	.skipY
	ADD.W	Player+bob_WorldY,D1			; D1 = nuova Y candidata
	; Fissa ai bordi mappa
	BPL.S	.y_setHi
	MOVEQ	#0,D1
	BRA.S	.y_check
.y_setHi:
	CMP.W	#PLAYER_MAX_Y,D1
	BLE.S	.y_check
	MOVE.W	#PLAYER_MAX_Y,D1
.y_check:
	; D1 = nuova Y candidata, controllo collisioni
	MOVE.W	Player+bob_WorldX,D0			; X attuale (eventualmente gia' aggiornata)
	BSR.W	IsBoxBlocked
	BNE.S	.y_blocked				; collide con tile, rifiuta movimento Y
	; Controllo collision con i nemici
	BSR.W	IsOverlapEnemies
	BNE.S	.y_blocked				; overlap con nemico -> rifiuta
	CMP.W	Player+bob_WorldY,D1
	BEQ.S	.y_blocked				; non si e' mosso (set) -> azzera ScrllY
	MOVE.W	D1,Player+bob_WorldY
	CLR.W	Player+bob_Grounded			; movimento verticale riuscito -> player in aria
	BRA.S	.skipY
.y_blocked:
	CLR.W	ScrllY					; sincronizza camera: niente scroll su Y
	; --- stato verticale: giu' bloccato = a terra, su bloccato = testata ---
	MOVE.W	IntentY,D0
	BPL.S	.y_land					; IntentY>=0 (scendeva) -> atterrato sul tile
	CLR.W	Player+bob_VelY				; IntentY<0 (saliva) -> testata sul soffitto
	CLR.W	Player+bob_FracY				; con la velocita' si azzera anche la frazione
	BRA.S	.skipY
.y_land:
	MOVE.W	#1,Player+bob_Grounded		; piedi su tile solido -> puo' saltare
	CLR.W	Player+bob_VelY
	CLR.W	Player+bob_FracY
.skipY:

	MOVEM.L	(SP)+,D0-D2/A2
	RTS

* CalcolaInseguimentoCameraY
*   Solo in modalita' platform (GravityOn=1): scroll verticale per inseguire
*   il player. In 8-direzioni (GravityOn=0) NON tocca nulla: ScrllY e' gia'
*   impostato dall'input (lockstep a 1px).
*   Passo adattivo (auto-riallineamento):
*   - se PixelOffY e' multiplo di CAM_STEP_Y -> passo pieno CAM_STEP_Y
*   - altrimenti -> passo 1px (nella direzione dell'inseguimento) finche'
*     PixelOffY torna allineato. Serve perche' il refill richiede passi
*     multipli che mantengano PixelOffY allineato; entrando da 8-direzioni
*     (passo 1) PixelOffY puo' essere qualsiasi, e cosi' si riallinea liscio.
*   errore = (bob_WorldY - CENTER_Y) - (TileY*16 + PixelOffY)
*   |errore| <= CAM_DEADZONE_Y -> fermo.
CalcolaInseguimentoCameraY:
	MOVEM.L	D0-D2,-(SP)
	TST.W	GravityOn
	BEQ.W	.skip					; 8-direzioni: gestito dall'input (lockstep)
	MOVE.W	TileY,D0
	LSL.W	#4,D0					; TileY*16
	ADD.W	PixelOffY,D0			; D0 = CameraY corrente (px)
	MOVE.W	Player+bob_WorldY,D1
	SUB.W	#CENTER_Y,D1			; D1 = CameraY target
	SUB.W	D0,D1					; D1 = errore (target - corrente)
	CMP.W	#CAM_DEADZONE_Y,D1
	BGT.S	.needDown				; errore > +deadzone -> giu'
	CMP.W	#-CAM_DEADZONE_Y,D1
	BLT.S	.needUp					; errore < -deadzone -> su
	CLR.W	ScrllY					; dentro la dead-zone -> fermo
	BRA.S	.skip
.needDown:
	MOVE.W	PixelOffY,D2
	AND.W	#CAM_STEP_Y-1,D2		; PixelOffY mod CAM_STEP_Y (CAM_STEP_Y e' potenza di 2)
	BNE.S	.down1					; non allineato -> 1px per riallineare
	MOVE.W	#CAM_STEP_Y,ScrllY
	BRA.S	.skip
.down1:
	MOVE.W	#1,ScrllY
	BRA.S	.skip
.needUp:
	MOVE.W	PixelOffY,D2
	AND.W	#CAM_STEP_Y-1,D2
	BNE.S	.up1
	MOVE.W	#-CAM_STEP_Y,ScrllY
	BRA.S	.skip
.up1:
	MOVE.W	#-1,ScrllY
.skip:
	MOVEM.L	(SP)+,D0-D2
	RTS
* AggiornaPlayerScreenPos
*   Calcola bob_X/bob_Y (coordinate schermo del player) come differenza
*   tra bob_WorldX/Y (coordinate mondo) e la posizione della camera.
*   CameraX_pixel = TileX * 16 + PixelOffX
*   CameraY_pixel = TileY * 16 + PixelOffY
*   bob_X = bob_WorldX - CameraX_pixel
*   bob_Y = bob_WorldY - CameraY_pixel
*   In Fase 1 bob_WorldX/Y NON cambiano, quindi bob_X/Y resteranno
*   costanti a (144, 120) come prima -> nessun cambiamento visivo.
AggiornaPlayerScreenPos:
	MOVEM.L	D0-D1/A0,-(SP)

	LEA		Player,A0

	; Calcola CameraX_pixel = TileX*16 + PixelOffX
	MOVE.W	TileX,D0
	LSL.W	#4,D0					; D0 = TileX * 16
	ADD.W	PixelOffX,D0			; D0 = CameraX_pixel
	; bob_X = bob_WorldX - CameraX
	MOVE.W	Player+bob_WorldX,D1
	SUB.W	D0,D1
	MOVE.W	D1,bob_X(A0)

	; Calcola CameraY_pixel = TileY*16 + PixelOffY
	MOVE.W	TileY,D0
	LSL.W	#4,D0					; D0 = TileY * 16
	ADD.W	PixelOffY,D0			; D0 = CameraY_pixel
	; bob_Y = bob_WorldY - CameraY
	MOVE.W	Player+bob_WorldY,D1
	SUB.W	D0,D1
	MOVE.W	D1,bob_Y(A0)

	MOVEM.L	(SP)+,D0-D1/A0
	RTS


* ScegliPosaPlayer
*   Sceglie quale delle cinque pose mostrare e con quale banda, e per le due
*   pose a fotogramma esterno (salto e lancio) lo fa anche avanzare.
*   Con l'armatura indossata (ArmaMappa = ARMA_INDOSSATA) la posa e' sempre
*   POSA_ARMATURA, e il resto della routine non gira.
*
*   L'ORDINE NON E' INDIFFERENTE: va chiamata DOPO Proiettile. Le servono
*   bob_Grounded e bob_VelY come li ha lasciati la fisica (Gioco.s, AggiornaFisica
*   e AggPosizioneGlobale) e bob_Cooldown appena decrementato (Proiettile).
*   Chiamata insieme all'input leggerebbe lo stato del quadro PRECEDENTE, e il
*   primo quadro di un salto mostrerebbe la caduta.
*
*   "FERMO" SI LEGGE DA IntentX, NON DA ScrllX. ScrllX e' lo spostamento della
*   CAMERA, e RettangoloScrollNelCentro lo azzera ogni volta che il player non
*   e' nella finestra centrale: camminando verso il bordo della mappa varrebbe
*   zero e il player respirerebbe mentre cammina. E' lo stesso inciampo che
*   SuonoPassi ha gia' pagato una volta, ed e' scritto nel suo commento.
*
*   IN 8 DIREZIONI (GravityOn=0) bob_Grounded resta 0 e bob_VelY non la muove
*   nessuno, quindi si e' sempre "in aria" a velocita' zero. Fino al 13
*   dicembre questo dava posa idle con la banda verso lo schermo; adesso zero
*   e' sotto CADUTA_VY_MIN, quindi si cade nel ramo di terra e l'omino cammina
*   e sta fermo come in platform. E' un miglioramento di contorno in una
*   modalita' di prova, ma e' un cambiamento: saperlo evita di cercare un
*   difetto che non c'e'.
*
*   DISTRUGGE: nulla.
ScegliPosaPlayer:
	MOVEM.L	D0-D2/A0,-(SP)
	LEA		Player,A0

	; ----- L'ARMATURA INDOSSATA BATTE TUTTO -----
	; Vola senza gravita', quindi niente di quello che segue la riguarda: ne'
	; salto e caduta, ne' giro, frenata e cammino, che sono pose dell'omino.
	; Posa, banda e fotogramma li decide ScegliPosaArmatura, piu' sotto in
	; questo file, che ha anche il suo giro.
	CMP.W	#ARMA_INDOSSATA,ArmaMappa
	BNE.S	.omino
	BSR.W	ScegliPosaArmatura
	BRA.W	.fine
.omino:

	; ----- la banda: l'ultimo verso orizzontale, che mantiene Proiettile -----
	; Chi vuole guardare lo schermo sovrascrive D1 piu' sotto.
	MOVEQ	#BANDA_DX,D1
	TST.W	bob_UltimaDirX(A0)
	BPL.S	.bandaFatta
	MOVEQ	#BANDA_SX,D1
.bandaFatta:

	TST.W	bob_Grounded(A0)
	BNE.S	.aTerra

	; =========================== IN ARIA ===========================
	; SALTO O CADUTA, e non serve un campo per distinguerli: un salto comincia
	; SEMPRE con bob_VelY negativa, perche' JUMP_VEL_88 lo e'; una caduta da un
	; bordo comincia con la gravita', cioe' positiva. E una volta che la posa e'
	; SALTO ci si resta, se no a meta' arco - dove la velocita' cambia segno -
	; si passerebbe alla caduta a mezzo volo.
	TST.W	bob_VelY(A0)
	BMI.S	.salto
	MOVE.L	bob_Gfx(A0),D2
	CMP.L	#OMINO_SALTO,D2
	BEQ.S	.salto
	CMP.L	#OMINO_CADUTA,D2
	BEQ.S	.caduta					; gia' sta cadendo: ci resta
	; CADUTA SENZA AVER SALTATO, e ha un foglio SUO. Tre note sull'ordine:
	; i due controlli sul foglio stanno PRIMA di questo, se no all'apice di un
	; salto - dove bob_VelY passa per zero - la posa cadrebbe qui; la banda
	; resta quella di lato, perche' il foglio della caduta ha due bande e
	; BANDA_GIU verrebbe mascherata a BANDA_DX da DisegnaBOB; e il fotogramma
	; non si tocca, perche' ApplicaPosa lo azzera e lo zero del foglio della
	; caduta e' gia' la prima posa che scende.
	; La velocita' passa per un registro invece di confrontarla sul posto:
	; `CMP.W #imm,d16(An)` nel sorgente non c'e', e una forma nuova va
	; assemblata prima di fidarsene. Questa e' la stessa scelta del 6 dicembre.
	MOVE.W	bob_VelY(A0),D2
	CMP.W	#CADUTA_VY_MIN,D2
	BLT.W	.aTerra					; scalino, non caduta: si continua a piedi
.caduta:
	MOVEQ	#POSA_CADUTA,D0
	BRA.W	.applica
.salto:
	MOVEQ	#POSA_SALTO,D0
	BRA.W	.applica				; .W e non .S: il blocco "a terra" che sta
									; in mezzo e' cresciuto e la stima dava
									; +110 su un limite di 127. Due byte contro
									; un `branch out of range` fra due consegne.

	; =========================== A TERRA ===========================
.aTerra:
	; TOCCATO TERRA LA POSA RESTA QUELLA DI PRIMA finche' i fotogrammi di
	; atterraggio non sono scorsi E l'ultimo non e' stato tenuto per il suo
	; tempo. Vale per DUE fogli, il salto e la caduta, che atterrano allo
	; stesso modo ma hanno lunghezze diverse: il confronto si fa sul numero di
	; fotogrammi del foglio che e' legato adesso.
	; Lo stato per saperlo c'e' gia' - quale foglio, a che fotogramma, quanto
	; e' fermo li' - e non serve una variabile "sto atterrando".
	; IL SECONDO CONTROLLO, quello sul contatore, non e' pedanteria: senza,
	; l'ultimo fotogramma lampeggerebbe per un quadro solo, perche' il selettore
	; lascerebbe la posa appena il fotogramma arriva in fondo. AvanzaSalto e
	; AvanzaCaduta NON azzerano il contatore quando tengono l'ultimo, ed e' li'
	; che lo si legge.
	MOVE.L	bob_Gfx(A0),D2
	CMP.L	#OMINO_SALTO,D2
	BNE.S	.forseCaduta
	MOVEQ	#POSA_SALTO,D0
	MOVE.W	#OMINO_SALTO_FRAMES-1,D2
	BRA.S	.provaAtter
.forseCaduta:
	CMP.L	#OMINO_CADUTA,D2
	BNE.S	.nonAtterra
	MOVEQ	#POSA_CADUTA,D0
	MOVE.W	#OMINO_CADUTA_FRAMES-1,D2
.provaAtter:
	CMP.W	bob_AnimFrame(A0),D2
	BGT.W	.applica				; non e' in fondo: la posa continua
	MOVE.W	bob_FrameCont(A0),D2
	CMP.W	bob_AnimDelay(A0),D2
	BLT.W	.applica				; in fondo ma non ancora tenuto
.nonAtterra:

	; ----- il lancio batte cammino e corsa, per tutto il cooldown -----
	TST.W	bob_Cooldown(A0)
	BEQ.S	.nonLancia
	MOVEQ	#POSA_LANCIO,D0
	BRA.W	.applica				; .W e non .S: il blocco del giro, che sta
									; qui sotto, ha portato la stima da +44 a
									; +110 su un limite di 127
.nonLancia:

	; ----- IL GIRO: cambiare verso costa dei quadri -----
	; Due domande distinte, e la prima deve venire prima: sta GIA' girando, e
	; allora ci resta finche' i fotogrammi non sono scorsi; oppure DEVE
	; cominciare, e allora la banda che vuole e' l'opposta di quella che sta
	; mostrando.
	; "QUELLA CHE STA MOSTRANDO" E' bob_Banda, che nessuno azzera fra un quadro
	; e l'altro: e' gia' lo stato del quadro precedente. Una variabile
	; "direzione mostrata" sarebbe la seconda copia di un fatto che c'e' gia'.
	; D1 porta la banda VOLUTA, calcolata in testa a questa routine da
	; bob_UltimaDirX, e a questo punto vale per forza BANDA_DX o BANDA_SX:
	; BANDA_GIU la scrive il ramo dell'idle, che sta piu' sotto.
	MOVE.L	bob_Gfx(A0),D2
	CMP.L	#OMINO_GIRO,D2
	BNE.S	.forseGira
	MOVE.W	#OMINO_GIRO_FRAMES-1,D2
	CMP.W	bob_AnimFrame(A0),D2
	BGT.S	.giroInCorso			; non e' in fondo
	MOVE.W	bob_FrameCont(A0),D2
	CMP.W	bob_AnimDelay(A0),D2
	BGE.S	.nonGira				; in fondo E tenuto: il giro e' finito, e
									; D1 e' ancora la banda del verso nuovo
.giroInCorso:
	; LA BANDA NON SI AGGIORNA finche' il giro non e' finito: va a termine
	; verso dove era partito. Se nel frattempo il giocatore ha cambiato idea,
	; al quadro dopo ne comincia un altro - meglio di un lampo a meta'
	; sequenza, che e' quello che si vedrebbe cambiando banda qui.
	MOVE.W	bob_Banda(A0),D1
	MOVEQ	#POSA_GIRO,D0
	BRA.S	.applica
.forseGira:
	; SI COMINCIA SOLO FRA I DUE PROFILI. Da BANDA_GIU - l'idle col tasto giu' -
	; non si gira, perche' il foglio quella transizione non ce l'ha e perche'
	; guardare lo schermo non e' un verso di marcia; e il sentinella
	; BANDA_DA_DIREZIONE e' negativo, quindi va escluso anche lui.
	MOVE.W	bob_Banda(A0),D2
	CMP.W	D1,D2
	BEQ.S	.nonGira				; guarda gia' da quella parte
	TST.W	D2
	BMI.S	.nonGira				; BANDA_DA_DIREZIONE
	CMP.W	#BANDA_GIU,D2
	BGE.S	.nonGira
	MOVEQ	#POSA_GIRO,D0
	BRA.S	.applica
.nonGira:

	; ----- LA FRENATA: scivolare non e' camminare -----
	; Fino al 14 dicembre questi quadri li copriva il foglio del CAMMINO, e a
	; schermo l'omino camminava mentre pattinava all'indietro.
	; LO STATO C'E' GIA' e non serve un campo nuovo: bob_RampaCont NEGATIVO
	; vuol dire "sta frenando" (CostGioco.i, blocco della frenata). La lettura
	; e' di questo quadro, perche' LeggiJoystick gira prima di qui.
	; STA DOPO IL GIRO e prima del cammino: frenando non si gira - il verso
	; voluto resta quello vecchio, che lo rimette bob_RampaDir - quindi
	; l'ordine fra i due non si vede mai; metterla invece sotto "fermo?"
	; sarebbe sbagliato, perche' chi frena ha IntentX diverso da zero e
	; cadrebbe nel cammino, che e' il difetto che si sta togliendo.
	TST.W	bob_RampaCont(A0)
	BPL.S	.nonFrena
	MOVEQ	#POSA_FRENATA,D0
	BRA.S	.applica
.nonFrena:

	; ----- fermo? -----
	TST.W	IntentX
	BNE.S	.cammina
	TST.W	DownNow
	BEQ.S	.idleDiLato
	MOVEQ	#BANDA_GIU,D1			; tasto giu': si gira verso lo schermo
.idleDiLato:
	MOVEQ	#POSA_IDLE,D0
	BRA.S	.applica

.cammina:
	; CAMMINO O CORSA CON UNA SOGLIA SOLA, quella del passo: bob_Speed ce l'ha
	; gia' scritta la rampa in LeggiJoystick. Cosi' velocita' e animazione non
	; possono dirsi cose diverse, e si ritarano insieme cambiando RAMPA_QUADRI.
	MOVEQ	#POSA_CAMMINO,D0
	MOVE.W	bob_Speed(A0),D2
	CMP.W	#PASSO_VELOCE,D2
	BLT.S	.applica
	MOVEQ	#POSA_CORSA,D0

.applica:
	MOVE.W	D1,bob_Banda(A0)
	BSR.W	ApplicaPosa
	; Le pose a fotogramma esterno. ApplicaPosa ha gia' messo
	; bob_IsMoving = ANIM_ESTERNA per loro, quindi DisegnaBOB non tocchera' ne'
	; il fotogramma ne' il contatore: da qui in giu' sono roba nostra.
	CMP.W	#POSA_SALTO,D0
	BEQ.S	.guidaSalto
	CMP.W	#POSA_CADUTA,D0
	BEQ.S	.guidaCaduta
	CMP.W	#POSA_GIRO,D0
	BEQ.S	.guidaGiro
	CMP.W	#POSA_FRENATA,D0
	BEQ.S	.guidaFrenata
	CMP.W	#POSA_LANCIO,D0
	BNE.S	.fine
	BSR.W	AvanzaLancio
	BRA.S	.fine
.guidaCaduta:
	BSR.W	AvanzaCaduta
	BRA.S	.fine
.guidaGiro:
	MOVE.W	#OMINO_GIRO_FRAMES-1,D2	; il giro dell'omino arriva sempre in fondo
	BSR.W	AvanzaGiro
	BRA.S	.fine
.guidaFrenata:
	BSR.W	AvanzaFrenata
	BRA.S	.fine
.guidaSalto:
	BSR.W	AvanzaSalto
.fine:
	MOVEM.L	(SP)+,D0-D2/A0
	RTS

* AvanzaSalto
*   Il fotogramma del salto, guidato dalla fisica e non da un ciclo:
*     0..SALTO_DA_VOLO-1     stacco, scorre una volta in salita
*     SALTO_DA_VOLO..        volo, in cerchio finche' si e' per aria
*     SALTO_DA_ATTER..fine   atterraggio, una volta, e poi tiene l'ultimo
*   Gira solo mentre la posa e' POSA_SALTO, che ha modo ANIM_ESTERNA.
*
*   IL PASSO E' DI GRUPPO, non di posa, e lo riscrive questa routine a ogni
*   quadro: con un passo solo o lo stacco e' lento o il volo e' frenetico.
*   Stesso impianto di AvanzaArmatura, che fa lo stesso per le sue due meta'.
*   Chi legge bob_AnimDelay piu' tardi - ScegliPosaPlayer, per sapere se
*   l'atterraggio e' finito - trova il passo del gruppo in cui il fotogramma
*   sta adesso, che e' quello giusto.
*   IN: A0 = Player.  DISTRUGGE: nulla.
AvanzaSalto:
	MOVEM.L	D0-D1,-(SP)

	; ----- il passo del gruppo in cui si trova il fotogramma -----
	MOVE.W	bob_AnimFrame(A0),D1
	MOVE.W	#SALTO_DELAY_STACCO,D0
	CMP.W	#SALTO_DA_VOLO,D1
	BLT.S	.passoScelto
	MOVE.W	#SALTO_DELAY_VOLO,D0
	CMP.W	#SALTO_DA_ATTER,D1
	BLT.S	.passoScelto
	MOVE.W	#SALTO_DELAY_ATTER,D0
.passoScelto:
	MOVE.W	D0,bob_AnimDelay(A0)

	ADDQ.W	#1,bob_FrameCont(A0)
	MOVE.W	bob_FrameCont(A0),D0
	CMP.W	bob_AnimDelay(A0),D0
	BLT.S	.fine					; non e' ancora ora di cambiare fotogramma
	MOVE.W	bob_AnimFrame(A0),D0
	TST.W	bob_Grounded(A0)
	BNE.S	.aTerra
	; ----- in aria: finito lo stacco, il volo gira in cerchio -----
	ADDQ.W	#1,D0
	CMP.W	#SALTO_DA_ATTER,D0
	BLT.S	.scrivi
	MOVEQ	#SALTO_DA_VOLO,D0		; fine del volo: si ricomincia il ciclo
	BRA.S	.scrivi
.aTerra:
	CMP.W	#SALTO_DA_ATTER,D0
	BLT.S	.primoAtter				; stava ancora volando: ha appena toccato
	CMP.W	#OMINO_SALTO_FRAMES-1,D0
	BGE.S	.fine					; ULTIMO: si tiene, e il contatore NON si
									; azzera - e' cosi' che ScegliPosaPlayer
									; sa che l'atterraggio e' finito.
	ADDQ.W	#1,D0
	BRA.S	.scrivi
.primoAtter:
	MOVEQ	#SALTO_DA_ATTER,D0
.scrivi:
	MOVE.W	D0,bob_AnimFrame(A0)
	CLR.W	bob_FrameCont(A0)
.fine:
	MOVEM.L	(SP)+,D0-D1
	RTS

* AvanzaCaduta
*   Il fotogramma della caduta: DUE gruppi e NESSUN ciclo, che e' la
*   differenza con il salto.
*     0..CADUTA_DA_ATTER-1    scende, scorre una volta e TIENE l'ultima
*     CADUTA_DA_ATTER..fine   atterraggio, scorre una volta e tiene l'ultimo
*   Tenere invece di ciclare e' il punto: una caduta di cento pixel mostra la
*   stessa posa fino a terra, che e' quello che fa un corpo che cade. Il volo
*   del salto invece cicla, ed e' per questo che riusarlo per le cadute dava un
*   omino che si riraggomitolava a mezz'aria.
*   IN: A0 = Player.  DISTRUGGE: nulla.
AvanzaCaduta:
	MOVEM.L	D0,-(SP)
	ADDQ.W	#1,bob_FrameCont(A0)
	MOVE.W	bob_FrameCont(A0),D0
	CMP.W	bob_AnimDelay(A0),D0
	BLT.S	.fine					; non e' ancora ora di cambiare fotogramma
	MOVE.W	bob_AnimFrame(A0),D0
	TST.W	bob_Grounded(A0)
	BNE.S	.aTerra
	; ----- in aria: la discesa scorre una volta e poi si tiene -----
	CMP.W	#CADUTA_DA_ATTER-1,D0
	BLT.S	.avanti
	CLR.W	bob_FrameCont(A0)		; tiene l'ultima: il contatore si azzera,
	BRA.S	.fine					; se no cresce per tutta la caduta
.aTerra:
	CMP.W	#CADUTA_DA_ATTER,D0
	BLT.S	.primoAtter				; stava scendendo: ha appena toccato
	CMP.W	#OMINO_CADUTA_FRAMES-1,D0
	BGE.S	.fine					; ULTIMO: si tiene, e il contatore NON si
									; azzera - e' cosi' che ScegliPosaPlayer
									; sa che l'atterraggio e' finito.
.avanti:
	ADDQ.W	#1,D0
	BRA.S	.scrivi
.primoAtter:
	MOVEQ	#CADUTA_DA_ATTER,D0
.scrivi:
	MOVE.W	D0,bob_AnimFrame(A0)
	CLR.W	bob_FrameCont(A0)
.fine:
	MOVEM.L	(SP)+,D0
	RTS

* AvanzaGiro
*   I fotogrammi del giro scorrono UNA volta e poi l'ultimo si tiene. Non e'
*   un ciclo e non ha gruppi: e' una transizione, e quando e' finita la posa
*   la lascia ScegliPosaPlayer.
*
*   SOMIGLIA A AvanzaLancio MA NON E' LUI, e la differenza e' una riga: qui
*   sull'ultimo fotogramma IL CONTATORE CONTINUA A SALIRE. AvanzaLancio esce
*   prima di toccarlo, perche' li' a dire quando mollare la posa e' il
*   cooldown; qui non c'e' nessun altro orologio, e il contatore fermo a zero
*   vorrebbe dire un giro che non finisce mai. E' lo stesso motivo per cui
*   AvanzaCaduta non azzera il contatore sull'ultimo fotogramma.
*   DOVE FERMARSI LO DICE CHI CHIAMA, in D2, e dal 20 dicembre 2026 e' l'unica
*   differenza fra i due giri che la usano. L'omino passa sempre il suo ultimo
*   fotogramma, OMINO_GIRO_FRAMES-1, cioe' il numero che prima stava scritto
*   qui: per lui non e' cambiato niente. L'armatura passa il suo ultimo, o il
*   fotogramma del fronte quando il giro e' un mezzo giro (ScegliPosaArmatura).
*   IN: A0 = Player, D2.W = il fotogramma su cui fermarsi.  DISTRUGGE: nulla.
AvanzaGiro:
	MOVEM.L	D0,-(SP)
	ADDQ.W	#1,bob_FrameCont(A0)
	MOVE.W	bob_FrameCont(A0),D0
	CMP.W	bob_AnimDelay(A0),D0
	BLT.S	.fine					; non e' ancora ora di cambiare fotogramma
	MOVE.W	bob_AnimFrame(A0),D0
	CMP.W	D2,D0
	BGE.S	.fine					; ULTIMO: si tiene, e il contatore NON si
									; azzera - e' cosi' che ScegliPosaPlayer sa
									; che il giro e' finito
	ADDQ.W	#1,D0
	MOVE.W	D0,bob_AnimFrame(A0)
	CLR.W	bob_FrameCont(A0)
.fine:
	MOVEM.L	(SP)+,D0
	RTS

* AvanzaFrenata
*   Il fotogramma della scivolata, e qui NON C'E' NESSUN CONTATORE: lo stato
*   che serve esiste gia'. bob_RampaCont sale da -FRENATA_QUADRI a zero mentre
*   si frena, quindi i quadri GIA' SCIVOLATI sono FRENATA_QUADRI + RampaCont,
*   e il fotogramma e' quel numero diviso FRENATA_DELAY.
*
*   PERCHE' NON bob_FrameCont come le altre pose: un contatore proprio sarebbe
*   una seconda copia di un fatto gia' scritto, e le due copie possono
*   discordare - basta che la frenata venga interrotta e ripresa. Cosi' invece
*   il fotogramma e' una FUNZIONE dello stato, e al quadro in cui la scivolata
*   finisce e' per forza l'ultimo.
*
*   LA DIVISIONE SI FA A SOTTRAZIONI, al massimo OMINO_FRENATA_FRAMES-1 giri:
*   DIVU costerebbe un centinaio di cicli per risparmiare tre confronti, e
*   soprattutto il ciclo non ha bisogno di sapere quanti fotogrammi ci sono -
*   si ferma sull'ultimo da solo.
*   IN: A0 = Player.  DISTRUGGE: nulla.
AvanzaFrenata:
	MOVEM.L	D0-D1,-(SP)
	MOVE.W	bob_RampaCont(A0),D0
	ADD.W	#FRENATA_QUADRI,D0		; 0..FRENATA_QUADRI: i quadri scivolati
	MOVEQ	#0,D1
.conta:
	CMP.W	#FRENATA_DELAY,D0
	BLT.S	.scrivi
	SUB.W	#FRENATA_DELAY,D0
	ADDQ.W	#1,D1
	CMP.W	#OMINO_FRENATA_FRAMES-1,D1
	BLT.S	.conta
.scrivi:
	MOVE.W	D1,bob_AnimFrame(A0)
	MOVEM.L	(SP)+,D0-D1
	RTS

* AvanzaLancio
*   Scorre una volta i fotogrammi del lancio e tiene l'ultimo finche' la posa
*   non viene lasciata, cioe' finche' bob_Cooldown non arriva a zero.
*
*   IL PASSO E' DI GRUPPO, non di posa, e lo riscrive questa routine a ogni
*   quadro, esattamente come AvanzaSalto per i suoi tre gruppi:
*     0..LANCIO_DA_SCATTO-1    carica, lenta
*     LANCIO_DA_SCATTO..       scatto, svelto
*     LANCIO_DA_FINALE..fine   finale, medio
*   Il passo lo SCEGLIE il fotogramma in cui ci si trova e lo scrive in
*   bob_AnimDelay PRIMA di qualunque uscita: cosi' chi legge quel campo piu'
*   tardi trova il passo del gruppo in cui il fotogramma sta adesso, anche
*   quando il fotogramma e' l'ultimo e la routine esce subito.
*   IN: A0 = Player.  DISTRUGGE: nulla.
AvanzaLancio:
	MOVEM.L	D0-D1,-(SP)

	; ----- il passo del gruppo in cui si trova il fotogramma -----
	MOVE.W	bob_AnimFrame(A0),D1
	MOVE.W	#LANCIO_DELAY_CARICA,D0
	CMP.W	#LANCIO_DA_SCATTO,D1
	BLT.S	.passoScelto
	MOVE.W	#LANCIO_DELAY_SCATTO,D0
	CMP.W	#LANCIO_DA_FINALE,D1
	BLT.S	.passoScelto
	MOVE.W	#LANCIO_DELAY_FINALE,D0
.passoScelto:
	MOVE.W	D0,bob_AnimDelay(A0)

	CMP.W	#OMINO_LANCIO_FRAMES-1,D1
	BGE.S	.fine					; gia' sull'ultimo: si tiene
	ADDQ.W	#1,bob_FrameCont(A0)
	MOVE.W	bob_FrameCont(A0),D0
	CMP.W	bob_AnimDelay(A0),D0
	BLT.S	.fine
	CLR.W	bob_FrameCont(A0)
	ADDQ.W	#1,D1					; D1 e' ancora il fotogramma letto in testa:
	MOVE.W	D1,bob_AnimFrame(A0)	; da li' in giu' nessuno lo tocca
.fine:
	MOVEM.L	(SP)+,D0-D1
	RTS

* AvanzaArmatura
*   I primi ARMA_N_FERMO fotogrammi sono l'armatura che si tiene su, gli altri
*   ARMA_N_VOLO sono i propulsori che spingono. Due cicli dentro lo stesso
*   foglio, e la meta' la sceglie il MOVIMENTO.
*
*   PERCHE' NON BASTA IL WRAP DI DisegnaBOB: `AND (bob_Frames-1)` riparte da 0,
*   quindi sa ciclare 0..7 e non 4..7; e abbassare bob_Frames a 4 non si puo',
*   perche' quello stesso campo e' anche il passo di riga del foglio. Percio'
*   questa posa e' ANIM_ESTERNA: il fotogramma e il contatore sono nostri.
*
*   "SI MUOVE" SI LEGGE DA IntentX/IntentY, come il "fermo" di
*   ScegliPosaPlayer: sono lo spostamento VOLUTO dal player, non quello della
*   camera. Con l'armatura la Y conta quanto la X, perche' si vola.
*
*   IL PASSO LO PORTA bob_AnimDelay, che questa routine riscrive quando cambia
*   meta': cosi' resta un campo solo a dire "ogni quanti quadri avanza", e il
*   fermo puo' andare piu' piano del volo.
*
*   IN: A0 = Player.  DISTRUGGE: nulla.
AvanzaArmatura:
	MOVEM.L	D0-D2,-(SP)

	; ----- quale meta' vuole questo quadro: D1 = primo, D0 = ultimo -----
	MOVE.W	IntentX,D2
	OR.W	IntentY,D2
	BNE.S	.vuoleVolo
	MOVE.W	#ARMA_DELAY_FERMO,bob_AnimDelay(A0)
	MOVEQ	#0,D1
	MOVE.W	#ARMA_DA_VOLO-1,D0
	BRA.S	.metaScelta
.vuoleVolo:
	MOVE.W	#ARMA_DELAY_VOLO,bob_AnimDelay(A0)
	MOVE.W	#ARMA_DA_VOLO,D1
	MOVE.W	#OMINO_ARMA_FRAMES-1,D0
.metaScelta:

	; ----- se il fotogramma non e' in questa meta', ci si mette al suo primo --
	; Senza, passando da fermo a volo resterebbe nella meta' sbagliata finche'
	; il ciclo non ci ricapita per caso, e nel frattempo conterebbe col passo
	; dell'altra.
	MOVE.W	bob_AnimFrame(A0),D2
	CMP.W	D2,D1
	BGT.S	.fuoriMeta				; primo > fotogramma: sta prima
	CMP.W	D2,D0
	BGE.S	.dentroMeta				; ultimo >= fotogramma: ci siamo
.fuoriMeta:
	MOVE.W	D1,bob_AnimFrame(A0)
	CLR.W	bob_FrameCont(A0)
	BRA.S	.fine
.dentroMeta:

	; ----- il ciclo dentro la meta' -----
	ADDQ.W	#1,bob_FrameCont(A0)
	MOVE.W	bob_FrameCont(A0),D2
	CMP.W	bob_AnimDelay(A0),D2
	BLT.S	.fine					; non e' ancora ora
	CLR.W	bob_FrameCont(A0)
	MOVE.W	bob_AnimFrame(A0),D2
	ADDQ.W	#1,D2
	CMP.W	D0,D2
	BLE.S	.scrivi					; sta ancora entro l'ultimo
	MOVE.W	D1,D2					; fine della meta': si ricomincia dal primo
.scrivi:
	MOVE.W	D2,bob_AnimFrame(A0)
.fine:
	MOVEM.L	(SP)+,D0-D2
	RTS

* ScegliPosaArmatura
*   La posa del player che indossa l'armatura: l'armatura che vola
*   (POSA_ARMATURA) oppure il suo giro (POSA_ARMA_GIRO), intero fra i due
*   profili o MEZZO fra un profilo e il fronte.
*
*   LE VISTE SONO TRE, e sono la dx di DirectionDeltas: +1 il profilo
*   destro (E, SE, NE), -1 il sinistro (W, SW, NW), 0 il fronte (N e S). E'
*   la stessa tabella da cui tools/armatura.py disegna le bande, quindi vista
*   e disegno non possono dirsi cose diverse.
*
*   IL FOGLIO DEL GIRO ha due bande e la banda e' il verso di ARRIVO, come nel
*   giro dell'omino: la 0 arriva a destra (fotogrammi: profilo sx, tre quarti
*   sx, FRONTE, tre quarti dx, profilo dx), la 1 e' lo specchio. Quindi:
*     da un profilo all'altro      0 .. fine, banda della vista voluta
*     dal fronte a un profilo      FRONTE .. fine, banda della vista voluta
*     da un profilo al fronte      0 .. FRONTE, banda che PARTE da quel profilo
*   DOVE SI FERMA non e' scritto da nessuna parte: si ricava a ogni quadro
*   dalla vista voluta e dal fotogramma. In fondo, se si vuole la vista
*   d'arrivo o se il fronte e' gia' passato; al FRONTE altrimenti, cioe' se si
*   vuole il fronte o se si vuole tornare indietro prima di averlo passato -
*   e da li' parte un mezzo giro verso la vista voluta.
*   Cambiare idea a giro passato il fronte fa finire il giro, e poi ne
*   comincia un altro: e' la regola del giro dell'omino, per non vedere un
*   lampo a meta' sequenza.
*
*   QUELLO CHE SI MOSTRAVA al quadro prima e' gia' scritto: bob_Gfx dice quale
*   foglio, bob_Banda quale riga, bob_AnimFrame quale fotogramma. Per questo,
*   in volo, bob_Banda porta l'ottante ESPLICITO e non BANDA_DA_DIREZIONE: il
*   disegno e' identico, ma cosi' la banda ricorda la vista. Una variabile
*   "vista mostrata" sarebbe la seconda copia di un fatto che c'e' gia'.
*   Il primo quadro dopo la presa il foglio e' ancora quello dell'omino, e
*   quello che si vedeva era l'armatura posata: il fronte.
*
*   Durante il giro l'armatura non si sposta in orizzontale: lo fa il blocco in
*   fondo a LeggiJoystick che inchioda il giro dell'omino.
*   IN: A0 = Player.  DISTRUGGE: nulla.
ScegliPosaArmatura:
	MOVEM.L	D0-D4/A1,-(SP)

	; ----- D4 = la vista VOLUTA, dalla direzione di questo quadro -----
	MOVE.W	bob_Direzione(A0),D3
	BSR.W	VistaOttante
	MOVE.W	D3,D4

	MOVE.L	bob_Gfx(A0),D0
	CMP.L	#OMINO_ARMAGIRO,D0
	BNE.W	.vistaDalVolo

	; ========================= UN GIRO IN CORSO =========================
	; D1 = la vista d'ARRIVO della banda: la 0 arriva a destra
	MOVEQ	#1,D1
	TST.W	bob_Banda(A0)
	BEQ.S	.arrivo
	MOVEQ	#-1,D1
.arrivo:
	; D2 = dove si ferma
	MOVE.W	#OMINO_ARMAGIRO_FRAMES-1,D2
	CMP.W	D1,D4
	BEQ.S	.fermata				; si vuole la vista d'arrivo: fino in fondo
	MOVE.W	bob_AnimFrame(A0),D0
	CMP.W	#ARMA_GIRO_FRONTE,D0
	BGT.S	.fermata				; il fronte e' passato: fino in fondo
	MOVEQ	#ARMA_GIRO_FRONTE,D2
.fermata:
	; FINITO e' arrivato li' E ci e' stato il suo tempo: AvanzaGiro sul
	; fotogramma d'arrivo non azzera il contatore, e' cosi' che lo si sa
	MOVE.W	bob_AnimFrame(A0),D0
	CMP.W	D2,D0
	BLT.S	.continua
	MOVE.W	bob_FrameCont(A0),D0
	CMP.W	bob_AnimDelay(A0),D0
	BLT.S	.continua
	; finito: si mostra la vista d'arrivo, o il fronte se ci si e' fermati li'
	MOVE.W	D1,D3
	CMP.W	#ARMA_GIRO_FRONTE,D2
	BNE.S	.confronta
	MOVEQ	#0,D3
	BRA.S	.confronta
.continua:
	; LA BANDA NON CAMBIA finche' il giro non e' finito, come per l'omino
	MOVEQ	#POSA_ARMA_GIRO,D0
	BSR.W	ApplicaPosa				; stesso foglio: non azzera niente
	BSR.W	AvanzaGiro				; D2 = dove fermarsi
	BRA.W	.fine

	; ======================= FUORI DAL GIRO =======================
.vistaDalVolo:
	MOVEQ	#0,D3					; il primo quadro dopo la presa: il fronte
	CMP.L	#OMINO_ARMA,D0
	BNE.S	.confronta
	MOVE.W	bob_Banda(A0),D3		; l'ottante del quadro prima
	BSR.W	VistaOttante

	; D3 = la vista mostrata, D4 = quella voluta
.confronta:
	CMP.W	D3,D4
	BEQ.S	.vola

	; ======================= COMINCIA UN GIRO =======================
	; LA BANDA: verso un profilo e' quella che ci arriva; verso il fronte e'
	; quella che PARTE dal profilo mostrato, cioe' quella che arriva all'altro.
	MOVEQ	#0,D1					; la banda 0 arriva a destra
	TST.W	D4
	BGT.S	.banda					; si va a destra
	BMI.S	.bandaSx				; si va a sinistra
	TST.W	D3						; si va al fronte: da quale profilo?
	BMI.S	.banda					; da sinistra: la banda 0 ci parte
.bandaSx:
	MOVEQ	#1,D1
.banda:
	MOVE.W	D1,bob_Banda(A0)
	MOVEQ	#POSA_ARMA_GIRO,D0
	BSR.W	ApplicaPosa
	; IL FOTOGRAMMA DI PARTENZA SI SCRIVE QUI e non si lascia ad ApplicaPosa:
	; lei azzera solo se il foglio cambia, e un giro puo' cominciare subito
	; dopo un altro - mezzo giro fino al fronte, poi mezzo giro verso l'altro
	; lato - col foglio gia' legato e il contatore rimasto alto. Si parte dal
	; FRONTE se e' il fronte che si mostrava, dal fotogramma 0 se no.
	MOVEQ	#0,D0
	TST.W	D3
	BNE.S	.partenza
	MOVEQ	#ARMA_GIRO_FRONTE,D0
.partenza:
	MOVE.W	D0,bob_AnimFrame(A0)
	CLR.W	bob_FrameCont(A0)
	; dove si ferma: in fondo verso un profilo, al fronte verso il fronte
	MOVE.W	#OMINO_ARMAGIRO_FRAMES-1,D2
	TST.W	D4
	BNE.S	.giraFino
	MOVEQ	#ARMA_GIRO_FRONTE,D2
.giraFino:
	BSR.W	AvanzaGiro
	BRA.S	.fine

	; ============================ VOLA ============================
.vola:
	MOVE.W	bob_Direzione(A0),bob_Banda(A0)	; l'ottante, esplicito
	MOVEQ	#POSA_ARMATURA,D0
	BSR.W	ApplicaPosa
	BSR.W	AvanzaArmatura
.fine:
	MOVEM.L	(SP)+,D0-D4/A1
	RTS

* VistaOttante
*   D3.W = ottante -> D3.W = la sua dx in DirectionDeltas: +1 il profilo
*   destro, -1 il sinistro, 0 il fronte. L'AND tiene l'indice dentro la
*   tabella qualunque cosa arrivi, come fa Proiettile con la stessa tabella.
*   DISTRUGGE: A1.
VistaOttante:
	AND.W	#7,D3
	LSL.W	#2,D3					; quattro byte a riga: dx e dy
	LEA		DirectionDeltas,A1
	MOVE.W	(A1,D3.W),D3
	RTS
