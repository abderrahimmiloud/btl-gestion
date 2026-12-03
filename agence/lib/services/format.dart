import 'package:intl/intl.dart';

num toNum(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v;
  return num.tryParse(v.toString()) ?? 0;
}

/// 50.0 -> "50", 12.5 -> "12.5"
String numText(dynamic v) {
  final n = toNum(v);
  return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
}

/// 12500 -> "12 500 DA"
String money(dynamic v, {bool unit = true}) {
  final n = toNum(v).round();
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}$b${unit ? ' DA' : ''}';
}

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  return DateTime.tryParse(v.toString());
}

String fmtDateTime(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return DateFormat('EEE dd/MM/yyyy · HH:mm', 'fr_FR').format(d.toLocal());
}

String fmtDate(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return DateFormat('dd/MM/yyyy').format(d.toLocal());
}

String fmtDateLong(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '—';
  return DateFormat('EEEE d MMMM yyyy', 'fr_FR').format(d);
}

String isoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

String currentPeriod() => DateFormat('yyyy-MM').format(DateTime.now());

/// "2026-12" -> "Décembre 2026"
String monthLabel(String? period) {
  if (period == null || period.isEmpty) return '—';
  final d = DateTime.tryParse('$period-01');
  if (d == null) return period;
  final s = DateFormat('MMMM yyyy', 'fr_FR').format(d);
  return s[0].toUpperCase() + s.substring(1);
}

/// "14:00:00" -> "14:00"
String fmtTime(dynamic v) {
  if (v == null) return '';
  final s = v.toString();
  return s.length >= 5 ? s.substring(0, 5) : s;
}

const weekdayLabels = {
  1: 'Lundi',
  2: 'Mardi',
  3: 'Mercredi',
  4: 'Jeudi',
  5: 'Vendredi',
  6: 'Samedi',
  7: 'Dimanche',
};

const methodLabels = {
  'cash': 'Espèces',
  'ccp': 'CCP',
  'baridimob': 'BaridiMob',
  'virement': 'Virement',
  'autre': 'Autre',
};

const kindLabels = {
  'etudes': 'Études',
  'immigration': 'Immigration',
  'visa': 'Visa',
  'autre': 'Autre',
};

const paymentModeLabels = {
  'installments': 'Prix total en tranches',
  'stages': 'Paiement par étape',
};

const dossierStatusLabels = {
  'open': 'Ouvert',
  'in_progress': 'En cours',
  'accepted': 'Admis',
  'visa_ok': 'Visa obtenu',
  'refused': 'Refusé',
  'cancelled': 'Annulé',
  'done': 'Terminé',
};

const appointmentKindLabels = {
  'rdv_visa': 'Rendez-vous visa',
  'depot': 'Dépôt de dossier',
  'entretien': 'Entretien',
  'test': 'Test de langue',
  'deadline': 'Date limite',
  'autre': 'Autre',
};

const leadSourceLabels = {
  'instagram': 'Instagram',
  'tiktok': 'TikTok',
  'facebook': 'Facebook',
  'whatsapp': 'WhatsApp',
  'telephone': 'Téléphone',
  'visite': 'Visite',
  'site': 'Site web',
  'autre': 'Autre',
};

const leadStatusLabels = {
  'new': 'Nouveau',
  'contacted': 'Contacté',
  'meeting': 'Rendez-vous',
  'client': 'Client',
  'lost': 'Perdu',
};

const countries = [
  'Canada', 'France', 'Italie', 'Pologne', 'Belgique', 'Hongrie',
  'Royaume-Uni', 'États-Unis', 'Allemagne', 'Espagne', 'Turquie', 'Autre',
];

String initials(String? name) {
  final parts = (name ?? '').trim().split(RegExp(r'\s+'));
  final letters = parts.where((p) => p.isNotEmpty).take(2).map((p) => p[0]);
  final s = letters.join().toUpperCase();
  return s.isEmpty ? '?' : s;
}

/// Montant en lettres (pour les reçus) : 12500 -> "douze mille cinq cents"
String numberToFrench(int n) {
  if (n == 0) return 'zéro';
  if (n < 0) return 'moins ${numberToFrench(-n)}';
  const units = [
    '', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit',
    'neuf', 'dix', 'onze', 'douze', 'treize', 'quatorze', 'quinze', 'seize',
  ];
  const tens = [
    '', '', 'vingt', 'trente', 'quarante', 'cinquante', 'soixante',
  ];

  String below100(int x) {
    if (x <= 16) return units[x];
    if (x < 20) return 'dix-${units[x - 10]}';
    if (x < 70) {
      final t = x ~/ 10, u = x % 10;
      if (u == 0) return tens[t];
      if (u == 1) return '${tens[t]} et un';
      return '${tens[t]}-${units[u]}';
    }
    if (x < 80) {
      if (x == 71) return 'soixante et onze';
      return 'soixante-${below100(x - 60)}';
    }
    if (x == 80) return 'quatre-vingts';
    return 'quatre-vingt-${below100(x - 80)}';
  }

  String below1000(int x) {
    final h = x ~/ 100, r = x % 100;
    var s = '';
    if (h == 1) {
      s = 'cent';
    } else if (h > 1) {
      s = '${units[h]} cent${r == 0 ? 's' : ''}';
    }
    if (r > 0) s = s.isEmpty ? below100(r) : '$s ${below100(r)}';
    return s;
  }

  String beforeMultiplier(int x) {
    // « deux cent mille », « quatre-vingt mille » : pas de « s » devant mille
    var s = below1000(x);
    if (s.endsWith('cents')) s = s.substring(0, s.length - 1);
    if (s.endsWith('vingts')) s = s.substring(0, s.length - 1);
    return s;
  }

  final parts = <String>[];
  final millions = n ~/ 1000000;
  final thousands = (n % 1000000) ~/ 1000;
  final rest = n % 1000;
  if (millions > 0) {
    parts.add(millions == 1 ? 'un million' : '${below1000(millions)} millions');
  }
  if (thousands > 0) {
    parts.add(thousands == 1 ? 'mille' : '${beforeMultiplier(thousands)} mille');
  }
  if (rest > 0) parts.add(below1000(rest));
  return parts.join(' ');
}
