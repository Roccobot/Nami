# 🌊 NamiConvert

Il pacchetto di **Nami per macOS** che converte le immagini in lotto: prende una selezione di file, applica una catena ordinata di moduli (colori, filtri, testo, metadati...), un ridimensionamento e una filigrana, e scrive i risultati secondo i criteri d'uscita (formato, cartella, nomi, file esistenti, metadati).

**Un modulo è un passo della conversione.** Si chiama così nella finestra e in questo manuale; nel codice e nelle ricette in JSON è un'azione (`ActionKind`, `ActionStep`, `actions`).

È autonomo. Il motore non ha interfaccia e non dipende da Nami; la finestra è facoltativa. Come Nami lo usa (voce di menu, selezione, lingua, ultima ricetta, scheda delle impostazioni) è scritto in [`docs/Convert.md`](../../docs/Convert.md).

## 📦 Che cosa c'è nel pacchetto

| Percorso | Contenuto |
|---|---|
| `Package.swift` | Prodotti, bersagli e impostazioni di compilazione |
| `Sources/NamiConvertCore/` | Il motore, senza interfaccia: è l'unica parte indispensabile |
| `Sources/NamiConvertUI/` | La finestra (parametri, anteprima, elenco dei file), le impostazioni generali e i profili: usa solo l'API pubblica del motore |
| `Sources/NamiConvertDemo/` | Una piccola app che apre la finestra da sola, per le prove; un'app che usa il pacchetto non la collega |
| `Tests/NamiConvertCoreTests/` | Le prove del motore, su immagini generate al momento |
| `Tests/NamiConvertUITests/` | Le prove dei testi e della logica della finestra che non vogliono lo schermo |
| `Sources/CEncoders/` | Il ponte in C fra il motore e jpegli, libpng, libavif e libheif: una funzione per formato |
| `Vendor/CJXL` | I sorgenti di libjxl (con Highway, Brotli e skcms), con le loro licenze |
| `Vendor/CJPEGLI`, `CPNG`, `CAVIF`, `CAOM`, `CHEIF`, `CX265`, `CX265Deep` | I sorgenti di jpegli, libpng, libavif, libaom, libheif e x265 (a 8 e a 10 bit), con le loro licenze |
| `Tools/strings.json` | I testi della finestra e i messaggi del motore, in inglese e in italiano |
| `Tools/make_strings.py` | Scrive i file dei testi a partire da `Tools/strings.json` |
| `Tools/vendor_libs.py` | Aggiorna i sorgenti di libjxl in `Vendor/` |
| `Tools/vendor_encoders.py` | Aggiorna i sorgenti degli altri codificatori in `Vendor/` |
| `Makefile` | `make`, `make test`, `make demo` |
| `CREDITS.md` | Crediti, versioni e licenze delle librerie |

I prodotti sono tre: le librerie `NamiConvertCore` e `NamiConvertUI`, e l'eseguibile `NamiConvertDemo`.

## ✅ Requisiti

- macOS 12 o successivo, su un Mac con Apple Silicon: gli stessi di Nami.
- Xcode con Swift 5.9 o successivo. Il pacchetto si compila in modalità Swift 5, con C++17 per libjxl e C++20 per libheif.
- Una sola dipendenza esterna: libwebp, dal pacchetto `libwebp-Xcode`, a una versione fissata in `Package.swift`. È lo stesso pacchetto che Nami collega già per leggere i WebP, e un programma contiene una sola copia di una libreria C: per questo libwebp non è fra i sorgenti di NamiConvert. Le altre librerie sono nella cartella.
- Nessuno stato globale: ogni cosa passa da `NamiConverter` e da `Recipe`.
- Il pacchetto si collega **come cartella locale**. I sorgenti in `Vendor/` hanno l'opzione `-w`, che toglie gli avvisi del loro codice originale, e SwiftPM la accetta solo per un pacchetto radice o locale.

## 🧩 Il motore: `NamiConvertCore`

### I tipi

| Tipo | Che cos'è |
|---|---|
| `NamiConverter` | Il motore. Si crea una volta e si usa per tutti i lotti. |
| `NamiConverter.Options` | I limiti del motore: vedi 'Memoria e limiti'. |
| `Recipe` | La ricetta: `name`, `author`, `actions`, `actionsEnabled`, `resize`, `resizeFirst`, `watermark`, `output`, `version`. Si salva in JSON. |
| `ActionStep` | Un modulo coi suoi valori: `kind`, `params`, `isEnabled`, `id`. Sono fatti così anche il ridimensionamento e la filigrana della conversione. |
| `ActionKind` | I moduli del catalogo, con `group`, `isOffered`, `paramSpecs` e `defaultParams`. |
| `ActionGroup` | I gruppi in cui un'interfaccia offre i moduli: `actions(name:)` ne dà l'elenco, in ordine alfabetico tranne `Metadati e colore`, che ha un ordine suo. |
| `ParamValue` | Il valore di un parametro: numero, sì o no, testo, colore. |
| `OutputSettings` | I criteri d'uscita. |
| `OutputFormat` | Il formato d'uscita, o `.sameAsSource`. |
| `ConversionEvent` | Gli eventi di un lotto: inizio, file cominciato, avanzamento di un file, file finito, fine. |
| `FileResult` | L'esito di un file: `.converted`, `.skipped(motivo)` o `.failed(motivo)`, coi file scritti, i byte e i secondi. |
| `BatchSummary` | Il riepilogo del lotto. |
| `ConflictQuestion`, `ConflictDecision` | La domanda su un file che esiste già, e la risposta. |
| `NamiConvertError` | Gli errori, con un testo in inglese e in italiano. |
| `GeneralSettings` | Le impostazioni che valgono per ogni conversione, qualunque sia il profilo: vedi 'Impostazioni generali e profili'. |
| `ConversionProfile`, `ProfileStore` | Un profilo, cioè una ricetta con un nome, e la cartella che li conserva. |
| `PreviewImage`, `PlannedOutput` | L'immagine da mostrare prima della conversione, e cartella e nome previsti di un file: vedi 'Anteprima e nomi previsti'. |
| `PreviewSession` | Le anteprime di una finestra, con gli originali già letti in memoria. |
| `VectorRasterizer` | La funzione che disegna un file vettoriale come pixel: vedi 'Quali file si convertono'. |

### Avviare un lotto

