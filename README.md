
<p align="center">
<h1 align="center">Nami</h1>
<h3 align="center">Waterfall-style Image Viewer for macOS<br><br><a href="https://roccobot.github.io/Nami/">Website</a> · <a href="#italiano">Italiano</a></h3>
</p>

[![](https://img.shields.io/github/release/Roccobot/Nami.svg?color=blue)](https://github.com/Roccobot/Nami/releases/latest "GitHub release") [![](https://img.shields.io/github/downloads/Roccobot/Nami/total?color=blue)](https://github.com/Roccobot/Nami/releases/latest "GitHub downloads") ![GitHub License](https://img.shields.io/github/license/Roccobot/Nami?color=blue)

Nami is a fork of [FlowVision](https://github.com/netdcy/FlowVision) by netdcy.

## Screenshots

### Light Mode
![preview](https://roccobot.github.io/Nami/images/hero-light-en.webp)

### Dark Mode
![preview](https://roccobot.github.io/Nami/images/hero-dark-en.webp)

## Features:
 - Adaptive layout mode, light/dark mode
 - Convenient file management (similar to Finder)
 - Right-click gestures, quickly find the previous/next folder with images/videos
 - Performance optimizations for directories with a large number of images
 - High-quality scaling (reduces moiré and other issues)
 - Support for video playback, with zoom and pan, and a volume up to 200%
 - Support for HDR display
 - Navigator: a small copy of an image larger than the window, to move around it
 - Status bar with position, name, type, size, dimensions and zoom of the file
 - Information about photos and videos: camera, exposure, dates, metadata; where a file has coordinates, two buttons show the place in Apple Maps or Google Maps
 - Vector files (SVG, SVGZ and Illustrator) drawn again at every zoom, so they stay sharp; in an Illustrator file with several artboards you choose the one to see
 - Go to Folder: type or paste a path, with suggestions from the folders on your disk
 - Tabs at the bottom of the window: over an image they are a small pill in the status bar
 - Recursive mode
 - File conversion: resizing, an ordered chain of modules (crop, rotate, text, color, metadata and more) and a watermark on many images at once, SVG and Illustrator files included, saved as JPEG, PNG, WebP, AVIF, HEIC, TIFF, JPEG XL or GIF; the originals are never overwritten; profiles keep the parameters you reuse; for JPEG, PNG, AVIF and HEIC you choose between the encoder from Apple (faster) and an open-source one (more options)
 - Edit/Annotate: arrows, lines, shapes, text, pills, blurred areas and another image on top of a photo, with seven adjustments under them (exposure, vibrance, curves, grayscale, sharpening, noise); it saves a copy as PNG or WebP, and the original is never overwritten
 - Preview of vector files from the Finder: with SVG or Illustrator files selected, 'Preview in Nami' (in the Services menu, or ⌘⇧V) shows them as Nami draws them; the arrow keys move between the files and Return opens one in Nami
 - Videos macOS cannot open (MKV, WebM, FLV, WMV) in the Finder: their thumbnails, and with the space bar a preview that plays; of a long video it shows the beginning

## Installation and Usage

### System Requirements

 - macOS 12 or later, on a Mac with Apple Silicon

### Privacy and Security

 - Open source
 - Your files stay on your Mac. Nami connects only to GitHub, to check for and download updates. The coordinates of a photo leave your Mac only when you open them in a map.

### Download

Download the latest version from the [website](https://roccobot.github.io/Nami/) or from [Releases](https://github.com/Roccobot/Nami/releases/latest). The app is signed with a Developer ID and notarized by Apple: unzip it and move `Nami.app` to the Applications folder.

## Instructions:
### In Image View:
 - Double-click to open/close the image
 - Pinch on the trackpad, or scroll up or down with the mouse, to zoom. The zoom pauses briefly when the image fits the window and at 100%: the option is in Settings, under Viewer
 - Hold down the middle mouse button and drag to move the window
 - Long press the left mouse button to switch to 100% zoom
 - Long press the right mouse button to fit the image to the view
### On a Trackpad:
 - Two fingers move a zoomed image; three fingers go to the previous/next image
 - Two fingers change image too, when the whole image is in view, where macOS keeps the three-finger swipe for itself; the option is in Settings, under Features
 - For the three-finger swipe, macOS must leave it to apps: System Settings, Trackpad, More Gestures, 'Swipe between pages' set to 'Swipe with Three Fingers'
### With a Mouse:
 - A wheel zooms in steps, one for each click; a Magic Mouse zooms smoothly, following your finger
 - In Settings, under Features, you can use the wheel or the Magic Mouse to change image instead, and reverse their direction. If up and down change image, hold Shift while you scroll to zoom, and scroll to move the zoomed image: useful for comics and long screenshots
 - Hold down a mouse button, or Command, while you scroll to zoom in any case
### Right-Click Gestures:
 - Right/Left: Switch to the next/previous folder with images/videos (logically equivalent to the next folder when sorting all folders on the disk)
 - Up: Switch to the parent directory
 - Down: Return to the previous directory
 - Up-Right: Switch to the next folder with images at the same level as the current folder
 - Down-Right: Close the tab/window
### Keyboard Shortcuts:
 - W: Same as the right-click gesture Up
 - A/D: Same as the right-click gesture Left/Right
 - S: Same as the right-click gesture Down
 - ⌘↑ / ⌘↓ in the thumbnails: go up one folder / open the selected item
 - ⌘← / ⌘→ in the thumbnails: back / forward
 - ⌘↑ or ⌘← / ⌘↓ or ⌘→ in the image view: first / last image
 - ← / → in a video that is playing: 10 seconds back / forward; ↑ / ↓: volume. In a paused video they go to the previous / next file, as with an image: hold ⇧ to use them on the video
 - ⌥← / ⌥→ in a video: one frame back / forward
 - ⇧Space in the image view: back to the thumbnails
 - X or 9 / Z or 0 in the image view: fits the image to the window / shows it at 100%
 - V / B / G in the image view: shows or hides the navigator / shows or hides the status bar / enlarges small images or not
 - G / J / C in the thumbnails: grid / justified / waterfall layout; ⌘L: `Layout…`
 - ⌘A in the thumbnails, or an item held down for a second: selects all
 - ⌘Return: opens the selected image or video and closes it, whatever Return is set to do
 - ⌘G: `Go to Folder…`, to type or paste a path
 - ⌘U: `Convert…`, the `File conversion` window with the selected files
 - ⌘E: `Edit/Annotate…`, for the selected image or the one in the image view

## Build

### Environment

Xcode 26 or later: the code uses the macOS 26 SDK.

### Libraries

 - https://github.com/attaswift/BTree, commit `407fda7`
 - https://github.com/sindresorhus/Settings, commit `f414757`

FFmpeg and dav1d, for the videos macOS cannot open, are already in this repository as a small program for Apple Silicon, in `Vendor/ffmpeg`; `scripts/build-ffmpeg.sh` builds it again from the official sources.

The file conversion module is in this repository, in `Packages/NamiConvert`: a Swift package with its own manual and tests, which Xcode builds with the app. The editor of Edit/Annotate is next to it, in `Packages/NamiAnnotate`, with ten typefaces under the SIL Open Font License.

### Steps

1. Clone the source code of the project and libraries.
2. Organize the directory structure as shown below:

    ```
    ├── Nami
    │   ├── FlowVision.xcodeproj
    │   └── FlowVision
    │       └── Sources
    ├── BTree
    │   ├── Package.swift
    │   └── Sources
    └── Settings
        ├── Package.swift
        └── Sources
    ```

3. Open `FlowVision.xcodeproj` by Xcode, click 'Product' -> 'Build For' -> 'Profiling' in menu bar.
4. Then 'Product' -> 'Show Build Folder in Finder', and you will find the app is at `Products/Release/Nami.app`.

`scripts/release.sh` builds the signed and notarized zip for a release.

## Donate

If you find Nami helpful, feel free to buy me a coffee.

[!["Buy Me A Coffee"](https://www.buymeacoffee.com/assets/img/custom_images/orange_img.png)](https://buymeacoffee.com/roccobot)

## License

This project is licensed under the GPL License, like FlowVision. See the [LICENSE](https://github.com/Roccobot/Nami/blob/main/LICENSE) file for the full license text.

---

## Italiano

Nami è un visualizzatore di immagini a cascata per macOS, fork di [FlowVision](https://github.com/netdcy/FlowVision) di netdcy.

### Funzioni

 - Disposizione adattiva, tema chiaro e tema scuro
 - Gestione dei file comoda, simile al Finder
 - Gesti col tasto destro per trovare subito la cartella precedente o successiva con immagini o video
 - Prestazioni ottimizzate per le cartelle con moltissime immagini
 - Ridimensionamento di alta qualità (meno effetto moiré e altri difetti)
 - Riproduzione dei video, che si possono ingrandire e spostare, col volume fino al 200%
 - Supporto agli schermi HDR
 - Navigatore: una copia piccola di un'immagine più grande della finestra, per spostarsi al suo interno
 - Barra di stato con posizione, nome, tipo, peso, dimensioni e zoom del file
 - Informazioni su foto e video: fotocamera, esposizione, date, metadati; se il file ha le coordinate, due pulsanti mostrano il luogo in Apple Maps o in Google Maps
 - File vettoriali (SVG, SVGZ e Illustrator) disegnati di nuovo a ogni zoom, quindi sempre nitidi; in un file di Illustrator con più tavole da disegno scegli quale vedere
 - Vai alla cartella: si scrive o si incolla un percorso, con suggerimenti presi dalle cartelle del disco
 - Pannelli in basso nella finestra: su un'immagine sono una piccola pillola nella barra di stato
 - Modalità ricorsiva
 - Conversione file: ridimensionamento, una catena ordinata di moduli (ritaglio, rotazione, testo, colore, metadati e altro) e una filigrana su molte immagini insieme, SVG e file di Illustrator compresi, salvate in JPEG, PNG, WebP, AVIF, HEIC, TIFF, JPEG XL o GIF; gli originali non sono mai sovrascritti; i profili conservano i parametri che riusi; per JPEG, PNG, AVIF e HEIC scegli fra il codificatore di Apple (più veloce) e uno open source (più opzioni)
 - Modifica/Annota: frecce, linee, forme, testi, pillole, aree sfocate e un'altra immagine sopra una foto, con sette regolazioni sotto (esposizione, vividezza, curve, scala di grigi, nitidezza, rumore); salva una copia in PNG o WebP, e l'originale non è mai sovrascritto
 - Anteprima dei file vettoriali dal Finder: con uno o più SVG o file di Illustrator selezionati, 'Anteprima in Nami' (nel menu Servizi, o ⌘⇧V) li mostra come li disegna Nami; le frecce passano da un file all'altro e Invio ne apre uno in Nami
 - I video che macOS non apre (MKV, WebM, FLV, WMV) nel Finder: le miniature e, con la barra spaziatrice, un'anteprima che si riproduce; di un video lungo mostra l'inizio

### Installazione e uso

#### Requisiti di sistema

 - macOS 12 o successivo, su un Mac con Apple Silicon

#### Privacy e sicurezza

 - Open source
 - I file restano sul Mac. Nami si collega solo a GitHub, per controllare e scaricare gli aggiornamenti. Le coordinate di una foto lasciano il Mac solo quando le apri in una mappa.

#### Download

Scarica l'ultima versione dalla [pagina di download](https://roccobot.github.io/Nami/) o da [Releases](https://github.com/Roccobot/Nami/releases/latest). L'app è firmata con un Developer ID e notarizzata da Apple: decomprimi lo zip e sposta `Nami.app` nella cartella Applicazioni.

### Istruzioni

#### Nel visualizzatore

 - Doppio clic per aprire o chiudere l'immagine
 - Pizzica sul trackpad, o scorri su o giù con il mouse, per ingrandire o ridurre. Lo zoom fa una breve pausa quando l'immagine è adattata alla finestra e al 100%: l'opzione è nelle impostazioni, scheda Visualizzatore
 - Tieni premuto il tasto centrale e trascina per spostare la finestra
 - Pressione lunga del tasto sinistro: zoom al 100%
 - Pressione lunga del tasto destro: immagine adattata alla vista

#### Col trackpad

 - Due dita spostano un'immagine ingrandita, tre dita passano alla precedente o alla successiva
 - Anche due dita cambiano immagine, quando si vede per intero, dove macOS tiene per sé il gesto con tre dita; l'opzione è nelle impostazioni, scheda Funzionalità
 - Per le tre dita, macOS deve lasciare il gesto alle app: Impostazioni di Sistema, Trackpad, Altre azioni, 'Scorri tra le pagine' impostato su 'Scorri con tre dita'

#### Con il mouse

 - La rotella ingrandisce e riduce a scatti, uno per ogni clic; il Magic Mouse lo fa in modo continuo, seguendo il dito
 - Nelle impostazioni, scheda Funzionalità, puoi scegliere di cambiare immagine con la rotella o con il Magic Mouse, e di invertirne la direzione. Se la cambi scorrendo su o giù, per ingrandire scorri tenendo premuto Maiusc, poi scorri per spostare l'immagine ingrandita: è utile per fumetti e schermate lunghe
 - Tenendo premuto un tasto del mouse, o Comando, mentre scorri, lo zoom funziona sempre

#### Gesti col tasto destro

 - Destra o sinistra: cartella successiva o precedente con immagini o video (come la cartella successiva se si ordinassero tutte le cartelle del disco)
 - Su: cartella superiore
 - Giù: ritorno alla cartella precedente
 - Su e poi destra: cartella successiva con immagini, allo stesso livello di quella attuale
 - Giù e poi destra: chiude il pannello o la finestra

#### Scorciatoie da tastiera

 - W: come il gesto Su
 - A e D: come i gesti Sinistra e Destra
 - S: come il gesto Giù
 - ⌘↑ e ⌘↓ nelle miniature: cartella superiore e apertura dell'elemento selezionato
 - ⌘← e ⌘→ nelle miniature: indietro e avanti
 - ⌘↑ o ⌘←, ⌘↓ o ⌘→ nel visualizzatore: prima e ultima immagine
 - ← e → in un video in riproduzione: 10 secondi indietro o avanti; ↑ e ↓: volume. Con il video in pausa passano al file precedente o successivo, come con un'immagine: con ⇧ valgono per il video
 - ⌥← e ⌥→ in un video: un fotogramma indietro o avanti
 - ⇧Spazio nel visualizzatore: ritorno alle miniature
 - X o 9, Z o 0 nel visualizzatore: immagine adattata alla finestra, immagine al 100%
 - V, B e G nel visualizzatore: mostra o nasconde il navigatore, mostra o nasconde la barra di stato, ingrandisce o no le immagini piccole
 - G, J e C nelle miniature: vista a griglia, giustificata, a cascata; ⌘L: `Layout…`
 - ⌘A nelle miniature, o un elemento tenuto premuto per un secondo: seleziona tutto
 - ⌘Invio: apre l'immagine o il video selezionato e lo chiude, qualunque sia la scelta per il tasto Invio
 - ⌘G: `Vai alla cartella…`, per scrivere o incollare un percorso
 - ⌘U: `Converti…`, la finestra `Conversione file` con gli elementi selezionati
 - ⌘E: `Modifica/Annota…`, per l'immagine selezionata o per quella nel visualizzatore

### Build

#### Ambiente

Xcode 26 o successivo: il codice usa l'SDK di macOS 26.

#### Librerie

 - https://github.com/attaswift/BTree, commit `407fda7`
 - https://github.com/sindresorhus/Settings, commit `f414757`

FFmpeg e dav1d, per i video che macOS non apre, sono già in questo repository come un piccolo programma per Apple Silicon, in `Vendor/ffmpeg`; `scripts/build-ffmpeg.sh` lo ricrea dai sorgenti ufficiali.

Il modulo della conversione file è in questo repository, in `Packages/NamiConvert`: un pacchetto Swift col suo manuale e le sue prove, che Xcode compila insieme all'app. L'editor di Modifica/Annota è lì accanto, in `Packages/NamiAnnotate`, con dieci caratteri con licenza SIL Open Font License.

#### Passi

1. Clona il codice del progetto e delle librerie.
2. Disponi le cartelle così:

    ```
    ├── Nami
    │   ├── FlowVision.xcodeproj
    │   └── FlowVision
    │       └── Sources
    ├── BTree
    │   ├── Package.swift
    │   └── Sources
    └── Settings
        ├── Package.swift
        └── Sources
    ```

3. Apri `FlowVision.xcodeproj` con Xcode e scegli 'Product' -> 'Build For' -> 'Profiling' nella barra dei menu.
4. Poi scegli 'Product' -> 'Show Build Folder in Finder': l'app è in `Products/Release/Nami.app`.

`scripts/release.sh` crea lo zip firmato e notarizzato per una release.

### Sostegno

Se Nami ti è utile, puoi offrirmi un caffè su [Buy Me a Coffee](https://buymeacoffee.com/roccobot).

### Licenza

Il progetto è distribuito con licenza GPL, come FlowVision. Il testo completo è nel file [LICENSE](https://github.com/Roccobot/Nami/blob/main/LICENSE).
