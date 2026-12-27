import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

class PickedVehiclePhoto {
  const PickedVehiclePhoto({
    required this.bytes,
    required this.filename,
    this.mimeType,
  });

  final Uint8List bytes;
  final String filename;
  final String? mimeType;
}

typedef VehicleImagePicker = Future<PickedVehiclePhoto?> Function(
  ImageSource source,
);

/// Full-screen camera mode for Visual Search with an embedded Gallery button
/// inside the capture interface.
class VisualSearchCameraScreen extends StatefulWidget {
  const VisualSearchCameraScreen({
    super.key,
    this.availableCamerasLoader,
    this.cameraCaptureOverride,
    this.galleryPickerOverride,
  });

  final Future<List<CameraDescription>> Function()? availableCamerasLoader;
  final Future<PickedVehiclePhoto?> Function()? cameraCaptureOverride;
  final Future<PickedVehiclePhoto?> Function()? galleryPickerOverride;

  @override
  State<VisualSearchCameraScreen> createState() =>
      _VisualSearchCameraScreenState();
}

class _VisualSearchCameraScreenState extends State<VisualSearchCameraScreen>
    with WidgetsBindingObserver {
  final ImagePicker _imagePicker = ImagePicker();

  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  int _selectedCameraIndex = 0;
  FlashMode _flashMode = FlashMode.auto;

  bool _isInitializingCamera = true;
  bool _isProcessingAction = false;
  bool _isOpeningGallery = false;
  String? _cameraError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.inactive) {
      final controller = _controller;
      if (controller != null) {
        _controller = null;
        controller.dispose();
      }
      return;
    }

    if (state == AppLifecycleState.resumed &&
        !_isOpeningGallery &&
        _controller == null &&
        _cameras.isNotEmpty) {
      _startController(_cameras[_selectedCameraIndex]);
    }
  }

  Future<void> _initializeCamera() async {
    setState(() {
      _isInitializingCamera = true;
      _cameraError = null;
    });

    try {
      final loader = widget.availableCamerasLoader ?? availableCameras;
      final cameras = await loader().timeout(const Duration(seconds: 4));
      if (!mounted) return;

      if (cameras.isEmpty) {
        setState(() {
          _cameras = const [];
          _isInitializingCamera = false;
          _cameraError =
              'Kamera tidak tersedia di perangkat ini. Anda tetap dapat memilih foto dari galeri.';
        });
        return;
      }

      final backIndex = cameras.indexWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
      );
      _cameras = cameras;
      _selectedCameraIndex = backIndex >= 0 ? backIndex : 0;

      await _startController(_cameras[_selectedCameraIndex]);
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _cameras = const [];
        _isInitializingCamera = false;
        _cameraError =
            'Mode kamera langsung belum tersedia. Pilih foto kendaraan dari galeri di bawah.';
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _cameraError = _mapCameraError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _cameraError =
            'Gagal membuka kamera. Pilih foto kendaraan dari galeri di bawah.';
      });
    }
  }

  Future<void> _startController(CameraDescription description) async {
    final previous = _controller;
    if (previous != null) {
      _controller = null;
      await previous.dispose();
    }

    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await controller.initialize().timeout(const Duration(seconds: 5));
      try {
        await controller.setFlashMode(_flashMode);
      } on CameraException {
        // Ignore flash mode errors on cameras without flash.
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _isInitializingCamera = false;
        _cameraError = null;
      });
    } on CameraException catch (e) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _controller = null;
        _isInitializingCamera = false;
        _cameraError = _mapCameraError(e);
      });
    } on TimeoutException {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _controller = null;
        _isInitializingCamera = false;
        _cameraError =
            'Kamera tidak merespons tepat waktu. Pilih foto kendaraan dari galeri di bawah.';
      });
    }
  }

  String _mapCameraError(CameraException error) {
    final code = error.code.toLowerCase();
    if (code.contains('access') || code.contains('permission')) {
      return 'Izin kamera belum diberikan. Izinkan kamera atau pilih foto dari galeri.';
    }
    return 'Kamera tidak dapat diakses (${error.description ?? error.code}). Gunakan tombol Galeri di bawah.';
  }

  Future<void> _capturePhoto() async {
    if (_isProcessingAction) return;

    final override = widget.cameraCaptureOverride;
    final controller = _controller;
    if (override == null &&
        (controller == null || !controller.value.isInitialized)) {
      return;
    }

    setState(() {
      _isProcessingAction = true;
    });

    try {
      final PickedVehiclePhoto? photo;
      if (override != null) {
        photo = await override();
      } else {
        final file = await controller!.takePicture();
        final bytes = await file.readAsBytes();
        photo = PickedVehiclePhoto(
          bytes: bytes,
          filename: file.name.isEmpty ? 'vehicle_camera.jpg' : file.name,
          mimeType: file.mimeType,
        );
      }
      if (!mounted) return;
      if (photo != null) {
        Navigator.of(context).pop(photo);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal mengambil foto: $e')),
        );
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingAction = false;
        });
      }
    }
  }

  Future<void> _pickFromGallery() async {
    if (_isProcessingAction) return;

    setState(() {
      _isProcessingAction = true;
      _isOpeningGallery = true;
    });

    try {
      final PickedVehiclePhoto? photo;
      final override = widget.galleryPickerOverride;
      if (override != null) {
        photo = await override();
      } else {
        final file = await _imagePicker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 88,
        );
        if (file == null) {
          photo = null;
        } else {
          final bytes = await file.readAsBytes();
          photo = PickedVehiclePhoto(
            bytes: bytes,
            filename: file.name.isEmpty ? 'vehicle_gallery.jpg' : file.name,
            mimeType: file.mimeType,
          );
        }
      }

      if (!mounted) return;
      if (photo != null) {
        Navigator.of(context).pop(photo);
        return;
      }

      if (_controller == null && _cameras.isNotEmpty) {
        await _startController(_cameras[_selectedCameraIndex]);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal membuka galeri: $e')),
        );
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingAction = false;
          _isOpeningGallery = false;
        });
      }
    }
  }

  Future<void> _cycleFlashMode() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final nextMode = switch (_flashMode) {
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      _ => FlashMode.auto,
    };

    try {
      await controller.setFlashMode(nextMode);
      if (!mounted) return;
      setState(() {
        _flashMode = nextMode;
      });
    } on CameraException {
      // Ignore if flash control is unsupported on active lens.
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isProcessingAction) return;
    setState(() {
      _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
      _isInitializingCamera = true;
    });
    await _startController(_cameras[_selectedCameraIndex]);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final hasLivePreview =
        controller != null && controller.value.isInitialized;
    final canCapture =
        !_isProcessingAction &&
        (hasLivePreview || widget.cameraCaptureOverride != null);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildViewport(controller, hasLivePreview),
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _CircleOverlayButton(
                    buttonKey: const Key('visual_search_close_button'),
                    icon: Icons.close,
                    tooltip: 'Tutup kamera',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Visual Search Mobil',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (hasLivePreview)
                    _CircleOverlayButton(
                      buttonKey: const Key('visual_search_flash_button'),
                      icon: switch (_flashMode) {
                        FlashMode.always => Icons.flash_on,
                        FlashMode.off => Icons.flash_off,
                        _ => Icons.flash_auto,
                      },
                      tooltip: 'Mode flash',
                      onTap: _cycleFlashMode,
                    )
                  else
                    const SizedBox(width: 44, height: 44),
                ],
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.85),
                    ],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text(
                        'Arahkan kamera ke sudut serong depan mobil atau pilih dari galeri',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        InkWell(
                          key: const Key('visual_search_gallery_button'),
                          onTap: _isProcessingAction ? null : _pickFromGallery,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.photo_library_outlined,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Galeri',
                                  style: TextStyle(
                                    fontFamily: 'Manrope',
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        GestureDetector(
                          key: const Key('visual_search_capture_button'),
                          onTap: canCapture ? _capturePhoto : null,
                          child: Container(
                            width: 72,
                            height: 72,
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: canCapture
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.35),
                                width: 3.5,
                              ),
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: canCapture
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.35),
                              ),
                              child: _isProcessingAction
                                  ? const Padding(
                                      padding: EdgeInsets.all(18),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.black,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        if (_cameras.length > 1)
                          _CircleOverlayButton(
                            buttonKey: const Key(
                              'visual_search_switch_camera_button',
                            ),
                            icon: Icons.cameraswitch_outlined,
                            tooltip: 'Ganti kamera',
                            onTap: _switchCamera,
                          )
                        else
                          const SizedBox(width: 62, height: 46),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewport(CameraController? controller, bool hasLivePreview) {
    if (_isInitializingCamera) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 12),
            Text(
              'Menyiapkan kamera...',
              style: TextStyle(
                fontFamily: 'Manrope',
                color: Colors.white70,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    if (hasLivePreview && controller != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Center(child: CameraPreview(controller)),
          const IgnorePointer(child: _ViewfinderOverlay()),
        ],
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.cameraCaptureOverride != null
                  ? Icons.photo_camera_outlined
                  : Icons.no_photography_outlined,
              color: Colors.white70,
              size: 52,
            ),
            const SizedBox(height: 14),
            Text(
              _cameraError ??
                  'Kamera siap atau pilih foto mobil langsung dari galeri.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Manrope',
                color: Colors.white70,
                fontSize: 13,
                height: 1.45,
              ),
            ),
            if (_cameraError != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _initializeCamera,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                ),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Coba Muat Kamera'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CircleOverlayButton extends StatelessWidget {
  const _CircleOverlayButton({
    this.buttonKey,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final Key? buttonKey;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _ViewfinderOverlay extends StatelessWidget {
  const _ViewfinderOverlay();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 28, vertical: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.45),
            width: 1.5,
          ),
        ),
      ),
    );
  }
}
