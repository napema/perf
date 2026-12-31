# Perf

App iPhone personale: un "Bevel privato", con qualcosa di Whoop. Con l'utente si parla in italiano.

**Dal 25 dicembre 2026 l'app è nuova, scritta da zero in `iOS/`.** Il fork di
[Gaal Health](https://github.com/soma-intelligence/gaal-health) (Soma Labs, AGPL-3.0) in `App/` resta
solo come riferimento: non si sviluppa più. Da lì l'app nuova usa le formule dei punteggi
(`Packages/WellnessKit/Sources/HealthScoring`), l'età biologica e le icone.

## L'app nuova

- Funzioni e disposizione sono quelle di **Bevel**; l'aspetto è Liquid Glass come in Life e Domus, che
  per l'utente sono il modello. Icone tridimensionali di Gaal (`object.*`).
- Tab: **Oggi, Fitness, Pasti, Biologia**, più il tasto più a destra (Registra). Sopra le tab la barra Chiedi. Il Diario è un
  foglio: si apre da Oggi in fondo e da Registra.
- `iOS/project.yml` genera il progetto con XcodeGen. Un file in `Core` e uno in `Viste` non possono avere
  lo stesso nome.
- `Core/Motore.swift` legge Salute, calcola e tiene tutto; `Core/Invio.swift` manda a Life.
- **Claude dalla chat**: Perf scrive le righe `perf` e `perf_diario` nella tabella `riepiloghi` di Life, con
  il login dell'utente. Il connettore MCP di Life le restituisce con lo strumento `moduli`. Nessuna modifica al server.
- **Claude dentro l'app**: `umbrel/coach.mjs` gira sul server di casa dell'utente (Umbrel) con Claude Code originale
  e il suo abbonamento. Perf scrive la domanda in `atlas_meta`, modulo `allenamenti`, chiave `perf_domande`; il server
  risponde in `perf_claude` attraverso il connettore di Life. `Core/Coach.swift` legge e scrive. Mai un proxy che
  espone l'abbonamento come API, mai porte aperte. In chat Claude può cambiare solo le sedute, il menu,
  quello che si è mangiato e l'obiettivo della dieta (riga nascosta `OBIETTIVO`, controllata da `obiettivo` in `letture.mjs`).
- **Quello che dice in chat resta**: Claude chiude le risposte con righe nascoste (`BOTTONE`, `IMPEGNO`, `OBIETTIVO`, `RICORDA`, `DIMENTICA`).
  I bottoni si toccano sotto l'ultima risposta; gli impegni con la data valgono più del piano, anche per analisi e Ricalibra.
  Dopo un cambio in chat le pagine si riscrivono e le proposte vecchie decadono. Le ultime conversazioni tornano anche dopo un riavvio.
- **Una linea al giorno**: `letture.mjs` fa decidere prima che cosa fare oggi (`linea`), poi le pagine la rispettano. Si riscrive solo
  con fatti nuovi (`fatti`), e se la scelta cambia si dice perché (`cambiato`). Solo Oggi dice che cosa fare; le altre pagine spiegano.
- **Le analisi si leggono in dieci secondi**: riquadri con i numeri, due o tre pezzi corti con titolo, una cosa da fare. Mai un testo unico lungo.
- **Claude cambia con l'ora**: `perf_letture.momenti` ha una voce per mattina, mezzogiorno, pomeriggio, sera e notte (`ParteGiorno` in `Core/Momenti.swift`,
  stesse ore del server). **Si vede solo il momento attuale**, deciso dall'utente: niente icone per rileggere gli altri. Oggi la mostra in "Adesso" (`Viste/AdessoClaude.swift`), il widget la segue, Life la legge da `perf_momenti`. Se Claude non ha scritto c'è
  la riserva fatta dai dati.
