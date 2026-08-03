import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:medsync/features/auth/auth_provider.dart';
import 'package:medsync/features/auth/login_screen.dart';
import 'package:medsync/features/home/home_screen.dart';
import 'package:medsync/features/patients/patient_detail_screen.dart';
import 'package:medsync/features/patients/patient_new_screen.dart';
import 'package:medsync/features/patients/patients_list_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // GoRouter will refresh its redirect whenever auth state changes.
  final authNotifier = ref.watch(authChangeNotifierProvider);

  return GoRouter(
    initialLocation: '/login',
    debugLogDiagnostics: true,
    refreshListenable: authNotifier,
    redirect: (context, state) {
      final authState = ref.read(authProvider);

      // Still restoring session from secure storage — don't redirect yet.
      if (!authState.isInitialized) return null;

      final isLoggedIn = authState.isAuthenticated;
      final isOnLogin = state.matchedLocation == '/login';

      if (!isLoggedIn && !isOnLogin) return '/login';
      if (isLoggedIn && isOnLogin) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/patients',
        builder: (context, state) => const PatientsListScreen(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) {
              // extra is a Patient when coming from the edit button.
              final existing = state.extra as Patient?;
              return PatientNewScreen(existingPatient: existing);
            },
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final patientId = state.pathParameters['id']!;
              return PatientDetailScreen(patientId: patientId);
            },
          ),
        ],
      ),
    ],
  );
});
