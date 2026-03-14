import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'student_security_notice_screen.dart';
import '../auth/force_change_password_screen.dart';

class StudentLoginScreen extends StatefulWidget {
  const StudentLoginScreen({super.key});

  @override
  State<StudentLoginScreen> createState() => _StudentLoginScreenState();
}

class _StudentLoginScreenState extends State<StudentLoginScreen> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  bool isLoading = false;

  static const Color srmBlue = Color(0xFF1565C0);

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  // ================= LOGIN LOGIC =================

  Future<void> _login() async {
    final email = emailController.text.trim();
    final password = passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter SRM mail ID and password')),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final supabase = Supabase.instance.client;

      final authRes = await supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final userId = authRes.user?.id;
      if (userId == null) {
        throw Exception('Login failed');
      }

      final profile = await supabase
          .from('profiles')
          .select('role, is_active, must_change_password')
          .eq('id', userId)
          .maybeSingle();
      if (profile == null) {
        await supabase.auth.signOut();
        _showError('Profile not found. Contact administrator.');
        return;
      }

      if (profile['is_active'] != true) {
        await supabase.auth.signOut();
        _showError('Your account has been disabled. Contact faculty.');
        return;
      }

      if (profile['role'] != 'student') {
        await supabase.auth.signOut();
        _showError('This account is not authorized for student login.');
        return;
      }

      if (!mounted) return;

      final mustChange = profile['must_change_password'] == true;

      if (mustChange) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ForceChangePasswordScreen()),
        );
        return;
      }
      // normal flow
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const StudentSecurityNoticeScreen()),
      );
    } on AuthException {
      _showError('Invalid email or password.');
    } on PostgrestException {
      _showError('Unable to login at the moment. Please try again.');
    } catch (_) {
      _showError('Something went wrong. Please try again later.');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  // ================= ERROR HELPER =================

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        Navigator.pop(context);
        return false;
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),

                // 🔙 BACK BUTTON
                IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.pop(context),
                ),

                const SizedBox(height: 20),

                // 🔵 SRM LOGO
                Center(
                  child: Image.asset(
                    'assets/images/srm_logo.png',
                    width: 130,
                    height: 130,
                    fit: BoxFit.contain,
                  ),
                ),

                const SizedBox(height: 24),

                const Center(
                  child: Text(
                    'STUDENT LOGIN',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),

                const SizedBox(height: 40),

                // 📧 EMAIL
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    hintText: 'SRM Mail ID',
                    prefixIcon: const Icon(Icons.person),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // 🔑 PASSWORD
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    hintText: 'Password',
                    prefixIcon: const Icon(Icons.lock),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                ),

                const SizedBox(height: 36),

                // 🔘 LOGIN BUTTON
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: srmBlue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                      elevation: 6,
                    ),
                    onPressed: isLoading ? null : _login,
                    child: isLoading
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Login',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 50),

                // 🔻 FOOTER
                Center(
                  child: Column(
                    children: const [
                      Text(
                        'Powered by',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'SRM Secure Exam App',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: srmBlue,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