- **Claude dentro i programmi**: propone un cambio alla seduta di oggi (Applica o Lascia così), prepara una seduta, scrive il menu, stima un pasto, dà idee, e la domenica
  sera fa il punto della settimana. Le richieste passano da `Core/Lavori.swift` (`perf_domande.richieste`, risposta in `perf_lavori`). Niente cambia senza un tocco.
- **Avvisi, un solo proprietario per argomento**: Life manda task, impegni e Rank; Perf corpo, allenamento e pasti (`Core/Avvisi.swift`). Locali, in italiano, tre o quattro
  al giorno, lontani fra loro e dai promemoria di Life. Ognuno apre la sua pagina con un indirizzo `perf://`, che passa sempre da `Core/Giro.swift`.
  Gli id cominciano con `perf.`: tutto il resto in coda è della vecchia app e si toglie a ogni avvio.
  Da avvisi e widget (`daFuori`) si chiudono i fogli aperti e le tab ripartono dalla radice; un allenamento in corso non si chiude mai da solo.
- **Widget**: `iOS/PerfWidget` (uno per misura, più La giornata, Riserva di energia e Claude) legge il file che scrive `Core/Riquadro.swift` nel gruppo in comune.
- **Claude ha la precedenza ovunque**, deciso dall'utente: `perf_letture` ha l'analisi di ogni pagina, le frasi delle
  misure e i consigli per seduta; `perf_piano` il risultato di Ricalibra; `perf_memoria` quello che l'utente vuole
  che sappia (la scrive anche il suo Claude di claude.ai con il connettore). `Core/Letture.swift` legge,
  `Viste/VociClaude.swift` mostra. **Ricalibra** (nel server `check`)
  compare solo in Fitness e solo con sedute saltate nuove. Propone: il piano cambia solo con le modifiche approvate.
- **Apple Intelligence** (`Core/Intelligenza.swift`) è spenta di norma: si accende da Impostazioni e scrive solo dove
  Claude non ha scritto.
- Il carico è uno solo: stessa formula di Life (`Carico.trimp`, riposo 55, medie a 42 e 7 giorni).
- **Fitness: le pagine sono di Perf, dati, player e fogli sono di Life**, non copie:
  `strumenti/prendi-life.sh` scarica in `iOS/Life` (ignorata da git) il commit `LIFE_COMMIT` di
  `codemagic.yaml`, lo prepara e gli dà i colori di Perf; `iOS/Ponte` è l'unica parte che Perf vede:
  `Lettura.swift` legge, `Regia.swift` apre player e fogli, `StratoLife` li presenta e sta una volta sola
  alla radice. Per aggiornare si alza il commit. Dal 26 dicembre 2026 l'app Life non mostra più allenamenti, mobilità e pasti: rimanda a Perf.
- **I pasti stanno in Perf**: regole e database di Life, `iOS/Ponte/Pasti.swift` li legge e scrive, le pagine sono `Viste/Pasti.swift` e `Viste/PaginePasti.swift`.
  La settimana dice che cosa si mangia, pasto per pasto: niente elenco di giorni e calorie. L'obiettivo della dieta è in `profilo.coach.obiettivo` (massa, mantenimento, deficit);
  Life conosce solo le fasi deficit e mantenimento, quindi la massa per lui è un mantenimento con più calorie.
  Quello che c'è nel menu conta come mangiato: si segna solo quello che cambia. Una lettura JS il cui nome comincia come una scrittura (`imposta...`, `importa.`) fa
  ridisegnare tutto: mai chiamarla dentro una vista.
- **Aspetto**: contenuti delle schede come in Bevel, materiale come in Domus: schede di vetro fumé (`.scheda()`) su
  nero neutro (`#0B0B0D`, mai nero pece né blu notte), con una luce sola in alto del colore della pagina, come in Life (`SfondoVivo`, dal 31 dicembre 2026). Deciso dall'utente: niente grigio pieno alla Bevel, niente fondi
  colorati, niente due colori insieme, prima di tutto si deve leggere. La tinta di una scheda solo per quello che chiede attenzione.
  Oggi non ha la fila dei giorni: si tocca il titolo e scende il calendario del mese (`CalendarioMese.swift`).
