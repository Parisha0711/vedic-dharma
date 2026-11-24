import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:vedic_dharma/screens/main_shell.dart';
import 'package:vedic_dharma/screens/register_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Displays Sign-in interface for existing users
// Stateful because form values, visibility, loading and errors can change.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  // Stores controllers and changing data used by login form
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

// Controllers provide access to text entered in each field
class _LoginScreenState extends State<LoginScreen> {
  // Stores email address entered by the user.
  final TextEditingController emailController = TextEditingController();

  // Stores password entered by the user
  final TextEditingController passwordController = TextEditingController();

  //Identifies form so its fields can be validated together
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  // Controls whether password characters are hidden
  bool obscurePassword = true;

  bool isLoading = false;

  // Converts Firebase error codes into clear user-facing messages.
  String loginErrorMessage(String code) {
    switch (code) {
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'network-request-failed':
        return 'Check your internet connection and try again.';
      default:
        return 'Unable to sign in. Please try again.';
    }
  }

  // Validates fields and prepares their values for Firebase sign-in
  Future<void> signIn() async {
    final bool isValid = formKey.currentState!.validate();

    if (!isValid) {
      return;
    }

    final String email = emailController.text.trim();
    final String password = passwordController.text;

    setState(() {
      isLoading = true;
    });

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      // Avoids updating UI if screen was removed during async request
      if (!mounted) return;

      // Signed in successfully
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const MainShell()),
        (route) => false,
      );
    } on FirebaseAuthException catch (error) {
      // Displays an authentication error returned by Firebase
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Unable to sign in')),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // Signs the user in to Firebase using their Google account.
  Future<void> signInWithGoogle() async {
    setState(() {
      isLoading = true;
    });

    try {
      // Opens Google's account selection window
      final GoogleSignInAccount googleUser = await GoogleSignIn.instance
          .authenticate();

      // Obtain authentication token
      final GoogleSignInAuthentication googleAuth = googleUser.authentication;

      // Create credential Firebase
      final OAuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      // Authenticate with Firebase
      await FirebaseAuth.instance.signInWithCredential(credential);
      if (!mounted) return;

      // Signed in successfully
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const MainShell()),
        (route) => false,
      );
    } on GoogleSignInException catch (error) {
      // Closing the Google window intentionallly is not an error
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return;
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.description ?? 'Unable to sign in with Google'),
        ),
      );
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(loginErrorMessage(error.code))));
    } finally {
      // Always restores the buttons, whether sign-in fails or succeeds
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // Sends reset link to email currently entered in the form
  Future<void> resetPassword() async {
    final String email = emailController.text.trim();

    if (email.isEmpty) {
      (ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enter your email address first')),
      ));
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Password reset email sent')));
    } on FirebaseAuthException catch (error) {
      // Displays an authentication error returned by Firebase
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Unable to send reset email')),
      );
    }
  }

  // Builds visible login interface
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Icon
                Icon(Icons.local_fire_department_rounded, size: 48),

                // Title
                SizedBox(height: 40),
                Text(
                  'WELCOME BACK',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
                ),

                // Subtitle
                SizedBox(height: 23),
                Text(
                  'Sign In To Continue your Journey',
                  textAlign: TextAlign.center,
                ),

                // Email Field
                SizedBox(height: 40),
                TextFormField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Email Address',
                    hintText: 'your@email.com',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),

                  // Returns an error message when the email is missing or invalid
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your email address';
                    }

                    if (!value.contains('@')) {
                      return 'Please enter a valid email address';
                    }
                    return null;
                  },
                ),

                // Password Field
                SizedBox(height: 23),
                TextFormField(
                  controller: passwordController,
                  obscureText: obscurePassword,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    hintText: 'Enter your password',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() {
                          obscurePassword = !obscurePassword;
                        });
                      },
                      icon: Icon(
                        obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      tooltip: obscurePassword
                          ? 'Show password'
                          : 'Hide password',
                    ),
                  ),

                  // Ensures password is present and meets minimum length
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your password';
                    }

                    if (value.length < 6) {
                      return 'Password must contain at least 6 characters';
                    }
                    return null;
                  },
                ),

                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: resetPassword,
                    child: const Text('Forgot Password?'),
                  ),
                ),

                //Sign-In Button; will validate form and sign the user in with firebase
                SizedBox(height: 24),
                FilledButton(
                  // Prevents duplicate requests and controls loading indicator
                  onPressed: isLoading ? null : signIn,
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Sign In'),
                ),

                // Allows Google-sign
                SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(padding: EdgeInsets.all(24), child: Text('or')),
                    const Expanded(child: Divider()),
                  ],
                ),
                SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: signInWithGoogle,
                  icon: const Icon(Icons.g_mobiledata_rounded),
                  label: const Text('Continue with Google'),
                ),

                // Allows new users to open account-registration Screen
                SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Don't have an account?"),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => RegisterScreen(),
                          ),
                        );
                      },
                      child: Text('Register'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Releases text controllers when screen removed
  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }
}
