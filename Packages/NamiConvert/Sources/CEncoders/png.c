#include "CEncoders.h"

#include <png.h>
#include <setjmp.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
  uint8_t *data;
  size_t size;
  size_t capacity;
} Buffer;

static void Append(png_structp png, png_bytep bytes, size_t count) {
  Buffer *b = png_get_io_ptr(png);
  if (b->size + count > b->capacity) {
    size_t capacity = (b->size + count) * 2;
    uint8_t *grown = realloc(b->data, capacity);
    if (!grown) png_error(png, "memory");
    b->data = grown;
    b->capacity = capacity;
  }
  memcpy(b->data + b->size, bytes, count);
  b->size += count;
}

static void Flush(png_structp png) { (void)png; }
static void Leave(png_structp png, png_const_charp message) {
  (void)message;
  png_longjmp(png, 1);
}
static void Quiet(png_structp png, png_const_charp message) {
  (void)png;
  (void)message;
}

/// libpng refuses a profile whose length is not the one written inside it, or not a multiple of four:
/// a copy with zeros at the end and the right length. NULL when there is no profile.
static uint8_t *Profile(const nami_image *image, size_t *size) {
  *size = 0;
  if (image->icc_size < 132 || image->icc_size > PNG_UINT_31_MAX - 3) return NULL;
  const size_t whole = (image->icc_size + 3) & ~(size_t)3;
  uint8_t *copy = calloc(whole, 1);
  if (!copy) return NULL;
  memcpy(copy, image->icc, image->icc_size);
  if (png_get_uint_32(copy) != whole) {
    png_save_uint_32(copy, (png_uint_32)whole);
    // The checksum of the profile, which is no longer that one: zero means not computed.
    memset(copy + 84, 0, 16);
  }
  *size = whole;
  return copy;
}

int nami_encode_png(const nami_image *image, const nami_png_settings *settings, nami_file *out) {
  static const int filters[] = {PNG_FILTER_NONE, PNG_FILTER_SUB, PNG_FILTER_UP, PNG_FILTER_AVG, PNG_FILTER_PAETH, PNG_ALL_FILTERS};
  static const int types[] = {0, PNG_COLOR_TYPE_GRAY, PNG_COLOR_TYPE_GRAY_ALPHA, PNG_COLOR_TYPE_RGB, PNG_COLOR_TYPE_RGB_ALPHA};
  Buffer buffer = {0};
  Buffer *b = &buffer;
  out->data = NULL;
  out->size = 0;
  png_structp png = png_create_write_struct(PNG_LIBPNG_VER_STRING, NULL, Leave, Quiet);
  if (!png) return 0;
  png_infop info = png_create_info_struct(png);
  // libpng reads the rows of an interlaced image seven times: it wants all of them at once.
  png_bytep *rows = malloc(sizeof(png_bytep) * image->height);
  char *text = image->xmp_size ? calloc(image->xmp_size + 1, 1) : NULL;
  size_t icc_size;
  uint8_t *icc = Profile(image, &icc_size);
  int failed = !info || !rows || (image->xmp_size && !text) || (image->icc_size && !icc);
  if (!failed) {
    if (setjmp(png_jmpbuf(png))) failed = 1;
  }
  if (failed) {
    png_destroy_write_struct(&png, &info);
    free(rows);
    free(text);
    free(icc);
    free(b->data);
    return 0;
  }
  for (uint32_t y = 0; y < image->height; y++) rows[y] = (png_bytep)image->pixels + image->row_bytes * y;
  png_set_write_fn(png, b, Append, Flush);
  // The largest image of the module is wider than the limits libpng starts with.
  png_set_user_limits(png, PNG_UINT_31_MAX, PNG_UINT_31_MAX);
  png_set_IHDR(png, info, image->width, image->height, image->bits > 8 ? 16 : 8, types[image->channels],
               settings->interlaced ? PNG_INTERLACE_ADAM7 : PNG_INTERLACE_NONE, PNG_COMPRESSION_TYPE_DEFAULT,
               PNG_FILTER_TYPE_DEFAULT);
  png_set_compression_level(png, settings->level);
  png_set_filter(png, PNG_FILTER_TYPE_BASE, filters[settings->filter]);
  if (icc) {
    png_set_iCCP(png, info, "ICC Profile", PNG_COMPRESSION_TYPE_BASE, icc, (png_uint_32)icc_size);
  } else if (image->channels > 2) {
    png_set_sRGB(png, info, PNG_sRGB_INTENT_PERCEPTUAL);
  }
  if (image->dpi > 0) {
    png_uint_32 meter = (png_uint_32)(image->dpi / 0.0254 + 0.5);
    png_set_pHYs(png, info, meter, meter, PNG_RESOLUTION_METER);
  }
  if (image->exif_size > 0) png_set_eXIf_1(png, info, (png_uint_32)image->exif_size, (png_bytep)image->exif);
  if (text) {
    memcpy(text, image->xmp, image->xmp_size);
    png_text chunk = {0};
    chunk.compression = PNG_ITXT_COMPRESSION_NONE;
    chunk.key = "XML:com.adobe.xmp";
    chunk.text = text;
    chunk.itxt_length = image->xmp_size;
    chunk.lang = "";
    chunk.lang_key = "";
    png_set_text(png, info, &chunk, 1);
  }
  png_write_info(png, info);
  if (image->bits > 8) png_set_swap(png);
  png_write_image(png, rows);
  png_write_end(png, info);
  png_destroy_write_struct(&png, &info);
  free(rows);
  free(text);
  free(icc);
  out->data = b->data;
  out->size = b->size;
  return 1;
}
