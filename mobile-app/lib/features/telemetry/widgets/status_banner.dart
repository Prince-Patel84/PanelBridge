import 'package:flutter/material.dart';

class StatusBanner extends StatelessWidget {
  final String cameraStatus;
  final int viewerCount;
  final String streamStatus;
  final bool isLandscape;

  const StatusBanner({
    super.key,
    required this.cameraStatus,
    required this.viewerCount,
    required this.streamStatus,
    required this.isLandscape,
  });

  String _getCombinedStatus() {
    final cameraDisconnected = cameraStatus == "offline";
    final camera = cameraDisconnected
        ? "❌📷 Camera disconnected"
        : "📷 Camera online";
    final viewers = viewerCount > 0
        ? "👀 $viewerCount watching"
        : "👁 Waiting...";
    if (cameraDisconnected) {
      return "$camera • $viewers";
    }
    return "$streamStatus        $viewers";
  }

  @override
  Widget build(BuildContext context) {
    final text = _getCombinedStatus();

    if (isLandscape) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.3),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: Colors.white),
        ),
      );
    } else {
      return Container(
        padding: const EdgeInsets.all(10),
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
      );
    }
  }
}
