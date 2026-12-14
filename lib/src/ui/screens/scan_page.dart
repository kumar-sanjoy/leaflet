import 'dart:async';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/species.dart';
import '../../ml/leaf_classifier.dart';
import '../../state/app_settings.dart';
import '../../state/scan_session.dart';
import '../../theme/app_theme.dart';
import '../sheets/settings_sheet.dart';
import '../widgets/glass_icon_button.dart';
import '../widgets/result_panel.dart';
import '../widgets/scan_overlay.dart';
import 'photo_page.dart';

/// Live camera scanner: points the rear camera at a leaf and keeps running
/// the ONNX model on the centre of the frame.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.classifier, required this.settings});

  final LeafClassifier classifier;
  final AppSettings settings;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final ScanSession _session;
  late final AnimationController _sweep;
  bool _wentToBackground = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sweep = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
    _session = ScanSession(
      classifier: widget.classifier,
      settings: widget.settings,
      onMatch: _onMatch,
    );
    unawaited(_session.start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sweep.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        if (!_wentToBackground) {
          _wentToBackground = true;
          unawaited(_session.suspend());
        }
      case AppLifecycleState.resumed:
        if (_wentToBackground) {
          _wentToBackground = false;
          unawaited(_session.resume());
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  void _onMatch(Species species) {
    HapticFeedback.mediumImpact();
  }

  Future<void> _openPhoto() async {
    await _session.suspend();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoPage(
          classifier: widget.classifier,
          settings: widget.settings,
        ),
      ),
    );
    if (mounted) await _session.resume();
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
    _session.setPortrait(
      MediaQuery.orientationOf(context) == Orientation.portrait,
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      body: AnimatedBuilder(
        animation: _session,
        builder: (context, _) => switch (_session.status) {
          ScanStatus.starting => _StatusView(
            title: 'Starting camera',
            message: 'If your system asks, allow camera access for Leaflet.',
            leading: const _PulsingLeaf(),
          ),
          ScanStatus.failed => _CameraErrorView(
            title: _session.errorTitle ?? 'Camera unavailable',
            message: _session.errorDetail ?? 'The camera could not be opened.',
            onRetry: _session.restart,
            onPhoto: _openPhoto,
            onSettings: _openSettings,
          ),
          ScanStatus.unsupported => _CameraErrorView(
            title: 'Live scanning is not available here',
            message:
                'This platform has no camera stream. Identify a leaf from a '
                'photo instead.',
            onPhoto: _openPhoto,
            onSettings: _openSettings,
          ),
          ScanStatus.ready => _buildLive(context),
        },
      ),
    );
  }

  Widget _buildLive(BuildContext context) {
    final controller = _session.controller;
    if (controller == null) {
      return const SizedBox.shrink();
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        _CameraPreview(controller: controller),
        const _Scrims(),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: _Header(onSettings: _openSettings),
              ),
              Expanded(
                child: IgnorePointer(
                  child: ScanOverlay(sweep: _sweep, locked: _session.snapshot.isConfident),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Controls(
                      session: _session,
                      onPhoto: _openPhoto,
                    ),
                    const SizedBox(height: 10),
                    ResultPanel(
                      snapshot: _session.snapshot,
                      threshold: widget.settings.threshold,
                      showAlternatives: widget.settings.showAlternatives,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'On-device · LeafNet · '
                      '${widget.classifier.catalog.length} species',
                      style: const TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 0.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CameraPreview extends StatelessWidget {
  const _CameraPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final preview = controller.value.previewSize;
    final portrait = size.height >= size.width;
    final landscapeAspect = preview == null
        ? 16 / 9
        : preview.width / preview.height;
    final displayAspect = portrait ? 1 / landscapeAspect : landscapeAspect;
    final boxWidth = size.width;
    final boxHeight = boxWidth / displayAspect;

    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: boxWidth,
          height: boxHeight,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}

class _Scrims extends StatelessWidget {
  const _Scrims();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.55),
              Colors.transparent,
              Colors.transparent,
              Colors.black.withValues(alpha: 0.78),
            ],
            stops: const [0.0, 0.18, 0.52, 1.0],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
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
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Leaflet',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                height: 1.1,
              ),
            ),
            Text(
              'Point at a leaf',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
                letterSpacing: 0.2,
                height: 1.3,
              ),
            ),
          ],
        ),
        const Spacer(),
        GlassIconButton(
          icon: Icons.tune_rounded,
          tooltip: 'Scan settings',
          size: 46,
          onPressed: onSettings,
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.session, required this.onPhoto});

  final ScanSession session;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (session.torchSupported)
          GlassIconButton(
            icon: session.torchOn
                ? Icons.flashlight_on_rounded
                : Icons.flashlight_off_rounded,
            tooltip: session.torchOn ? 'Turn torch off' : 'Turn torch on',
            active: session.torchOn,
            onPressed: () async {
              final ok = await session.toggleTorch();
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('The torch is not available.')),
                );
              }
            },
          ),
        if (session.torchSupported)
          const SizedBox(width: 10),
        if (session.cameraCount > 1) ...[
          GlassIconButton(
            icon: Icons.cameraswitch_rounded,
            tooltip: 'Switch camera',
            onPressed: session.switchCamera,
          ),
          const SizedBox(width: 10),
        ],
        _PhotoButton(onPressed: onPhoto),
      ],
    );
  }
}

class _PhotoButton extends StatelessWidget {
  const _PhotoButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface.withValues(alpha: 0.7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(25),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: const SizedBox(
          height: 50,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.photo_library_outlined, size: 20),
                SizedBox(width: 8),
                Text(
                  'Photo',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PulsingLeaf extends StatefulWidget {
  const _PulsingLeaf();

  @override
  State<_PulsingLeaf> createState() => _PulsingLeafState();
}

class _PulsingLeafState extends State<_PulsingLeaf>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween<double>(begin: 0.94, end: 1.05).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.accent.withValues(alpha: 0.12),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
        ),
        child: const Icon(
          Icons.eco_rounded,
          color: AppColors.accent,
          size: 40,
        ),
      ),
    );
  }
}

class _StatusView extends StatelessWidget {
  const _StatusView({
    required this.title,
    required this.message,
    this.leading,
  });

  final String title;
  final String message;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.4),
          radius: 1.1,
          colors: [Color(0xFF122016), AppColors.background],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?leading,
                const SizedBox(height: 26),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 26),
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraErrorView extends StatelessWidget {
  const _CameraErrorView({
    required this.title,
    required this.message,
    required this.onPhoto,
    required this.onSettings,
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback onPhoto;
  final VoidCallback onSettings;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.5),
          radius: 1.2,
          colors: [Color(0xFF131E16), AppColors.background],
        ),
      ),
      child: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: 10,
              right: 16,
              child: GlassIconButton(
                icon: Icons.tune_rounded,
                tooltip: 'Scan settings',
                size: 46,
                onPressed: onSettings,
              ),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(32, 40, 32, 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.warning.withValues(alpha: 0.12),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.3),
                        ),
                      ),
                      child: const Icon(
                        Icons.no_photography_outlined,
                        color: AppColors.warning,
                        size: 34,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 26),
                    if (onRetry != null)
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => unawaited(onRetry!()),
                          icon: const Icon(Icons.refresh_rounded, size: 19),
                          label: const Text('Try again'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    if (onRetry != null) const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: onPhoto,
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 19,
                        ),
                        label: const Text('Identify from a photo'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          minimumSize: const Size.fromHeight(50),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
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
}
