import 'dart:convert';
import 'package:flutter/material.dart';

void main() {
  runApp(const PCRemoteApp());
}

class PCRemoteApp extends StatelessWidget {
  const PCRemoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PC Remote',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0D0D0D),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF141414),
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontFamily: 'monospace',
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
            color: Color(0xFFE0E0E0),
          ),
          iconTheme: IconThemeData(color: Color(0xFF9E9E9E)),
        ),
        colorSchemeSeed: const Color(0xFF6C63FF),
        useMaterial3: true,
      ),
      home: const RemoteScreen(),
    );
  }
}

class RemoteScreen extends StatefulWidget {
  const RemoteScreen({super.key});

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  final FocusNode _focusNode = FocusNode();
  final TextEditingController _textController = TextEditingController();

  static const _modifiers = ['Esc', 'Tab', 'Ctrl', 'Alt', 'Win'];

  @override
  void dispose() {
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _emit(Map<String, dynamic> payload) {
    print(jsonEncode(payload));
  }

  void _onModifierTap(String key) {
    _emit({
      'device': 'keyboard',
      'action': 'tap',
      'data': {'key': key},
    });
  }

  void _onKeyInput(String value) {
    if (value.isNotEmpty) {
      final char = value[value.length - 1];
      _emit({
        'device': 'keyboard',
        'action': 'tap',
        'data': {'key': char},
      });
      _textController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('REMOTE'),
        actions: [
          IconButton(
            icon: const Icon(Icons.keyboard_rounded),
            tooltip: 'Open Keyboard',
            onPressed: () => _focusNode.requestFocus(),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Modifier Keys ──────────────────────────────
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF141414),
              border: Border(
                bottom: BorderSide(color: Color(0xFF2A2A2A), width: 1),
              ),
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _modifiers.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final key = _modifiers[index];
                return _ModifierChip(
                  label: key,
                  onTap: () => _onModifierTap(key),
                );
              },
            ),
          ),

          // ── Trackpad ───────────────────────────────────
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (details) {
                _emit({
                  'device': 'mouse',
                  'action': 'move',
                  'data': {
                    'dx': double.parse(details.delta.dx.toStringAsFixed(2)),
                    'dy': double.parse(details.delta.dy.toStringAsFixed(2)),
                  },
                });
              },
              onTap: () {
                _emit({
                  'device': 'mouse',
                  'action': 'click',
                  'data': {'button': 'left'},
                });
              },
              onLongPress: () {
                _emit({
                  'device': 'mouse',
                  'action': 'click',
                  'data': {'button': 'right'},
                });
              },
              child: Container(
                margin: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF2A2A2A),
                    width: 1,
                  ),
                ),
                child: CustomPaint(
                  painter: _GridPainter(),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.touch_app_rounded,
                          size: 36,
                          color: Color(0xFF333333),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'TRACKPAD',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            letterSpacing: 3,
                            color: Color(0xFF333333),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ── Hidden Keyboard Interceptor ────────────────
          Offstage(
            offstage: true,
            child: TextField(
              focusNode: _focusNode,
              controller: _textController,
              onChanged: _onKeyInput,
              autocorrect: false,
              enableSuggestions: false,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Modifier Chip Widget ───────────────────────────────────
class _ModifierChip extends StatelessWidget {
  const _ModifierChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1E1E1E),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        splashColor: const Color(0xFF6C63FF).withValues(alpha: 0.2),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF2A2A2A)),
          ),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFFB0B0B0),
                letterSpacing: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Subtle Grid Painter for the Trackpad ───────────────────
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF222222)
      ..strokeWidth = 0.5;

    const spacing = 28.0;

    for (double x = spacing; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = spacing; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