```swift
// Con async e await: restituisce il riepilogo alla fine. Annullare il Task ferma il lotto.
func run(_ urls: [URL], among list: [URL]? = nil, recipe: Recipe, conflictHandler: ConflictHandler? = nil,
         onEvent: (@Sendable (ConversionEvent) -> Void)? = nil) async -> BatchSummary

// Come flusso di eventi: interrompere la lettura ferma il lotto.
func events(_ urls: [URL], recipe: Recipe, conflictHandler: ConflictHandler? = nil) -> AsyncStream<ConversionEvent>

// Per AppKit: eventi e domande arrivano sul thread principale. Il valore restituito ha `cancel()`.
func convert(_ urls: [URL], among list: [URL]? = nil, recipe: Recipe,
             conflictHandler: ((ConflictQuestion, @escaping (ConflictDecision) -> Void) -> Void)? = nil,
             onEvent: @escaping (ConversionEvent) -> Void) -> ConversionHandle
```

In tutti e tre i modi:

- c'è un evento all'inizio e uno alla fine di ogni file, più l'inizio e la fine del lotto; fra i due, `.fileProgress(index:fraction:)` dice a che punto è il file, da 0 a 1: dopo ogni fotogramma elaborato e dopo la codifica;
- `among` è l'elenco intero quando se ne converte solo una parte: contatore, struttura delle cartelle e protezione degli originali sono quelli dell'elenco intero, e gli indici degli eventi contano da `urls`;
- un lotto annullato lascia finire i file in corso, e gli altri non partono (`summary.cancelled` è vero);
- un errore su un file non ferma gli altri: quel file risulta `.failed(motivo)`;
- la ricetta si usa in una copia coi valori riportati dentro i loro limiti (`Recipe.sanitized()`).

```swift
import NamiConvertCore

let converter = NamiConverter()
var recipe = Recipe(name: "Web 2048")
recipe.resize = ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(2048)])
recipe.add(ActionStep(.unsharpMask))
recipe.output.format = .webp
recipe.output.filenamePattern = "{name}_web_##"

let handle = converter.convert(urls, recipe: recipe) { event in
    if case .finished(let summary) = event { print(summary.converted, summary.failed, summary.seconds) }
}
```

### L'ordine del lavoro: moduli, ridimensionamento, filigrana

- **`recipe.actions`** è la catena dei moduli, nell'ordine in cui si applicano. `recipe.actionsEnabled` la esclude per intero dal lavoro senza toglierla dalla ricetta.
- **`recipe.resize`** è il ridimensionamento della conversione: un `ActionStep(.resize)` che vive fuori dalla catena. Si applica quando il suo `isEnabled` è vero; una ricetta nuova lo ha disattivato (`Recipe.noResize`).
- **`recipe.resizeFirst`** decide quando si ridimensiona. Di serie è falso, e si ridimensiona dopo i moduli; se è vero si ridimensiona per prima cosa, e i moduli lavorano sull'immagine già ridimensionata.
- **`recipe.watermark`** è la filigrana della conversione: un `ActionStep(.watermark)` che vive fuori dalla catena ed è sempre l'ultimo passo. Una ricetta nuova l'ha disattivata (`Recipe.noWatermark`). Attiva e senza un file, dà `noFileChosen` su ogni file del lotto.
- **`recipe.add(_:)`** aggiunge un modulo dove di solito serve: `text` in fondo alla catena, gli altri prima dei testi che la chiudono. Poi l'ordine si cambia a piacere.
- **`recipe.steps`** è quello che il motore esegue su ogni file, già in ordine e senza le parti disattivate. Anteprima, nomi e stima della memoria seguono lo stesso elenco.

### I file che esistono già

`output.conflictPolicy` decide che cosa succede quando il nome d'uscita è già di un file: `.rename` (di serie) aggiunge `_1`, `_2`...; `.skip` lascia il file com'è; `.replace` lo sostituisce; `.ask` chiede al gestore.

```swift
let summary = await converter.run(urls, recipe: recipe, conflictHandler: { question in
    // question.existing è il file già presente, col nome che ha sul disco;
    // question.source è l'originale in conversione.
    ConflictDecision(.rename, applyToAll: true)
})
```

- Si apre una domanda per volta.
- `applyToAll` fa valere la risposta per i file che seguono.
- Con `.ask` e senza un gestore, il file si salta.

Queste regole valgono con qualunque criterio, e non si possono disattivare:

- **un originale del lotto non si sostituisce mai**, che sia quello del file in conversione o quello di un altro: l'uscita prende un nome libero (`_1`, `_2`...) e nessuna domanda lo riguarda. Con `among` sono protetti anche gli originali dell'elenco che non si convertono;
- un originale si riconosce sia dal file sia dal nome: valgono anche un nome scritto con maiuscole diverse, un collegamento simbolico o fisico che lo raggiunge, e un originale salvato di nuovo mentre il lotto lavora;
- un'uscita non sostituisce mai una cartella, un collegamento o un file scritto dallo stesso lotto: prende un nome libero;
- due uscite che differiscono solo per le maiuscole non si sovrappongono, perché i nomi si prenotano.

### Quali file si convertono

```swift
isConvertibleImage(url)          // giudicato dall'estensione: il contenuto si legge alla conversione
convertibleContentTypes()        // i tipi da offrire in un pannello di scelta
readableTypeIdentifiers()        // i tipi che NamiConvert converte su questo Mac
OutputFormat.writableFormats     // i formati che questo Mac scrive adesso
OutputFormat.avif.isWritable
```

- Si converte quello che ImageIO legge su quel Mac: JPEG, PNG, TIFF, GIF, HEIC, AVIF, WebP, JPEG XL, i RAW delle fotocamere, PSD, BMP e gli altri.
- **Un disegno vettoriale** (`VectorImages.extensions`: SVG, SVG compressi e documenti di Illustrator) entra nella catena come immagine: è disegnato in sRGB a 8 bit, col lato lungo di `VectorImages.inputLongestSide` pixel e con la sua trasparenza. Col formato `Come l'originale` diventa un PNG.
  - Di serie lo disegna `VectorImages.appKit`, con AppKit: decomprime un `.svgz` e legge un `.ai` come un PDF. Un'app che ha un suo motore di disegno lo passa in `NamiConverter.Options.vectorRasterizer`: riceve il file e il lato lungo chiesto, e restituisce l'immagine o niente.
  - La funzione è chiamata fuori dal thread principale, anche per più file insieme. Un disegno che non riesce è un file illeggibile.
  - Di un `.ai` si converte la prima tavola da disegno, nel suo riquadro di ritaglio. Il disegno è nel PDF che il documento contiene: uno salvato senza è un file illeggibile, e non arriva alla funzione dell'app, che potrebbe prendere per il disegno la pagina che lo dice.
