import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class ImageViewer extends StatelessWidget {
  final Uint8List? imageBytes;
  final bool isConnected;
  final bool isPaused;
  final String streamStatus;
  final String cameraStatus;
  final bool isLandscape;
  final VoidCallback togglePause;
  final BoxConstraints constraints;
  final Widget? landscapeStatusBanner;

  const ImageViewer({
    super.key,
    required this.imageBytes,
    required this.isConnected,
    required this.isPaused,
    required this.streamStatus,
    required this.cameraStatus,
    required this.isLandscape,
    required this.togglePause,
    required this.constraints,
    this.landscapeStatusBanner,
  });

  @override
  Widget build(BuildContext context) {
    if (!isConnected && !isPaused) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Opacity(
              opacity: 0.3,
              child: Icon(Icons.signal_wifi_off, size: 100, color: Colors.grey),
            ),
            const SizedBox(height: 20),
            Text(
              "Status: $streamStatus",
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    if (imageBytes == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text("Waiting for image..."),
          ],
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          panEnabled: true,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Image.memory(
              imageBytes!,
              key: ValueKey(imageBytes),
              fit: BoxFit.contain,
              semanticLabel: 'Live streamed screen image',
              width: constraints.maxWidth,
              height: constraints.maxHeight,
            ),
          ),
        ),
        if (cameraStatus == 'offline')
          const Positioned(
            top: 20,
            right: 20,
            child: Icon(Icons.videocam_off, size: 40, color: Colors.redAccent),
          ),
        if (isLandscape && landscapeStatusBanner != null)
          Positioned(
            top: 16,
            left: 16,
            child: landscapeStatusBanner!,
          ),
        if (isLandscape)
          Positioned(
            bottom: 24,
            right: 24,
            child: FilledButton(
              onPressed: togglePause,
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
              ),
              child: Icon(isPaused ? Icons.play_arrow : Icons.pause),
            ),
          ),
      ],
    );
  }
}
