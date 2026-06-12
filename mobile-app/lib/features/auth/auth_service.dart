import 'dart:convert';
import 'package:http/http.dart' as http;

class AuthService {
  Future<bool> authenticate(String serverIp, String password) async {
    final response = await http.post(
      Uri.parse("http://$serverIp/auth"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({"password": password}),
    );
    return response.statusCode == 200;
  }

  Future<bool> updatePassword(
    String serverIp,
    String adminPassword,
    String newPassword,
  ) async {
    final response = await http.post(
      Uri.parse("http://$serverIp/set-password"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "adminPassword": adminPassword,
        "newPassword": newPassword,
      }),
    );
    return response.statusCode == 200;
  }
}
