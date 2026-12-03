# 🧊 Scado

Un'app Android per ricordarti i cibi che stanno per scadere, con un **frigo
condiviso** tra le persone di casa.

## Cosa fa

- **«Ho fatto la spesa»**: quando torni a casa tocchi il pulsante (o la
  scorciatoia tenendo premuta l'icona dell'app) e Scado ti chiede **un prodotto
  alla volta**: nome e data di scadenza. La data si sceglie con il selettore
  di date nativo di Android (Material 3), oppure con le scorciatoie rapide
  (domani, 3 giorni, 1 settimana…). «Avanti» salva e passa al prodotto
  successivo, «Ho finito» chiude.
- **Più notifiche per prodotto**: per ogni prodotto puoi scegliere quando
  essere avvisato (il giorno stesso, 1, 2, 3, 7 giorni prima, oppure un numero
  di giorni a piacere). I promemoria proposti di default e l'orario delle
  notifiche si cambiano nelle Impostazioni.
- **Frigo condiviso e sincronizzato**: ogni nucleo familiare ha il suo frigo
  (un piccolo database). Solo i membri ne vedono il contenuto; per entrare
  serve il codice invito di 6 caratteri, che trovi nelle Impostazioni.
  Funziona anche offline: le modifiche si sincronizzano appena torna la rete.
- La lista è ordinata per scadenza e colorata per urgenza. Toccalo per
  modificarlo.
