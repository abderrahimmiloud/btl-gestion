import 'package:flutter/material.dart';

import '../config.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'appointments_screen.dart';
import 'leads_screen.dart';
import 'services_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final email = db.auth.currentUser?.email ?? '';
    Widget tile(IconData icon, String title, String sub, Widget page) =>
        Container(
          margin: const EdgeInsets.only(bottom: 1),
          child: ListTile(
            tileColor: Colors.white,
            leading: Icon(icon, color: AppColors.navy),
            title: Text(title),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                Navigator.push(context, pageRoute(builder: (_) => page)),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Plus')),
      body: ListView(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Image.asset('assets/images/logo.png', width: 90),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(AppConfig.agencyName,
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                              color: AppColors.navy)),
                      Text(email, style: const TextStyle(color: AppColors.grey)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          tile(Icons.event, 'Rendez-vous', 'Visa, dépôts, entretiens, dates limites',
              const AppointmentsScreen()),
          tile(Icons.person_search, 'Prospects',
              'Instagram, TikTok, WhatsApp… à suivre', const LeadsScreen()),
          tile(Icons.inventory_2_outlined, 'Prestations',
              'Étapes, documents et prix de chaque service', const ServicesScreen()),
          const SizedBox(height: 8),
          ListTile(
            tileColor: Colors.white,
            leading: Icon(Icons.logout, color: Colors.red.shade700),
            title: const Text('Se déconnecter'),
            onTap: () async {
              if (await confirmDialog(context, 'Se déconnecter ?',
                  action: 'Se déconnecter')) {
                await db.auth.signOut();
              }
            },
          ),
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Born To Leave — Gestion 1.0',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.grey)),
          ),
        ],
      ),
    );
  }
}
