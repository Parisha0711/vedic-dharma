import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:vedic_dharma/screens/main_shell.dart';

// Displays account-creation interface for new users
// Stateful because form values, loading and errors can change
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

// Stores controllers and changing data used by registration
class _RegisterScreenState extends State<RegisterScreen> {
  // Stores full name entered by user
  final TextEditingController fullNameController = TextEditingController();

  // Stores email address entered by user
  final TextEditingController emailController = TextEditingController();

  // Stores password entered by the user
  final TextEditingController passwordController = TextEditingController();

  //Stores confirm password entered by user
  final TextEditingController confirmPasswordController =
      TextEditingController();

  // Identifies form so that keys can be validated together
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  // Password visibility booleans
  bool obscurePassword = true;
  bool obscureConfirmPassword = true;

  // Prevents repeated requests while Firebase creates account
  bool isloading = false;

  // Converts Firebase registration errors into understandable messages
  String registrationErrorMessage(String code) {
    switch (code) {
      case 'email-already-in-use':
        return 'An account already exists for this email';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'weak-password':
        return 'Choose a stronger password.';
      case 'operation-not-allowed':
        return 'Email registration is currently unavailable';
      case 'network-request-failed':
        return 'Check your internet connection and try again.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later';
      default:
        return 'Unable to create your account. Please try again.';
    }
  }

  // Registration create button and validates form
  Future<void> createAccount() async {
    final bool isValid = formKey.currentState!.validate();
    if (!isValid) {
      return;
    }

    final String fullName = fullNameController.text.trim();
    final String email = emailController.text.trim();
    final String password = passwordController.text;

    setState(() {
      isloading = true;
    });

    try {
      final UserCredential credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);
      // Stores user's name in their Firebase Authentication profile
      await credential.user?.updateDisplayName(fullName);
      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const MainShell()),
        (route) => false,
      );
    }
    // Creates the Firebase account and saves the user's display name
    on FirebaseAuthException catch (error) {
      // Displays an authentication error returned by Firebase
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(registrationErrorMessage(error.code))),
      );
    }
    // Restores button whether registration succeeds or fails
    finally {
      if (mounted) {
        setState(() {
          isloading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            Navigator.pop(context);
          },
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
        ),
        title: const Text('Create Account'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Form(
            key: formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                //Center subtitle
                Text(
                  'Begin Your Vedic Journey Today',
                  textAlign: TextAlign.center,
                ),

                // Collects user's display name
                SizedBox(height: 24),
                TextFormField(
                  controller: fullNameController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Full Name',
                    hintText: 'Enter Your Full Name',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),

                  // Validates the user's display name.
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your full name';
                    }
                    return null;
                  },
                ),

                // Collects Registration Email
                SizedBox(height: 16),
                TextFormField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Email Address',
                    hintText: 'your@email.com',
                    prefixIcon: const Icon(Icons.email_outlined),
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

                // Collects password data from user
                SizedBox(height: 16),
                TextFormField(
                  controller: passwordController,
                  obscureText: obscurePassword,
                  textInputAction: TextInputAction.next,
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

                // Ensures user entered same password twice
                SizedBox(height: 16),
                TextFormField(
                  controller: confirmPasswordController,
                  obscureText: obscureConfirmPassword,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Confirm Password',
                    hintText: 'Enter your password again',
                    prefixIcon: Icon(Icons.lock_reset_rounded),
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() {
                          obscureConfirmPassword = !obscureConfirmPassword;
                        });
                      },

                      icon: Icon(
                        obscureConfirmPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      tooltip: obscureConfirmPassword
                          ? 'Show password'
                          : 'Hide password',
                    ),
                  ),
                  // Validate if passwords match
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please confirm your password';
                    }

                    if (value != passwordController.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),

                // Confirm password button
                SizedBox(height: 24),
                FilledButton(
                  onPressed: isloading
                      ? null
                      : createAccount, //passes method to button
                  child: isloading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Create Account'),
                ),

                // Sign in button/ Already have an account
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Already have an account?'),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                      },
                      child: const Text('Sign in'),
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

  // Releases all text controllers when this screen is removed
  @override
  void dispose() {
    fullNameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }
}