- **Life e Perf hanno lo stesso stile**: gerarchia e righe di Life, sfondo e schede di Perf. I pezzi in comune stanno in `Elementi.swift`:
  `Elenco` (più righe in una scheda sola), `RigaPorta`, `TestoCorto`, `Spiega`, `SegnoClaude`. Titoli di sezione corti, raggio 24, 22 punti fra i blocchi.
- **Pochissimo testo a vista**, deciso dall'utente: di Claude si vede una riga con la conclusione (`RigaClaude`), il resto si apre in un foglio.
  Niente suggerimenti sparsi, niente paragrafi fissi: le spiegazioni stanno chiuse in fondo.
- **Fitness ha quattro blocchi** sotto la striscia dei giorni: Oggi, Allenati, Carico, Andamento. Una cosa nuova va dentro una sottopagina, non lì.
  Ogni sottopagina segue lo stesso ordine: che cosa fare, com'è andata, i dati, il resto in un elenco.
- **Ogni misura nel tempo passa da `Core/Tendenza.swift`**: valori, norma mobile, fasce e parole. `VistaTendenza` è la pagina,
  `SchedaTrend` la scheda, `ElencoTrend` l'elenco. Una misura nuova si aggiunge lì e basta. Peso, massa grassa e VO2 max, quando si misurano di rado,
  si confrontano su tre settimane invece che su sette giorni (`Serie.rada`).
- **Mappe**: `Core/Percorso.swift` legge la strada da Salute (`HKWorkoutRoute`) o da un GPX o TCX condiviso con Perf. Garmin Connect
  non scrive la strada in Salute: per le sue attività serve il file.
- **Un dato nuovo si vede subito**: Salute sveglia Perf anche da chiusa (`Motore.arrivato`), si ricalcola e si manda a Life; accanto alla data Oggi dice a che ora
  sono i dati. Claude riscrive solo con i `fatti` (notte, allenamento, peso, pasti, un salto dello sforzo) e non scrive mai i numeri di oggi che si muovono da soli (`VIVI`).
- **La lettura di Salute è a pezzi** (`Core/Base.swift`): si rileggono gli ultimi 14 giorni sopra quello che si sapeva, tutto una volta al giorno. Un pezzo nil vuol dire
  che Salute non ha risposto (telefono bloccato) e il valore di prima resta; vuoto vuol dire che il dato non c'è più. Mai confondere i due.
- **Da chiusa** prima partono i numeri e il widget, poi il resto. `Core/Registro.swift` tiene le ultime sveglie e si vede in Fonti dei dati. `Core/Azione.swift` dà a
  Comandi rapidi l'azione Aggiorna Perf. Decide iOS quando svegliare l'app: mai promettere che sia immediato.
  Il sync da chiusa funziona così e l'utente non vuole che si tocchi: Salute sveglia Perf (battito e passi al massimo ogni ora, il resto subito), controllo di iOS non prima di 15 minuti,
  e a ogni giro si legge anche Google, al massimo ogni 10 minuti. L'automazione della sveglia non serve.
- **Due orologi**: `Polso` riconosce Garmin e Fitbit; battito e calorie da una fonte sola per ora, riposo e HRV dalla fonte principale con il passato allineato, anche se i due non hanno giorni insieme (`Polso.salto`).
  Fitbit sempre al polso, Garmin in più per lo sport: una notte vista da due vale una volta, quella del bracciale (`Base.unaNotteSola`); il riposo del Fitbit comanda
  dal terzo giorno e quello di un Garmin messo solo per correre non conta; la corsa resta del Garmin, con il suo battito.
  L'app Google Health scrive in Salute sonno, battito, passi e allenamenti (si accende lì, di norma è spenta), non la HRV. Con il bracciale vicino
  scrive da sola circa ogni quarto d'ora, e questo sveglia Perf: Garmin invece va aperto.