- Restano fuori le icone e i cursori di Windows (`.ico`, `.cur`) e i PDF.
- Di un'icona `.icns` si converte la misura più grande.

### Ricette in JSON

```swift
try recipe.save(to: url)
let loaded = try Recipe(contentsOf: url)
let data = try recipe.jsonData()
let again = try Recipe(jsonData: data)
```

- Le chiavi che mancano prendono i valori di serie: `{"actions":[{"kind":"invert"}]}` è una ricetta valida. Una chiave che NamiConvert non conosce è ignorata.
- I colori sono `{"color": "#RRGGBBAA"}` nei parametri, e `"#RRGGBBAA"` nei criteri d'uscita.
- Un valore fuori dal suo intervallo si riporta dentro, una scelta che non esiste torna a quella di serie, un angolo fa il giro. Gli intervalli sono in `ActionKind.paramSpecs`.
- Una ricetta con una `version` più alta di `Recipe.currentVersion` dà `unsupportedPresetVersion`.
- Un modulo che ha misure in pixel e nessuna unità le conserva in pixel, e dà lo stesso risultato: le misure relative valgono per i moduli nuovi.
- Una ricetta con una `version` più bassa si legge così:
  - **ridimensionamento nella catena** (`version` 1): un solo `resize` in testa o in coda diventa il ridimensionamento della conversione, nello stesso punto; in mezzo alla catena, o ripetuto, resta un modulo come gli altri;
  - **`resizeAfterActions`** (`version` 1 e 2): `resizeFirst` è il suo contrario quando il ridimensionamento è attivo, così il lavoro resta lo stesso; quando non lo è, prende il valore di serie;
  - **filigrana nella catena** (`version` 1 e 2): l'ultima diventa la filigrana della conversione, se dopo di lei ci sono solo testi, moduli disattivati o moduli che non cambiano l'aspetto. Dove si sovrappongono, un testo che la seguiva resta sotto. Le altre restano moduli della catena, e così una filigrana misurata in pixel che un ridimensionamento finale deve scalare.

### Impostazioni generali e profili

- **`GeneralSettings`** raccoglie quello che vale per ogni conversione: `metadata`, `colorProfile`, `colorProfilePath`, `renderingIntent`, `autoOrient`, `keepFileDates`, `keepAnimation`, `flattenColor`. Sono campi di `OutputSettings`: `recipe.applying(general)` li scrive nella ricetta che va al motore.
- **Un profilo** è una ricetta con un nome, senza le impostazioni generali: destinazione, nomi dei file, formato, moduli, ridimensionamento e filigrana. `recipe.asProfile(named:)` la prepara:
  - le impostazioni generali tornano ai valori di serie, e `profileData(named:)` non ne scrive le chiavi;
  - la scelta che può far sparire dei file (la regola `.replace`) non si conserva;
  - i percorsi dentro la cartella Inizio si scrivono con `~` (`Recipe.portable`), così il profilo vale su un altro Mac.
- **`recipe.author`** è il nome di chi ha fatto il profilo, e viaggia col file. Un profilo importato da un file che non lo dice ha un autore vuoto. Un profilo salvato qui senza un nome non ha il campo: `ProfileStore.sign(as:)` lo scrive nel file di quelli, e lascia com'è ogni profilo che ha già un autore, anche vuoto.
- **Il nome di un profilo** ha al massimo `ProfileStore.maxNameLength` caratteri; uno più lungo, in un file importato, si accorcia.
- **`isSameProfile(as:)`** dice se due ricette sono lo stesso profilo: nome, autore, impostazioni generali e identificativi dei moduli non contano.
- **`ProfileStore`** tiene i profili della persona in una cartella, un file `.ncp` ciascuno, dopo quelli di serie che riceve alla creazione (`builtIns`) e che non si modificano, non si rinominano e non si eliminano.
  - `add`, `update`, `rename`, `delete`; un nome è unico senza distinguere le maiuscole, e gli errori sono `ProfileError`.
  - `export(_:to:)` scrive un profilo in un file `.ncp`; `export(_:toList:)` ne scrive una lista in un file `.nconvert`.
  - `importFiles` copia nella cartella i profili di file `.ncp` e `.nconvert`, e anche il JSON di una ricetta; un nome già preso riceve un numero, e i file che non sono profili tornano nell'esito.
  - `objects(of:)` e `restore(fromObjects:)` servono a un file che contiene anche altro, come le impostazioni di un'app: un profilo con lo stesso nome di uno della persona lo sostituisce, gli altri si aggiungono.

### Anteprima e nomi previsti

```swift
let original = try converter.originalPreview(of: url, maxSide: 1200)   // nil: tutti i pixel
let result = try converter.resultPreview(of: url, recipe: recipe, maxSide: 1200)
let planned = converter.plannedOutputs(urls, recipe: recipe)   // cartella e nome di ogni file
```

- **`originalPreview`** dà l'originale come entra nella catena, raddrizzato, non più grande di `maxSide`. `pixelSize` è la misura intera.
- **`resultPreview`** dà quello che la ricetta fa del file, senza scrivere niente: il primo fotogramma dopo tutti i passi della ricetta, sullo sfondo dei formati senza trasparenza. `pixelSize` è la misura del file che la conversione scriverebbe. La compressione del formato non è applicata.
- **`plannedOutputs`** dà cartella e nome di ogni uscita, nell'ordine dei file, senza fare il lavoro. Gli originali si aprono solo se lo schema del nome legge qualcosa dal loro contenuto (`FileNamer.readsContent`). Le misure dell'uscita, dove lo schema le chiede, sono un punto interrogativo, e un nome già preso riceve `_1`, `_2`... solo alla scrittura.
- Le tre funzioni sono sincrone e si chiamano fuori dal thread principale.

Una finestra, dove la ricetta cambia di continuo, chiede le stesse immagini a una `PreviewSession`:

```swift
let pictures = PreviewSession(converter: converter)   // una per finestra
let result = try pictures.result(of: url, recipe: recipe, maxSide: 1200, isCancelled: { stopped })
pictures.removeAll()                                  // alla chiusura
```

