#include "CEncoders.h"

#include <libheif/heif.h>

#include <cstdlib>
#include <algorithm>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>

namespace {

template <typename T, void (*Release)(T *)>
struct Releaser {
  void operator()(T *p) const { Release(p); }
};
using Context = std::unique_ptr<heif_context, Releaser<heif_context, heif_context_free>>;
using Encoder = std::unique_ptr<heif_encoder, Releaser<heif_encoder, heif_encoder_release>>;
using Options = std::unique_ptr<heif_encoding_options, Releaser<heif_encoding_options, heif_encoding_options_free>>;
using Color = std::unique_ptr<heif_color_profile_nclx, Releaser<heif_color_profile_nclx, heif_nclx_color_profile_free>>;
struct ImageRelease {
  void operator()(const heif_image *p) const { heif_image_release(p); }
};
struct HandleRelease {
  void operator()(const heif_image_handle *p) const { heif_image_handle_release(p); }
};

bool Good(const heif_error &e) { return e.code == heif_error_Ok; }

heif_error Append(heif_context *, const void *data, size_t size, void *user) {
  static_cast<std::string *>(user)->append(static_cast<const char *>(data), size);
  return {heif_error_Ok, heif_suberror_Unspecified, ""};
}

/// The pixels as libheif wants them: 8 bits, or the wanted depth in 16-bit words.
heif_image *Pixels(const nami_image &image, int depth) {
  const bool alpha = image.channels == 4;
  const heif_chroma chroma = depth > 8 ? (alpha ? heif_chroma_interleaved_RRGGBBAA_LE : heif_chroma_interleaved_RRGGBB_LE)
                                       : (alpha ? heif_chroma_interleaved_RGBA : heif_chroma_interleaved_RGB);
  heif_image *raw = nullptr;
  const int width = static_cast<int>(image.width), height = static_cast<int>(image.height);
  if (!Good(heif_image_create(width, height, heif_colorspace_RGB, chroma, &raw))) return nullptr;
  std::unique_ptr<heif_image, ImageRelease> out(raw);
  if (!Good(heif_image_add_plane(raw, heif_channel_interleaved, width, height, depth))) return nullptr;
  size_t stride = 0;
  uint8_t *plane = heif_image_get_plane2(raw, heif_channel_interleaved, &stride);
  if (!plane) return nullptr;
  const size_t values = static_cast<size_t>(image.width) * image.channels;
  const uint32_t top = (1u << depth) - 1;
  for (uint32_t y = 0; y < image.height; y++) {
    const uint8_t *from = static_cast<const uint8_t *>(image.pixels) + image.row_bytes * y;
    uint8_t *to = plane + stride * y;
    const uint16_t *from16 = reinterpret_cast<const uint16_t *>(from);
    uint16_t *to16 = reinterpret_cast<uint16_t *>(to);
    if (depth > 8) {
      const uint32_t full = image.bits > 8 ? 65535 : 255;
      for (size_t i = 0; i < values; i++) {
        const uint32_t v = image.bits > 8 ? from16[i] : from[i];
        to16[i] = static_cast<uint16_t>((v * top + full / 2) / full);
      }
    } else if (image.bits > 8) {
      for (size_t i = 0; i < values; i++) to[i] = static_cast<uint8_t>((from16[i] * 255u + 32767u) / 65535u);
    } else {
      std::memcpy(to, from, values);
    }
  }
  return out.release();
}

bool Set(heif_encoder *encoder, const char *name, const std::string &value) {
  return Good(heif_encoder_set_parameter_string(encoder, name, value.c_str()));
}

/// libheif puts its own values over the ones of the preset and of the tune: here they come back.
bool Restore(heif_encoder *encoder, const nami_image &image, const nami_heic_settings &settings) {
  const std::string preset = settings.preset, tune = settings.tune;
  int depth = preset == "placebo" ? 4 : preset == "slower" || preset == "veryslow" ? 3 : 1;
  // A narrow image has blocks of 16 pixels, which cannot be split four times.
  if (std::min(image.width, image.height) < 32) depth = std::min(depth, 3);
  if (!Set(encoder, "x265:tu-intra-depth", std::to_string(depth)) || !Set(encoder, "x265:tu-inter-depth", std::to_string(depth))) {
    return false;
  }
  const bool grain = tune == "grain";
  return Set(encoder, "x265:aq-mode", tune == "ssim" ? "2" : "0") && Set(encoder, "x265:psy-rd", grain ? "4.0" : "0") &&
         Set(encoder, "x265:psy-rdoq", grain ? "10.0" : "0");
}

bool Encode(const nami_image &image, const nami_heic_settings &settings, std::string *out) {
  if (!Good(heif_init(nullptr))) return false;
  Context context(heif_context_alloc());
  heif_encoder *rawEncoder = nullptr;
  if (!context || !Good(heif_context_get_encoder_for_format(context.get(), heif_compression_HEVC, &rawEncoder))) return false;
  Encoder encoder(rawEncoder);
  static const char *const chromas[] = {"444", "422", "420"};
  const std::string pools = std::to_string(image.threads);
  if (!Good(heif_encoder_set_lossless(rawEncoder, settings.lossless)) ||
      (!settings.lossless && !Good(heif_encoder_set_lossy_quality(rawEncoder, settings.quality))) ||
      !Good(heif_encoder_set_parameter_string(rawEncoder, "preset", settings.preset)) ||
      !Good(heif_encoder_set_parameter_string(rawEncoder, "tune", settings.tune)) ||
      !Good(heif_encoder_set_parameter_string(rawEncoder, "chroma", settings.lossless ? "444" : chromas[settings.chroma])) ||
      !Set(rawEncoder, "x265:pools", pools) || !Restore(rawEncoder, image, settings)) {
    return false;
  }

  std::unique_ptr<heif_image, ImageRelease> pixels(Pixels(image, settings.depth));
  Options options(heif_encoding_options_alloc());
  Color color(heif_nclx_color_profile_alloc());
  if (!pixels || !options || !color) return false;
  // sRGB when there is no profile; with one, these numbers only say how luma and chroma are made.
  color->color_primaries = heif_color_primaries_ITU_R_BT_709_5;
  color->transfer_characteristics = heif_transfer_characteristic_IEC_61966_2_1;
  color->matrix_coefficients =
      settings.lossless ? heif_matrix_coefficients_RGB_GBR : heif_matrix_coefficients_ITU_R_BT_601_6;
  color->full_range_flag = 1;
  if (image.icc_size > 0 &&
      !Good(heif_image_set_raw_color_profile(pixels.get(), "prof", image.icc, image.icc_size))) {
    return false;
  }
  options->output_nclx_profile = color.get();
  options->save_two_colr_boxes_when_ICC_and_nclx_available = 1;
  options->image_orientation = static_cast<heif_orientation>(image.orientation);

  heif_image_handle *rawHandle = nullptr;
  const heif_error encoded = heif_context_encode_image(context.get(), pixels.get(), rawEncoder, options.get(), &rawHandle);
  options->output_nclx_profile = nullptr;
  if (!Good(encoded)) return false;
  std::unique_ptr<heif_image_handle, HandleRelease> handle(rawHandle);
  if (image.exif_size > 0 &&
      !Good(heif_context_add_exif_metadata(context.get(), rawHandle, image.exif, static_cast<int>(image.exif_size)))) {
    return false;
  }
  if (image.xmp_size > 0 &&
      !Good(heif_context_add_XMP_metadata(context.get(), rawHandle, image.xmp, static_cast<int>(image.xmp_size)))) {
    return false;
  }
  heif_writer writer = {1, Append};
  return Good(heif_context_write(context.get(), &writer, out)) && !out->empty();
}

/// x265 fills its tables of functions during the first encoding, without a lock: one small image for each
/// depth does it before the real ones, which can run together.
void Prepare(int depth) {
  static std::once_flag done[2];
  std::call_once(done[depth > 8], [depth] {
    const uint8_t gray[64 * 3] = {};
    nami_image image = {};
    image.pixels = gray;
    image.width = 64;
    image.height = 64;
    image.channels = 3;
    image.bits = 8;
    image.orientation = 1;
    image.threads = 1;
    const nami_heic_settings settings = {50, 0, NAMI_CHROMA_420, depth, "ultrafast", "ssim"};
    std::string file;
    Encode(image, settings, &file);
  });
}

}  // namespace

int nami_encode_heic(const nami_image *image, const nami_heic_settings *settings, nami_file *out) {
  out->data = nullptr;
  out->size = 0;
  // Memory can run out inside libheif, and an exception must not reach Swift.
  try {
    Prepare(settings->depth);
    std::string file;
    if (!Encode(*image, *settings, &file)) return 0;
    out->data = static_cast<uint8_t *>(malloc(file.size()));
    if (!out->data) return 0;
    std::memcpy(out->data, file.data(), file.size());
    out->size = file.size();
    return 1;
  } catch (...) {
    return 0;
  }
}