- **Codice a barre e data dalla foto**: nel form c'è lo scanner del codice a
  barre (il nome arriva da [Open Food Facts](https://world.openfoodfacts.org)
  o da quello che il frigo ricorda) e «Leggi dalla foto», che legge la data
  stampata sulla confezione direttamente sul telefono.
- **Suggerimenti**: mentre scrivi, Scado propone i prodotti già inseriti e la
  scadenza che avevano l'ultima volta.
- **«L'ho aperto»**: dal dettaglio del prodotto scegli entro quanti giorni va
  consumato una volta aperto; la scadenza e le notifiche si adeguano. Con più
  confezioni se ne apre una sola.
- **Mangiato o buttato**: scorri a destra se l'avete mangiato, a sinistra se
  l'avete buttato (sempre con «Annulla»). Le statistiche (icona del grafico)
  mostrano quanto avete salvato ogni mese e cosa buttate più spesso.
- **Lista della spesa condivisa**: ciò che finisce ci va da solo (si può
  disattivare), ciò che compri sparisce quando lo inserisci nel frigo.
- **Riepilogo quotidiano** (facoltativo, nelle Impostazioni): una notifica al
  giorno con tutto ciò che scade a breve.

## Come è fatta

| Parte | Tecnologia |
|---|---|
| UI | Kotlin, Jetpack Compose, Material 3 |
| Account | Firebase Authentication (email + password) |
| Database e sincronizzazione | Cloud Firestore (cache offline inclusa) |
| Notifiche | WorkManager, programmate localmente su ogni telefono |
| Codice a barre e data | Google code scanner e ML Kit (sul telefono) |

Struttura dei dati su Firestore:

```
users/{uid}                        profilo + frigo di appartenenza
households/{id}                    il frigo: nome, membri, codice invito
households/{id}/products/{pid}     i prodotti
households/{id}/shopping/{id}      la lista della spesa
households/{id}/catalog/{nome}     prodotti già visti (suggerimenti, codici a barre)
households/{id}/events/{id}        mangiato / buttato, per le statistiche
households/{id}/joins/{uid}        prova che il membro conosceva il codice
invites/{codice}                   codice invito → frigo
```

Le regole di sicurezza sono in [`firestore.rules`](firestore.rules): sono loro
a garantire che ogni frigo sia visibile solo ai suoi membri.

Le notifiche sono calcolate su ogni telefono: quando la lista cambia (anche
perché l'altro membro ha aggiunto qualcosa) l'app riprogramma i promemoria, e
ogni 6 ore un lavoro in background riscarica la lista anche se l'app non è
stata aperta.

## Configurazione (una volta sola)

Serve un progetto Firebase. Il piano gratuito (Spark) basta e avanza.

1. Vai su <https://console.firebase.google.com> e crea un progetto
   (Google Analytics non serve).
2. **Authentication** → *Inizia* → *Metodo di accesso* → abilita
   **Email/password**.
3. **Firestore Database** → *Crea database* → scegli una località europea
   (es. `eur3`) → modalità produzione.
4. In Firestore apri la scheda **Regole**, incolla il contenuto di
   [`firestore.rules`](firestore.rules) e pubblica.
5. Nelle impostazioni del progetto (⚙️) → *Aggiungi app* → **Android** con
   nome del pacchetto `it.scado`. Scarica il file `google-services.json`.
6. Metti il file nell'app in uno di questi due modi:
   - **Build con GitHub Actions** (consigliato): nel repository vai su
     *Settings → Secrets and variables → Actions → New repository secret*, nome
     `GOOGLE_SERVICES_JSON`, valore: tutto il contenuto del file.
   - **Build in locale con Android Studio**: copia il file in
     `app/google-services.json` (è già in `.gitignore`).

## Compilare e installare

**Con GitHub Actions**: a ogni push la action *Build APK* compila l'app.
Scarica `scado.apk` dall'ultima **Release** del repository (oppure l'artifact
`scado-apk` dalla scheda *Actions*) e installalo sui telefoni (va permessa
l'installazione da origini sconosciute). Senza il secret `GOOGLE_SERVICES_JSON` l'APK si compila
lo stesso, ma non si collega a Firebase.

**In locale**: apri la cartella con Android Studio e premi *Run*, oppure:

```bash
./gradlew assembleDebug
```

L'APK firmato con la chiave inclusa nel repository (`app/debug.keystore`) si
installa sopra le versioni precedenti senza dover disinstallare.

## Aggiornamenti automatici

Basta installare l'APK a mano **una volta sola**: poi l'app si aggiorna da sé.

- A ogni push sul branch principale (con il secret `GOOGLE_SERVICES_JSON`
  configurato) la action pubblica una **Release** `vN` con l'APK `scado.apk`.
  Il numero di versione è il numero progressivo della build.
- L'app controlla l'ultima release all'avvio e una volta al giorno in
  background (con una notifica). Se c'è una versione nuova mostra le novità,
  la scarica e apre l'installer di Android.
- La prima volta Android chiede di consentire a Scado di installare app
  («Consenti da questa fonte»): l'app ti porta direttamente all'impostazione.
- Puoi controllare anche a mano da *Impostazioni → Versione*.

Le release sono pubbliche, come il repository. L'APK contiene la
configurazione di Firebase: non è un segreto, perché i dati sono protetti dalle
regole di sicurezza e ogni frigo resta visibile solo ai suoi membri.

## Primo utilizzo in due

1. La prima persona crea un account e un frigo («Casa di …»).
2. Da *Impostazioni → Invita* manda il codice all'altra persona.
3. La seconda persona crea il suo account e sceglie *Entra nel frigo* con il
   codice. Da quel momento vedete gli stessi prodotti.

Se in futuro altre famiglie useranno l'app, ognuna creerà il proprio frigo con
il proprio codice: i contenuti restano separati.

## 🍎 App iOS

Nella cartella [`ios/`](ios) c'è la versione nativa per iPhone (SwiftUI, iOS 17
o successivo). Usa **lo stesso progetto Firebase e lo stesso frigo**: un
telefono Android e un iPhone vedono gli stessi prodotti.

Funzioni come su Android: spesa un prodotto alla volta con il calendario nativo
di iOS, quantità, più promemoria per prodotto, frigo condiviso con codice
invito, frigo vuoto animato, nomi modificabili, tema chiaro/scuro e l'azione
rapida «Ho fatto la spesa» tenendo premuta l'icona.

Per ora mancano su iPhone le novità arrivate dopo: codice a barre, data dalla
foto, «L'ho aperto», lista della spesa, suggerimenti, riepilogo quotidiano e
mangiato o buttato. I prodotti aggiunti o modificati da Android con queste
funzioni si vedono comunque anche sull'iPhone.

Differenze dovute a iOS:
- **niente aggiornamento automatico dall'app**: iOS non permette di installare
  app scaricate da internet, gli aggiornamenti passano da Xcode o TestFlight;
- le notifiche sono programmate sul telefono (al massimo le 60 più vicine).
  Se l'altro membro toglie un prodotto mentre l'app è chiusa, iOS può mostrare
  comunque l'avviso finché l'app non si riapre o non si sincronizza in background.

### Configurazione

1. Nel progetto Firebase → *Aggiungi app* → **iOS**, con bundle ID
   `it.scado.app` (se lo cambi, cambialo anche in `ios/project.yml`).
2. Scarica `GoogleService-Info.plist` e copialo in `ios/Scado/` (è in
   `.gitignore`). Per la build su GitHub, salva il suo contenuto nel secret
   `GOOGLE_SERVICE_INFO_PLIST`.

### Provarla su un iPhone

Serve un Mac con Xcode 16:

```bash
brew install xcodegen
```

```bash
cd ios && xcodegen generate && open Scado.xcodeproj
```

In Xcode: *Signing & Capabilities* → scegli il tuo Apple ID come *Team*,
collega l'iPhone e premi ▶︎. Con un Apple ID gratuito l'app funziona per 7
giorni, poi va reinstallata da Xcode; con l'Apple Developer Program (99 €/anno)
si può distribuire con TestFlight.
