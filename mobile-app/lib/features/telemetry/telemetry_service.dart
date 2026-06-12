import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class TelemetryService {
  WebSocketChannel connectWebSocket(String serverIp) {
    final wsUrl = 'ws://$serverIp';
    return IOWebSocketChannel.connect(Uri.parse(wsUrl));
  }

  Future<String> getCameraStatus(String serverIp) async {
    final response = await http.get(
      Uri.parse("http://$serverIp/getVideoStatus"),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['status'] ?? 'offline';
    }
    throw Exception("Failed to get camera status");
  }
}