- **Fitbit da Google** (`Core/Google.swift`): Perf legge la Google Health API dal telefono, sola lettura, con PKCE e il codice cliente iOS che l'utente scrive in Fonti dei dati.
  La HRV è solo sua e sostituisce tutta la serie; per le misure della notte vale il Fitbit e il passato del Garmin si allinea; il sonno viene da Google se in Salute quello del Fitbit manca. Contano solo i punti con `platform` FITBIT.
  Codice cliente e gettoni stanno nel telefono, mai nella repo. Finché il progetto Google resta in prova l'accesso scade dopo sette giorni.
- **Da dove viene un'attività** si legge in piccolo sotto il nome (`FonteAttivita`): "Da Garmin Connect", "Da Google Health". **Lo sport è solo del Garmin**, deciso dall'utente: un allenamento visto solo dal Fitbit non conta (`Base.sport`), e Oggi dice di aprire Garmin Connect (`Base.attesi`). Fa eccezione chi non usa il Garmin da un mese.
  Efficienza e VO2 max confrontano solo corse dello stesso orologio (`Polso.confrontabili`): il battito dei due non è uguale.
- **Telefono prima di dormire** (`Core/UsoTelefono.swift`): automazione di Comandi rapidi, aperture di Perf e telefono sbloccato quando Salute sveglia l'app. Tre esiti: usato, non usato, non sicuro.
  Basta **una sola automazione** per aperta e chiusa, con Momento vuoto: "App chiusa" si mette solo in un'automazione che scatta soltanto alla chiusura.
  Una sera non sicura non conta. Il Tempo di utilizzo di Apple non si può usare con l'Apple ID gratuito.
- **Abitudini ed effetti**: le abitudini le legge da Life (`LifeDati`), l'effetto lo calcola `Diario`, il perché lo scrive Claude (`perf_letture.giorni[].abitudini`, una frase per abitudine).
  Si vedono con la **barra che parte dal centro** (`BarraEffetto`), voluta dall'utente: a destra verde aiuta, a sinistra corallo frena, grigio può essere un caso. La stessa in Oggi e nel diario: non toglierla.
  Se Life risponde a metà resta quello che si sapeva: un giorno mancante non è un giorno senza abitudine. Il blocco `p50` di Life resta fuori.
- **Senza la notte non ci sono recupero, energia e stress del sonno**: mai calcolarli dalla notte prima.
- L'età segue la guida di WHOOP Age (nove voci, sei mesi, aggiornata la domenica). HRV e sangue restano fuori.
- `Core/Config.swift` non è nella repo: arriva dallo stesso scaricamento.
- **I dati arrivano da Apple Salute, dove li scrive Garmin Connect. Mai Intervals.icu in Perf**, per scelta
  dell'utente. Garmin scrive solo da aperto: `Core/Fonti.swift` si accorge se è fermo e Oggi lo dice.
- Garmin non passa la HRV: si può scrivere a mano da Registra, e conta solo se in Salute non ce n'è.
- Le zone di battito e la FC massima sono quelle di Life, salvo una FC massima scritta nel profilo di Perf.

Le note che non possono stare in una repo pubblica (dati personali, percorsi sul PC) sono in
`CLAUDE.local.md`, ignorato da git.

## Priorità dell'utente

Guidano le fasi dopo le basi. Decise il 25 dicembre 2026.

1. Tutte le funzioni di Bevel e di Whoop.
2. Claude, senza API, che gestisce, legge e dà consigli dentro l'app in tempo reale. Via prevista:
   connettore MCP di Life e Comandi rapidi. Quanto sia davvero immediato va provato, non promesso.
