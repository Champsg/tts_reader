// Compact Skip / play / pause controls with inline 1x, 1.5x, 2x speed pills.

import 'package:flutter/material.dart';

import '../controllers/reader_controller.dart';
import 'speed_selector.dart';

class PlaybackControls extends StatelessWidget {
  const PlaybackControls({super.key, required this.controller});

  final ReaderController controller;

  @override
  Widget build(BuildContext context) {
    final enabled =
        controller.session != null && controller.phase != ReaderPhase.input;
    final isPlaying = controller.isPlaying;
    final currentSpeed = controller.speed;

    return Row(
      children: [
        // Rewind 10s
        IconButton(
          tooltip: 'Rewind 10s',
          iconSize: 22,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          color: enabled ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
          onPressed: enabled
              ? () => controller.skipBackward(const Duration(seconds: 10))
              : null,
          icon: const Icon(Icons.replay_10_rounded),
        ),
        const SizedBox(width: 4),

        // Play / Pause Circle (compact 38x38)
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled ? const Color(0xFF6366F1) : const Color(0xFF334155),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : [],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: enabled ? controller.togglePlayPause : null,
              child: Icon(
                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 24,
                color: enabled ? Colors.white : const Color(0xFF64748B),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),

        // Forward 10s
        IconButton(
          tooltip: 'Forward 10s',
          iconSize: 22,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          color: enabled ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
          onPressed: enabled
              ? () => controller.skipForward(const Duration(seconds: 10))
              : null,
          icon: const Icon(Icons.forward_10_rounded),
        ),

        const Spacer(),

        // Direct Speed Pills: 1x, 1.5x, 2x, and More (•••)
        _SpeedChip(
          label: '1x',
          isSelected: currentSpeed == 1.0,
          onTap: enabled ? () => controller.setSpeed(1.0) : null,
        ),
        const SizedBox(width: 5),
        _SpeedChip(
          label: '1.5x',
          isSelected: currentSpeed == 1.5,
          onTap: enabled ? () => controller.setSpeed(1.5) : null,
        ),
        const SizedBox(width: 5),
        _SpeedChip(
          label: '2x',
          isSelected: currentSpeed == 2.0,
          onTap: enabled ? () => controller.setSpeed(2.0) : null,
        ),
        const SizedBox(width: 5),
        _SpeedChip(
          label: (currentSpeed != 1.0 && currentSpeed != 1.5 && currentSpeed != 2.0)
              ? formatSpeedLabel(currentSpeed)
              : '•••',
          isSelected: (currentSpeed != 1.0 && currentSpeed != 1.5 && currentSpeed != 2.0),
          onTap: enabled ? () => showSpeedSelectorModal(context, controller) : null,
        ),
      ],
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF4F46E5) : const Color(0xFF1E2436),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? const Color(0xFF818CF8) : const Color(0xFF334155),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? const Color(0xFFFFFFFF) : const Color(0xFF94A3B8),
            ),
          ),
        ),
      ),
    );
  }
}