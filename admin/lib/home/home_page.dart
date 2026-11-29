import 'package:flutter/material.dart';

import '../auth/auth_service.dart';

/// Temporary placeholder so the login has somewhere to go.
/// We will design the real admin home page later.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Home'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () async {
              await AuthService.signOut();
              if (context.mounted) {
                Navigator.of(context).pushReplacementNamed('/login');
              }
            },
          ),
        ],
      ),
      body: const Center(child: Text('Logged in as admin ✅')),
    );
  }
}
