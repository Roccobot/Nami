#include "CEncoders.h"

#include <avif/avif.h>
#include <stdlib.h>

// Orientation as the rotation and the mirror of the container (MIAF, 7.3.6.7): the rotation comes first.
static void SetOrientation(avifImage *avif, int orientation) {
  static const struct { int rotate, angle, mirror, axis; } codes[] = {
      {0, 0, 0, 0}, {0, 0, 1, 1}, {1, 2, 0, 0}, {0, 0, 1, 0}, {1, 1, 1, 0}, {1, 3, 0, 0}, {1, 3, 1, 0}, {1, 1, 0, 0}};
  if (orientation < 2 || orientation > 8) return;
  const int i = orientation - 1;
  if (codes[i].rotate) {
    avif->transformFlags |= AVIF_TRANSFORM_IROT;
    avif->irot.angle = (uint8_t)codes[i].angle;
  }
  if (codes[i].mirror) {
    avif->transformFlags |= AVIF_TRANSFORM_IMIR;
    avif->imir.axis = (uint8_t)codes[i].axis;
  }
}

static avifResult Fill(const nami_image *image, const nami_avif_settings *settings, avifImage *avif) {
  avifResult result = AVIF_RESULT_OK;
  avif->yuvRange = AVIF_RANGE_FULL;
  // Lossless: the three colors go in the file as they are, without a conversion to luma and chroma.
  avif->matrixCoefficients = settings->lossless ? AVIF_MATRIX_COEFFICIENTS_IDENTITY : AVIF_MATRIX_COEFFICIENTS_BT601;
  if (image->icc_size > 0) {
    result = avifImageSetProfileICC(avif, image->icc, image->icc_size);
  } else {
    avif->colorPrimaries = AVIF_COLOR_PRIMARIES_BT709;
    avif->transferCharacteristics = AVIF_TRANSFER_CHARACTERISTICS_SRGB;
  }
  if (result == AVIF_RESULT_OK && image->exif_size > 0) result = avifImageSetMetadataExif(avif, image->exif, image->exif_size);
  if (result == AVIF_RESULT_OK && image->xmp_size > 0) result = avifImageSetMetadataXMP(avif, image->xmp, image->xmp_size);
  if (result != AVIF_RESULT_OK) return result;
  SetOrientation(avif, image->orientation);

  avifRGBImage rgb;
  avifRGBImageSetDefaults(&rgb, avif);
  rgb.format = image->channels == 4 ? AVIF_RGB_FORMAT_RGBA : AVIF_RGB_FORMAT_RGB;
  rgb.depth = image->bits;
  rgb.chromaDownsampling = AVIF_CHROMA_DOWNSAMPLING_BEST_QUALITY;
  rgb.maxThreads = image->threads;
  rgb.pixels = (uint8_t *)image->pixels;
  rgb.rowBytes = (uint32_t)image->row_bytes;
  return avifImageRGBToYUV(avif, &rgb);
}

int nami_encode_avif(const nami_image *image, const nami_avif_settings *settings, nami_file *out) {
  static const avifPixelFormat formats[] = {AVIF_PIXEL_FORMAT_YUV444, AVIF_PIXEL_FORMAT_YUV422, AVIF_PIXEL_FORMAT_YUV420};
  out->data = NULL;
  out->size = 0;
  avifRWData data = AVIF_DATA_EMPTY;
  avifResult result = AVIF_RESULT_OUT_OF_MEMORY;
  avifImage *avif = avifImageCreate(image->width, image->height, (uint32_t)settings->depth,
                                    settings->lossless ? AVIF_PIXEL_FORMAT_YUV444 : formats[settings->chroma]);
  avifEncoder *encoder = avifEncoderCreate();
  if (avif && encoder) {
    encoder->maxThreads = image->threads;
    encoder->speed = settings->speed;
    encoder->autoTiling = AVIF_TRUE;
    encoder->quality = settings->lossless ? AVIF_QUALITY_LOSSLESS : settings->quality;
    encoder->qualityAlpha = encoder->quality;
    result = Fill(image, settings, avif);
    if (result == AVIF_RESULT_OK) result = avifEncoderWrite(encoder, avif, &data);
  }
  if (result == AVIF_RESULT_OK && data.size > 0) {
    // The memory of libavif is its own: the caller frees with free().
    out->data = malloc(data.size);
    if (out->data) {
      __builtin_memcpy(out->data, data.data, data.size);
      out->size = data.size;
    }
  }
  avifRWDataFree(&data);
  if (encoder) avifEncoderDestroy(encoder);
  if (avif) avifImageDestroy(avif);
  return out->data != NULL;
}
