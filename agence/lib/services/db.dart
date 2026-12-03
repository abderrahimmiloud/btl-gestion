import 'package:supabase_flutter/supabase_flutter.dart';

/// Une ligne de la base de données.
typedef Rec = Map<String, dynamic>;

SupabaseClient get db => Supabase.instance.client;

/// Remplace les textes vides par null avant l'envoi.
Rec clean(Rec data) => data.map(
    (k, v) => MapEntry(k, v is String && v.trim().isEmpty ? null : v));

/// Crée (id == null) ou modifie une ligne, et renvoie la ligne enregistrée.
Future<Rec> saveRow(String table, Rec data, {String? id}) async {
  final d = clean(data);
  if (id == null) {
    return await db.from(table).insert(d).select().single();
  }
  return await db.from(table).update(d).eq('id', id).select().single();
}

Future<void> deleteRow(String table, String id) async {
  await db.from(table).delete().eq('id', id);
}

/// Lit une valeur imbriquée : dig(row, 'groups.courses.name').
dynamic dig(dynamic m, String path) {
  dynamic cur = m;
  for (final k in path.split('.')) {
    if (cur is Map) {
      cur = cur[k];
    } else {
      return null;
    }
  }
  return cur;
}

/// Nombre renvoyé par un embed « table(count) ».
int embeddedCount(dynamic v) {
  if (v is List && v.isNotEmpty && v.first is Map) {
    final c = (v.first as Map)['count'];
    if (c is num) return c.toInt();
  }
  return 0;
}

/// Nettoie un texte de recherche pour un filtre « or » de PostgREST.
String searchTerm(String s) =>
    s.trim().replaceAll(RegExp(r'[,()%*.:"\\]'), ' ').replaceAll(RegExp(r'\s+'), ' ');

/// Message d'erreur lisible en français.
String errorText(Object e) {
  if (e is PostgrestException) {
    switch (e.code) {
      case '23503':
        return 'Impossible : cet élément est lié à d\'autres données '
            '(paiements, inscriptions, groupes…).';
      case '23505':
        return 'Cet élément existe déjà.';
      case '23514':
        return 'Une valeur saisie n\'est pas valide.';
      case '42501':
        return 'Accès refusé : ${e.message}';
    }
    return '${e.message}${e.code == null ? '' : ' (${e.code})'}';
  }
  if (e is AuthException) {
    if (e.message.toLowerCase().contains('invalid login')) {
      return 'E-mail ou mot de passe incorrect.';
    }
    return e.message;
  }
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('Failed host lookup')) {
    return 'Pas de connexion Internet.';
  }
  return s;
}
