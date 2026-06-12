import 'package:flutter/material.dart';
import 'auth_service.dart';

class AuthDialog extends StatefulWidget {
  final String serverIp;
  final AuthService authService;
  final bool isChangingPassword;
  final VoidCallback? onAuthenticated;

  const AuthDialog({
    super.key,
    required this.serverIp,
    required this.authService,
    this.isChangingPassword = false,
    this.onAuthenticated,
  });

  static Future<void> show({
    required BuildContext context,
    required String serverIp,
    required AuthService authService,
    bool isChangingPassword = false,
    VoidCallback? onAuthenticated,
  }) {
    return showDialog(
      barrierDismissible: false,
      context: context,
      builder: (context) => AuthDialog(
        serverIp: serverIp,
        authService: authService,
        isChangingPassword: isChangingPassword,
        onAuthenticated: onAuthenticated,
      ),
    );
  }

  @override
  State<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<AuthDialog> {
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController newPasswordController = TextEditingController();
  bool isLoading = false;

  @override
  void dispose() {
    passwordController.dispose();
    newPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.isChangingPassword
            ? "Change Stream Password"
            : "Enter Stream Password",
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: passwordController,
            keyboardType: TextInputType.number,
            obscureText: true,
            decoration: InputDecoration(
              labelText:
                  widget.isChangingPassword ? "Admin Password" : "Password",
            ),
          ),
          if (widget.isChangingPassword)
            TextField(
              controller: newPasswordController,
              keyboardType: TextInputType.number,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "New Stream Password",
              ),
            ),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.only(top: 16.0),
              child: CircularProgressIndicator(),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: isLoading
              ? null
              : () async {
                  final password = passwordController.text.trim();
                  setState(() {
                    isLoading = true;
                  });

                  if (widget.isChangingPassword) {
                    final newPassword = newPasswordController.text.trim();
                    try {
                      final success = await widget.authService.updatePassword(
                        widget.serverIp,
                        password,
                        newPassword,
                      );

                      if (mounted) {
                        setState(() {
                          isLoading = false;
                        });
                        if (success) {
                          Navigator.of(context).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("Password updated successfully."),
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("Admin password incorrect"),
                            ),
                          );
                        }
                      }
                    } catch (e) {
                      if (mounted) {
                        setState(() {
                          isLoading = false;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Connection error"),
                          ),
                        );
                      }
                    }
                  } else {
                    try {
                      final success = await widget.authService.authenticate(
                        widget.serverIp,
                        password,
                      );

                      if (mounted) {
                        setState(() {
                          isLoading = false;
                        });
                        if (success) {
                          Navigator.of(context).pop();
                          if (widget.onAuthenticated != null) {
                            widget.onAuthenticated!();
                          }
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("Invalid password")),
                          );
                        }
                      }
                    } catch (e) {
                      if (mounted) {
                        setState(() {
                          isLoading = false;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Connection error")),
                        );
                      }
                    }
                  }
                },
          child: Text(widget.isChangingPassword ? "Update" : "Connect"),
        ),
      ],
    );
  }
}
