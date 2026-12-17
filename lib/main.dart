import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart' hide FirebaseService;
import 'package:firebase_performance/firebase_performance.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'firebase_options.dart';
import 'services/auth_service.dart';
import 'services/firebase_service.dart';
import 'screens/main_screen.dart';
import 'screens/change_password_screen.dart';
import 'models/app_user.dart';
import 'models/student.dart';
import 'core/app_theme.dart';
import 'core/utils.dart';
import 'widgets/google_sign_in_button.dart';

/// Provider gérant les droits d'accès administrateur.
class AdminProvider with ChangeNotifier {
  bool _isAdmin = false;
  bool get isAdmin => _isAdmin;

  /// Initialise l'état admin.
  /// Par défaut, le mode admin est toujours désactivé au lancement.
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    // On force le mode admin à false au démarrage pour plus de sécurité
    _isAdmin = false;
    await prefs.setBool('is_admin_mode', false);
    notifyListeners();
  }

  /// Active ou désactive le mode admin sans restriction d'email.
  void setAdmin(bool value, {String? userEmail, BuildContext? context}) async {
    _isAdmin = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_admin_mode', value);
    
    if (context != null && context.mounted) {
      showCustomSnackBar(
        context,
        message: value ? 'Mode Administrateur activé' : 'Mode Administrateur désactivé',
        backgroundColor: value ? Colors.orange : Colors.blueGrey,
        icon: value ? Icons.admin_panel_settings : Icons.person_outline,
      );
    }
    notifyListeners();
  }
}

/// Gère le thème clair / sombre de l'application avec persistance locale.
class ThemeProvider with ChangeNotifier {
  bool _isDark = false;
  bool get isDark => _isDark;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _isDark = prefs.getBool('is_dark_mode') ?? false;
    notifyListeners();
  }

  void setDark(bool value) async {
    if (_isDark == value) return;
    _isDark = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_dark_mode', value);
  }

  void toggle() => setDark(!_isDark);
}

/// Gère l'onglet sélectionné dans la navigation principale.
class TabProvider with ChangeNotifier {
  int _selectedIndex = 0;
  Student? _pendingSaleStudent;

  int get selectedIndex => _selectedIndex;

  void setTab(int index) {
    _selectedIndex = index;
    notifyListeners();
  }

  /// Ouvre l'onglet Vente (index 1) avec un étudiant pré-sélectionné.
  void openSaleForStudent(Student student) {
    _pendingSaleStudent = student;
    _selectedIndex = 1;
    notifyListeners();
  }

  /// Consomme l'étudiant en attente de pré-sélection sans déclencher de rebuild.
  Student? consumePendingSaleStudent() {
    final student = _pendingSaleStudent;
    _pendingSaleStudent = null;
    return student;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final adminProvider = AdminProvider();
  await adminProvider.init();

  final themeProvider = ThemeProvider();
  await themeProvider.init();

  // Initialisation Firebase SDK Officiel
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Initialisation de Firebase Performance Monitoring
  // L'appel à newTrace force l'initialisation effective de getPerformance() sur le Web
  final startupTrace = FirebasePerformance.instance.newTrace('app_start');
  await startupTrace.start();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: adminProvider),
        ChangeNotifierProvider.value(value: themeProvider),
        ChangeNotifierProvider(create: (_) => TabProvider()),
        Provider<AuthService>(create: (_) => AuthService()),
        Provider<FirebaseService>(create: (_) => FirebaseService()),
        // Fournit l'utilisateur actuel à toute l'app
        StreamProvider<AppUser?>(
          create: (context) => context.read<AuthService>().user,
          initialData: null,
        ),
      ],
      child: const MyApp(),
    ),
  );

  await startupTrace.stop();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AdminProvider>().isAdmin;
    final isDark = context.watch<ThemeProvider>().isDark;

    return MaterialApp(
      title: 'Boutique BDA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.getTheme(isAdmin: isAdmin, isDark: false),
      darkTheme: AppTheme.getTheme(isAdmin: isAdmin, isDark: true),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: const AuthWrapper(),
    );
  }
}

