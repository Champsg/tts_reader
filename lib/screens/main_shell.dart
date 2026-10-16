import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/reader_controller.dart';
import 'browser_screen.dart';
import 'reader_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final readerController = context.watch<ReaderController>();
    final isPlaying = readerController.isPlaying;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0E14),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          BrowserScreen(
            onOpenFullReader: () {
              setState(() => _currentIndex = 1);
            },
          ),
          ReaderScreen(isActive: _currentIndex == 1),
        ],
      ),
      bottomNavigationBar: Container(
        color: const Color(0xFF0F172A),
        child: SafeArea(
          top: false,
          child: Container(
            height: 48,
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0xFF1E293B), width: 1),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _NavBarTab(
                    icon: Icons.language_rounded,
                    label: 'WTR Browser',
                    isSelected: _currentIndex == 0,
                    onTap: () => setState(() => _currentIndex = 0),
                  ),
                ),
                Container(width: 1, height: 20, color: const Color(0xFF1E293B)),
                Expanded(
                  child: _NavBarTab(
                    icon: Icons.auto_stories_rounded,
                    label: 'Reader Studio',
                    isSelected: _currentIndex == 1,
                    showBadge: isPlaying,
                    onTap: () => setState(() => _currentIndex = 1),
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

class _NavBarTab extends StatelessWidget {
  const _NavBarTab({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.showBadge = false,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? const Color(0xFF1E2436) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Badge(
                isLabelVisible: showBadge,
                smallSize: 7,
                backgroundColor: const Color(0xFF10B981),
                child: Icon(
                  icon,
                  size: 18,
                  color: isSelected ? const Color(0xFF818CF8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? const Color(0xFFF8FAFC) : const Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}