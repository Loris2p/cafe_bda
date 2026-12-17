import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/payment_method.dart';
import '../services/firebase_service.dart';
import '../core/app_theme.dart';

class PaymentInfoScreen extends StatelessWidget {
  const PaymentInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final firebaseService = context.read<FirebaseService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Paiements')),
      body: StreamBuilder<List<PaymentMethod>>(
        stream: firebaseService.getPaymentMethods(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          
          final methods = snapshot.data?.where((m) => m.isActive).toList() ?? [];

          if (methods.isEmpty) {
            return const Center(child: Text('Aucun moyen de paiement configuré.'));
          }

          return DefaultTabController(
            length: methods.length,
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  decoration: BoxDecoration(color: context.surfaceVariantColor, borderRadius: BorderRadius.circular(16)),
                  child: TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.center,
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    indicator: BoxDecoration(
                      color: context.surfaceColor,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: context.isDark ? 0.2 : 0.05), blurRadius: 5)],
                    ),
                    labelColor: Theme.of(context).primaryColor,
                    unselectedLabelColor: context.textMuted,
                    labelStyle: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                    tabs: methods.map((m) => Tab(text: m.label)).toList(),
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: methods.map((m) => _ModernPaymentDetail(
                      phone: m.phone,
                      link: m.link,
                    )).toList(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ModernPaymentDetail extends StatelessWidget {
  final String phone;
  final String link;

  const _ModernPaymentDetail({required this.phone, required this.link});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          if (link.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: context.surfaceColor,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: context.borderColor),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: context.isDark ? 0.2 : 0.05), blurRadius: 20, offset: const Offset(0, 10))],
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: QrImageView(
                      data: link,
                      version: QrVersions.auto,
                      size: 200.0,
                      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: Colors.black87),
                      dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: Colors.black87),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => launchUrl(Uri.parse(link)),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('OUVRIR LYDIA'),
                    style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50), elevation: 0),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 48),
          ],
          
          Text('Transfert direct', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(
              color: context.surfaceColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: context.borderColor),
            ),
            child: Row(
              children: [
                Icon(Icons.phone_android, color: Theme.of(context).primaryColor),
                const SizedBox(width: 16),
                Expanded(child: Text(phone, style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold))),
                IconButton(
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: phone));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Numéro copié !')));
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
