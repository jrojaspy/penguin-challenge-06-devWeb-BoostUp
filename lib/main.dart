import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb, Uint8List;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:universal_html/html.dart' as html;

void main() {
  runApp(const FotoMagiaApp());
}

class FotoMagiaApp extends StatelessWidget {
  const FotoMagiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FotoMagia',
      theme: ThemeData(
        primarySwatch: Colors.deepPurple,
        useMaterial3: true,
      ),
      home: const FotoMagiaHome(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class FotoMagiaHome extends StatefulWidget {
  const FotoMagiaHome({super.key});

  @override
  State<FotoMagiaHome> createState() => _FotoMagiaHomeState();
}

class _FotoMagiaHomeState extends State<FotoMagiaHome> {
  final ImagePicker _picker = ImagePicker();
  File? _imageFile;
  Uint8List? _imageBytes;
  bool _isProcessing = false;

  // Matrices de Color para los filtros en tiempo real (vista previa)
  final Map<String, List<double>> _filters = {
    'Original': [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0],
    'Blanco y Negro': [
      0.33, 0.33, 0.33, 0, 0,
      0.33, 0.33, 0.33, 0, 0,
      0.33, 0.33, 0.33, 0, 0,
      0, 0, 0, 1, 0,
    ],
    'Sepia': [
      0.39, 0.76, 0.18, 0, 0,
      0.34, 0.68, 0.16, 0, 0,
      0.27, 0.53, 0.13, 0, 0,
      0, 0, 0, 1, 0,
    ],
    'Invertido': [
      -1, 0, 0, 0, 255,
      0, -1, 0, 0, 255,
      0, 0, -1, 0, 255,
      0, 0, 0, 1, 0,
    ],
  };

  String _currentFilterName = 'Original';

  // ---------------------------------------------------------
  // 1. SELECCIÓN DE IMAGEN (Cámara o Galería)
  // ---------------------------------------------------------
  // 1. SELECCIÓN DE IMAGEN (Cámara o Galería)
  Future<void> _pickImage(ImageSource source) async {
    // En web, el navegador maneja los permisos automáticamente
    if (kIsWeb) {
      try {
        final XFile? image = await _picker.pickImage(
          source: source,
          imageQuality: 85,
        );
        if (image != null) {
          final bytes = await image.readAsBytes();
          setState(() {
            _imageBytes = bytes;
            _imageFile = null;
            _currentFilterName = 'Original';
          });
        }
      } catch (e) {
        _showSnackBar('❌ Error al invocar la imagen: $e');
      }
      return;
    }

    // 📱 MÓVIL: Manejo inteligente de permisos según la versión de Android
    bool hasPermission = false;
    
    if (source == ImageSource.camera) {
      // Para cámara, siempre pedimos permiso de cámara
      final status = await Permission.camera.request();
      hasPermission = status.isGranted;
    } else {
      // Para galería, detectamos la versión de Android
      if (await Permission.photos.isGranted || await Permission.photos.isLimited) {
        hasPermission = true;
      } else {
        // Android 13+ usa READ_MEDIA_IMAGES
        // Android 12 y anteriores usan STORAGE
        final photosStatus = await Permission.photos.request();
        final storageStatus = await Permission.storage.request();
        hasPermission = photosStatus.isGranted || storageStatus.isGranted;
      }
    }

    if (!hasPermission) {
      _showSnackBar('⚠️ Permiso denegado. La magia requiere tu autorización.');
      // Ofrecer abrir configuración si el usuario denegó permanentemente
      if (await Permission.photos.isPermanentlyDenied || 
          await Permission.storage.isPermanentlyDenied) {
        _showOpenSettingsDialog();
      }
      return;
    }

    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        imageQuality: 85,
      );

      if (image != null) {
        setState(() {
          _imageFile = File(image.path);
          _imageBytes = null;
          _currentFilterName = 'Original';
        });
      }
    } catch (e) {
      _showSnackBar('❌ Error al invocar la imagen: $e');
    }
  }

