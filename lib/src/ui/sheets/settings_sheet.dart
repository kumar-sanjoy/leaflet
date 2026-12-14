import 'package:material_ui/material_ui.dart';

import '../../core/model_spec.dart';
import '../../state/app_settings.dart';
import '../../theme/app_theme.dart';

/// Bottom sheet with the knobs that matter for live scanning.
Future<void> showScanSettings(
  BuildContext context, {
  required AppSettings settings,
  required int speciesCount,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (context) => AnimatedBuilder(
      animation: settings,
      builder: (context, _) => _SettingsSheet(
        settings: settings,
        speciesCount: speciesCount,
      ),
    ),
  );
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({required this.settings, required this.speciesCount});

  final AppSettings settings;
  final int speciesCount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final thresholdPercent = (settings.threshold * 100).round();

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Scan settings', style: textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text(
              'Tune how eagerly Leaflet commits to a species.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Confidence threshold',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$thresholdPercent%',
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            Slider(
              value: settings.threshold,
              min: 0.30,
              max: 0.95,
              divisions: 13,
              label: '$thresholdPercent%',
              onChanged: (value) => settings.threshold = value,
            ),
            Text(
              'Below this score the result is shown as a guess and never '
              'locked in. Raise it to avoid wrong matches in busy scenes.',
              style: TextStyle(
                color: AppColors.textMuted.withValues(alpha: 0.9),
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 22),
            _SectionLabel('Frame rotation'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _RotationChip(
                  label: 'Auto',
                  value: null,
                  settings: settings,
                ),
                for (final turns in [0, 1, 2, 3])
                  _RotationChip(
                    label: '${turns * 90}°',
                    value: turns,
                    settings: settings,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Auto rotates Android portrait frames upright. Change this only '
              'if leaves look sideways to the model.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.accent,
              title: const Text(
                'Show alternative matches',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'List the next two candidates under the main result.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              value: settings.showAlternatives,
              onChanged: (value) => settings.showAlternatives = value,
            ),
            const SizedBox(height: 10),
            Divider(color: Colors.white.withValues(alpha: 0.07)),
            const SizedBox(height: 14),
            _InfoRow(label: 'Model', value: 'LeafNet · MobileNetV3-Large'),
            _InfoRow(
              label: 'Input',
              value: '${ModelSpec.inputSize}×${ModelSpec.inputSize} RGB · ONNX opset 18',
            ),
            _InfoRow(label: 'Classes', value: '$speciesCount plant species'),
            const _InfoRow(
              label: 'Inference',
              value: 'On-device · ONNX Runtime',
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: settings.reset,
                child: const Text('Reset to defaults'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: const TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.4,
      color: AppColors.textMuted,
    ),
  );
}

class _RotationChip extends StatelessWidget {
  const _RotationChip({
    required this.label,
    required this.value,
    required this.settings,
  });

  final String label;
  final int? value;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final selected = settings.quarterTurnsOverride == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => settings.quarterTurnsOverride = value,
      backgroundColor: AppColors.surfaceHigh,
      selectedColor: AppColors.accent,
      side: BorderSide(
        color: selected ? AppColors.accent : Colors.white.withValues(alpha: 0.1),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: selected ? AppColors.onAccent : AppColors.textPrimary,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12.5, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
