# Crediti

NamiConvert è il pacchetto di conversione di Nami per macOS, sotto licenza GPL-3.0-or-later come Nami.

L'idea di una catena ordinata di moduli seguita dai criteri d'uscita è quella dei convertitori in lotto, fra cui XnConvert di XnSoft (Francia). NamiConvert non contiene codice, file, testi, icone né immagini di XnConvert.

## Librerie di terze parti

Oltre ai framework di Apple (ImageIO, Core Image, Core Graphics, Core Text, Accelerate, PDFKit, AppKit, SwiftUI), il pacchetto usa queste librerie. Tutte le licenze sono compatibili con GPL-3.0.

| Libreria | Versione | Licenza | Autori | A che cosa serve | Da dove arriva |
|---|---|---|---|---|---|
| libwebp (con libwebpmux e libsharpyuv) | 1.6.0 | BSD-3-Clause, più concessione di brevetti | Google LLC (Stati Uniti) e contributori | Scrittura dei WebP, fissi e animati | Il pacchetto Swift `libwebp-Xcode` del progetto open source SDWebImage, lo stesso che Nami collega già |
| libjxl | 0.13.0 | BSD-3-Clause, più concessione di brevetti | JPEG XL Project Authors: Google (Zurigo), Cloudinary e altri | Scrittura dei JPEG XL, fissi e animati | `Vendor/CJXL` |
| Highway | quella fissata da libjxl | Apache-2.0 | Google LLC (Stati Uniti) | Istruzioni SIMD per libjxl | `Vendor/CJXL/third_party` |
| Brotli | quella fissata da libjxl | MIT | Google LLC (Stati Uniti) | Compressione dei metadati in libjxl | `Vendor/CJXL/third_party` |
| skcms | quella fissata da libjxl | BSD-3-Clause | Google LLC (Stati Uniti), progetto Skia | Profili colore in libjxl | `Vendor/CJXL/third_party` |
| jpegli | commit `c7d342c` | BSD-3-Clause, più concessione di brevetti | JPEG XL Project Authors: Google (Stati Uniti e Zurigo) | Scrittura dei JPEG con più opzioni | `Vendor/CJPEGLI` |
| libjpeg-turbo (solo le intestazioni) | commit `8ecba36`, quello fissato da jpegli | IJG e BSD-3-Clause | The libjpeg-turbo Project e Independent JPEG Group, volontari internazionali | I tipi comuni di chi scrive JPEG | `Vendor/CJPEGLI` |
| libpng | 1.6.59 | PNG Reference Library License 2 | PNG Reference Library Authors, volontari internazionali | Scrittura dei PNG con più opzioni; usa la zlib di macOS | `Vendor/CPNG` |
| libavif (con libyuv) | 1.4.2 | BSD-2-Clause; libyuv BSD-3-Clause | Alliance for Open Media, consorzio internazionale con sede negli Stati Uniti | Scrittura degli AVIF con più opzioni | `Vendor/CAVIF` |
| libaom (con fastfeat e vector) | 3.15.3 | BSD-2-Clause, più concessione di brevetti; fastfeat BSD-3-Clause, vector MIT, coi testi nei loro sorgenti | Alliance for Open Media | Codificatore AV1 per libavif | `Vendor/CAOM` |
| libheif | 1.23.7 | LGPL-3.0-or-later | struktur AG (Germania) e Dirk Farin | Scrittura degli HEIC con più opzioni | `Vendor/CHEIF` |
| x265 | 4.2 | GPL-2.0-or-later | MulticoreWare (Stati Uniti) e contributori | Codificatore HEVC per libheif, a 8 e a 10 bit | `Vendor/CX265`, `Vendor/CX265Deep` |

Come chiede la licenza IJG: this software is based in part on the work of the Independent JPEG Group.

I sorgenti in `Vendor/CJXL` sono quelli ufficiali (solo i file della libreria, senza strumenti né prove), con le licenze in `Vendor/CJXL/licenses`. L'unico ritocco è nei commenti di un file di libjxl, dove i trattini tipografici sono resi col trattino semplice, e lo fa `Tools/vendor_libs.py`.

Lo stesso vale per gli altri codificatori: `Tools/vendor_encoders.py` copia dai sorgenti ufficiali solo i file che servono, rende col trattino semplice i trattini tipografici dei commenti e fa le poche modifiche elencate all'inizio dello script. Le licenze sono nella cartella `licenses` di ogni libreria. jpegli usa la copia di Highway di `Vendor/CJXL`.

Per aggiornare uno di quei codificatori: si scaricano le sue versioni ufficiali in una cartella a parte, una sottocartella per libreria (`jpegli` col sottomodulo `third_party/libjpeg-turbo`, `libpng`, `aom`, `libavif`, `libheif`, `x265`), si lancia `python3 -I Tools/vendor_encoders.py <cartella> Vendor --cmake <cmake>`, poi `swift test`.

Per aggiornare libjxl: si scarica la versione nuova in una cartella a parte, coi sottomoduli `third_party/highway`, `brotli` e `skcms`, si lancia `python3 -I Tools/vendor_libs.py <libjxl> Vendor`, poi `swift test`. Per aggiornare libwebp si cambia la versione in `Package.swift`, insieme a quella che Nami risolve per SDWebImageWebPCoder. Le versioni si aggiornano in questa tabella, in `Package.swift` e nella scheda Info di Nami.