  // 🛠️ Diálogo para abrir configuración si el permiso fue denegado permanentemente
  void _showOpenSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('🔒 Permiso necesario'),
        content: const Text(
          'Para usar la galería, necesitamos permiso para acceder a tus fotos. '
          '¿Deseas abrir la configuración para habilitarlo?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text('Abrir Configuración'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // 3. GUARDAR LA OBRA MAESTRA (Multiplataforma)
  // ---------------------------------------------------------
  Future<void> _saveImage() async {
    setState(() => _isProcessing = true);

    try {
      Uint8List bytes;

      if (kIsWeb) {
        bytes = _imageBytes!;
      } else {
        bytes = await _imageFile!.readAsBytes();
      }

      // Decodificar imagen
      final img.Image decodedImage = img.decodeImage(bytes)!;

      // Aplicar filtro con las funciones modernas del paquete 'image'
      img.Image filteredImage;
      switch (_currentFilterName) {
        case 'Blanco y Negro':
          filteredImage = img.grayscale(decodedImage);
          break;
        case 'Sepia':
          filteredImage = img.sepia(decodedImage);
          break;
        case 'Invertido':
          filteredImage = img.invert(decodedImage);
          break;
        default:
          filteredImage = decodedImage;
      }

      // Codificar imagen final en JPG
      final encodedBytes = img.encodeJpg(filteredImage, quality: 95);

      if (kIsWeb) {
        // 🌐 WEB: Descargar archivo
        final blob = html.Blob([encodedBytes]);
        final url = html.Url.createObjectUrlFromBlob(blob);

        final anchor = html.AnchorElement(href: url)
          ..setAttribute(
            "download",
            "fotomagia_${DateTime.now().millisecondsSinceEpoch}.jpg",
          );

        anchor.click();
        html.Url.revokeObjectUrl(url);

        _showSnackBar('✨ ¡Obra maestra descargada!');
      } else {
        // 📱 MÓVIL: Guardar en galería real
        final directory = await getTemporaryDirectory();
        final fileName =
            "fotomagia_${DateTime.now().millisecondsSinceEpoch}.jpg";
        final tempPath = '${directory.path}/$fileName';
        final File tempFile = File(tempPath);

        await tempFile.writeAsBytes(encodedBytes);

        // Guardar en la galería real del dispositivo
        await ImageGallerySaverPlus.saveFile(tempPath);

        // Limpiar archivo temporal
        if (await tempFile.exists()) await tempFile.delete();

        _showSnackBar('✨ ¡Obra maestra guardada en tu galería!');
      }

      // Volver a la pantalla inicial tras 2 segundos
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() {
            _imageFile = null;
            _imageBytes = null;
          });
        }
      });
    } catch (e) {
      _showSnackBar('❌ Error al guardar el hechizo: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ---------------------------------------------------------
  // BUILD PRINCIPAL
  // ---------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final bool hasImage = kIsWeb ? _imageBytes != null : _imageFile != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('📸 FotoMagia'),
        centerTitle: true,
        actions: [
          if (hasImage)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() {
                _imageFile = null;
                _imageBytes = null;
              }),
            ),
        ],
      ),
      body: hasImage ? _buildEditScreen() : _buildSelectionScreen(),
    );
  }

  // ---------------------------------------------------------
  // PASO 1: Pantalla de Selección
  // ---------------------------------------------------------
  Widget _buildSelectionScreen() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.auto_awesome, size: 80, color: Colors.deepPurple),
            const SizedBox(height: 20),
            const Text(
              'Transforma tus fotos en arte',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              kIsWeb ? 'Versión Web' : 'Versión Móvil',
              style: const TextStyle(color: Colors.grey, fontSize: 14),
            ),
            const SizedBox(height: 40),
            ElevatedButton.icon(
              icon: const Icon(Icons.camera_alt),
              label: const Text('Tomar Foto'),
              style: ElevatedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                minimumSize: const Size(250, 50),
              ),
              onPressed: () => _pickImage(ImageSource.camera),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: const Icon(Icons.photo_library),
              label: const Text('Elegir de la Galería'),
              style: ElevatedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                minimumSize: const Size(250, 50),
              ),
              onPressed: () => _pickImage(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // PASOS 2 y 3: Pantalla de Edición
  // ---------------------------------------------------------
  Widget _buildEditScreen() {
    return Column(
      children: [
        // Imagen con filtro en tiempo real
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ColorFiltered(
              colorFilter: ColorFilter.matrix(_filters[_currentFilterName]!),
              child: kIsWeb
                  ? Image.memory(_imageBytes!, fit: BoxFit.contain)
                  : Image.file(_imageFile!, fit: BoxFit.contain),
            ),
          ),
        ),

        // Barra de filtros inferior
        Container(
          height: 100,
          color: Colors.grey[200],
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _filters.keys.length,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemBuilder: (context, index) {
              final filterName = _filters.keys.elementAt(index);
              final isSelected = _currentFilterName == filterName;

              return GestureDetector(
                onTap: () => setState(() => _currentFilterName = filterName),
                child: Container(
                  width: 80,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: isSelected ? Colors.deepPurple : Colors.transparent,
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        height: 50,
                        width: 50,
                        child: ColorFiltered(
                          colorFilter: ColorFilter.matrix(_filters[filterName]!),
                          child: kIsWeb
                              ? Image.memory(_imageBytes!, fit: BoxFit.cover)
                              : Image.file(_imageFile!, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        filterName,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // Botón de Guardar
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepPurple,
              ),
              onPressed: _isProcessing ? null : _saveImage,
              child: _isProcessing
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text(
                      kIsWeb
                          ? '✨ Descargar Obra Maestra'
                          : '✨ Guardar Obra Maestra',
                      style:
                          const TextStyle(fontSize: 16, color: Colors.white),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}