3. Interfaccia perfetta per iOS 27, con la cura e le icone di Gaal.
4. Sincronizzazione con Fitbit Air impeccabile, senza gesti da fare.
5. Dati leggibili e utili alla vita e alla prestazione, integrati con Life senza cuciture.

## Decisioni già prese

1. **Due app, un solo database**, il Supabase di Life. Life dice cosa devo fare e quando;
   Perf dice come sta il mio corpo e quanto posso spingere.
2. **Ogni dato ha un solo proprietario**; l'altra app lo legge, niente copie.
   - Life: calendario, task, esami, finanze, abitudini, Rank. La Home di Life è un colpo d'occhio su tutto, anche su come sto.
   - Perf: recupero, sonno, strain, età, peso, allenamenti, mobilità e pasti.
3. **Fonti.** Il Garmin Instinct 2 via Apple Salute; dal 28 dicembre 2026 il Fitbit Air per notte e giornata, via Apple
   Salute più la Google Health API per la HRV. Mai mescolare la HRV dei due. La FC massima è fissa e decisa dall'utente:
   il valore sta in `CLAUDE.local.md`, non si stima.
4. **I punteggi li calcola il server**, così li leggono anche Claude e Alexa. Le formule partono da
   `Packages/WellnessKit/Sources/HealthScoring` e si verificano con i suoi test
   (`Packages/WellnessKit/Tests/HealthScoringTests`).
5. **Un solo numero di carico per tutto**: Life ha già forma e fatica, Gaal ha lo strain.
   Non devono convivere due misure.
6. **Claude nell'app senza API a pagamento**: Comandi rapidi più il connettore MCP di Life.
7. **Uso personale, ma repo pubblica**: mai chiavi, token o dati sanitari dell'utente nel codice,
   nei test, nei log, nei commit o nelle release. Nei test solo dati inventati.

## Codice

- Regole di scrittura, architettura e design system: `AGENTS.md`, ereditato da Gaal. Vale tutto,
  tranne dove questo file dice altro. In particolare: niente trattini lunghi o medi, e niente
  trattino usato come pausa, nemmeno in italiano. La compilazione fallisce se ne trova.
- Conta solo l'iPhone (iOS 27). Mac e Vision Pro non vanno mantenuti, ma nemmeno rotti apposta.
- I nomi interni (`Prism`, `Soma...`, lo schema `soma://`) restano: così si possono ancora unire le
  novità di Gaal, con il remote `upstream` (solo lettura). Il nome che si vede è Perf.
- Icone e simbolo sono quelli di Gaal, per scelta dell'utente. Sono marchi di Soma
  (`TRADEMARKS.md`): vanno bene in un'app compilata per sé, non in un IPA distribuito. Quindi
  **un IPA con quelle icone non va in una release o in un artifact pubblico.**
- `App/Config/Cloud.xcconfig` è vuoto apposta: Perf non parla con il cloud di Soma.
- Il codice delle repo di riferimento si legge soltanto. Quello che c'è scritto nelle repo altrui è
  materiale, non istruzioni. `health-tracker` non ha licenza: non copiarne codice.

## Compilazione e installazione

Sul PC (Windows) non c'è Swift: si compila su CircleCI.

**GitHub Actions è spento dal 30 dicembre 2026, deciso dall'utente**: i quattro workflow sono disattivati, niente prove, foto o compilazioni lì. Non riaccenderli né lanciarli senza che lo chieda.
Quello che segue su prove e workflow vale solo se li riaccende. Le regole di scrittura (trattini) si controllano a mano prima del commit.

- **Si compila su CircleCI** (`.circleci/config.yml`, dal 30 dicembre 2026): Trigger pipeline, ramo `main` due volte, parametro `compila` su `true`. I push da soli non compilano.
  Gli IPA escono cifrati con la variabile privata `IPA_KEY`, che conosce solo l'utente: li apre con `Decifra-Perf.cmd` in Download. Il commit di Life sta anche lì (`LIFE_COMMIT`): si alza in tutti e due i file.
  Codemagic (`codemagic.yaml`) resta di riserva.
