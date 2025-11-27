import 'package:echonotes/features/auth/ui/login_screen.dart';
import 'package:echonotes/features/auth/ui/signup_screen.dart';
import 'package:echonotes/features/notes/data/notes_model.dart';
import 'package:echonotes/features/notes/ui/main_app_screen.dart';
import 'package:echonotes/features/onboarding/ui/onboarding_screen.dart';
import 'package:echonotes/features/splash/ui/splash_screen.dart';
import 'package:echonotes/features/notes/ui/note_detail_screen.dart';
import 'package:echonotes/widgets/new_note_screen.dart';
import 'package:flutter/material.dart';

class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String signup = '/signup';
  static const String home = '/home';
  static const String newNote = '/new_note';
  static const String noteDetail = '/note_detail';
  static const String onBoarding = '/onboarding';

  static Map<String, WidgetBuilder> getRoutes() {
    return {
      splash: (context) => const SplashScreen(),
      login: (context) => const LoginScreen(),
      signup: (context) => const SignupScreen(),
      home: (context) => const MainAppScreen(),
      newNote: (context) => const NewNoteScreen(),
      onBoarding: (context) => const OnboardingScreen(),
      noteDetail: (context) {
        final args = ModalRoute.of(context)!.settings.arguments as Note;
        return NoteDetailScreen(note: args);
      },
    };
  }
}