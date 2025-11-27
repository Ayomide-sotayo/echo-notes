import 'package:echonotes/core/app_routes.dart';
import 'package:echonotes/services/subscription_service.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'firebase_options.dart'; 

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await SubscriptionService().init();
  await Supabase.initialize(
    url: 'https://tfrphyseflawashlscod.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRmcnBoeXNlZmxhd2FzaGxzY29kIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTU0MjU2OTcsImV4cCI6MjA3MTAwMTY5N30.bwlfg7MFqXM7a3wgUgh-_fJO8FP6_aOvXYS2UC4NL7U',
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EchoNotes',
      debugShowCheckedModeBanner: false,
      initialRoute: AppRoutes.splash, // Start with splash
      routes: AppRoutes.getRoutes(),
    );
  }
}
