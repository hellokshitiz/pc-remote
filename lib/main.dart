import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() {
  runApp(const PCRemoteApp());
}

// ─────────────────────────────────────────────────────────────
//  App Shell
// ─────────────────────────────────────────────────────────────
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
      home: const DiscoveryScreen(),
    );
  }
}

// ═════════════════════════════════════════════════════════════
//  SCREEN 1 — UDP Auto-Discovery
// ═════════════════════════════════════════════════════════════
class DiscoveryScreen extends StatefulWidget {
  const DiscoveryScreen({super.key});

  @override
  State<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends State<DiscoveryScreen>
    with SingleTickerProviderStateMixin {
  RawDatagramSocket? _socket;
  late final AnimationController _pulseController;
  String _statusText = 'Scanning for PC...';

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _startListening();
  }

  Future<void> _startListening() async {
    try {
      _socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        8766,
      );
      _socket!.broadcastEnabled = true;

      _socket!.listen((RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final datagram = _socket!.receive();
          if (datagram == null) return;

          try {
            final message =
                jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;

            if (message['service'] == 'pc-remote') {
              final ip = datagram.address.address;
              final port = message['ws_port'] as int;
              print('Discovered PC at $ip:$port');

              _socket?.close();
              _socket = null;

              if (!mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => RemoteScreen(serverIp: ip, serverPort: port),
                ),
              );
            }
          } catch (e) {
            print('Failed to parse discovery packet: $e');
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _statusText = 'Error binding port 8766');
      }
      print('UDP bind error: $e');
    }
  }

  @override
  void dispose() {
    _socket?.close();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Pulsing radar ring
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final scale = 1.0 + (_pulseController.value * 0.35);
                final opacity = 1.0 - (_pulseController.value * 0.6);
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    // Outer pulse
                    Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF6C63FF)
                                .withValues(alpha: opacity),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    // Inner icon
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF6C63FF).withValues(alpha: 0.15),
                      ),
                      child: const Icon(
                        Icons.wifi_tethering_rounded,
                        size: 36,
                        color: Color(0xFF6C63FF),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 32),
            Text(
              _statusText,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                letterSpacing: 2,
                color: Color(0xFF808080),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Listening for broadcast on port 8766',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: Color(0xFF4A4A4A),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════
//  SCREEN 2 — Remote Control (WebSocket-Connected)
// ═════════════════════════════════════════════════════════════
class RemoteScreen extends StatefulWidget {
  const RemoteScreen({
    super.key,
    required this.serverIp,
    required this.serverPort,
  });

  final String serverIp;
  final int serverPort;

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  final FocusNode _focusNode = FocusNode();
  final TextEditingController _textController = TextEditingController();

  late final WebSocketChannel _channel;
  bool _connected = false;

  static const _modifiers = ['Esc', 'Tab', 'Ctrl', 'Alt', 'Win'];

  @override
  void initState() {
    super.initState();
    _connectWebSocket();
  }

  void _connectWebSocket() {
    final uri = Uri.parse('ws://${widget.serverIp}:${widget.serverPort}');
    print('Connecting to $uri');

    _channel = WebSocketChannel.connect(uri);

    _channel.ready.then((_) {
      if (mounted) setState(() => _connected = true);
      print('WebSocket connected');
    }).catchError((error) {
      print('WebSocket connection error: $error');
    });

    _channel.stream.listen(
      (message) => print('Server: $message'),
      onError: (error) => print('WebSocket error: $error'),
      onDone: () {
        if (mounted) setState(() => _connected = false);
        print('WebSocket closed');
      },
    );
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _textController.dispose();
    _channel.sink.close();
    super.dispose();
  }

  void _emit(Map<String, dynamic> payload) {
    final encoded = jsonEncode(payload);
    print(encoded);
    if (_connected) {
      _channel.sink.add(encoded);
    }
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
        title: Row(
          children: [
            const Text('REMOTE'),
            const SizedBox(width: 10),
            _ConnectionDot(connected: _connected),
          ],
        ),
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

// ── Connection Status Dot ──────────────────────────────────
class _ConnectionDot extends StatelessWidget {
  const _ConnectionDot({required this.connected});
  final bool connected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: connected ? const Color(0xFF4ADE80) : const Color(0xFF666666),
        boxShadow: connected
            ? [
                BoxShadow(
                  color: const Color(0xFF4ADE80).withValues(alpha: 0.5),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ]
            : null,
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
