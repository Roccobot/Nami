# Crediti

NamiConvert è il modulo di conversione di Nami per macOS, sotto licenza GPL-3.0-or-later come Nami.

L'idea di una catena ordinata di azioni seguita dai criteri d'uscita è quella dei convertitori in lotto, fra cui XnConvert di XnSoft (Francia). NamiConvert non contiene codice, file, testi, icone né immagini di XnConvert.

## Librerie di terze parti

Oltre ai framework di Apple (ImageIO, Core Image, Core Graphics, Core Text, Accelerate, AppKit, SwiftUI), il pacchetto contiene i sorgenti di queste librerie, copiati in `Vendor/` (solo i file della libreria, senza strumenti né prove). Il codice è quello dei sorgenti ufficiali; l'unico ritocco è nei commenti di un file di libjxl, dove i trattini tipografici sono resi col trattino semplice, e lo fa `Tools/vendor_libs.py`. Tutte le licenze sono compatibili con GPL-3.0; i testi completi sono in `Vendor/CWebP/licenses` e `Vendor/CJXL/licenses`.

| Libreria | Versione | Licenza | Autori | A che cosa serve |
|---|---|---|---|---|
| libwebp (con libwebpmux e libsharpyuv) | 1.6.0 | BSD-3-Clause, più concessione di brevetti | Google LLC (Stati Uniti) e contributori | Scrittura dei WebP, fissi e animati |
| libjxl | 0.13.0 | BSD-3-Clause, più concessione di brevetti | JPEG XL Project Authors: Google (Zurigo), Cloudinary e altri | Scrittura dei JPEG XL, fissi e animati |
| Highway | quella fissata da libjxl | Apache-2.0 | Google LLC (Stati Uniti) | Istruzioni SIMD per libjxl |
| Brotli | quella fissata da libjxl | MIT | Google LLC (Stati Uniti) | Compressione dei metadati in libjxl |
| skcms | quella fissata da libjxl | BSD-3-Clause | Google LLC (Stati Uniti), progetto Skia | Profili colore in libjxl |

Per aggiornarle: si scaricano le versioni nuove in una cartella a parte (libjxl coi sottomoduli `third_party/highway`, `brotli` e `skcms`), si lancia `python3 -I Tools/vendor_libs.py <libwebp> <libjxl> Vendor`, poi `swift test`. Le versioni si aggiornano in questa tabella, in `Package.swift` e nella scheda Info di Nami.
