import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/api_client.dart';
import 'core/app_colors.dart';
import 'core/app_nav.dart';
import 'core/push_service.dart';
import 'core/app_settings.dart';
import 'pages/auth_page.dart';
import 'pages/main_navigation_page.dart';
import 'pages/splash_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Future.wait([ApiClient.instance.init(), AppSettings.instance.load()]);
  await PushService.init();

  runApp(const WashCareApp());
}

class WashCareApp extends StatelessWidget {
  const WashCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return MaterialApp(
          title: 'WashCare',
          debugShowCheckedModeBanner: false,
          navigatorKey: AppNav.navigatorKey,
          navigatorObservers: [_UnfocusOnPush()],
          scaffoldMessengerKey: AppNav.messengerKey,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          themeMode: settings.dark ? ThemeMode.dark : ThemeMode.light,
          // App chỉ có tiếng Việt (giống Website); locale dùng cho lịch, giờ của Material.
          locale: const Locale('vi'),
          supportedLocales: const [Locale('vi')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: context.isDarkTheme
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: child!,
          ),
          home: const AuthGate(),
        );
      },
    );
  }

  ThemeData _theme(Brightness brightness) {
    final colors = ColorScheme.fromSeed(
      seedColor: primaryBlue,
      brightness: brightness,
    );
    final dark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: dark ? colors.surface : backgroundColor,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? colors.surfaceContainer : nightBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: Colors.white,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(
        color: dark ? colors.surfaceContainer : Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: dark ? colors.outlineVariant : AppColors.line,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryBlue,
          side: const BorderSide(color: Color(0xFFC4D6FB)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? colors.surfaceContainer : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: dark ? colors.outlineVariant : const Color(0xFFD7DFEC),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: dark ? colors.primary : primaryBlue,
            width: 1.6,
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _splashDone = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ApiClient.instance,
      builder: (context, _) {
        final Widget screen;
        if (!_splashDone || !ApiClient.instance.initialized) {
          screen = SplashPage(
            key: const ValueKey('splash'),
            onComplete: () {
              if (mounted) setState(() => _splashDone = true);
            },
          );
        } else if (ApiClient.instance.isLoggedIn) {
          screen = const MainNavigationPage(key: ValueKey('main'));
        } else {
          screen = const AuthPage(key: ValueKey('auth'));
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: screen,
        );
      },
    );
  }
}

/// Ẩn bàn phím khi mở màn mới: không thì lúc quay lại, ô đang gõ (vd. tìm dịch vụ) tự bật bàn phím che nửa màn hình.
class _UnfocusOnPush extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    FocusManager.instance.primaryFocus?.unfocus();
  }
}
