import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../config.dart';
import '../controllers/reader_controller.dart';
import '../services/api_client.dart';

Future<void> showServerSettingsDialog(BuildContext context) async {
  final controller = context.read<ReaderController>();
  final urlController = TextEditingController(text: controller.serverBaseUrl);

  await showDialog<void>(
    context: context,
    builder: (ctx) => _ServerSettingsDialogContent(
      urlController: urlController,
      controller: controller,
    ),
  );
}

class _ServerSettingsDialogContent extends StatefulWidget {
  const _ServerSettingsDialogContent({
    required this.urlController,
    required this.controller,
  });

  final TextEditingController urlController;
  final ReaderController controller;

  @override
  State<_ServerSettingsDialogContent> createState() => _ServerSettingsDialogContentState();
}

class _ServerSettingsDialogContentState extends State<_ServerSettingsDialogContent> {
  bool _isTesting = false;
  bool _isRestarting = false;
  String? _testResult;
  bool _testSuccess = false;

  String? _normalizedInputUrl() {
    final raw = widget.urlController.text.trim();
    return raw.isEmpty ? null : AppConfig.normalizeBaseUrl(raw);
  }

  Future<void> _testConnection() async {
    final formatted = _normalizedInputUrl();
    if (formatted == null) return;

    setState(() {
      _isTesting = true;
      _testResult = null;
    });

    try {
      final uri = Uri.parse('$formatted/docs');
      final response = await http.get(uri).timeout(const Duration(seconds: 4));
      if (response.statusCode >= 200 && response.statusCode < 400) {
        setState(() {
          _testSuccess = true;
          _testResult = 'Online! Connected to TTS Server (HTTP ${response.statusCode}).';
        });
      } else {
        setState(() {
          _testSuccess = false;
          _testResult = 'Server returned HTTP ${response.statusCode}. Endpoint reachable.';
        });
      }
    } on TimeoutException {
      setState(() {
        _testSuccess = false;
        _testResult = 'Connection timed out (4s). Check that your PC and phone are on the same Wi-Fi.';
      });
    } catch (e) {
      setState(() {
        _testSuccess = false;
        _testResult = 'Could not reach server: ${e.toString().split(':').last.trim()}';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isTesting = false;
        });
      }
    }
  }

  Future<void> _restartServer() async {
    final formatted = _normalizedInputUrl();
    if (formatted == null) return;

    setState(() {
      _isRestarting = true;
      _testResult = null;
    });

    try {
      final message = await widget.controller.restartServer(targetUrl: formatted);
      if (mounted) {
        setState(() {
          _testSuccess = true;
          _testResult = message;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _testSuccess = false;
          _testResult = e.statusCode == 404
              ? 'Restart endpoint not found on this running server yet — restart run_backend.bat once to enable it.'
              : e.message;
        });
      }
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _testSuccess = false;
          _testResult = 'Server restart request timed out.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _testSuccess = false;
          _testResult = 'Could not restart server: ${e.toString().split(':').last.trim()}';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRestarting = false;
        });
      }
    }
  }

  Future<void> _save() async {
    final rawUrl = widget.urlController.text.trim();
    if (rawUrl.isEmpty) return;

    await widget.controller.updateServerUrl(rawUrl);

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('TTS Server updated to: ${widget.controller.serverBaseUrl}'),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const pcWifiIp = 'http://192.168.1.49:8000';
    const emulatorIp = 'http://10.0.2.2:8000';
    const localhostIp = 'http://127.0.0.1:8000';

    return AlertDialog(
      backgroundColor: const Color(0xFF141824),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: const [
          Icon(Icons.settings_rounded, color: Color(0xFF818CF8), size: 22),
          SizedBox(width: 10),
          Text('Wtr Read Settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Specify the Kokoro TTS server address for speech synthesis:',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: widget.urlController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                labelText: 'Server Base URL',
                labelStyle: const TextStyle(color: Color(0xFF818CF8)),
                hintText: 'http://192.168.1.49:8000',
                hintStyle: const TextStyle(color: Color(0xFF64748B)),
                filled: true,
                fillColor: const Color(0xFF0F172A),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF334155)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF334155)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF6366F1)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Quick Presets:',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.phone_android_rounded, size: 14, color: Color(0xFF818CF8)),
                  label: const Text('Phone Wi-Fi (192.168.1.49)', style: TextStyle(fontSize: 11)),
                  backgroundColor: const Color(0xFF1E293B),
                  side: const BorderSide(color: Color(0xFF334155)),
                  onPressed: () {
                    widget.urlController.text = pcWifiIp;
                    setState(() { _testResult = null; });
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.laptop_chromebook_rounded, size: 14, color: Color(0xFF818CF8)),
                  label: const Text('BlueStacks / Emulator', style: TextStyle(fontSize: 11)),
                  backgroundColor: const Color(0xFF1E293B),
                  side: const BorderSide(color: Color(0xFF334155)),
                  onPressed: () {
                    widget.urlController.text = emulatorIp;
                    setState(() { _testResult = null; });
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.computer_rounded, size: 14, color: Color(0xFF818CF8)),
                  label: const Text('Localhost (127.0.0.1)', style: TextStyle(fontSize: 11)),
                  backgroundColor: const Color(0xFF1E293B),
                  side: const BorderSide(color: Color(0xFF334155)),
                  onPressed: () {
                    widget.urlController.text = localhostIp;
                    setState(() { _testResult = null; });
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(color: Color(0xFF1E293B), height: 1),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Estimated Time to Read',
                style: TextStyle(color: Color(0xFFF8FAFC), fontSize: 14, fontWeight: FontWeight.w500),
              ),
              subtitle: const Text(
                'Show estimated reading duration in Reader Studio',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              ),
              value: widget.controller.showEstimatedReadTime,
              activeThumbColor: const Color(0xFF818CF8),
              activeTrackColor: const Color(0xFF312E81),
              onChanged: (val) async {
                await widget.controller.setShowEstimatedReadTime(val);
                if (mounted) setState(() {});
              },
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Show Browser URL Bar',
                style: TextStyle(color: Color(0xFFF8FAFC), fontSize: 14, fontWeight: FontWeight.w500),
              ),
              subtitle: const Text(
                'Show or hide the top bar in WTR Browser',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              ),
              value: widget.controller.showBrowserBar,
              activeThumbColor: const Color(0xFF818CF8),
              activeTrackColor: const Color(0xFF312E81),
              onChanged: (val) async {
                await widget.controller.setShowBrowserBar(val);
                if (mounted) setState(() {});
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: (_isTesting || _isRestarting) ? null : _testConnection,
                    icon: _isTesting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF818CF8)),
                          )
                        : const Icon(Icons.wifi_tethering_rounded, size: 16),
                    label: Text(_isTesting ? 'Testing...' : 'Test'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF4F46E5)),
                      foregroundColor: const Color(0xFF818CF8),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: (_isTesting || _isRestarting) ? null : _restartServer,
                    icon: _isRestarting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF59E0B)),
                          )
                        : const Icon(Icons.restart_alt_rounded, size: 16),
                    label: Text(_isRestarting ? 'Restarting...' : 'Restart Server'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFB45309)),
                      foregroundColor: const Color(0xFFFBBF24),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
            if (_testResult != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _testSuccess ? const Color(0xFF064E3B) : const Color(0xFF451A1A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _testSuccess ? const Color(0xFF059669) : const Color(0xFFDC2626),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _testSuccess ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                      size: 16,
                      color: _testSuccess ? const Color(0xFF34D399) : const Color(0xFFF87171),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _testResult!,
                        style: TextStyle(
                          fontSize: 12,
                          color: _testSuccess ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
        ),
        FilledButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.save_rounded, size: 16),
          label: const Text('Save & Apply'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
        ),
      ],
    );
  }
}