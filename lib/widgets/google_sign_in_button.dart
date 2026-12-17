import 'package:material_ui/material_ui.dart';

import 'google_sign_in_button_stub.dart'
    if (dart.library.js_interop) 'google_sign_in_button_web.dart';

/// Bouton de connexion Google adapté à la plateforme (GIS sur Web, Material sur Mobile).
class GoogleSignInButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool isDark;

  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return buildGoogleSignInButton(
      onPressed: onPressed,
      isDark: isDark,
    );
  }
}
