#include "CEncoders.h"

#include <csetjmp>
#include <cstdlib>

#include "lib/jpegli/encode.h"

namespace {

struct ErrorManager {
  jpeg_error_mgr base;
  jmp_buf jump;
};

void Leave(j_common_ptr cinfo) { longjmp(reinterpret_cast<ErrorManager *>(cinfo->err)->jump, 1); }
void Quiet(j_common_ptr) {}

/// The file in memory. The one of jpegli does not check that the memory is there.
struct Destination {
  jpeg_destination_mgr base;
  uint8_t *data;
  size_t capacity;
};

void Grow(j_compress_ptr cinfo, size_t capacity) {
  Destination *d = reinterpret_cast<Destination *>(cinfo->dest);
  uint8_t *grown = static_cast<uint8_t *>(realloc(d->data, capacity));
  if (!grown) cinfo->err->error_exit(reinterpret_cast<j_common_ptr>(cinfo));
  d->base.next_output_byte = grown + d->capacity;
  d->base.free_in_buffer = capacity - d->capacity;
  d->data = grown;
  d->capacity = capacity;
}
void Begin(j_compress_ptr cinfo) { Grow(cinfo, 1 << 16); }
boolean Full(j_compress_ptr cinfo) {
  Grow(cinfo, reinterpret_cast<Destination *>(cinfo->dest)->capacity * 2);
  return TRUE;
}
void End(j_compress_ptr) {}

// No object with a destructor lives in this function: longjmp would skip it.
int Encode(const nami_image *image, const nami_jpegli_settings *settings, Destination *destination, nami_file *out) {

  jpeg_compress_struct cinfo = {};
  ErrorManager errors = {};
  cinfo.err = jpegli_std_error(&errors.base);
  errors.base.error_exit = Leave;
  errors.base.output_message = Quiet;
  if (setjmp(errors.jump)) {
    jpegli_destroy_compress(&cinfo);
    return 0;
  }
  jpegli_create_compress(&cinfo);
  destination->base.init_destination = Begin;
  destination->base.empty_output_buffer = Full;
  destination->base.term_destination = End;
  cinfo.dest = &destination->base;
  cinfo.image_width = image->width;
  cinfo.image_height = image->height;
  cinfo.input_components = image->channels;
  cinfo.in_color_space = image->channels == 1 ? JCS_GRAYSCALE : JCS_RGB;
  jpegli_set_defaults(&cinfo);
  if (cinfo.num_components == 3) {
    cinfo.comp_info[0].h_samp_factor = settings->chroma == NAMI_CHROMA_444 ? 1 : 2;
    cinfo.comp_info[0].v_samp_factor = settings->chroma == NAMI_CHROMA_420 ? 2 : 1;
    for (int c = 1; c < 3; c++) {
      cinfo.comp_info[c].h_samp_factor = 1;
      cinfo.comp_info[c].v_samp_factor = 1;
    }
  }
  jpegli_set_input_format(&cinfo, image->bits > 8 ? JPEGLI_TYPE_UINT16 : JPEGLI_TYPE_UINT8, JPEGLI_NATIVE_ENDIAN);
  jpegli_enable_adaptive_quantization(&cinfo, settings->adaptive_quantization ? TRUE : FALSE);
  jpegli_set_quality(&cinfo, settings->quality, TRUE);
  jpegli_set_progressive_level(&cinfo, settings->progressive ? 2 : 0);
  // A progressive JPEG always has its own Huffman tables.
  cinfo.optimize_coding = settings->optimize_huffman || settings->progressive ? TRUE : FALSE;
  cinfo.smoothing_factor = settings->smoothing;
  if (image->dpi >= 1 && image->dpi <= 65535) {
    cinfo.density_unit = 1;
    cinfo.X_density = cinfo.Y_density = static_cast<UINT16>(image->dpi + 0.5);
  }
  jpegli_start_compress(&cinfo, TRUE);
  for (size_t i = 0; i + 4 <= image->segments_size && image->segments[i] == 0xFF;) {
    const size_t length = image->segments[i + 2] << 8 | image->segments[i + 3];
    if (length < 2 || i + 2 + length > image->segments_size) break;
    jpegli_write_marker(&cinfo, image->segments[i + 1], image->segments + i + 4, static_cast<unsigned int>(length - 2));
    i += 2 + length;
  }
  if (image->icc_size > 0) {
    jpegli_write_icc_profile(&cinfo, image->icc, static_cast<unsigned int>(image->icc_size));
  }
  while (cinfo.next_scanline < cinfo.image_height) {
    JSAMPROW row = static_cast<JSAMPROW>(const_cast<void *>(image->pixels)) + image->row_bytes * cinfo.next_scanline;
    jpegli_write_scanlines(&cinfo, &row, 1);
  }
  jpegli_finish_compress(&cinfo);
  jpegli_destroy_compress(&cinfo);
  out->data = destination->data;
  out->size = destination->capacity - destination->base.free_in_buffer;
  return 1;
}

}  // namespace

int nami_encode_jpegli(const nami_image *image, const nami_jpegli_settings *settings, nami_file *out) {
  out->data = nullptr;
  out->size = 0;
  Destination destination = {};
  // Memory can run out inside jpegli, and an exception must not reach Swift.
  try {
    if (Encode(image, settings, &destination, out)) return 1;
  } catch (...) {
  }
  free(destination.data);
  return 0;
}