- **Tiene in memoria gli originali decodificati**, perché quasi tutto il tempo di un'anteprima è la decodifica del file: un cambio della ricetta non la ripete. Un originale si riconosce da percorso, data e peso, quindi un file riscritto si legge di nuovo.
- **L'anteprima è quella della conversione**: ogni modulo lavora su tutti i pixel dell'originale, e l'immagine si riduce alla fine. Gli originali si tengono a 16 bit in virgola mobile, la profondità in cui lavora il motore, 8 byte per pixel.
- **La memoria ha un tetto**, `memoryLimit`: di serie un ottavo di quella del Mac, al massimo 1,5 GB. Oltre, si lasciano gli originali usati meno di recente; un file che da solo lo supera si rilegge ogni volta.
- **`isCancelled`** interrompe una richiesta superata, con `NamiConvertError.cancelled`. Una decodifica già cominciata arriva in fondo e resta in memoria.

## 📤 I criteri d'uscita

Sono tutti in `recipe.output` (`OutputSettings`).

| Campo | Valori | Di serie | Note |
|---|---|---|---|
| `format` | vedi 'I formati d'uscita' | `.jpeg` | `.sameAsSource` tiene il formato dell'originale se quel Mac lo scrive, altrimenti JPEG. |
| `destination` | `.folder`, `.subfolder`, `.sourceFolder` | `.folder` | |
| `folderPath` | un percorso, anche con `~` | `~/Desktop/NamiConvert` | Per `.folder`. La cartella si crea se manca. |
| `subfolderName` | un nome | `NamiConvert` | Per `.subfolder`: una sottocartella nella cartella di ogni originale. Il nome si ripulisce come quello di un file; vuoto, `.` o `..` valgono la cartella dell'originale. |
| `keepFolderStructure` | sì, no | no | Con `.folder` ricrea le sottocartelle a partire dalla cartella comune agli originali. |
| `filenamePattern` | uno schema | `{name}` | Vedi 'I nomi dei file'. L'estensione è quella del formato. |
| `letterCase` | `unchanged`, `allLowercase`, `allUppercase`, `nameLowercase`, `nameUppercase`, `extensionLowercase`, `extensionUppercase`, `capitalizeWords` | `unchanged` | |
| `counterStart` | un intero in `OutputSettings.counterRange` | 1 | Il primo valore del contatore `#`. |
| `conflictPolicy` | `.rename`, `.skip`, `.replace`, `.ask` | `.rename` | Vedi 'I file che esistono già'. |
| `metadata` | `keepEXIF`, `keepIPTC`, `keepXMP`, `keepGPS` | tutto conservato | Senza `keepGPS` si toglie dove è stata scattata la foto: vedi 'I metadati'. Nei file delle impostazioni c'è il suo contrario, `removeGPS`. |
| `colorProfile` | `.keep`, `.convertToSRGB`, `.displayP3`, `.adobeRGB`, `.gray`, `.file`, `.remove` | `.keep` | `.keep` conserva lo spazio colore dell'originale. `.remove` converte i colori in sRGB e non scrive il profilo. Le altre voci convertono i colori e scrivono il profilo; un modulo `convertProfile` o `assignProfile` nella catena vince su questa scelta. |
| `colorProfilePath` | un percorso, anche con `~` | vuoto | Il file `.icc` o `.icm` di `.file`, RGB o grigio. |
| `renderingIntent` | `perceptual`, `relativeColorimetric`, `saturation`, `absoluteColorimetric` | `perceptual` | Con `.file`: come entrano nel profilo i colori che ne sono fuori. |
| `autoOrient` | sì, no | sì | Vedi 'L'orientamento'. |
| `keepFileDates` | sì, no | no | Copia le date di creazione e di modifica dell'originale. |
| `keepAnimation` | sì, no | sì | Conserva fotogrammi e pagine dove il formato li ammette. |
| `flattenColor` | un colore | bianco | Lo sfondo, sempre opaco, per i formati senza trasparenza. |

## 🖼️ I formati d'uscita

JPEG, PNG, AVIF e HEIC hanno due voci, che producono lo stesso tipo di file:

- quella di Apple, scritta da ImageIO, è più veloce. `isWritable` lo chiede a ImageIO ogni volta, perché dipende dalla versione di macOS;
- quella della libreria ha più opzioni, ed è sempre disponibile. `appleTwin` dà la voce di Apple dello stesso formato.

TIFF e GIF li scrive ImageIO, WebP e JPEG XL li scrivono libwebp e libjxl.

| Formato | Estensione | Di serie | Più fotogrammi | Trasparenza | 16 bit | Scala di grigi |
|---|---|---|---|---|---|---|
| JPEG (Apple), `.jpeg` | `.jpg` | qualità 85, non progressivo | no | no | no | sì |
| JPEG (jpegli), `.jpegli` | `.jpg` | qualità 85, 4:4:4, progressivo | no | no | no | sì |
| PNG (Apple), `.png` | `.png` | non interlacciato | no | sì | sì | sì |
| PNG (libpng), `.libpng` | `.png` | livello 6, filtro scelto riga per riga | no | sì | sì | sì |
| WebP | `.webp` | senza perdita; qualità 80 e metodo 4 se con perdita | sì | sì | no | no |
| AVIF (Apple), `.avif` | `.avif` | qualità 95 | no | sì | no | no |
| AVIF (libavif), `.libavif` | `.avif` | qualità 80, 4:4:4, velocità 6 | no | sì | 10 o 12 | no |
| HEIC (Apple), `.heic` | `.heic` | qualità 85 | no | sì | no | no |
| HEIC (libheif), `.libheif` | `.heic` | qualità 55, 4:2:0, preset `slow` | no | sì | 10 | no |
| TIFF | `.tif` | LZW | sì, come pagine | sì | sì | sì |
| JPEG XL | `.jxl` | senza perdita; qualità 80 e sforzo 7 se con perdita | sì | sì | sì | no |
| GIF | `.gif` | ritardo di 0,1 s dove manca, ripetizione senza fine | sì | sì, a 1 bit | no | sì |

