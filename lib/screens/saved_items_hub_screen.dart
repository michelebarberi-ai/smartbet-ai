import 'package:flutter/material.dart';
import 'personal_coupons_screen.dart';
import 'review_coupon_screen.dart';
import 'saved_screen.dart';

/// One entry point without migrating, clearing or merging existing stores.
class SavedItemsHubScreen extends StatelessWidget {
  const SavedItemsHubScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Le mie schedine')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Schedine personali, revisione e pronostici conservati '
            'in un unico punto. I dati già salvati restano disponibili.'),
        const SizedBox(height: 12),
        _entry(context,
          title: 'Schedine personali',
          subtitle: 'Crea, rinomina e verifica le tue selezioni',
          icon: Icons.confirmation_number_outlined,
          destination: const PersonalCouponsScreen(),
        ),
        _entry(context,
          title: 'Revisione schedina',
          subtitle: 'Controlla una schedina prima di salvarla',
          icon: Icons.fact_check_outlined,
          destination: const ReviewCouponScreen(),
        ),
        _entry(context,
          title: 'Pronostici salvati',
          subtitle: 'Consulta le analisi conservate',
          icon: Icons.bookmark_border,
          destination: const SavedScreen(),
        ),
      ],
    ),
  );

  Widget _entry(BuildContext context, {
    required String title, required String subtitle,
    required IconData icon, required Widget destination,
  }) => Card(
    child: ListTile(
      leading: Icon(icon, color: const Color(0xFF00C853)),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => destination),
      ),
    ),
  );
}
