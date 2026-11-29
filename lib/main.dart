import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'meal_home.dart';
import 'meal_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const serverClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  String? setupError;
  if ([projectId, appId, apiKey, senderId, serverClientId].contains('')) {
    setupError = 'This build needs its office Firebase configuration.';
  } else {
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          projectId: projectId,
          appId: appId,
          apiKey: apiKey,
          messagingSenderId: senderId,
        ),
      );
      await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
    } catch (error) {
      debugPrint('Office Meals startup failed: ${error.runtimeType}');
      setupError = 'Could not initialize sign-in. Check the app configuration.';
    }
  }
  runApp(OfficeMealsApp(setupError: setupError));
}

class OfficeMealsApp extends StatelessWidget {
  const OfficeMealsApp({super.key, this.setupError});

  final String? setupError;

  @override
  Widget build(BuildContext context) {
    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xffb58af4),
          brightness: Brightness.dark,
        ).copyWith(
          surface: const Color(0xff121526),
          surfaceContainer: const Color(0xff22263b),
          primary: const Color(0xffcba7ff),
          onPrimary: const Color(0xff261340),
        );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Office Meals',
      theme: ThemeData(colorScheme: colors, useMaterial3: true),
      home: setupError == null
          ? const _Session()
          : Scaffold(
              appBar: AppBar(title: const Text('Office Meals')),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(setupError!, textAlign: TextAlign.center),
                ),
              ),
            ),
    );
  }
}

class _Session extends StatefulWidget {
  const _Session();

  @override
  State<_Session> createState() => _SessionState();
}

class _SessionState extends State<_Session> {
  late final _auth = FirebaseAuth.instance;
  late final _sessions = _auth.authStateChanges();
  late final _service = FirebaseMealService();
  bool _busy = false;
  String? _error;

  Future<void> _changeSession(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on GoogleSignInException catch (error) {
      if (error.code != GoogleSignInExceptionCode.canceled && mounted) {
        setState(() => _error = 'Google sign-in failed. Please try again.');
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) setState(() => _error = error.message ?? 'Sign-in failed.');
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not change your session.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() => _changeSession(() async {
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) throw StateError('Missing Google ID token');
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  });

  Future<void> _signOut() => _changeSession(() async {
    await GoogleSignIn.instance.signOut();
    await _auth.signOut();
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _sessions,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user != null) {
          return MealHome(
            key: ValueKey(user.uid),
            service: _service,
            onSignOut: _busy ? null : _signOut,
            sessionError: _error,
          );
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Office Meals')),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.room_service_outlined,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  const Text('Use your office Google account.'),
                  if (_error != null)
                    Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  if (snapshot.connectionState == ConnectionState.waiting ||
                      _busy)
                    const CircularProgressIndicator()
                  else
                    FilledButton(
                      onPressed: _signIn,
                      child: const Text('Sign in with Google'),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