- **Le opzioni in più**, tutte in `output.formats`:
  - `jpegli`: qualità, sottocampionamento del colore (4:4:4, 4:2:2, 4:2:0), caricamento progressivo, ottimizzazione delle tabelle di Huffman, quantizzazione adattiva, sfumatura prima della compressione;
  - `libpng`: livello di compressione da 0 a 9, filtro delle righe, interlacciatura;
  - `libavif`: qualità o senza perdita, sottocampionamento, bit per canale (8, 10, 12), velocità da 0 a 10;
  - `libheif`: qualità o senza perdita, sottocampionamento, bit per canale (8, 10), preset e priorità di x265. Su una sola immagine `slower` e `veryslow` danno lo stesso file;
  - `webp`, con perdita: tipo di immagine, forza e nitidezza del filtro antiblocchi, conversione precisa dei colori, peso di destinazione (dell'immagine: i metadati si aggiungono). Il tipo di immagine imposta anche il filtro, che poi si può cambiare (`choose`);
  - `tiff`: LZW, ZIP, PackBits o nessuna compressione.
- **La stessa qualità non vuol dire lo stesso risultato** in due voci o in due formati: ogni codificatore ha la sua scala. Per esempio HEIC (libheif) a 55 pesa circa quanto HEIC (Apple) a 80.
- **Metadati e profilo colore** si conservano in tutti i formati tranne il GIF, che non ha dove tenerli ed è sempre in sRGB.
- **Senza perdita**: PNG, TIFF, WebP, JPEG XL, AVIF (libavif) e HEIC (libheif). Un originale a 16 bit entra in un AVIF arrotondato a 12 bit e in un HEIC arrotondato a 10, che sono i massimi dei due formati; la scelta dei bit per canale vale solo con perdita. L'AVIF di Apple non ha questa modalità, e la sua qualità più alta è 99. In JPEG XL con perdita la qualità 100 usa la distanza più piccola della scala, 0,1.
- **16 bit**: dove il formato li ammette si conservano quando l'originale ne ha più di 8; gli altri formati si scrivono a 8 bit. AVIF (libavif) e HEIC (libheif) scelgono i bit da soli, o quelli indicati.
- **Scala di grigi**: un'immagine grigia si scrive in grigio solo dove la tabella dice sì; negli altri formati si scrive in RGB, senza cambiarne l'aspetto. Lo stesso per una foto a colori convertita in un profilo grigio.
- **Lato massimo**: WebP 16.383 pixel, GIF e JPEG (jpegli) 65.500, JPEG (Apple), AVIF (libavif) e HEIC (libheif) 65.535 (`maxPixelSide`). Un'immagine più grande dà `sideTooLong`. HEIC (libheif) ha anche un massimo di 142.606.336 pixel in tutto (`maxPixelArea`), oltre il quale dà `tooManyPixels`: HEIC (Apple) non lo ha.
- **'Come l'originale'** usa le voci di Apple, e quella della libreria solo dove macOS non scrive il formato. L'estensione dell'originale si conserva com'è (`IMG.JPG` resta `.JPG`, `foto.jpeg` resta `.jpeg`); un `.heif` si scrive come HEIC e tiene `.heif`.
- **Animazioni**: di un GIF, un WebP o un PNG animato si conservano fotogrammi, durate e ripetizioni (`gif.loopCount` vale solo quando l'originale non le indica), e i moduli si applicano a ogni fotogramma. I fotogrammi di misura diversa si adattano al quadro del primo: ridotti se più grandi, mai ingranditi, centrati su fondo trasparente. Le pagine di un TIFF restano immagini a sé.

### L'orientamento

- Con `autoOrient` attivo (di serie) i pixel si raddrizzano all'apertura, e i moduli lavorano sull'immagine come la si vede.
- Con `autoOrient` disattivato i pixel restano come li ha scritti la fotocamera, e l'orientamento si conserva nel file in JPEG, PNG, WebP, JPEG XL, TIFF, HEIC e AVIF (libavif).
- GIF e AVIF (Apple) si raddrizzano sempre, perché non conservano l'orientamento; così anche le animazioni e i TIFF di più pagine, dove ogni pagina segue il suo orientamento.
- **Rotazione senza perdita**: se il lavoro ha solo `losslessRotate` e moduli sui metadati, e il formato resta quello dell'originale, un JPEG o un TIFF non si ricomprime: cambia solo l'orientamento scritto nel file. Negli altri formati si ruotano i pixel, con lo stesso risultato a vederlo.

### I metadati

- **`removeGPS`** (il modulo, o l'impostazione `keepGPS` disattivata) toglie le coordinate GPS dell'EXIF, i nomi di luogo dell'IPTC (città, provincia, nazione, luogo) e, nei tag di qualunque produttore, i valori che si chiamano GPS, latitudine o longitudine.
- **`removeMetadata` con `colorProfile`** converte i colori in sRGB, perché un file senza profilo è letto come sRGB. Fra i moduli sul profilo vale l'ultimo della catena.
- **`shiftDate`** sposta le date di scatto, di digitalizzazione e di modifica sull'ora che mostrano: il fuso orario scritto accanto alla data resta com'è.

## 🏷️ I nomi dei file

| Segnaposto | Valore |
|---|---|
| `{name}`, `{ext}`, `{folder}` | nome, estensione e cartella dell'originale |
| `{width}`, `{height}` | misure dell'originale |
| `{outwidth}`, `{outheight}` | misure dell'uscita |
| `{date}`, `{date:yyyy-MM-dd}` | data del lotto |
| `{taken}`, `{taken:yyyyMMdd_HHmmss}` | data di scatto |
| `{make}`, `{model}`, `{lens}`, `{iso}` | fotocamera, obiettivo, ISO |
| `{title}`, `{author}`, `{copyright}`, `{keywords}` | campi IPTC |
| `{latitude}`, `{longitude}` | posizione, in gradi decimali |
| `#`, `##`, `###`... | contatore con gli zeri davanti, da `counterStart` |

- `{{` scrive una graffa e `\#` un cancelletto; le graffe vuote si scrivono come sono.
- I caratteri `/ \ :` diventano `-`, i caratteri di controllo si tolgono, e un nome troppo lungo per il disco si accorcia a un carattere intero.
- Un file sostituito prende la grafia del nome chiesto: `IMG.JPG` sostituito da `IMG.jpg` si chiama `IMG.jpg`.
- Gli stessi segnaposto valgono nei testi dei moduli `text` e `qrCode`. Il codice QR non si aggiunge se un segnaposto resta vuoto, per esempio senza posizione.
- `FileNamer.tokens` elenca le chiavi; `FileNamer.pieces(of:)` divide uno schema in segnaposto e testo, per un'interfaccia che li mostra separati.

## 🧰 I moduli

Le chiavi (`kind`) sono quelle delle ricette in JSON. Parametri, intervalli, scelte e valori di serie di ogni modulo sono in `ActionKind.paramSpecs`, in `Sources/NamiConvertCore/ActionCatalog.swift`; i nomi che la finestra mostra sono in `Tools/strings.json`.

| Gruppo | Moduli che la finestra offre |
|---|---|
| Geometria | `crop`, `autoCrop`, `canvasResize`, `rotate`, `mirror`, `losslessRotate`, `addBorder`, `roundCorners`, `aspectPad`, `deskew`, `blurredFrame` |
| Regolazioni | `grayscale`, `reduceColors`, `bitDepth`, `clearTransparent`, `exposure`, `vibrance`, `curves` |
| Filtri | `unsharpMask`, `median`, `noiseReduction`, `addNoise`, `erodeDilate`, `text` |
| Metadati e colore | `editIPTC`, `setResolution`, `shiftDate`, `assignProfile`, `convertProfile`, in quest'ordine |

- **`resize` e `watermark`** sono il ridimensionamento e la filigrana della conversione (`recipe.resize`, `recipe.watermark`), ed è lì che la finestra li offre: non sono nei menu dei moduli. In una catena scritta a mano valgono come gli altri, e la finestra li mostra e li modifica.
- **Gli altri moduli di `ActionKind`** restano nel motore, che li esegue nelle ricette e nei profili che li contengono; la finestra li mostra in una catena che li ha già e non li offre (`isOffered`). Quali metadati si conservano, l'orientamento e il profilo colore di ogni file si decidono nelle impostazioni generali; i due moduli sul profilo servono a una singola conversione.
- **Le misure sono relative**: percentuali del lato lungo dell'immagine, o dei suoi lati per ritaglio e quadro. `unit` dice l'unità dove si può scegliere. I raggi dei filtri restano in pixel, perché agiscono sui pixel del file.
- **La posizione** di `crop`, `canvasResize`, `watermark` e `text` è una delle nove di `anchorKeys`. In `watermark` e `text` `distance` è la distanza dai bordi, uguale su tutti, e `shiftX`/`shiftY` spostano da lì; in `crop` lo spostamento è `xPercent`/`yPercent`.
- **Una ricetta in pixel** (`offsetX`, `marginX`, `width` di `addBorder`...) resta in pixel: `unit` vale `pixels` e il risultato non cambia.
- `addBorder` aggiunge lo stesso spessore su tutti i lati, `thickness`, in percentuale del lato lungo, con la linea verso l'immagine sfumata di `softEdge` pixel. Un `text` in alto o in basso che segue una cornice si centra sulla sua altezza. `Recipe.add` dà a un testo nuovo il nero, senza ombra, se la cornice che lo precede è chiara.
- `watermark` e `mask` accettano anche un disegno vettoriale: è disegnato alla misura che serve, così si riduce soltanto.
- In `text` il parametro `font` è il nome di una famiglia di caratteri del Mac; vuoto, vale il carattere del modulo.
- `assignProfile` lascia com'è i numeri dei pixel e ne cambia il significato; `convertProfile` cambia i numeri e tiene i colori.
- Un profilo colore dato da file (`convertProfile`, `assignProfile`) deve essere RGB o grigio e adatto alla scrittura; altrimenti il file dà `invalidProfile`.
- I percorsi dei file nei parametri (`watermark`, `mask`, i profili colore) possono cominciare con `~`.

I filtri e i moduli sul colore lavorano sui colori: un'immagine opaca resta opaca, e le zone trasparenti restano trasparenti.

## ⚙️ Come lavora il motore

- **In parallelo**: i file si elaborano insieme fino a `maxConcurrentFiles`, di serie il numero dei core di prestazione. I codificatori di JPEG XL, AVIF (libavif) e HEIC (libheif) usano i core che gli altri file lasciano liberi.
- **Colore**: l'elaborazione è in Core Image a 16 bit in virgola mobile, nello spazio colore dell'originale: una foto Display P3 tiene i suoi colori attraverso i moduli. Un'immagine sRGB dà lo stesso risultato pixel per pixel.
- **Scrittura sicura**: ogni file si scrive prima in una cartella di passaggio che il sistema crea per quel disco, e arriva al suo nome solo a scrittura riuscita. Un file vuoto conta come errore. A lotto finito le cartelle di passaggio si tolgono.
  - Se la cartella di passaggio è su un altro disco, il file si copia prima accanto al suo nome, nascosto, e prende il nome a copia finita.
  - Se una sostituzione si ferma a metà e il sistema ha spostato altrove il file che c'era, quel file torna al suo nome; dove non può tornare resta dov'è, e la sua cartella di passaggio non si toglie.
- **Nomi**: valgono le regole di 'I file che esistono già'.

### 🧠 Memoria e limiti

`NamiConverter.Options` contiene i limiti, e i valori di serie si calcolano dalla memoria del Mac:

| Opzione | Di serie | Che cosa limita |
|---|---|---|
| `maxConcurrentFiles` | i core di prestazione | I file elaborati insieme. |
| `memoryBudget` | un quarto della memoria, al massimo 8 GB | La memoria stimata dei file in corso: un file aspetta se il totale la supererebbe, e un file più grande del limite parte da solo. |
| `maxImagePixels` | la memoria divisa per 32, al massimo 2^30 pixel | La misura di una sola immagine, anche dopo un modulo che la ingrandisce. Oltre, il file dà `imageTooLarge`. |
| `maxFrameBytes` | un quarto della memoria | I fotogrammi di un solo file, che restano in memoria insieme fino alla scrittura. |

Un lato non supera mai 1.000.000 di pixel, e un testo da disegnare troppo grande dà `textTooLarge`.

## 🪟 La finestra: `NamiConvertUI`

```swift
let controller = NamiConvertWindowController(urls: urls, recipe: recipe, converter: converter)
controller.onClose = { /* si lascia il riferimento */ }
controller.showWindow(nil)
```

- Chi apre la finestra tiene un riferimento al controller finché è aperta. `controller.model.recipe` è la ricetta com'è al momento, `controller.isConverting` dice se un lotto è in corso.
- La finestra si apre grande quanto lo schermo in uso, ed è divisa in due colonne, 40% e 60%, con una divisione che si trascina:
  - **a sinistra in alto, `Moduli`, `Ridimensiona` e `Filigrana`**: tre schede con la loro casella, che applica o esclude la funzione senza perderne i valori. Sono nell'ordine in cui la funzione agisce: con `Applica prima degli altri moduli`, `Ridimensiona` passa a sinistra di `Moduli`. Un valore cambiato in `Ridimensiona` o in `Filigrana` attiva la sua casella, un modulo aggiunto attiva la catena;
  - **a sinistra in basso, l'anteprima**, che il pulsante con l'occhio nasconde;
  - **a destra, le schede `Opzioni`, `Origine` e `Destinazione`**: la prima, su cui la finestra si apre, ha `Destinazione`, `Nomi dei file` e `Formato di destinazione`; le altre due sono l'elenco dei file, coi nomi e le cartelle degli originali o dei file che la conversione scriverà. Accanto, i pulsanti `Aggiungi…`, `Rimuovi` e `Rimuovi tutto`.
- **Il pannello `Moduli`** ha la lista, con sopra `Sposta su`, `Sposta giù` e `Rimuovi` e sotto un pulsante per ogni gruppo, che apre il menu dei suoi moduli: verso l'alto, quando sotto non c'è posto. Accanto alla lista ci sono le impostazioni del modulo selezionato.
  - All'apertura nessun modulo è selezionato, e al posto delle impostazioni c'è la spiegazione di come funziona la catena.
  - Con `⌘` e `⇧` se ne seleziona più d'uno, per eliminarli insieme. L'ordine si cambia anche trascinandoli.
  - Dove lo spazio è stretto le impostazioni sono sotto la lista. I tre comandi mostrano l'icona e il nome; dove i nomi non entrano, la sola icona, col nome nel suggerimento.
- **`Filigrana` attiva senza un file**, o con un file che non c'è più, lo dice nel suo pannello. La conversione parte lo stesso, ogni file risulta non riuscito col suo motivo, e la finestra torna su quel pannello.
- **L'anteprima** mostra il risultato della ricetta sul file selezionato, e segue i valori mentre cambiano, anche durante un lotto. Un clic su un file in `Origine` mostra l'originale, finché non cambia un parametro o la scheda. Si ingrandisce fino al 400% (menu, pulsanti, rotella, pizzico, doppio clic) e si trascina. Senza un file selezionato è vuota. Gli originali restano in memoria finché la finestra è aperta (`PreviewSession`).
- **Lo sfondo dell'anteprima**, sotto un'immagine con parti trasparenti, è la vista che l'app dà con `ConverterLooks.makeGround`, da assegnare prima di aprire la finestra: è grande quanto l'area dell'anteprima e riceve l'immagine e il suo posto (`PreviewGround`). Senza, ci sono i quadretti.
- **Un segno `ⓘ`** accanto a un'opzione mostra la sua spiegazione al passaggio del mouse e al clic.
- **I numeri** si scrivono, si cambiano col cursore dove l'intervallo è breve, e si trascinano a sinistra e a destra dal nome o dal campo: con `⇧` a passi di dieci, con `⌥` a decimi. Un numero digitato entra nella ricetta a ogni tasto, dentro l'intervallo del suo parametro: `Converti` e i profili lo trovano anche se il campo è ancora in uso.
- Lo schema del nome è un campo di pillole: un segnaposto scritto, incollato o trascinato diventa una pillola, e le pillole disponibili sono sotto il campo.
- **In basso**: il menu `Profilo` coi comandi `Importa…`, `Esporta`, `Salva con nome…`, `Aggiorna`, `Rinomina` ed `Elimina` (in un menu solo quando la finestra è stretta), il pulsante `Impostazioni`, la scelta fra `Tutto` e `Selezione`, e `Converti` (`⌘⏎`) o `Interrompi`.
- Il clic destro su un file dell'elenco offre `Converti solo questo file` e `Mostra nel Finder`, che mostra l'originale o il file scritto secondo la scheda.
- Durante un lotto la finestra passa a `Destinazione`, e ogni file mostra il suo avanzamento. Alla fine si apre nel Finder la cartella dei risultati, se l'opzione in fondo a `Opzioni` è attiva; un'app può sostituire l'apertura con `model.openFolder`.
- Col formato `Come l'originale` le opzioni mostrano le impostazioni dei formati che sono nell'elenco.
- **`ConverterStore`** tiene le impostazioni generali e i profili fra una finestra e l'altra: le prime nelle preferenze dell'app, i secondi nella sua cartella Application Support. `ConverterStore.shared` è quello dell'app; la finestra ne riceve uno alla creazione, e manda al motore `model.effectiveRecipe`, la ricetta con le impostazioni generali.
  - I profili di serie sono due, `Predefinito` e `Web`.
  - Il nome di chi usa l'app è nella preferenza `userName` (`ConverterStore.userNameKey`), che è l'app a chiedere, e firma i profili: quelli nuovi quando si salvano, quelli rimasti senza autore quando si legge la cartella e quando il nome è scritto, dopo qualche secondo in cui non cambia. L'elenco dei profili dice di chi è ognuno (`origin(of:)`): `Predefinito di Nami`, oppure `Creato da` e il nome.
  - `exportPayload()` e `applyPayload(_:)` danno e ricevono impostazioni generali e profili della persona come oggetto JSON, per il file di impostazioni di un'app.
- **`ConverterSettingsView`** è la vista delle impostazioni generali (`Metadati e colore`, `Opzioni`) e dei profili. Un'app la ospita nelle sue impostazioni e assegna `model.onOpenSettings`, che il pulsante `Impostazioni` chiama; senza, la finestra la mostra da sé in un foglio.
- Le cartelle si leggono fuori dal thread principale, sottocartelle comprese, e la lettura si può interrompere; i file nascosti e il contenuto dei pacchetti (un'app, una libreria di foto) restano fuori, e la lista dice quanti elementi non sono immagini convertibili.
- Domande e pannelli sono attaccati alla finestra, che per una domanda torna sullo schermo anche dal Dock. Nelle domande la risposta che non perde niente è quella di serie.
- Chiudere la finestra durante una conversione chiede conferma.
- Da macOS 26 lo sfondo è `NSGlassEffectView`; prima è `NSVisualEffectView`.
- Chi vuole solo la vista: `NSHostingView(rootView: NamiConvertView(model: ConversionModel(urls: urls)))`.

### I testi

- I testi della finestra (`ui`) e i messaggi del motore (`core`) sono in `Tools/strings.json`, in inglese e in italiano: si modifica quel file e si lancia `python3 -I Tools/make_strings.py`, che riscrive i file dei testi in `Sources/NamiConvertUI/Resources` e in `Sources/NamiConvertCore/Resources`.
- Lo script si ferma se a un testo manca una lingua, o se i segnaposto delle due lingue non coincidono.
- La lingua è quella dell'app che contiene il pacchetto: l'app deve dichiarare l'italiano fra le sue lingue, altrimenti la finestra resta in inglese.

## 🧪 Le prove

```sh
swift test                      # tutte
swift test --filter SafetyTests # una classe
```

- Nessun file esterno: le immagini di prova si generano al momento, in cartelle temporanee.
- Che cosa coprono: ogni modulo; ogni formato d'uscita, coi suoi limiti; animazioni e TIFF di più pagine; metadati, profilo colore e orientamento formato per formato; colori Display P3 attraverso i moduli; nomi, contatore e file esistenti; la protezione degli originali; i valori estremi di ogni parametro e le ricette fuori misura; la lettura delle ricette di ogni versione; i limiti di memoria; l'annullamento; i disegni vettoriali come originali, filigrane e maschere; il ridimensionamento, la filigrana e il loro ordine; l'avanzamento di ogni file; anteprima e nomi previsti, e l'anteprima dalla memoria uguale a quella dal file, modulo per modulo; impostazioni generali e profili; i testi nelle due lingue, la lettura delle cartelle, l'elenco, la conversione della selezione, l'anteprima, il suo ingrandimento e il suo sfondo, i numeri trascinati, gli autori dei profili e le pillole dello schema del nome.
- Ogni opzione dei quattro formati delle librerie si prova rileggendo il file con ImageIO; senza perdita, pixel per pixel.
- AVIF (Apple) e HEIC (Apple) si saltano dove macOS non li scrive.
- I tempi si misurano solo con la build ottimizzata (`swift test -c release -Xswiftc -enable-testing`): senza ottimizzazione libwebp e libjxl sono decine di volte più lente.
- Alcune prove si saltano senza una variabile d'ambiente:
  - `NAMI_PREVIEW_BENCH`, una cartella: `PreviewSpeedTests` ci crea una volta sola delle foto da 12, 24 e 48 megapixel in AVIF, HEIC, JPEG, PNG e WebP, misura i tempi dell'anteprima e la confronta con quella del file;
  - `NAMI_AI_FILES`, i percorsi di documenti di Illustrator veri separati da `:`: sono convertiti e controllati, solo in lettura. `NAMI_AI_OUTPUT` dice in che cartella lasciare i risultati.
- `make demo` apre la finestra con qualche immagine d'esempio; `make screenshot` e `make selftest` la provano da sola, disegnandola fuori dallo schermo.

## 🧭 Le scelte

- **Swift 5 e SwiftUI**, come Nami; il controller AppKit avvolge la vista SwiftUI.
- **ImageIO è la scelta di serie per tutto quello che Apple scrive**; una libreria dove macOS legge ma non scrive (WebP, JPEG XL) o dove dà opzioni che ImageIO non ha.
- **jpegli senza XYB**: quello spazio colore riduce ancora il peso, ma un programma che ignora i profili mostra colori sbagliati.
- **Le librerie si compilano dai sorgenti, a versioni fissate**: nessun binario già compilato. Sono nel pacchetto, tranne libwebp, che è il pacchetto che Nami collega già.
- **Niente si perde senza una scelta esplicita**: di serie un'uscita prende un nome libero, metadati e profilo colore restano, WebP e JPEG XL sono senza perdita. Gli originali non si sostituiscono con nessuna scelta.
- **Avvisi**: nessuno nel codice Swift; tolti con `-w` solo nel codice C e C++ di terze parti in `Vendor/`.

## ⚠️ I limiti

- **Le voci di Apple**: ImageIO non lascia scegliere sottocampionamento, bit per canale e livello di compressione: servono le voci delle librerie.
- **AVIF e HEIC**: si scrive un'immagine sola, senza sequenze.
- **Un modulo che la finestra non offre** resta nel motore finché una ricetta può contenerlo.
- **Mediana**: oltre 3 × 3 è una serie di passaggi 3 × 3, che approssima una mediana più grande.
- **Gruppi di metadati**: EXIF comprende `exif`, `exifEX`, `tiff` e `aux`; IPTC comprende `photoshop`, `Iptc4xmpCore`, `Iptc4xmpExt` e `dc`; XMP è tutto il resto. Altri programmi li raggruppano in altro modo.
- **Formati scritti da una libreria**: l'EXIF si prepara con ImageIO e poi se ne correggono le misure in pixel; tranne che nel JPEG, i campi IPTC sono nel pacchetto XMP, perché questi formati non hanno un blocco IPTC.
- **Un disegno vettoriale non resta tale**: entra come immagine di `VectorImages.inputLongestSide` pixel sul lato lungo. Di un `.ai` si converte solo la prima tavola da disegno, i PDF non si convertono, e di un'icona `.icns` si converte una misura sola.
- **Un `.ai` senza PDF** si riconosce dalla frase inglese che Illustrator scrive nella sua unica pagina: se quella frase fosse in un'altra lingua, sarebbe convertita la pagina.
- **L'anteprima del risultato** non mostra la perdita di qualità del formato, e i nomi previsti non conoscono ancora le misure dell'uscita.
- **Due originali che chiedono lo stesso nome**: lo prende quello che finisce per primo, e l'altro riceve `_1`. L'ordine non è quello dell'elenco; un contatore nello schema del nome, o la struttura delle cartelle, li distingue in modo stabile.
- **La regola `.replace` vale per ogni file che ha il nome d'uscita**, anche se non è nato da una conversione: una foto della fotocamera con lo stesso nome dell'uscita, se non è un originale del lotto, è sostituita. I soli file che la regola non tocca sono quelli elencati in 'I file che esistono già'.
- **Dopo una chiusura forzata durante un lotto** può restare una cartella di passaggio del sistema, che macOS toglie da sé, oppure un file nascosto `.namiconvert-...` nella cartella di destinazione, dove il sistema non dà una cartella di passaggio.
- **Provato su un solo sistema**: macOS 27 su Apple Silicon. Su macOS da 12 a 26 non sono verificati l'elenco dei formati di ImageIO, AVIF, HEIC e l'aspetto senza Liquid Glass.
- **La destinazione di serie è sulla Scrivania**: la prima volta macOS può chiedere il permesso di accedervi.

## 📚 Librerie e licenze

NamiConvert è sotto **GPL-3.0-or-later**. Le librerie che contiene, con versioni, licenze e autori, sono in [`CREDITS.md`](CREDITS.md); i testi delle licenze sono nella cartella `licenses` di ogni libreria in `Vendor/`, quello di libwebp è nel suo pacchetto.
