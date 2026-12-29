; Input.i - Joystick e tastiera
; Incluso da Gioco.s: contiene solo codice/dati, la SECTION la dichiara Gioco.s.


* LEGGI JOYSTICK
LeggiJoystick:
	movem.l D0-D3/A0-A1,-(SP)

	MOVE.W	#0,ScrllX	; inizializzo lo spostamento orizzontale
	MOVE.W	#0,ScrllY	; inizializzo lo spostamento verticale
	MOVE.W	#0,UpNow	; azzero lo stato del tasto salto per questo frame
	MOVE.W	#0,DownNow	; e quello del tasto giu', che sceglie l'idle frontale

	IFNE	PROFILING
; --- scroll automatico (tasto 6): carico IDENTICO a ogni prova ---------------
; Scrive arrow_rx/arrow_sx, cioe' entra dove entrerebbe la tastiera: tutto
; quello che sta a valle non si accorge della differenza.
; Il periodo NON puo' essere corto: RettangoloScrollNelCentro azzera ScrllX
; finche' bob_X non e' ESATTAMENTE CENTER_X, quindi il player prima deve
; camminare fino al centro e solo dopo la camera comincia a scorrere. Con 64
; quadri per verso il tempo finiva prima di arrivarci e lo scroll non partiva
; mai. 2^8 = 256 quadri, circa 5 secondi per lato.
AUTOSCROLL_BIT		EQU		8
	TST.B	AutoScrollOn
	BEQ.S	.auto_fine
	ADDQ.W	#1,AutoScrollCnt
	MOVE.W	AutoScrollCnt,D3
	BTST	#AUTOSCROLL_BIT,D3
	SNE		arrow_rx
	SEQ		arrow_sx
.auto_fine:
	ENDC
	; Mappatura bit dopo NOT:
	; Bit 0 = Destra
	; Bit 1 = Sinistra
	; Bit 8 = Basso
	; Bit 9 = Alto

	MOVE.W	$DFF00C,D3	; JOY1DAT
	BTST.L	#1,D3		; il bit 1 ci dice se si va a destra
	BEQ.S	.NODESTRA	; se vale zero non si va a destra
	ADDQ.W	#1,ScrllX	;
	BRA.S	.CHECK_Y	; vai al controllo della Y
.NODESTRA:
	BTST	#9,D3		; il bit 9 ci dice se si va a sinistra
	BEQ.S	.CHECK_Y	; se vale zero non si va a sinistra
	SUBQ.W	#1,ScrllX	;
.CHECK_Y:
	MOVE.W	D3,D2		; copia il valore del registro
	LSR.W	#1,D2		; fa scorrere i bit di un posto verso destra
	EOR.W	D2,D3		; esegue l'or esclusivo. Ora possiamo testare
	BTST	#8,D3		; testiamo se va in alto
	BEQ.S	.NOALTO		; se no, controlla giu'
	MOVE.W	#1,UpNow	; su = richiesta salto (platform)
	SUBQ.W	#1,ScrllY	; su = -1 (usato in 8-direzioni)
	BRA.S	.ENDJOYST
.NOALTO:
	BTST	#0,D3		; testiamo se va in basso
	BEQ.S	.ENDJOYST	; se no, finito
	MOVE.W	#1,DownNow	; giu' = idle rivolto allo schermo (platform)
	ADDQ.W	#1,ScrllY	; giu' = +1 (usato in 8-direzioni)
.ENDJOYST:
;--- POLLING TASTIERA --------------------------------------
; Le flag arrow_* sono settate da ProcessaFrecce alla pressione
; e azzerate al rilascio. Qui le leggiamo ogni frame per generare
; movimento continuo finche' il tasto resta premuto.
; Nota: i tasti freccia possono sommarsi al joystick (entrambi
; settano +1/-1 sulla stessa variabile), quindi se premi joystick
; destra E freccia destra contemporaneamente non si raddoppia: il
; valore si limita comunque a +/-1 perche' usiamo flag binarie.
	TST.b	arrow_up
	BEQ.s	.no_kup
	MOVE.w	#1,UpNow	; freccia su = salto (platform)
	SUBQ.W	#1,ScrllY	; su = -1 (8-direzioni)
