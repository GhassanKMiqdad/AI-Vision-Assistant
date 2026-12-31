import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/models/models.dart';

/// Camera / photo library (image_picker) or a document file (file_picker:
/// PDF, JPEG, PNG, WEBP).
enum CaptureSource { camera, library, document }

/// A picked upload: an image or a document (the name is historical).
class PickedImage {
  const PickedImage({required this.bytes, required this.name, required this.mimeType, this.declaredSize});
  final Uint8List bytes;
  final String name;

  /// Sniffed from magic bytes, not trusted from the picker.
  final String? mimeType;

  /// Size reported by the picker when the file was too large to read (its
  /// [bytes] are then empty).
  final int? declaredSize;

  int get size => declaredSize ?? bytes.length;
  bool get isPdf => mimeType == 'application/pdf';
}

/// Thin seam over image_picker / file_picker so the workspace is testable.
///
/// [maxBytes] lets a source refuse to read a file it already knows is too
/// large (returning a [PickedImage] with [PickedImage.declaredSize] only).
abstract interface class ImageSourceService {
  Future<PickedImage?> pick(CaptureSource source, {int? maxBytes});
}

/// File extensions offered by the document picker (the contract's types).
const documentExtensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp'];

class ImagePickerSource implements ImageSourceService {
  ImagePickerSource([ImagePicker? picker]) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  @override
  Future<PickedImage?> pick(CaptureSource source, {int? maxBytes}) async {
    if (source == CaptureSource.document) return _pickDocument(maxBytes);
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

  Future<PickedImage?> _pickDocument(int? maxBytes) async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: documentExtensions);
    if (file == null) return null;
    final declared = file.lengthSync() ?? await file.length();
    if (maxBytes != null && declared != null && declared > maxBytes) {
      // Don't pull a file into memory only to reject it.
      return PickedImage(bytes: Uint8List(0), name: file.name, mimeType: mimeFromName(file.name), declaredSize: declared);
    }
    final bytes = await file.readAsBytes();
    return PickedImage(bytes: bytes, name: file.name, mimeType: sniffMime(bytes));
  }
}

/// Best guess from a file name, used only for files never read.
String? mimeFromName(String name) => switch (name.split('.').last.toLowerCase()) {
  'pdf' => 'application/pdf',
  'jpg' || 'jpeg' => 'image/jpeg',
  'png' => 'image/png',
  'webp' => 'image/webp',
  _ => null,
};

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
  if (image.size > limits.maxUploadBytes) return UploadRejection.tooLarge;
  if (image.bytes.isEmpty) return UploadRejection.empty;
  final mime = image.mimeType;
  if (mime == null || !limits.acceptedMimeTypes.contains(mime)) return UploadRejection.unsupportedType;
  return null;
}
