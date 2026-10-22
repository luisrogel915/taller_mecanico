import 'package:image_picker/image_picker.dart';

/// Abstracción sobre la elección de imágenes.
///
/// Permite probar la app sin depender de la cámara o de la galería real del
/// dispositivo.
abstract class ImagenService {
  /// Abre la cámara o la galería y devuelve el archivo elegido.
  ///
  /// Devuelve `null` si el usuario cancela o si la plataforma no permite
  /// abrir el selector.
  Future<XFile?> elegir({required bool desdeCamara});
}

/// Implementación real basada en `image_picker`.
///
/// `image_picker` delega en la app de cámara y en la galería del sistema, así
/// que la app no necesita pedir el permiso `CAMERA` en Android.
class ImagePickerImagenService implements ImagenService {
  ImagePickerImagenService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<XFile?> elegir({required bool desdeCamara}) async {
    try {
      return await _picker.pickImage(
        source: desdeCamara ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    } catch (_) {
      // Sin permiso, sin cámara o error de la plataforma: se trata como si
      // el usuario hubiera cancelado.
      return null;
    }
  }
}
