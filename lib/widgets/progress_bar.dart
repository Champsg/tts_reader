// Document progress slider with elapsed/total time scaled by speed.

import 'package:flutter/material.dart';

import '../controllers/reader_controller.dart';
import '../utils/playback_math.dart';

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.controller});

  final ReaderController controller;

  @override
  Widget build(BuildContext context) {
    if (!controller.showEstimatedReadTime) {
      return const SizedBox.shrink();
    }
    final totalSeconds = controller.totalDurationSeconds;
    final currentSeconds = controller.currentPositionSeconds;
    final fraction = totalSeconds > 0
        ? (currentSeconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;
    final enabled = controller.totalWords > 0;

    const timeStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: Color(0xFF94A3B8),
      fontFeatures: [FontFeature.tabularFigures()],
    );

    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Text(
            formatClock(currentSeconds),
            style: timeStyle,
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: const Color(0xFF6366F1),
              inactiveTrackColor: const Color(0xFF1E293B),
              thumbColor: const Color(0xFF818CF8),
              overlayColor: const Color(0xFF6366F1).withValues(alpha: 0.15),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
            ),
            child: Slider(
              value: fraction,
              onChanged:
                  enabled ? (value) => controller.seekFraction(value) : null,
            ),
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            formatClock(totalSeconds),
            style: timeStyle,
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}
