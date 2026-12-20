import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// The share of grey pixels at and above which a still is TfL's
/// placeholder.
///
/// As measured, placeholders have 0.86 to 0.92, real stills at most 0.31 and
/// a dark night still 0.048.
const double placeholderGreyShare = 0.6;

/// How far each of a pixel's red, green and blue may be from 128 for the
/// pixel to count as placeholder grey.
const int placeholderGreyTolerance = 6;

/// The widest or tallest still accepted. TfL's are 352 by 288; one far
/// larger is not a camera still, and decoding it could take more memory
/// than the server has.
const int maxStillSide = 2000;

/// Clips shorter than this are TfL's placeholder: it sends a one-second clip
/// of about 12 KB, and real ten-second clips are 50 KB or more.
const int placeholderClipBytes = 20 * 1024;

/// Whether [jpeg] is TfL's "camera not available" still: a flat mid-grey
/// frame with the time, camera id and place burned in.
///
/// The burned-in text changes every frame, so no hash finds it, and its
/// size overlaps real stills (a dark night still can be smaller), so the
/// test is on the pixels: the share within [placeholderGreyTolerance] of
/// (128, 128, 128) on every channel, at least [placeholderGreyShare].
///
/// Decodes the whole image, so call it once per fetch, not per request.
/// Reads the frame size from the JPEG header first, and throws a
/// [FormatException] for a still wider or taller than [maxStillSide]
/// without decoding it. Bytes whose size cannot be read, or that do not
/// decode as a JPEG, are not a placeholder.
bool isPlaceholderStill(Uint8List jpeg) {
  final size = jpegFrameSize(jpeg);
  if (size == null) return false;
  if (size.width > maxStillSide || size.height > maxStillSide) {
    throw FormatException(
      'A ${size.width} by ${size.height} still is not a camera still',
    );
  }
  final img.Image? image;
  try {
    image = img.decodeJpg(jpeg);
  } on Object {
    // Corrupt data can fail the decoder with an Error as well.
    return false;
  }
  if (image == null || image.width == 0 || image.height == 0) return false;
  var grey = 0;
  for (final pixel in image) {
    if (_nearMidGrey(pixel.r) &&
        _nearMidGrey(pixel.g) &&
        _nearMidGrey(pixel.b)) {
      grey++;
    }
  }
  return grey / (image.width * image.height) >= placeholderGreyShare;
}

/// Whether [mp4] is TfL's placeholder clip: see [placeholderClipBytes].
bool isPlaceholderClip(Uint8List mp4) => mp4.length < placeholderClipBytes;

/// The frame size in [jpeg]'s header (its start-of-frame segment), read
/// without decoding the image; null when the bytes are not a JPEG with a
/// frame header before the image data.
({int width, int height})? jpegFrameSize(Uint8List jpeg) {
  if (jpeg.length < 4 || jpeg[0] != 0xFF || jpeg[1] != 0xD8) return null;
  var i = 2;
  while (i + 3 < jpeg.length) {
    if (jpeg[i] != 0xFF) return null;
    final marker = jpeg[i + 1];
    if (marker == 0xFF) {
      // A fill byte before the marker.
      i++;
      continue;
    }
    if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
      // A marker with no segment.
      i += 2;
      continue;
    }
    // Image data or the end, with no frame header before it.
    if (marker == 0xDA || marker == 0xD9) return null;
    final length = (jpeg[i + 2] << 8) | jpeg[i + 3];
    if (length < 2) return null;
    final isFrame =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isFrame) {
      if (i + 8 >= jpeg.length) return null;
      return (
        height: (jpeg[i + 5] << 8) | jpeg[i + 6],
        width: (jpeg[i + 7] << 8) | jpeg[i + 8],
      );
    }
    i += 2 + length;
  }
  return null;
}

bool _nearMidGrey(num channel) =>
    (channel - 128).abs() <= placeholderGreyTolerance;
