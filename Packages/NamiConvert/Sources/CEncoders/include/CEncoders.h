// The encoders with more options, behind one C function each: pixels and settings in, a file out.
// They hide what Swift cannot use safely (libpng and jpegli report an error with longjmp) and keep
// the headers of the libraries out of the module.
#ifndef NAMI_CENCODERS_H_
#define NAMI_CENCODERS_H_

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Pixels without premultiplication, plus what goes in the file with them.
typedef struct {
  const void *pixels;
  uint32_t width;
  uint32_t height;
  size_t row_bytes;
  int channels;     // 1 gray, 2 gray and alpha, 3 RGB, 4 RGBA
  int bits;         // 8, or 16 in the byte order of the Mac
  int orientation;  // 1-8, as in EXIF
  double dpi;
  const uint8_t *icc;  // NULL: sRGB
  size_t icc_size;
  const uint8_t *exif;  // from the TIFF header on
  size_t exif_size;
  const uint8_t *xmp;
  size_t xmp_size;
  const uint8_t *segments;  // JPEG only: whole APPn segments, one after the other
  size_t segments_size;
  int threads;
} nami_image;

/// The file in memory: free `data` with free().
typedef struct {
  uint8_t *data;
  size_t size;
} nami_file;

/// Chroma subsampling.
enum { NAMI_CHROMA_444 = 0, NAMI_CHROMA_422 = 1, NAMI_CHROMA_420 = 2 };

typedef struct {
  int quality;  // 0-100
  int chroma;
  int progressive;
  int optimize_huffman;
  int adaptive_quantization;
  int smoothing;  // 0-100
} nami_jpegli_settings;

typedef struct {
  int level;   // 0-9
  int filter;  // 0 none, 1 sub, 2 up, 3 average, 4 Paeth, 5 the best for each row
  int interlaced;
} nami_png_settings;

typedef struct {
  int quality;  // 0-100
  int lossless;
  int chroma;
  int depth;  // 8, 10 or 12
  int speed;  // 0-10
} nami_avif_settings;

typedef struct {
  int quality;  // 0-100
  int lossless;
  int chroma;
  int depth;           // 8 or 10
  const char *preset;  // of x265
  const char *tune;    // of x265
} nami_heic_settings;

/// Every function returns 1 when the file is complete, 0 otherwise.
int nami_encode_jpegli(const nami_image *image, const nami_jpegli_settings *settings, nami_file *out);
int nami_encode_png(const nami_image *image, const nami_png_settings *settings, nami_file *out);
int nami_encode_avif(const nami_image *image, const nami_avif_settings *settings, nami_file *out);
int nami_encode_heic(const nami_image *image, const nami_heic_settings *settings, nami_file *out);

#ifdef __cplusplus
}
#endif

#endif  // NAMI_CENCODERS_H_
