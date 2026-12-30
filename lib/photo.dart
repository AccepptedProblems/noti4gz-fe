import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// What Discord takes in one message.
const maxPhotos = 10;

/// Shows the system's photo picker; empty when the user changes their mind. Large
/// photos come out smaller, so they send fast and stay within what Discord accepts.
Future<List<Uint8List>> pickPhotos() async {
  final files = await ImagePicker().pickMultiImage(
    maxWidth: 2048,
    maxHeight: 2048,
    imageQuality: 85,
  );
  // One more than can be sent is enough to tell that there were too many.
  return [for (final file in files.take(maxPhotos + 1)) await file.readAsBytes()];
}

/// Whether this is a HEIC photo, as iPhones take them. Goes by the content, since
/// not every system knows the type.
bool isHeic(Uint8List photo) =>
    photo.length > 12 &&
    String.fromCharCodes(photo, 4, 8) == 'ftyp' &&
    const {
      'heic', 'heix', 'heim', 'heis', 'hevc', 'hevx', 'mif1', 'msf1', //
    }.contains(String.fromCharCodes(photo, 8, 12));
