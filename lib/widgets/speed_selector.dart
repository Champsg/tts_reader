// Playback speed selector & Speechify-style speed modal sheet.

import 'package:flutter/material.dart';

import '../controllers/reader_controller.dart';

const List<double> kPlaybackSpeeds = [
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
  2.5,
  3.0,
];

String formatSpeedLabel(double speed) {
  if (speed == speed.roundToDouble()) {
    return '${speed.round()}x';
  }
  return '${speed.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '')}x';
}

void showSpeedSelectorModal(BuildContext context, ReaderController controller) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF141824),
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF334155),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: const [
                  Icon(Icons.speed_rounded, size: 20, color: Color(0xFF818CF8)),
                  SizedBox(width: 8),
                  Text(
                    'Reading Speed',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFF8FAFC),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 2.2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: kPlaybackSpeeds.length,
                itemBuilder: (context, index) {
                  final speed = kPlaybackSpeeds[index];
                  final isSelected = controller.speed == speed;
                  final isPrimary = speed == 1.0 || speed == 1.5 || speed == 2.0;

                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        controller.setSpeed(speed);
                        Navigator.pop(context);
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF4F46E5)
                              : (isPrimary ? const Color(0xFF1E293B) : const Color(0xFF0F172A)),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF818CF8)
                                : (isPrimary ? const Color(0xFF6366F1).withValues(alpha: 0.4) : const Color(0xFF1E293B)),
                            width: isSelected || isPrimary ? 1.5 : 1.0,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            formatSpeedLabel(speed),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected || isPrimary
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? const Color(0xFFFFFFFF)
                                  : (isPrimary
                                      ? const Color(0xFFEEF2FF)
                                      : const Color(0xFF94A3B8)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

class SpeedSelector extends StatelessWidget {
  const SpeedSelector({super.key, required this.controller});

  final ReaderController controller;

  static const List<double> quickSpeeds = [1.0, 1.25, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final currentSpeed = controller.speed;

    return Row(
      children: [
        for (final s in quickSpeeds) ...[
          Expanded(
            child: _SpeedButton(
              label: formatSpeedLabel(s),
              isSelected: currentSpeed == s,
              onTap: () => controller.setSpeed(s),
            ),
          ),
          const SizedBox(width: 6),
        ],
        _SpeedButton(
          label: !quickSpeeds.contains(currentSpeed)
              ? formatSpeedLabel(currentSpeed)
              : 'More',
          isSelected: !quickSpeeds.contains(currentSpeed),
          isMore: true,
          onTap: () => showSpeedSelectorModal(context, controller),
        ),
      ],
    );
  }
}

class _SpeedButton extends StatelessWidget {
  const _SpeedButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.isMore = false,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final bool isMore;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF4F46E5)
                : const Color(0xFF1E2436),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF818CF8)
                  : const Color(0xFF334155),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isMore && !isSelected) ...[
                  const Icon(Icons.tune_rounded, size: 12, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 3),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? const Color(0xFFFFFFFF)
                        : const Color(0xFF94A3B8),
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