/// Décide quel écran afficher en fonction de l'état d'authentification 
/// et des contraintes de sécurité (version, changement de mot de passe).
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    // La vérification de version est prioritaire sur tout
    return VersionCheckWrapper(
      child: _buildAuthContent(context),
    );
  }

  Widget _buildAuthContent(BuildContext context) {
    final user = context.watch<AppUser?>();
    
    if (user == null) {
      return const LoginScreen();
    }
    
    // Forçage du changement de mot de passe pour les nouveaux comptes
    if (user.mustChangePassword) {
      return const ChangePasswordScreen();
    }

    return const MainScreen();
  }
}

/// Widget bloquant l'application si une mise à jour est requise.
/// Compare la version locale du package avec la version 'latest' sur Firestore.
class VersionCheckWrapper extends StatefulWidget {
  final Widget child;
  const VersionCheckWrapper({super.key, required this.child});

  @override
  State<VersionCheckWrapper> createState() => _VersionCheckWrapperState();
}

class _VersionCheckWrapperState extends State<VersionCheckWrapper> {
  bool _isChecking = true;
  bool _needsUpdate = false;
  String _latestVersion = '';

  @override
  void initState() {
    super.initState();
    _checkVersion();
  }

  Future<void> _checkVersion() async {
    final firebaseService = context.read<FirebaseService>();
    final trace = FirebasePerformance.instance.newTrace('version_check');
    await trace.start();
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;
      
      final latestVersion = await firebaseService.getLatestVersion();
      final needsUpdate = latestVersion != null && _isVersionLower(currentVersion, latestVersion);
      trace.putAttribute('needs_update', needsUpdate.toString());
      
      if (!mounted) return;

      if (needsUpdate) {
        setState(() {
          _needsUpdate = true;
          _latestVersion = latestVersion;
          _isChecking = false;
        });
      } else {
        setState(() => _isChecking = false);
      }
    } catch (e) {
      trace.putAttribute('status', 'error');
      // En cas d'erreur réseau, on laisse passer l'utilisateur
      if (mounted) setState(() => _isChecking = false);
    } finally {
      await trace.stop();
    }
  }

  /// Compare deux chaînes de version (ex: "1.2.0" < "1.2.1").
  bool _isVersionLower(String current, String latest) {
    try {
      final v1 = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
      final v2 = latest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
      
      for (var i = 0; i < 3; i++) {
        final n1 = v1.length > i ? v1[i] : 0;
        final n2 = v2.length > i ? v2[i] : 0;
        if (n1 < n2) return true;
        if (n1 > n2) return false;
      }
    } catch (e) { /* Ignore */ }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_needsUpdate) {
      return Scaffold(
        body: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.red.shade900, Colors.red.shade600],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.system_update_alt, size: 80, color: Colors.white),
              const SizedBox(height: 24),
              Text(
                'Mise à jour requise',
                style: GoogleFonts.poppins(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              const SizedBox(height: 16),
              Text(
                'Une nouvelle version ($_latestVersion) est disponible. Vous devez mettre à jour l\'application pour continuer.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 48),
              ElevatedButton.icon(
                onPressed: () => launchUrl(Uri.parse('https://boutique-bda.web.app')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.red.shade900,
                  minimumSize: const Size(double.infinity, 60),
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('ACCÉDER À LA DERNIÈRE VERSION'),
              ),
            ],
          ),
        ),
      );
    }

    return widget.child;
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  StreamSubscription<GoogleSignInAuthenticationEvent>? _googleAuthSub;
  bool _isLoading = false;
  bool _googleReady = false;

  @override
  void initState() {
    super.initState();
    _initGoogleSignIn();
  }

  Future<void> _initGoogleSignIn() async {
    final authService = context.read<AuthService>();
    try {
      await authService.initGoogleSignIn();
      if (!mounted) return;

      if (!authService.supportsDirectGoogleAuthenticate) {
        _googleAuthSub = authService.googleAuthEvents.listen(
          (event) {
            if (event is GoogleSignInAuthenticationEventSignIn) {
              _handleGoogleAccount(event.user);
            }
          },
          onError: (Object error) {
            if (!mounted) return;
            showCustomSnackBar(
              context,
              message: 'Erreur Google Sign-In : $error',
              backgroundColor: Colors.redAccent,
              icon: Icons.lock_person_outlined,
            );
          },
        );
      }

      setState(() => _googleReady = true);

      if (kIsWeb) {
        unawaited(
          authService.attemptGoogleLightweightSignIn().catchError((_) {}),
        );
      }
    } catch (_) {
      // L'authentification email/mot de passe reste disponible même si GIS échoue à s'initialiser.
    }
  }

  @override
  void dispose() {
    _googleAuthSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [
                    Color.alphaBlend(
                      theme.colorScheme.primary.withValues(alpha: 0.35),
                      AppTheme.darkBackground,
                    ),
                    AppTheme.darkBackground,
                  ]
                : [
                    theme.colorScheme.primary,
                    theme.colorScheme.primary.withValues(alpha: 0.6),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Column(
                children: [
                  // Logo et Titre
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Image.asset('assets/icon/logoBDA_4_complet.png', height: 80),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Boutique BDA',
                    style: GoogleFonts.poppins(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 40),
                  
                  // Formulaire
                  Card(
                    elevation: 20,
                    shadowColor: Colors.black.withValues(alpha: 0.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: AutofillGroup(
                       child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Connexion',
                            style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 32),
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.username, AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                          ),
                          const SizedBox(height: 20),
                          TextField(
                            controller: _passwordController,
                            autofillHints: const [AutofillHints.password],
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _handleLogin(),
                            decoration: const InputDecoration(
                              labelText: 'Mot de passe',
                              prefixIcon: Icon(Icons.lock_outline_rounded),
                            ),
                            obscureText: true,
                          ),
                          const SizedBox(height: 40),
                          if (_isLoading)
                            const CircularProgressIndicator()
                          else
                            Column(
                              children: [
                                ElevatedButton(
                                  onPressed: _handleLogin,
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(double.infinity, 60),
                                    elevation: 0,
                                  ),
                                  child: const Text('SE CONNECTER'),
                                ),
                                if (_googleReady) ...[
                                  const SizedBox(height: 20),
                                  Row(
                                    children: [
                                      const Expanded(child: Divider()),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Text(
                                          'ou',
                                          style: TextStyle(
                                            color: context.textMuted,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      const Expanded(child: Divider()),
                                    ],
                                  ),
                                  const SizedBox(height: 20),
                                  GoogleSignInButton(
                                    onPressed: _handleMobileGoogleLogin,
                                    isDark: isDark,
                                  ),
                                ],
                                const SizedBox(height: 16),
                                TextButton(
                                  onPressed: _handleForgotPassword,
                                  child: const Text('Mot de passe oublié ?'),
                                ),
                              ],
                            ),
                        ],
                       ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      showCustomSnackBar(context, message: 'Veuillez saisir votre email', backgroundColor: Colors.orange, icon: Icons.warning_amber);
      return;
    }

    try {
      await context.read<AuthService>().sendPasswordResetEmail(email);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: const Text('Email envoyé'),
          content: Text('Un lien de réinitialisation a été envoyé à $email. Vérifiez vos courriers indésirables.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showCustomSnackBar(context, message: 'Erreur : $e', backgroundColor: Colors.red, icon: Icons.error_outline);
    }
  }

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    if (email.isEmpty || password.isEmpty) return;

    setState(() => _isLoading = true);
    try {
      await context.read<AuthService>().signInWithEmail(email, password);
      if (mounted) {
        TextInput.finishAutofillContext();
        context.read<AdminProvider>().setAdmin(false);
      }
    } catch (e) {
      if (!mounted) return;
      showCustomSnackBar(
        context, 
        message: 'Échec de connexion : $e', 
        backgroundColor: Colors.redAccent,
        icon: Icons.lock_person_outlined,
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleMobileGoogleLogin() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      final signedIn = await context.read<AuthService>().signInWithGoogle();
      if (signedIn && mounted) {
        context.read<AdminProvider>().setAdmin(false);
      }
    } catch (e) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        message: 'Échec de connexion Google : $e',
        backgroundColor: Colors.redAccent,
        icon: Icons.lock_person_outlined,
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleGoogleAccount(GoogleSignInAccount account) async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      await context.read<AuthService>().signInWithGoogleAccount(account);
      if (mounted) {
        context.read<AdminProvider>().setAdmin(false);
      }
    } catch (e) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        message: 'Échec de connexion Google : $e',
        backgroundColor: Colors.redAccent,
        icon: Icons.lock_person_outlined,
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}