.no_kup:
	TST.b	arrow_dn
	BEQ.s	.no_kdn
	MOVE.W	#1,DownNow	; freccia giu' = idle rivolto allo schermo (platform)
	ADDQ.W	#1,ScrllY	; giu' = +1 (8-direzioni)
.no_kdn:

	tst.b	arrow_sx
	beq.s	.no_ksx
	move.w	#-1,ScrllX
.no_ksx:
	tst.b	arrow_rx
	beq.s	.no_krx
	move.w	#1,ScrllX
.no_krx:

	; In platform il movimento verticale viene da gravita'/salto, NON dall'input:
	; azzera ScrllY cosi' direzione sprite, gate e scroll non vedono su/giu' da input.
	; In 8-direzioni invece ScrllY resta e muove il player in lockstep.
	TST.W	GravityOn
	BEQ.S	.keepInputY
	CLR.W	ScrllY
.keepInputY:

	LEA		Player,A0

	; QUI SI SCRIVEVA bob_IsMoving, normalizzato a 0 o 1 da ScrllX/ScrllY.
	; Non si scrive piu': dal 6 dicembre 2026 quel campo lo possiede la POSA, e
	; lo scrive ApplicaPosa leggendo posa_Modo. Con due scrittori vinceva
	; l'ultimo per ordine di chiamata, che e' il genere di dipendenza che non
	; si vede leggendo una routine sola. Il motivo per cui la normalizzazione
	; esisteva resta valido e vale la pena ricordarlo: ScrllX e ScrllY valgono
	; $FFFF, 0 o 1, e un MOVE+OR scriveva $FFFF appena una era -1, cioe' un
	; NEGATIVO, che per DisegnaBOB vuol dire ANIM_ESTERNA e inchiodava
	; l'animazione in tutte le direzioni con una componente negativa.

	; LA DIREZIONE NON SI CALCOLA PIU' QUI MA DOPO LA RAMPA, ed e' il 13
	; dicembre che l'ha spostata. Il motivo e' la frenata: mentre si frena il
	; verso che conta e' quello in cui si sta ANCORA scivolando, non il tasto
	; che e' appena stato premuto. Calcolandola prima, girandosi a tutta
	; velocita' l'omino si ribaltava sul posto nello stesso quadro in cui
	; cominciava a frenare, cioe' scivolava all'indietro guardando avanti.
	; Fuori dalla frenata e' lo STESSO conto di prima, perche' il verso che
	; arriva alla tabella e' lo stesso: vedi la nota la' sotto.

	; ===================== LA RAMPA DEL PASSO =====================
	; Due velocita': si parte a PASSO_LENTO e dopo RAMPA_QUADRI quadri di
	; movimento CONTINUO nello stesso verso si passa a PASSO_VELOCE.
	; QUESTO E' IL PUNTO GIUSTO e non e' per comodita': qui ScrllX e' definitivo
	; (lo azzerano le righe in testa a questa routine e lo scrivono tastiera e
	; joystick qui sopra; dopo di qui, fino a RettangoloScrollNelCentro, nessuno
	; lo tocca piu'), e la direzione del bob e' GIA' stata decisa poche righe
	; sopra, che e' obbligatorio: DirLookupTable si indicizza con ScrllX in
	; -1/0/+1 e da qui in giu' ScrllX vale anche +-2.
	;
	; LE TRE COSE CHE AZZERANO LA RAMPA, e nessuna costa un fronte da ricordare:
	;   fermarsi   -> ScrllX = 0
	;   girarsi    -> verso diverso da bob_RampaDir
	;   atterrare  -> in aria bob_RampaDir va a 0, e 0 e' diverso da qualunque
	;                 verso, quindi il primo quadro a terra cade da se' nel ramo
	;                 "girato". NON c'e' un rilevatore di atterraggio qui: il
	;                 fronte di bob_Grounded esiste gia' nel progetto
	;                 (bob_GroundedPrev, lo consuma SuonoPassi) e scriverne un
	;                 secondo vorrebbe dire tenerne in pari due.
	;
	; IN ARIA IL CONTATORE SI CONGELA, e non e' una dimenticanza: e' la
	; fotografia allo stacco. Un contatore fermo da' un passo fermo, quindi un
	; salto lungo come la corsa con cui e' partito, senza un terzo campo da
	; mantenere. Girarsi a mezz'aria non rallenta: in volo comanda lo stacco.
	;
	; IN 8 DIREZIONI (GravityOn=0) bob_Grounded resta 0, quindi la rampa resta
	; inerte e il passo resta PASSO_LENTO = il passo di sempre. E' voluto: li'
	; IntentY e' in lockstep con ScrllY, e scalare solo la X storcerebbe le
	; diagonali. La modalita' di prova continua a muoversi come prima.
	MOVE.W	ScrllX,D0				; verso richiesto: -1, 0, +1
	MOVE.W	bob_RampaCont(A0),D1	; la rampa come sta adesso
	TST.W	bob_Grounded(A0)
	BEQ.S	.rampaInAria
	CMP.W	bob_RampaDir(A0),D0
	BEQ.S	.rampaStesso			; stesso verso di prima (0 compreso)
	TST.W	D0
	BEQ.S	.rampaMolla				; ha mollato il tasto
	TST.W	bob_RampaDir(A0)
	BEQ.S	.rampaAzzera			; non veniva da nessun verso (atterraggio,
									; o si riparte da fermi): niente da frenare
	BRA.S	.rampaMolla				; SI E' GIRATO: prima frena nel verso vecchio
.rampaStesso:
	TST.W	D0
	BEQ.S	.rampaAzzera			; fermo da fermo
	TST.W	D1
	BPL.S	.rampaSale
	ADD.W	#RAMPA_QUADRI,D1		; riprende DALLA frenata, non da zero
.rampaSale:
	CMP.W	#RAMPA_QUADRI,D1
	BGE.S	.rampaPronta			; matura: non si conta all'infinito
	ADDQ.W	#1,D1
	MOVE.W	D1,bob_RampaCont(A0)
	BRA.S	.rampaPronta
.rampaMolla:
	; Qui ci si arriva per due strade che vogliono la stessa cosa: aver mollato
	; il tasto, e aver premuto il verso opposto. In tutti e due i casi, se si
	; stava CORRENDO, prima si frena.
	TST.W	D1
	BMI.S	.frenaAvanti			; sta gia' frenando
	CMP.W	#RAMPA_QUADRI,D1
	BLT.S	.rampaAzzera			; camminava soltanto: si ferma secco
	MOVE.W	#-FRENATA_QUADRI,D1		; correva: comincia la frenata
	BRA.S	.frenaScrivi
.frenaAvanti:
	ADDQ.W	#1,D1
	BEQ.S	.rampaAzzera			; frenata finita: adesso e' davvero fermo,
									; e se si era girato il verso nuovo entra
									; qui sotto con D0 come sta
.frenaScrivi:
	MOVE.W	D1,bob_RampaCont(A0)
	MOVE.W	bob_RampaDir(A0),D0		; si continua a scivolare nel verso vecchio
	BRA.S	.rampaPronta
.rampaInAria:
	MOVE.W	#0,bob_RampaDir(A0)		; il contatore NO: resta quello dello stacco
	BRA.S	.rampaPronta
.rampaAzzera:
	MOVEQ	#0,D1
	MOVE.W	D1,bob_RampaCont(A0)
	MOVE.W	D0,bob_RampaDir(A0)
.rampaPronta:

	; ---- LA DIREZIONE, col verso che e' uscito dalla rampa ----
	; Indice nella tabella = (ScrllY+1)*3 + (verso+1)
	;            verso:   -1     0     +1
	;   ScrllY=-1:    NW(5)  N(6)  NE(7)
	;   ScrllY= 0:     W(4)  --    E(0)
	;   ScrllY=+1:    SW(3)  S(2)  SE(1)
	; Se si e' fermi (centro tabella) la direzione NON si tocca: il player
	; conserva l'ultimo verso di movimento, che e' quello che sceglie la banda
	; dell'idle.
	;
	; IL VERSO E' D0 E NON PIU' ScrllX, ed e' tutta la differenza: fuori dalla
	; frenata i due valori sono lo stesso numero - nessun ramo della rampa
	; tocca D0 tranne .frenaScrivi - quindi il conto e' identico a prima;
	; durante la frenata D0 e' il verso in cui si scivola, che e' quello che
	; l'omino deve continuare a guardare. D0 qui vale ancora -1/0/+1: la
	; moltiplicazione per il passo viene dopo.
	MOVE.W	ScrllY,D3
	ADDQ.W	#1,D3					; (ScrllY+1), 0..2
	MULU.W	#3,D3
	MOVE.W	D0,D2
	ADDQ.W	#1,D2					; (verso+1), 0..2
	ADD.W	D2,D3					; indice 0..8
	LEA		DirLookupTable,A1
	MOVE.B	(A1,D3.W),D3			; direzione 0..7, oppure 255 se fermo
	CMPI.B	#255,D3
	BEQ.S	.no_dir_update
	AND.W	#$FF,D3					; byte -> word, esteso con zeri
	MOVE.W	D3,bob_Direzione(A0)
.no_dir_update:
	; D1 = la rampa di questo quadro su OGNI percorso. Il passo ne discende e
	; finisce in bob_Speed: da li' in poi "quanti px sposta questo bob in un
	; quadro" si legge in un posto solo, player e nemici allo stesso modo.
	MOVE.W	#PASSO_LENTO,D2
	CMP.W	#RAMPA_QUADRI,D1
	BLT.S	.passoScelto
	MOVE.W	#PASSO_VELOCE,D2
.passoScelto:

	; DUE MOMENTI IN CUI IL PLAYER NON SI SPOSTA, e sono la stessa idea:
	;   l'ATTERRAGGIO da caduta - chi arriva da sopra si accovaccia e si rialza,
	;     e se scivolasse mentre e' piegato l'atterraggio non peserebbe niente;
	;   il GIRO - se si muovesse mentre mostra ancora il profilo vecchio
	;     pattinerebbe, che e' il difetto che la frenata ha appena tolto. Qui
	;     valgono TUTTI i fotogrammi, non una coda: il giro e' corto e intero.
	;     Vale per i due giri, quello dell'omino e quello dell'armatura: in volo
	;     si toglie solo l'orizzontale, e su e giu' restano liberi.
	; Tutti e due si riconoscono dal foglio legato (e l'atterraggio anche dal
	; fotogramma), cioe' dallo stesso stato che legge ScegliPosaPlayer per
	; sapere quando lasciare la posa: non serve una variabile "sto atterrando"
	; o "sto girando" da tenere in pari con la posa.
	; QUI SI LEGGE LO STATO DEL QUADRO PRECEDENTE, perche' la posa di questo
	; quadro la sceglie ScegliPosaPlayer molto piu' tardi. E' voluto e si paga
	; UN quadro: il primo del giro il player lo fa ancora di moto, cioe' un
	; pixel a passo lento. L'atterraggio dura nove quadri e il giro otto.
	MOVE.L	bob_Gfx(A0),D3
	CMP.L	#OMINO_LANCIO,D3
	BEQ.S	.forsePasso
	CMP.L	#OMINO_GIRO,D3
	BEQ.S	.inchioda
	CMP.L	#OMINO_ARMAGIRO,D3
	BEQ.S	.inchioda
	CMP.L	#OMINO_CADUTA,D3
	BNE.S	.siMuove
	MOVE.W	bob_AnimFrame(A0),D3
	CMP.W	#CADUTA_DA_ATTER,D3
	BLT.S	.siMuove
.inchioda:
	MOVEQ	#0,D0					; ne' verso ne' passo
	MOVE.W	#PASSO_LENTO,D2
	MOVE.W	D0,bob_RampaCont(A0)	; e la rampa riparte da zero quando si
	MOVE.W	D0,bob_RampaDir(A0)		; ricomincia a camminare
	BRA.S	.siMuove

	; IL PASSO DEL LANCIO: qui il movimento non si toglie, SI METTE. Chi tira
	; sposta il peso in avanti, e per i fotogrammi LANCIO_PASSO_DA..A il player
	; avanza nel verso in cui guarda anche se il giocatore non preme niente -
	; il verso lo dice bob_UltimaDirX, che e' lo stesso che sceglie la banda e
	; che decide da che parte vola la pietra, quindi i tre non possono
	; discordare.
	; La rampa si azzera lo stesso: finito il lancio si riparte da passo lento,
	; non si eredita una corsa che qui non c'e' stata.
.forsePasso:
	MOVE.W	bob_AnimFrame(A0),D3
	CMP.W	#LANCIO_PASSO_DA,D3
	BLT.S	.siMuove
	CMP.W	#LANCIO_PASSO_A,D3
	BGT.S	.siMuove
	MOVE.W	bob_UltimaDirX(A0),D0
	MOVE.W	#LANCIO_PASSO,D2
	MOVE.W	#0,bob_RampaCont(A0)
	MOVE.W	#0,bob_RampaDir(A0)
.siMuove:

	MOVE.W	D2,bob_Speed(A0)

	; ScrllX porta il verso E il passo, perche' e' due numeri in uno: lo
	; spostamento del PLAYER (via IntentX) e quello della CAMERA (lo legge
	; ControllaBordi). Devono essere lo stesso valore: se la camera scorresse
	; di 1 e il player di 2, il player uscirebbe dal centro e lo scroll non lo
	; riprenderebbe piu'.
	MULS.W	D2,D0					; verso * passo
	MOVE.W	D0,ScrllX
	MOVE.W	D0,IntentX
	MOVE.W	ScrllY,IntentY	; 8-direzioni: lockstep. In platform ScrllY=0 qui e IntentY lo sovrascrive la fisica.

	; LA POSA NON SI SCEGLIE PIU' QUI, e non e' un trasloco di comodo: per
	; decidere fra idle, cammino, corsa, salto e lancio servono bob_Grounded e
	; bob_VelY AGGIORNATI e bob_Cooldown appena decrementato, e a questo punto
	; del quadro sono ancora quelli di ieri - la fisica gira alla riga 286 di
	; Gioco.s e Proiettile alla 344. Con i valori vecchi il primo quadro di
	; salto mostrerebbe la caduta. La sceglie ScegliPosaPlayer, chiamata dopo
	; Proiettile; qui resta solo l'input, che e' il mestiere di questa routine.

	MOVEM.l (SP)+,D0-D3/A0-A1
	RTS
; LeggiTastiera
;   Legge UN keycode dalla CIA-A (se disponibile),
;   decodifica e aggiorna ScrollX / ScrollY.
;   Registri modificati: d0, d1  (salvati/ripristinati)
LeggiTastiera:
	movem.l D0-D1,-(SP)

;--- Controlla se c'è un tasto in arrivo --------
	move.b  $BFED01,D0		; lettura ICR azzera i flag
	btst	#3,D0			; bit 3 = SP (keyboard data ready)
	beq		.no_key			; nessun tasto → esci

;--- Leggi il keycode grezzo dalla CIA-A --------
	move.b  $BFEC01,D0		; byte grezzo (bit invertiti, ruotato)

;--- Decodifica: NOT + ROR ----------------------
; Il keyboard controller Amiga invia i bit:
;   key[6],key[5]...key[0],release  (MSB first, active low)
; CIA-A li memorizza in SDR con bit 7 = primo bit ricevuto.
; NOT inverte la polarità, ROR #1 porta il release in bit 7.
	not.b   D0				; step 1: inverti polarità
	ror.b   #1,D0			; step 2: ruota → bit7=release, bit6-0=keycode

;--- Handshake obbligatorio ---------------------
; Dopo la lettura bisogna segnalare alla tastiera
; che il byte è stato ricevuto: SP in output per ~85μs,
; poi di nuovo in input. Senza questo la tastiera si blocca.
	move.b  $BFEE01,D1
	or.b	#$40,D1
	move.b  D1,$BFEE01		; SP → modalità output (bit 6 = 1)

	move.w  #150,D1			; ~85μs a 7.09 MHz ≈ 600 cicli
.ack:
	dbf		D1,.ack			; busy wait (3 cicli × 151 ≈ 453 cicli, ok)

	move.b  $BFEE01,D1
	and.b   #$BF,d1
	move.b  D1,$BFEE01		; SP → modalità input (bit 6 = 0)
	;--- Processa frecce ----------------------------
	bsr	 ProcessaFrecce

.no_key:
	movem.l (SP)+,D0-D1
	rts

; ProcessaFrecce
;   Input : d0.b = keycode decodificato
;			  bit7 = 0 pressione, 1 rilascio
;			  bit6-0 = codice tasto
;   Output: aggiorna arrow_*
;			non scrive ScrollX, ScrollY che vengono scritti
;			da LeggiJoystick
;   Registri modificati: d2 (salvato/ripristinato)
ProcessaFrecce:
	movem.l	D1-D2,-(SP)

	move.b	D0,D2
	and.b	#$7F,D2		 ; isola codice (senza bit rilascio)

	; Determina il valore da scrivere nella flag:
	;   pressione (bit7=0) -> 1
	;   rilascio  (bit7=1) -> 0
	moveq	#0,D1
	btst	#KEY_RELEASE_BIT,D0
	bne.s	.is_release
	moveq	#1,D1			; pressione: scriveremo 1 nella flag
.is_release:
	; (rilascio: d1 resta 0, scriveremo 0 nella flag)

;--- Identifica quale tasto e aggiorna la flag relativa ---
	cmp.b	#RAWKEY_UP,D2
	bne.s	.k_down
	move.b	D1,arrow_up
	bra.w	.done

.k_down:
	cmp.b	#RAWKEY_DOWN,D2
	bne.s	.k_left
	move.b	D1,arrow_dn
	bra.w	.done

.k_left:
	cmp.b	#RAWKEY_LEFT,D2
	bne.s	.k_right
	move.b	D1,arrow_sx
	bra.w	.done

.k_right:
	cmp.b	#RAWKEY_RIGHT,D2
	bne.s	.k_space
	move.b	D1,arrow_rx
	bra.w	.done

.k_space:
	cmp.b	#RAWKEY_SPACE,D2
	bne.s	.k_night
	move.b	D1,key_space
	bra.w	.done

.k_night:
	cmp.b	#RAWKEY_N,D2
	bne.s	.k_music
	; D1 = 1 (premuto) o 0 (rilasciato)
	; Toggle solo al "press" (edge): se NightKeyPrev=0 e D1=1, toggle
	tst.b	D1
	beq.s	.n_release				; rilasciato -> aggiorna prev e basta
	tst.b	NightKeyPrev
	bne.s	.n_release				; era gia' premuto -> no edge
	; Edge press: toggle NightMode
	eori.b	#1,NightMode
	; il darkplane statico va ridisegnato: e' l'unico momento in cui serve
	MOVEM.L	D0-D7/A0-A2,-(SP)
	LEA		$DFF000,A6
	BSR.W	PathBBuildDark
	MOVEM.L	(SP)+,D0-D7/A0-A2
.n_release:
	move.b	D1,NightKeyPrev

.k_music:
	cmp.b	#RAWKEY_M,D2
	bne.s	.k_gravity
	; D1 = 1 (premuto) o 0 (rilasciato)
	; Toggle solo al "press" (edge): se MusicKeyPrev=0 e D1=1, toggle
	tst.b	D1
	beq.s	.m_release				; rilasciato -> aggiorna prev e basta
	tst.b	MusicKeyPrev
	bne.s	.m_release				; era gia' premuto -> no edge
	; Edge press: toggle MusicOn
	eori.b	#1,MusicOn
	; Se MusicOn appena cambiato, dovremo gestirlo nel main loop
	; (= start/stop player). Per ora basta cambiare il flag.
.m_release:
	move.b	D1,MusicKeyPrev
.k_gravity:
	cmp.b	#RAWKEY_G,D2
	bne.s	.k_quadrante
	; D1 = 1 (premuto) o 0 (rilasciato); toggle solo sul fronte di pressione
	tst.b	D1
	beq.s	.g_release				; rilasciato -> aggiorna prev e basta
	tst.b	GravKeyPrev
	bne.s	.g_release				; era gia' premuto -> no edge
	; Edge press: inverti gravita' (platform <-> 8 direzioni)
	eori.w	#1,GravityOn
	clr.w	Player+bob_VelY				; reset stato fisica (rilevante al rientro in platform)
	clr.w	Player+bob_FracY
	clr.w	UpPrev
	clr.w	Player+bob_Grounded
	clr.w	Player+bob_RampaCont		; si rientra camminando piano, in entrambi
										; i versi: con la rampa matura e Grounded
										; a zero, in 8 direzioni si andrebbe a
										; PASSO_VELOCE con le diagonali storte.
.g_release:
	move.b	D1,GravKeyPrev

; --- tasti di prova degli strumenti del pannello ---
; Nel gioco non c'e' ancora chi comanda schermo, spie e lancetta: finche' non
; c'e', si guardano da qui. Quando arriveranno i veri clienti questi tre
; blocchi si tolgono, non si tengono "per sicurezza".
.k_quadrante:
	cmp.b	#RAWKEY_Q,D2
	bne.s	.k_schermo
	tst.b	D1
	beq.s	.q_release
	tst.b	QuadKeyPrev
	bne.s	.q_release
	; Edge press: la posizione dopo (ovest, nord, est, sud-sud-est)
	addq.w	#1,QuadranteObiettivo
	and.w	#3,QuadranteObiettivo
.q_release:
	move.b	D1,QuadKeyPrev

.k_schermo:
	cmp.b	#RAWKEY_S,D2
	bne.s	.k_spie
	tst.b	D1
	beq.s	.s_release
	tst.b	SchermoKeyPrev
	bne.s	.s_release
	; Edge press: neve, poi le cinque immagini, poi di nuovo neve
	addq.w	#1,SchermoModo
	cmp.w	#SCHERMO_IMMAGINI,SchermoModo
	bls.s	.s_release
	clr.w	SchermoModo
.s_release:
	move.b	D1,SchermoKeyPrev

.k_spie:
	cmp.b	#RAWKEY_L,D2
	bne.s	.k_lettera
	tst.b	D1
	beq.s	.l_release
	tst.b	SpieKeyPrev
	bne.s	.l_release
	; Edge press: una spia in piu' a ogni pressione, poi si ricomincia da zero.
	; D0 lo usa il ciclo che ha letto la tastiera: si salva.
	move.l	D0,-(sp)
	move.w	SpieAccese,D0
	cmp.w	#(1<<SPIE_TOT)-1,D0
	bne.s	.l_avanti
	moveq	#0,D0
	bra.s	.l_scrivi
.l_avanti:
	add.w	D0,D0
	or.w	#1,D0
.l_scrivi:
	move.w	D0,SpieAccese
	move.l	(sp)+,D0
.l_release:
	move.b	D1,SpieKeyPrev

.k_lettera:
	cmp.b	#RAWKEY_A,D2
	bne.s	.k_prof
	tst.b	D1
	beq.s	.a_release
	tst.b	LetteraKeyPrev
	bne.s	.a_release
	; Edge press: A, B, C ... Z, spazio, e si ricomincia. Lo spazio e' il glifo
	; vuoto, quindi e' anche il modo di SPEGNERE il quadrato: non serve un flag
	; a parte. D0 lo usa il ciclo che ha letto la tastiera: si salva.
	move.l	D0,-(sp)
	move.w	LetteraDestra,D0
	cmp.w	#'A',D0
	bcs.s	.a_riparte				; sotto la A (lo spazio) -> si riaccende
	cmp.w	#'Z',D0
	bcc.s	.a_spegne				; alla Z -> spazio
	addq.w	#1,D0
	bra.s	.a_scrive
.a_riparte:
	move.w	#'A',D0
	bra.s	.a_scrive
.a_spegne:
	move.w	#' ',D0
.a_scrive:
	move.w	D0,LetteraDestra
	move.l	(sp)+,D0
.a_release:
	move.b	D1,LetteraKeyPrev

; La label sta FUORI dal condizionale: .k_lettera ci salta sempre, anche
; quando l'harness e' escluso dalla build.
.k_prof:
	IFNE	PROFILING
	cmp.b	#RAWKEY_P,D2
	bne.s	.k_reset
	; D1 = 1 (premuto) o 0 (rilasciato); toggle solo sul fronte di pressione
	tst.b	D1
	beq.s	.p_release
	tst.b	ProfKeyPrev
	bne.s	.p_release
	; Edge press: mostra/nascondi i numeri del profilo.
	; Mentre sono mostrati la misura e' CONGELATA (vedi FineLavoro), cosi'
	; i valori che leggi restano quelli accumulati giocando e non vengono
	; sporcati dal costo del disegno dei numeri stesso.
	eori.b	#1,ProfShow
	; Spegnendo P il blocco del monitor va tolto dal pannello. Qui si alza solo
	; un flag: il ripristino e' un blit, vuole A6 e un punto sicuro del quadro,
	; e il gestore della tastiera non e' ne' l'uno ne' l'altro.
	tst.b	ProfShow
	bne.s	.p_release
	move.b	#1,ProfPanRipara
.p_release:
	move.b	D1,ProfKeyPrev

.k_reset:
	cmp.b	#RAWKEY_R,D2
	bne.s	.k_auto
	; Azzera WorstLines, DropCount e tutto ProfWorst. Serve perche' gli
	; high-water sono STICKY: un solo frame anomalo (avvio, cambio scena,
	; un hiccup qualsiasi) resta appiccicato per sempre e falsa la lettura.
	; Uso: premi R, gioca il caso che vuoi misurare, poi premi P e leggi.
	tst.b	D1
	beq.s	.r_release
	tst.b	ResetKeyPrev
	bne.s	.r_release
	move.w	#1,WorstReset
.r_release:
	move.b	D1,ResetKeyPrev

; Tasto 6: la camera cammina da sola, avanti e indietro. Serve perche' due
; misure fatte giocando a mano NON si confrontano: il 2 settembre WO 338 contro
; WO 108 raccontavano quanto si era giocato, non la configurazione. E quando la
; prova deforma l'immagine, giocare non e' nemmeno possibile.
; Vive dentro IFNE PROFILING come il resto dell'harness: in una build senza
; profiler non esiste.
.k_auto:
	cmp.b	#RAWKEY_6,D2
	bne.s	.done
	tst.b	D1
	beq.s	.a6_release
	tst.b	AutoKeyPrev
	bne.s	.a6_release
	eori.b	#1,AutoScrollOn
.a6_release:
	move.b	D1,AutoKeyPrev
	ENDC
.done:

	movem.l	(SP)+,D1-D2
	rts
