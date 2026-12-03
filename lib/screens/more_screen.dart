import 'package:flutter/material.dart';

import '../config.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'courses_screen.dart';
import 'leads_screen.dart';
import 'rooms_screen.dart';
import 'teachers_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  void _push(BuildContext context, Widget page) =>
      Navigator.push(context, pageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final email = db.auth.currentUser?.email ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Plus')),
      body: ListView(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ClipOval(
                    child: Image.asset('assets/images/logo.png',
                        width: 56, height: 56)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(AppConfig.schoolName,
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                              color: BtlColors.navy)),
                      Text(email, style: const TextStyle(color: BtlColors.grey)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _tile(context, Icons.person_search, 'Prospects',
              'Demandes d\'information à suivre', const LeadsScreen()),
          _tile(context, Icons.co_present, 'Enseignants',
              'Pourcentages, gains et versements', const TeachersScreen()),
          _tile(context, Icons.menu_book, 'Formations',
              'Cours, tarifs et modes de paiement', const CoursesScreen()),
          _tile(context, Icons.meeting_room, 'Salles',
              'Salles de classe', const RoomsScreen()),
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
            child: Text('BTL Gestion 1.0 — Born To Learn',
                textAlign: TextAlign.center,
                style: TextStyle(color: BtlColors.grey)),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, IconData icon, String title, String sub,
      Widget page) {
    return Container(
      margin: const EdgeInsets.only(bottom: 1),
      child: ListTile(
        tileColor: Colors.white,
        leading: Icon(icon, color: BtlColors.navy),
        title: Text(title),
        subtitle: Text(sub),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, page),
      ),
    );
  }
}
