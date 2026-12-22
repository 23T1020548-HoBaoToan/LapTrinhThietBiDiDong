import 'package:flutter/material.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/register_screen.dart';
import 'screens/subject_screen.dart'; // MỚI
import 'services/auth_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final token = await AuthService.getToken();
  final isLoggedIn = token != null && token.isNotEmpty;

  runApp(MyApp(isLoggedIn: isLoggedIn));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;

  const MyApp({super.key, required this.isLoggedIn});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quản lý Công việc & Học tập Sinh viên',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      onGenerateInitialRoutes: (initialRoute) {
        // Trường hợp CHƯA đăng nhập
        if (!isLoggedIn) {
          if (initialRoute == '/register') {
            return [
              MaterialPageRoute(
                settings: const RouteSettings(name: '/login'),
                builder: (_) => const LoginScreen(),
              ),
              MaterialPageRoute(
                settings: const RouteSettings(name: '/register'),
                builder: (_) => const RegisterScreen(),
              ),
            ];
          }
          if (initialRoute == '/forgot-password') {
            return [
              MaterialPageRoute(
                settings: const RouteSettings(name: '/login'),
                builder: (_) => const LoginScreen(),
              ),
              MaterialPageRoute(
                settings: const RouteSettings(name: '/forgot-password'),
                builder: (_) => const ForgotPasswordScreen(),
              ),
            ];
          }
          return [
            MaterialPageRoute(
              settings: const RouteSettings(name: '/login'),
              builder: (_) => const LoginScreen(),
            ),
          ];
        }

        // Trường hợp ĐÃ đăng nhập
        if (initialRoute == '/profile') {
          return [
            MaterialPageRoute(
              settings: const RouteSettings(name: '/home'),
              builder: (_) => const HomeScreen(),
            ),
            MaterialPageRoute(
              settings: const RouteSettings(name: '/profile'),
              builder: (_) => const ProfileScreen(),
            ),
          ];
        }

        // MỚI: giữ đúng trang /subjects khi reload trình duyệt
        if (initialRoute == '/subjects') {
          return [
            MaterialPageRoute(
              settings: const RouteSettings(name: '/home'),
              builder: (_) => const HomeScreen(),
            ),
            MaterialPageRoute(
              settings: const RouteSettings(name: '/subjects'),
              builder: (_) => const SubjectScreen(),
            ),
          ];
        }

        return [
          MaterialPageRoute(
            settings: const RouteSettings(name: '/home'),
            builder: (_) => const HomeScreen(),
          ),
        ];
      },
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/login':
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const LoginScreen(),
            );
          case '/register':
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const RegisterScreen(),
            );
          case '/forgot-password':
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const ForgotPasswordScreen(),
            );
          case '/home':
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const HomeScreen(),
            );
          case '/profile':
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const ProfileScreen(),
            );
          // MỚI
          case '/subjects':
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const SubjectScreen(),
            );
          default:
            return MaterialPageRoute(
              settings: RouteSettings(name: isLoggedIn ? '/home' : '/login'),
              builder: (_) =>
                  isLoggedIn ? const HomeScreen() : const LoginScreen(),
            );
        }
      },
    );
  }
}