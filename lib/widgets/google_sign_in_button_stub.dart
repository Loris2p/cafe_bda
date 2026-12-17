import 'package:material_ui/material_ui.dart';

/// Bouton Google Sign-In pour les plateformes mobiles (Android / iOS).
Widget buildGoogleSignInButton({
  required VoidCallback onPressed,
  required bool isDark,
}) {
  return OutlinedButton.icon(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(double.infinity, 54),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      side: BorderSide(
        color: isDark ? Colors.white24 : Colors.black26,
      ),
    ),
    icon: const Icon(Icons.account_circle_outlined, size: 22),
    label: const Text('Continuer avec Google'),
  );
}
