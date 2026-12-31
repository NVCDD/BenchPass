import 'package:flutter/material.dart';
import 'models/models.dart';
import 'screens/admin/admin_home.dart';
import 'screens/attendant/attendant_home.dart';
import 'screens/auth/login_screen.dart';
import 'screens/borrower/borrower_home.dart';
import 'services/api_service.dart';
import 'services/reminder_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ReminderService.init();
  runApp(const BenchPassApp());
}

class BenchPassApp extends StatefulWidget {
  const BenchPassApp({super.key});

  @override
  State<BenchPassApp> createState() => _BenchPassAppState();
}

class _BenchPassAppState extends State<BenchPassApp> {
  AppUser? _user;
  bool _checkingSession = true;

  @override
  void initState() {
    super.initState();
    _restore24HourSession();
  }

  Future<void> _restore24HourSession() async {
    final user = await ApiService.restoreSession();
    if (!mounted) return;
    setState(() {
      _user = user;
      _checkingSession = false;
    });
  }

  Future<void> _handleLogout() async {
    await ApiService.logout();
    if (!mounted) return;
    setState(() => _user = null);
  }

  Widget _homeForUser(AppUser user) {
    switch (user.role) {
      case 'admin':
        return AdminHome(user: user, onLogout: _handleLogout);
      case 'attendant':
        return AttendantHome(user: user, onLogout: _handleLogout);
      default:
        return BorrowerHome(user: user, onLogout: _handleLogout);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BenchPass — Campus Lab Loan System',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      home: _checkingSession
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : (_user == null
              ? LoginScreen(onAuthenticated: (u) => setState(() => _user = u))
              : _homeForUser(_user!)),
    );
  }
}
