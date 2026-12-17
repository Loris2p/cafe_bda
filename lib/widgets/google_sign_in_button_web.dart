import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:material_ui/material_ui.dart';

/// Bouton officiel Google Identity Services (GIS) pour le Web.
Widget buildGoogleSignInButton({
  required VoidCallback onPressed,
  required bool isDark,
}) {
  return Center(
    child: web.renderButton(
      configuration: web.GSIButtonConfiguration(
        theme: isDark
            ? web.GSIButtonTheme.filledBlack
            : web.GSIButtonTheme.outline,
        shape: web.GSIButtonShape.pill,
        size: web.GSIButtonSize.large,
        text: web.GSIButtonText.continueWith,
      ),
    ),
  );
}
