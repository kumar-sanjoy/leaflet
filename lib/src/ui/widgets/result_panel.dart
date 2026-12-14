import 'package:material_ui/material_ui.dart';

import '../../ml/leaf_classifier.dart';
import '../../state/scan_session.dart';
import '../../theme/app_theme.dart';
import 'confidence_ring.dart';

/// Bottom card that shows the current reading: species, confidence and the
/// runner-up matches. Used by both the live scanner and the photo screen.
class ResultPanel extends StatelessWidget {
  const ResultPanel({
    super.key,
    required this.snapshot,
    required this.threshold,
    this.showAlternatives = true,
  });

  final ScanSnapshot snapshot;
  final double threshold;
  final bool showAlternatives;

  @override
  Widget build(BuildContext context) {
    final locked = snapshot.locked;
    final best = snapshot.best;
    final display = locked?.species ?? best?.species;
    final score = (locked?.score ?? best?.score ?? 0).clamp(0.0, 1.0);
    final lowConfidence =
        locked == null && best != null && best.score >= threshold * 0.55;

    final String status;
    final Color statusColor;
    if (locked != null) {
      status = 'MATCH FOUND';
      statusColor = AppColors.accent;
    } else if (!snapshot.hasSamples) {
      status = 'GETTING READY';
      statusColor = AppColors.textMuted;
    } else if (lowConfidence) {
      status = 'LOW CONFIDENCE';
      statusColor = AppColors.warning;
    } else {
      status = 'SCANNING';
      statusColor = AppColors.textMuted;
    }

    final hint = locked != null
        ? 'Hold steady for a clearer reading'
        : lowConfidence
        ? 'Move closer so a single leaf fills the frame'
        : snapshot.hasSamples
        ? 'Keep the leaf inside the brackets'
        : 'The camera is warming up';

    final species = display;
    // The headline already shows the best hypothesis, so the list below only
    // carries the runners-up.
    final alternatives = [
      for (final prediction in snapshot.top)
        if (prediction.species.id != species?.id && prediction.score > 0.01)
          prediction,
    ];
    final rows = showAlternatives
        ? alternatives.take(3).toList(growable: false)
        : const <Prediction>[];

    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
      padding: const EdgeInsets.fromLTRB(20, 16, 18, 16),
      decoration: glassDecoration(
        radius: 28,
        border: locked != null
            ? AppColors.accent.withValues(alpha: 0.42)
            : AppColors.hairline,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StatusRow(label: status, color: statusColor),
                    const SizedBox(height: 6),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 320),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.18),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: Text(
                        species?.englishName ?? 'Point at a leaf',
                        key: ValueKey(species?.id ?? -1),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 27,
                          height: 1.05,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.7,
                          color: locked != null
                              ? AppColors.accent
                              : AppColors.textPrimary.withValues(alpha: 0.92),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      species?.localName ?? hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.textMuted,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              ConfidenceRing(
                value: score,
                color: locked != null
                    ? AppColors.accent
                    : (lowConfidence ? AppColors.warning : AppColors.textMuted),
              ),
            ],
          ),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.06)),
            const SizedBox(height: 10),
            for (var i = 0; i < rows.length; i++)
              _MatchRow(
                prediction: rows[i],
                highlight: i == 0 && locked != null,
                dimmed: i > 0,
              ),
          ],
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.55),
                blurRadius: 6,
                spreadRadius: 1,
              ),
            ],
          ),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({
    required this.prediction,
    required this.highlight,
    required this.dimmed,
  });

  final Prediction prediction;
  final bool highlight;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final color = highlight
        ? AppColors.accent
        : Colors.white.withValues(alpha: dimmed ? 0.5 : 0.8);
    final percent = (prediction.score * 100).round();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              prediction.species.englishName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: highlight ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: LayoutBuilder(
              builder: (context, constraints) => ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Container(
                  height: 5,
                  color: Colors.white.withValues(alpha: 0.07),
                  alignment: Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                    width:
                        constraints.maxWidth *
                        prediction.score.clamp(0.0, 1.0),
                    decoration: BoxDecoration(
                      color: highlight
                          ? AppColors.accent
                          : Colors.white.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 38,
            child: Text(
              '$percent%',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
