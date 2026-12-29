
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
 - Support for video playback
 - Support for HDR display
 - Recursive mode
 - File conversion: resizing and an ordered chain of actions (crop, rotate, watermark, color, metadata and more) on many images at once, SVG included, saved as JPEG, PNG, WebP, AVIF, HEIC, TIFF, JPEG XL or GIF; profiles keep the parameters you reuse; for JPEG, PNG, AVIF and HEIC you choose between the encoder from Apple (faster) and an open-source one (more options)
 - SVG preview from the Finder: with SVG files selected, 'Preview in Nami' (in the Services menu, or ⌘⇧V) shows them as Nami draws them; the arrow keys move between the files and Return opens one in Nami

## Installation and Usage

### System Requirements

 - macOS 12 or later, on a Mac with Apple Silicon

### Privacy and Security

 - Open source
 - Your files stay on your Mac. Nami connects only to GitHub to check for and download updates.

### Download

Download the latest version from the [website](https://roccobot.github.io/Nami/) or from [Releases](https://github.com/Roccobot/Nami/releases/latest). The app is signed with a Developer ID and notarized by Apple: unzip it and move `Nami.app` to the Applications folder.

## Instructions:
### In Image View:
 - Double-click to open/close the image
 - Hold down the right/left mouse button and scroll the wheel to zoom
 - Hold down the middle mouse button and drag to move the window
 - Long press the left mouse button to switch to 100% zoom
 - Long press the right mouse button to fit the image to the view
### On a Trackpad:
 - Two fingers move a zoomed image; three fingers go to the previous/next image
 - Two fingers change image too, when the whole image is in view, where macOS keeps the three-finger swipe for itself; the option is in Settings, under Actions
 - For the three-finger swipe, macOS must leave it to apps: System Settings, Trackpad, More Gestures, 'Swipe between pages' set to 'Swipe with Three Fingers'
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
 - ⌥← / ⌥→ in a video: one frame back / forward
 - ⇧Space in the image view: back to the thumbnails
 - ⌘Return: opens the selected image or video and closes it, whatever Return is set to do
 - ⌘U: `Convert Images…`, the `File conversion` window with the selected files

## Build

### Environment

Xcode 26 or later: the code uses the macOS 26 SDK.

### Libraries

 - https://github.com/arthenica/ffmpeg-kit
 - https://github.com/attaswift/BTree, commit `407fda7`
 - https://github.com/sindresorhus/Settings, commit `f414757`

The file conversion module is in this repository, in `Packages/NamiConvert`: a Swift package with its own manual and tests, which Xcode builds with the app.

### Steps

1. Clone the source code of the project and libraries.
2. For ffmpeg-kit, it need to be built to binary first. If you want to save time, you can directly download its pre-built binary, named like `ffmpeg-kit-full-gpl-6.0-macos-xcframework.zip` (not LTS version). Unzip it, then execute this in terminal to remove its quarantine attribute:

    ```
    sudo xattr -rd com.apple.quarantine ./ffmpeg-kit-full-gpl-6.0-macos-xcframework
    ```
    
    (Due to the project being discontinued and copyright reasons, the prebuilt binaries have been removed. Here is a [backup](https://github.com/netdcy/ffmpeg-kit/releases/download/v6.0/ffmpeg-kit-full-gpl-6.0-macos-xcframework.zip) of original file.)

3. Organize the directory structure as shown below:

    ```
    ├── Nami
    │   ├── FlowVision.xcodeproj
    │   └── FlowVision
    │       └── Sources
    ├── ffmpeg-kit-build
    │   └── bundle-apple-xcframework-macos
    │       ├── ffmpegkit.xcframework
    │       └── ...
    ├── BTree
    │   ├── Package.swift
    │   └── Sources
    └── Settings
        ├── Package.swift
        └── Sources
    ```

    Nami is built for Apple Silicon only: run `scripts/thin-ffmpeg-kit.sh` once to keep only the arm64 part of ffmpeg-kit.

4. Open `FlowVision.xcodeproj` by Xcode, click 'Product' -> 'Build For' -> 'Profiling' in menu bar.
5. Then 'Product' -> 'Show Build Folder in Finder', and you will find the app is at `Products/Release/Nami.app`.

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
 - Riproduzione dei video
 - Supporto agli schermi HDR
 - Modalità ricorsiva
 - Conversione file: ridimensionamento e una catena ordinata di azioni (ritaglia, ruota, filigrana, colore, metadati e altro) su molte immagini insieme, SVG compresi, salvate in JPEG, PNG, WebP, AVIF, HEIC, TIFF, JPEG XL o GIF; i profili conservano i parametri che riusi; per JPEG, PNG, AVIF e HEIC scegli fra il codificatore di Apple (più veloce) e uno open source (più opzioni)
 - Anteprima degli SVG dal Finder: con uno o più SVG selezionati, 'Anteprima in Nami' (nel menu Servizi, o ⌘⇧V) li mostra come li disegna Nami; le frecce passano da un file all'altro e Invio ne apre uno in Nami

### Installazione e uso

#### Requisiti di sistema

 - macOS 12 o successivo, su un Mac con Apple Silicon

#### Privacy e sicurezza

 - Open source
 - I file restano sul Mac. Nami si collega solo a GitHub per controllare e scaricare gli aggiornamenti.

#### Download

Scarica l'ultima versione dalla [pagina di download](https://roccobot.github.io/Nami/) o da [Releases](https://github.com/Roccobot/Nami/releases/latest). L'app è firmata con un Developer ID e notarizzata da Apple: decomprimi lo zip e sposta `Nami.app` nella cartella Applicazioni.

### Istruzioni

#### Nel visualizzatore

 - Doppio clic per aprire o chiudere l'immagine
 - Tieni premuto il tasto destro o sinistro del mouse e gira la rotella per lo zoom
 - Tieni premuto il tasto centrale e trascina per spostare la finestra
 - Pressione lunga del tasto sinistro: zoom al 100%
 - Pressione lunga del tasto destro: immagine adattata alla vista

#### Col trackpad

 - Due dita spostano un'immagine ingrandita, tre dita passano alla precedente o alla successiva
 - Anche due dita cambiano immagine, quando si vede per intero, dove macOS tiene per sé il gesto con tre dita; l'opzione è nelle impostazioni, scheda Azioni
 - Per le tre dita, macOS deve lasciare il gesto alle app: Impostazioni di Sistema, Trackpad, Altre azioni, 'Scorri tra le pagine' impostato su 'Scorri con tre dita'

#### Gesti col tasto destro

 - Destra o sinistra: cartella successiva o precedente con immagini o video (come la cartella successiva se si ordinassero tutte le cartelle del disco)
 - Su: cartella superiore
 - Giù: ritorno alla cartella precedente
 - Su e poi destra: cartella successiva con immagini, allo stesso livello di quella attuale
 - Giù e poi destra: chiude la scheda o la finestra

#### Scorciatoie da tastiera

 - W: come il gesto Su
 - A e D: come i gesti Sinistra e Destra
 - S: come il gesto Giù
 - ⌘↑ e ⌘↓ nelle miniature: cartella superiore e apertura dell'elemento selezionato
 - ⌘← e ⌘→ nelle miniature: indietro e avanti
 - ⌘↑ o ⌘←, ⌘↓ o ⌘→ nel visualizzatore: prima e ultima immagine
 - ⌥← e ⌥→ in un video: un fotogramma indietro o avanti
 - ⇧Spazio nel visualizzatore: ritorno alle miniature
 - ⌘Invio: apre l'immagine o il video selezionato e lo chiude, qualunque sia la scelta per il tasto Invio
 - ⌘U: `Converti le immagini…`, la finestra `Conversione file` con gli elementi selezionati

### Build

#### Ambiente

Xcode 26 o successivo: il codice usa l'SDK di macOS 26.

#### Librerie

 - https://github.com/arthenica/ffmpeg-kit
 - https://github.com/attaswift/BTree, commit `407fda7`
 - https://github.com/sindresorhus/Settings, commit `f414757`

Il modulo della conversione file è in questo repository, in `Packages/NamiConvert`: un pacchetto Swift col suo manuale e le sue prove, che Xcode compila insieme all'app.

#### Passi

1. Clona il codice del progetto e delle librerie.
2. ffmpeg-kit va prima compilato in binario. Per fare prima puoi scaricare il binario già compilato, con un nome come `ffmpeg-kit-full-gpl-6.0-macos-xcframework.zip` (non la versione LTS). Decomprimilo e togli l'attributo di quarantena col Terminale:

    ```
    sudo xattr -rd com.apple.quarantine ./ffmpeg-kit-full-gpl-6.0-macos-xcframework
    ```

    (Il progetto è chiuso e, per motivi di copyright, i binari precompilati sono stati tolti. Qui c'è una [copia di riserva](https://github.com/netdcy/ffmpeg-kit/releases/download/v6.0/ffmpeg-kit-full-gpl-6.0-macos-xcframework.zip) del file originale.)

3. Disponi le cartelle così:

    ```
    ├── Nami
    │   ├── FlowVision.xcodeproj
    │   └── FlowVision
    │       └── Sources
    ├── ffmpeg-kit-build
    │   └── bundle-apple-xcframework-macos
    │       ├── ffmpegkit.xcframework
    │       └── ...
    ├── BTree
    │   ├── Package.swift
    │   └── Sources
    └── Settings
        ├── Package.swift
        └── Sources
    ```

    Nami è solo per Apple Silicon: lancia una volta `scripts/thin-ffmpeg-kit.sh` per tenere solo la parte arm64 di ffmpeg-kit.

4. Apri `FlowVision.xcodeproj` con Xcode e scegli 'Product' -> 'Build For' -> 'Profiling' nella barra dei menu.
5. Poi scegli 'Product' -> 'Show Build Folder in Finder': l'app è in `Products/Release/Nami.app`.

`scripts/release.sh` crea lo zip firmato e notarizzato per una release.

### Sostegno

Se Nami ti è utile, puoi offrirmi un caffè su [Buy Me a Coffee](https://buymeacoffee.com/roccobot).

### Licenza

Il progetto è distribuito con licenza GPL, come FlowVision. Il testo completo è nel file [LICENSE](https://github.com/Roccobot/Nami/blob/main/LICENSE).
