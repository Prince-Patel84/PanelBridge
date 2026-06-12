import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/auth_service.dart';
import '../auth/auth_dialog.dart';
import 'telemetry_service.dart';
import 'widgets/status_banner.dart';
import 'widgets/image_viewer.dart';

class LiveViewerScreen extends StatefulWidget {
  final String serverIp;
  final bool isDarkMode;
  final VoidCallback toggleTheme;
  final AuthService authService;
  final TelemetryService telemetryService;

  const LiveViewerScreen({
    super.key,
    required this.serverIp,
    required this.isDarkMode,
    required this.toggleTheme,
    required this.authService,
    required this.telemetryService,
  });

  @override
  State<LiveViewerScreen> createState() => _LiveViewerScreenState();
}

class _LiveViewerScreenState extends State<LiveViewerScreen>
    with WidgetsBindingObserver {
  // Connection & State
  WebSocketChannel? channel;
  StreamSubscription<List<ConnectivityResult>>? connectivitySubscription;

  // Timers
  Timer? statusTimer;
  Timer? pollingTimer;
  Timer? _reconnectTimer; // Prevents rapid retry loops

  // Data
  Uint8List? imageBytes;
  String streamStatus = "Connecting...";
  String cameraStatus = 'unknown';
  int viewerCount = 0;

  // Flags
  bool isConnected = false;
  bool isPaused = false;
  bool isAuthenticated = false;

  // Safety Locks (Prevents connection loop)
  bool _isConnecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    monitorConnectivity();
    pollCameraStatus();
    // Defer dialog until after the first frame so MaterialLocalizations is available
    WidgetsBinding.instance.addPostFrameCallback((_) {
      promptForPassword();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Cancel ALL timers and connections
    _reconnectTimer?.cancel();
    statusTimer?.cancel();
    pollingTimer?.cancel();
    connectivitySubscription?.cancel();
    channel?.sink.close();
    super.dispose();
  }

  // Lifecycle Management
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Background: Kill connection immediately
      disconnectInternal();
    } else if (state == AppLifecycleState.resumed) {
      // Foreground: Reconnect if logged in
      if (isAuthenticated) {
        connectWebSocket();
      }
    }
  }

  void disconnectInternal() {
    _reconnectTimer?.cancel();
    channel?.sink.close();
    channel = null;
    if (mounted) {
      setState(() {
        isConnected = false;
        _isConnecting = false; // Release lock
        streamStatus = "⏸️ Background";
      });
    }
  }

  void monitorConnectivity() {
    connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      results,
    ) {
      final result = results.isNotEmpty
          ? results.first
          : ConnectivityResult.none;

      if (result != ConnectivityResult.none) {
        if (!isConnected && !_isConnecting && isAuthenticated) {
          Future.delayed(const Duration(seconds: 1), connectWebSocket);
        }
      } else {
        disconnectInternal();
        if (mounted) {
          setState(() {
            streamStatus = "🚫 No Internet";
          });
        }
      }
    });
  }

  void connectWebSocket() {
    if (!isAuthenticated) return;
    if (_isConnecting) return;

    _reconnectTimer?.cancel();
    if (channel != null) {
      channel!.sink.close();
    }

    setState(() {
      _isConnecting = true;
      streamStatus = "🔄 Connecting...";
    });

    try {
      channel = widget.telemetryService.connectWebSocket(widget.serverIp);

      channel!.stream.listen(
        (data) {
          if (_isConnecting) {
            _isConnecting = false; // UNLOCK on first success
          }

          try {
            if (data is List<int>) {
              if (!isPaused && mounted) {
                setState(() {
                  imageBytes = Uint8List.fromList(data);
                  streamStatus = "✅ Live";
                  isConnected = true;
                });
              }
            } else {
              final message = json.decode(data);
              if (message["type"] == "status" && mounted) {
                setState(() {
                  viewerCount = message["count"] ?? 0;
                  cameraStatus = message["camera"] ?? 'offline';
                });
              }
            }
          } catch (e) {
            if (kDebugMode) {
              print("Parsing error: $e");
            }
          }
        },
        onError: (error) {
          handleSocketDisconnect("❌ Error");
        },
        onDone: () {
          handleSocketDisconnect("🔌 Disconnected");
        },
      );
    } catch (e) {
      handleSocketDisconnect("⚠️ Failed");
    }
  }

  void handleSocketDisconnect(String reason) {
    if (!mounted) return;

    setState(() {
      isConnected = false;
      _isConnecting = false;
      streamStatus = reason;
    });

    scheduleReconnect();
  }

  void scheduleReconnect() {
    _reconnectTimer?.cancel();

    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return;
    }

    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        connectWebSocket();
      }
    });
  }

  void promptForPassword({bool isChangingPassword = false}) {
    AuthDialog.show(
      context: context,
      serverIp: widget.serverIp,
      authService: widget.authService,
      isChangingPassword: isChangingPassword,
      onAuthenticated: () {
        setState(() {
          isAuthenticated = true;
        });
        connectWebSocket();
        pollCameraStatus();
      },
    );
  }

  void pollCameraStatus() {
    pollingTimer?.cancel();
    pollingTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        final newStatus = await widget.telemetryService.getCameraStatus(
          widget.serverIp,
        );
        if (mounted && cameraStatus != newStatus) {
          setState(() {
            cameraStatus = newStatus;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            cameraStatus = 'offline';
          });
        }
      }
    });
  }

  void togglePause() {
    setState(() {
      isPaused = !isPaused;
      streamStatus = isPaused ? "⏸️ Paused" : "▶️ Live Resumed";
    });
    HapticFeedback.mediumImpact();
  }

  Future<void> shareCurrentImage() async {
    if (imageBytes == null) return;

    final now = DateTime.now();
    final hour = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final amPm = now.hour >= 12 ? 'PM' : 'AM';
    final formattedTime =
        '${hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')} $amPm';

    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/shared_image.png');
    await file.writeAsBytes(imageBytes!);

    await Share.shareXFiles([
      XFile(file.path),
    ], text: 'Stream at $formattedTime');
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    final statusBanner = StatusBanner(
      cameraStatus: cameraStatus,
      viewerCount: viewerCount,
      streamStatus: streamStatus,
      isLandscape: isLandscape,
    );

    return Scaffold(
      appBar: isLandscape
          ? null
          : AppBar(
              title: const Text("Live Screen"),
              actions: [
                IconButton(
                  icon: const Icon(Icons.share),
                  onPressed: shareCurrentImage,
                ),
                IconButton(
                  icon: Icon(
                    widget.isDarkMode ? Icons.light_mode : Icons.dark_mode,
                  ),
                  onPressed: widget.toggleTheme,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    isConnected ? Icons.cloud_done : Icons.cloud_off,
                    color: isConnected ? Colors.green : Colors.redAccent,
                  ),
                ),
                if (isAuthenticated)
                  IconButton(
                    icon: const Icon(Icons.password),
                    onPressed: () =>
                        promptForPassword(isChangingPassword: true),
                  ),
              ],
            ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isLandscape) statusBanner,
                Expanded(
                  child: ImageViewer(
                    imageBytes: imageBytes,
                    isConnected: isConnected,
                    isPaused: isPaused,
                    streamStatus: streamStatus,
                    cameraStatus: cameraStatus,
                    isLandscape: isLandscape,
                    togglePause: togglePause,
                    constraints: constraints,
                    landscapeStatusBanner: statusBanner,
                  ),
                ),
                if (!isLandscape)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    child: FilledButton.icon(
                      onPressed: togglePause,
                      icon: Icon(isPaused ? Icons.play_arrow : Icons.pause),
                      label: Text(isPaused ? "Resume Stream" : "Pause Stream"),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                if (!isLandscape)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12.0),
                    child: Center(
                      child: Text(
                        'Developed by Prince Patel',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
