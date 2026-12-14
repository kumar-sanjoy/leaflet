import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../../ml/leaf_classifier.dart';
import '../../ml/preprocess.dart';
import '../../state/app_settings.dart';
import '../../state/scan_session.dart';
import '../../theme/app_theme.dart';
import '../sheets/settings_sheet.dart';
import '../widgets/glass_icon_button.dart';
import '../widgets/leaf_mark.dart';
import '../widgets/result_panel.dart';

/// Photo-based identification. Used as a secondary screen on mobile and as
/// the home screen on desktop, where live camera scanning is unavailable.
class PhotoPage extends StatefulWidget {
  const PhotoPage({
    super.key,
    required this.classifier,
    required this.settings,
    this.asHome = false,
  });

  final LeafClassifier classifier;
  final AppSettings settings;
  final bool asHome;

  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _bytes;
  Classification? _result;
  bool _busy = false;
  String? _error;

  Future<void> _pickPhoto() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        imageQuality: 95,
      );
      if (picked == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _result = null;
      });
      final tensor = await compute(_tensorFromBytes, bytes);
      final result = await widget.classifier.classify(tensor);
      if (!mounted) return;
      setState(() {
        _result = result;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'That image could not be read. Try a JPEG or PNG photo.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$error')),
      );
    }
  }

  void _openSettings() {
    showScanSettings(
      context,
      settings: widget.settings,
      speciesCount: widget.classifier.catalog.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.75),
            radius: 1.3,
            colors: [Color(0xFF101B14), AppColors.background],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                    child: _Header(
                      title: widget.asHome ? 'Leaflet' : 'Photo check',
                      subtitle: 'Identify a leaf from a photo',
                      onBack: widget.asHome
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      onSettings: _openSettings,
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: _bytes == null
                          ? _EmptyState(
                              speciesCount: widget.classifier.catalog.length,
                              onPick: _pickPhoto,
                              busy: _busy,
                            )
                          : _Preview(
                              bytes: _bytes!,
                              busy: _busy,
                              onPick: _pickPhoto,
                            ),
                    ),
                  ),
                  if (_bytes != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_error != null) ...[
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.danger,
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 280),
                            child: _result == null
                                ? _PendingPanel(
                                    key: const ValueKey('pending'),
                                    busy: _busy,
                                  )
                                : ResultPanel(
                                    key: ValueKey(
                                      'result-${_result!.best?.species.id}',
                                    ),
                                    snapshot: ScanSnapshot(
                                      top: _result!.top,
                                      locked:
                                          _result!.best != null &&
                                              _result!.best!.score >=
                                                  widget.settings.threshold
                                          ? _result!.best
                                          : null,
                                      hasSamples: true,
                                    ),
                                    threshold: widget.settings.threshold,
                                    showAlternatives:
                                        widget.settings.showAlternatives,
                                  ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy ? null : _pickPhoto,
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Choose another'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textPrimary,
                                    minimumSize: const Size.fromHeight(48),
                                    side: BorderSide(
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Float32List _tensorFromBytes(Uint8List bytes) => tensorFromEncodedImage(bytes);

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.onSettings,
    this.onBack,
  });

  final String title;
  final String subtitle;
  final VoidCallback onSettings;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (onBack != null) ...[
          GlassIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back to camera',
            size: 44,
            onPressed: onBack,
          ),
          const SizedBox(width: 10),
        ] else ...[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.accent, AppColors.accentDeep],
              ),
            ),
            child: const Icon(
              Icons.eco_rounded,
              color: AppColors.onAccent,
              size: 24,
            ),
          ),
          const SizedBox(width: 11),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  height: 1.15,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        GlassIconButton(
          icon: Icons.tune_rounded,
          tooltip: 'Scan settings',
          size: 44,
          onPressed: onSettings,
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.speciesCount,
    required this.onPick,
    required this.busy,
  });

  final int speciesCount;
  final VoidCallback onPick;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LeafMark(size: 104),
            const SizedBox(height: 26),
            const Text(
              'Identify a leaf\nfrom a photo',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.8,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Pick a sharp, close-up photo of a single leaf. The image is '
              'processed entirely on this device.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13.5,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 26),
            FilledButton.icon(
              onPressed: busy ? null : onPick,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
              label: Text(busy ? 'Opening…' : 'Choose photo'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.onAccent,
                disabledBackgroundColor: AppColors.accent.withValues(
                  alpha: 0.4,
                ),
                minimumSize: const Size(220, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '$speciesCount species · LeafNet · ONNX Runtime',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.bytes,
    required this.busy,
    required this.onPick,
  });

  final Uint8List bytes;
  final bool busy;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: AppColors.surface,
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
              errorBuilder: (context, error, stack) => const Center(
                child: Icon(
                  Icons.broken_image_outlined,
                  color: AppColors.textMuted,
                  size: 36,
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: const Text(
                'PHOTO',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: GlassIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Choose another photo',
              size: 40,
              onPressed: busy ? null : onPick,
            ),
          ),
          if (busy)
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.45),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: AppColors.accent,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Classifying…',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PendingPanel extends StatelessWidget {
  const _PendingPanel({super.key, required this.busy});

  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: glassDecoration(radius: 26),
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              busy ? 'Running LeafNet on the photo…' : 'Preparing…',
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