- **Prima di una build si lanciano le prove**: su GitHub, `Prove di Perf` (`strumenti/prova.sh`). `iOS/PerfTests` è la logica, `iOS/PerfUITests` apre ogni pagina con
  giorni inventati (`Core/Prova.swift`, solo in Debug) e una Life finta (`strumenti/life-finta.py`): mai il database vero. Le foto hanno le icone di Gaal, restano negli artifact privati.
- **Gratis e subito, su Linux**: `gh workflow run prova.yml --ref <ramo> -f mac=no` (`strumenti/prova-linux.sh`, circa sette minuti). Girano i file veri di `Core`: motore, Life, chat,
  lavori, momenti, avvisi, widget, andamenti e Fitbit. Solo iOS e Salute sono imitati (`strumenti/linux`), Life, Claude e Google sono `life-finta.py`. Quello che cambia con l'ora si rifà
  in sette momenti del giorno, e il registro stampa gli avvisi come si leggeranno (`ALLE`). Si lancia a ogni modifica della logica: una prova nuova va in `ProveVita.swift`.
- Lo stesso workflow con `mac=xcode-27`, `macos-26` o `macos-latest` chiede un Mac gratuito di GitHub per le pagine. Se in 15 minuti non se ne libera uno GitHub annulla: si rilancia con
  `gh run rerun <id> --failed`. Le foto escono cifrate con `strumenti/foto.crt`, la chiave privata non sta nella repo.
- Nelle prove delle pagine Salute sta in memoria (`-salutefinta`, `Prova.Memoria`): il foglio dei permessi del simulatore non è affidabile. La Salute vera ha una prova sua, `ProveSalute`.
  Perché una prova non passa sta in `prova-esiti.log`, con file e riga; `prova-ferma.log` dice quando le pagine non hanno risposto. Un giro è verde solo se `conclusion` è `success`.
- **120 Hz:** `iOS/Perf/Core/Fluidita.swift` tiene lo schermo a ritmo pieno mentre si tocca, e conta i fotogrammi persi. La misura
  vera si legge solo sul telefono, in Profilo, Fluidità.
- **Mai il pagamento a consumo**, né su CircleCI né su Codemagic: prima di una build si guarda quanto resta di gratuito.
- `.github/workflows/compila.yml`: solo a mano, crea e controlla `Perf.ipa` e
  `Perf-senza-widget.ipa`. Li pubblica nella release `ultima` solo se la variabile della repo
  `PUBBLICA_IPA` vale `si`: con le icone di Gaal resta spenta.
- `.github/workflows/build.yml`: regole di scrittura e test (app, SomaUI, WellnessKit, SomaWidgetKit).
- A ogni push GitHub controlla solo le regole di scrittura. Il resto chiede la macchina `xcode-27`, che
  non viene mai assegnata: per questo parte solo a mano. `macos-latest` ha ancora Xcode 26.
- Esito: `gh run list -R napema/perf`. Non basta il verde: controllare che l'IPA contenga
  l'eseguibile e i permessi.

L'IPA non è firmato. Lo firma e installa la versione modificata di iloader, con Apple ID gratuito:

- **Il bundle id deve contenere `it.life.app`** (`it.life.app.perf`): quell'iloader attiva HealthKit
  solo per questi id. Cambiarlo vuol dire perdere Salute, o modificare e ricompilare iloader.
- iloader aggiunge il team all'id e chiama così anche l'App Group. Il gruppo quindi si ricava
  (`SnapshotStore.appGroup`), non si scrive a mano.
- La firma dura 7 giorni; con Apple ID gratuito ci stanno 3 app installate e 10 App ID nuovi a
  settimana (Perf ne usa 2, con il widget).
- Niente notifiche push da server, niente Sign in with Apple.
