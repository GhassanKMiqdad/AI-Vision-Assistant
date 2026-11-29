import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/models/models.dart';

enum CaptureSource { camera, library }

class PickedImage {
  const PickedImage({required this.bytes, required this.name, required this.mimeType});
  final Uint8List bytes;
  final String name;

  /// Sniffed from magic bytes, not trusted from the picker.
  final String? mimeType;
}

/// Thin seam over image_picker so the workspace is testable.
abstract interface class ImageSourceService {
  Future<PickedImage?> pick(CaptureSource source);
}

class ImagePickerSource implements ImageSourceService {
  ImagePickerSource([ImagePicker? picker]) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  @override
  Future<PickedImage?> pick(CaptureSource source) async {
    final file = await _picker.pickImage(
      source: source == CaptureSource.camera ? ImageSource.camera : ImageSource.gallery,
      // Re-encoding also converts HEIC captures to JPEG on iOS.
      maxWidth: 4096,
      maxHeight: 4096,
      imageQuality: 92,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return PickedImage(bytes: bytes, name: file.name, mimeType: sniffMime(bytes) ?? file.mimeType);
  }
}

final imageSourceProvider = Provider<ImageSourceService>((ref) => ImagePickerSource());

/// Magic-byte sniffing for the contract's accepted types.
String? sniffMime(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
  if (b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 && // RIFF
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50) {
    return 'image/webp';
  }
  if (b.length >= 4 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46) return 'application/pdf';
  return null;
}

enum UploadRejection { tooLarge, unsupportedType, empty }

/// Client-side pre-check against `/capabilities` limits. The server re-checks.
UploadRejection? validateUpload(PickedImage image, UploadLimits limits) {
  if (image.bytes.isEmpty) return UploadRejection.empty;
  if (image.bytes.length > limits.maxUploadBytes) return UploadRejection.tooLarge;
  final mime = image.mimeType;
  if (mime == null || !limits.acceptedMimeTypes.contains(mime)) return UploadRejection.unsupportedType;
  return null;
}
