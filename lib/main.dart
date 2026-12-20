import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'core/theme/theme_controller.dart';
import 'core/services/daily_motivation_service.dart';
import 'presentation/screens/splash_screen.dart';
import 'services/api_service.dart';

void main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      debugPrint('❌ FLUTTER ERROR: ${details.exception}');
    };

    try {
      await ApiService.initializeSession();
    } catch (e) {
      debugPrint('⚠️ Session restore failed: $e');
    }

    try {
      await DailyMotivationService.instance.initializeAndSchedule();
    } catch (e) {
      debugPrint('⚠️ Daily notifications init failed: $e');
    }

    try {
      await JustAudioBackground.init(
        androidNotificationChannelId:
            'com.example.shahid_beheshti_library.channel.audio',
        androidNotificationChannelName: 'کتابخانه شهید بهشتی',
        androidNotificationOngoing: true,
      );
    } catch (e) {
      debugPrint('⚠️ JustAudioBackground init failed: $e');
    }

    runApp(const ShahidLibraryApp());
  }, (error, stack) {
    debugPrint('❌ ZONE ERROR: $error');
  });
}

class ShahidLibraryApp extends StatelessWidget {
  const ShahidLibraryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ThemeController(),
      child: Consumer<ThemeController>(
        builder: (context, themeController, _) {
          return MaterialApp(
            title: 'کتابخانه شهید بهشتی',
            debugShowCheckedModeBanner: false,
            theme: themeController.themeFor(Brightness.light),
            darkTheme: themeController.themeFor(Brightness.dark),
            themeMode: themeController.mode,
            locale: const Locale('fa', 'IR'),
            builder: (context, child) {
              return Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              );
            },
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}
