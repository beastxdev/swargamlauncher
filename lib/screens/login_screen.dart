import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/app_providers.dart';
import '../widgets/glass_card.dart';
import '../widgets/primary_button.dart';
import 'home_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final TextEditingController _usernameController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final username = _usernameController.text.trim();
    if (username.isEmpty || username.length < 3) return;

    setState(() => _isLoading = true);

    final auth = ref.read(offlineAuthServiceProvider);
    final profile = await auth.login(username);

    if (!mounted) return;
    setState(() => _isLoading = false);

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => HomeScreen(username: profile.username)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF090D14),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Ambient glowing circles for glassmorphism backdrop
            Positioned(
              left: -50,
              top: -50,
              child: Container(
                width: 320,
                height: 320,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x1427C1A8),
                      blurRadius: 60,
                      spreadRadius: 30,
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 600.ms),
            ),
            Positioned(
              right: -80,
              bottom: -80,
              child: Container(
                width: 400,
                height: 400,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x0D82E8D8),
                      blurRadius: 80,
                      spreadRadius: 40,
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 800.ms),
            ),

            // Login box
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: GlassCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.sports_esports_rounded, color: Color(0xFF27C1A8), size: 36),
                            const SizedBox(width: 10),
                            const Text(
                              'SWARGAM',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Offline Login',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Enter your Minecraft username to continue in offline mode.',
                          style: TextStyle(color: Colors.grey[400], fontSize: 13),
                        ),
                        const SizedBox(height: 24),
                        TextField(
                          controller: _usernameController,
                          maxLength: 16,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                          decoration: const InputDecoration(
                            labelText: 'Username',
                            hintText: 'Enter account name',
                            prefixIcon: Icon(Icons.person_outline),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (_isLoading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: LinearProgressIndicator(),
                          )
                        else
                          PrimaryButton(
                            label: 'Launch Dashboard',
                            onPressed: _continue,
                          ),
                      ],
                    ),
                  ).animate().fadeIn(duration: 500.ms).scale(begin: const Offset(0.97, 0.97)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
