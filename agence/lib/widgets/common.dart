import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/db.dart';
import '../services/format.dart';
import '../theme.dart';

// ---------------------------------------------------------------------------
//  États de chargement
// ---------------------------------------------------------------------------

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

class ErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const ErrorView({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: AppColors.grey),
            const SizedBox(height: 12),
            Text(errorText(error), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyView({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Icon(icon, size: 48, color: AppColors.grey.withValues(alpha: 0.6)),
          const SizedBox(height: 12),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.grey)),
        ],
      ),
    );
  }
}

/// FutureBuilder avec chargement, erreur et bouton « Réessayer ».
class AsyncBody<T> extends StatelessWidget {
  final Future<T> future;
  final Widget Function(T data) builder;
  final VoidCallback onRetry;

  /// Pour un écran complet : affiche une barre de titre pendant le chargement.
  final bool fullScreen;
  const AsyncBody(
      {super.key,
      required this.future,
      required this.builder,
      required this.onRetry,
      this.fullScreen = false});

  Widget _wrap(Widget child) =>
      fullScreen ? Scaffold(appBar: AppBar(), body: child) : child;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _wrap(const LoadingView());
        }
        if (snap.hasError) {
          return _wrap(ErrorView(error: snap.error!, onRetry: onRetry));
        }
        return builder(snap.data as T);
      },
    );
  }
}

// ---------------------------------------------------------------------------
//  Écrans sur ordinateur : centrés, largeur limitée
// ---------------------------------------------------------------------------

/// Largeur maximale d'un écran ouvert (fiche, formulaire) sur ordinateur.
const double kPageMaxWidth = 920;

/// Comme MaterialPageRoute, mais centre l'écran sur les grandes fenêtres.
Route<T> pageRoute<T>({required WidgetBuilder builder}) =>
    MaterialPageRoute<T>(builder: (ctx) => DesktopFrame(child: builder(ctx)));

class DesktopFrame extends StatelessWidget {
  final Widget child;
  const DesktopFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth <= kPageMaxWidth + 80) return child;
      return ColoredBox(
        color: const Color(0xFFE6E4F0),
        child: Center(
          child: Container(
            width: kPageMaxWidth,
            decoration: BoxDecoration(boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 24),
            ]),
            child: child,
          ),
        ),
      );
    });
  }
}

// ---------------------------------------------------------------------------
//  Messages et confirmations
// ---------------------------------------------------------------------------

void toast(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? Colors.red.shade700 : null,
    ));
}

Future<bool> confirmDialog(BuildContext context, String message,
    {String action = 'Supprimer', bool danger = true}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler')),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

// ---------------------------------------------------------------------------
//  Petits éléments d'affichage
// ---------------------------------------------------------------------------

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  const StatusChip(this.label, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

Color statusColor(String? status) {
  switch (status) {
    case 'accepted':
    case 'visa_ok':
    case 'done':
    case 'client':
    case 'active':
      return AppColors.green;
    case 'open':
    case 'new':
      return AppColors.orange;
    case 'in_progress':
    case 'contacted':
    case 'meeting':
      return Colors.blue.shade700;
    case 'refused':
    case 'cancelled':
    case 'lost':
      return Colors.red.shade700;
    default:
      return AppColors.grey;
  }
}

class Avatar extends StatelessWidget {
  final String? name;
  final Color color;
  const Avatar(this.name, {super.key, this.color = AppColors.navy});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      backgroundColor: color.withValues(alpha: 0.12),
      foregroundColor: color,
      child: Text(initials(name),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
    );
  }
}

/// Carte avec un titre et un bouton d'action optionnel.
class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? action;
  const SectionCard(
      {super.key, required this.title, required this.child, this.action});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.navy)),
                ),
                if (action != null) action!,
              ],
            ),
            const SizedBox(height: 6),
            child,
          ],
        ),
      ),
    );
  }
}

class InfoLine extends StatelessWidget {
  final String label;
  final String? value;
  const InfoLine(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    if (value == null || value!.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: const TextStyle(color: AppColors.grey)),
          ),
          Expanded(child: Text(value!)),
        ],
      ),
    );
  }
}

/// Trois chiffres côte à côte : dû / payé / reste.
class MoneySummary extends StatelessWidget {
  final dynamic due;
  final dynamic paid;
  final dynamic balance;
  const MoneySummary(
      {super.key, required this.due, required this.paid, required this.balance});

  @override
  Widget build(BuildContext context) {
    final b = toNum(balance);
    return Row(
      children: [
        _cell('Dû', money(due), AppColors.navy),
        _cell('Payé', money(paid), AppColors.green),
        _cell('Reste', money(balance),
            b > 0 ? Colors.red.shade700 : AppColors.green),
      ],
    );
  }

  Widget _cell(String label, String value, Color color) => Expanded(
        child: Column(
          children: [
            Text(label,
                style: const TextStyle(color: AppColors.grey, fontSize: 12)),
            const SizedBox(height: 2),
            FittedBox(
              child: Text(value,
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.bold, fontSize: 15)),
            ),
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
//  Champs de formulaire
// ---------------------------------------------------------------------------

/// Contrôleurs de texte d'un formulaire, initialisés depuis une ligne.
class FormCtl {
  final Map<String, TextEditingController> _c = {};

  FormCtl(Rec? init, List<String> keys) {
    for (final k in keys) {
      _c[k] = TextEditingController(text: _str(init?[k]));
    }
  }

  static String _str(dynamic v) {
    if (v == null) return '';
    if (v is num) {
      return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    }
    return v.toString();
  }

  TextEditingController operator [](String k) => _c[k]!;

  String? text(String k) {
    final t = _c[k]!.text.trim();
    return t.isEmpty ? null : t;
  }

  num? number(String k) {
    final t = text(k);
    if (t == null) return null;
    return num.tryParse(t.replaceAll(' ', '').replaceAll(',', '.'));
  }

  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
  }
}

String? requiredValidator(String? v) =>
    (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null;

String? numberValidator(String? v, {bool required = false}) {
  if (v == null || v.trim().isEmpty) {
    return required ? 'Champ obligatoire' : null;
  }
  final n = num.tryParse(v.trim().replaceAll(' ', '').replaceAll(',', '.'));
  if (n == null) return 'Nombre invalide';
  if (n < 0) return 'Doit être positif';
  return null;
}

class TextInput extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool required;
  final bool number;
  final TextInputType? keyboard;
  final int maxLines;
  final String? suffix;
  final IconData? icon;

  const TextInput(this.controller, this.label,
      {super.key,
      this.required = false,
      this.number = false,
      this.keyboard,
      this.maxLines = 1,
      this.suffix,
      this.icon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : keyboard,
        maxLines: maxLines,
        textCapitalization: number || keyboard != null
            ? TextCapitalization.none
            : TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          suffixText: suffix,
          prefixIcon: icon == null ? null : Icon(icon, size: 20),
        ),
        validator: number
            ? (v) => numberValidator(v, required: required)
            : (required ? requiredValidator : null),
      ),
    );
  }
}

class SelectInput<T> extends StatelessWidget {
  final String label;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T?> onChanged;
  final bool required;
  final bool allowEmpty;

  const SelectInput(
      {super.key,
      required this.label,
      required this.value,
      required this.items,
      required this.onChanged,
      this.required = false,
      this.allowEmpty = false});

  @override
  Widget build(BuildContext context) {
    final current = items.containsKey(value) ? value : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<T>(
        // ignore: deprecated_member_use
        value: current,
        isExpanded: true,
        decoration: InputDecoration(labelText: required ? '$label *' : label),
        items: [
          if (allowEmpty)
            DropdownMenuItem<T>(value: null, child: const Text('—')),
          ...items.entries.map((e) => DropdownMenuItem<T>(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis))),
        ],
        onChanged: onChanged,
        validator: required
            ? (v) => v == null ? 'Champ obligatoire' : null
            : null,
      ),
    );
  }
}

Future<String?> pickDate(BuildContext context, String? current) async {
  final init = parseDate(current) ?? DateTime.now();
  final d = await showDatePicker(
    context: context,
    initialDate: init,
    firstDate: DateTime(2015),
    lastDate: DateTime(2100),
  );
  return d == null ? null : isoDate(d);
}

class DateInput extends StatelessWidget {
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool clearable;

  const DateInput(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged,
      this.clearable = true});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () async {
          final v = await pickDate(context, value);
          if (v != null) onChanged(v);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: value != null && clearable
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 20),
                    onPressed: () => onChanged(null))
                : const Icon(Icons.calendar_today, size: 18),
          ),
          child: Text(value == null ? '—' : fmtDate(value)),
        ),
      ),
    );
  }
}

/// Bouton « Enregistrer » collé en bas des formulaires.
class SaveBar extends StatelessWidget {
  final bool saving;
  final VoidCallback onPressed;
  final String label;
  const SaveBar(
      {super.key,
      required this.saving,
      required this.onPressed,
      this.label = 'Enregistrer'});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: saving ? null : onPressed,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          icon: saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.check),
          label: Text(label),
        ),
      ),
    );
  }
}

/// Champ de recherche pour les listes.
class SearchBox extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  const SearchBox(
      {super.key,
      required this.controller,
      required this.hint,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  }),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(30),
              borderSide: BorderSide.none),
        ),
      ),
    );
  }
}

/// Rangée de filtres (chips) défilante.
class FilterBar<T> extends StatelessWidget {
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;
  const FilterBar(
      {super.key,
      required this.options,
      required this.selected,
      required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final e in options.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(e.value),
                selected: e.key == selected,
                onSelected: (_) => onSelected(e.key),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
//  Appel et WhatsApp
// ---------------------------------------------------------------------------

Future<void> callPhone(BuildContext context, String? phone) async {
  if (phone == null || phone.trim().isEmpty) return;
  final ok = await launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')));
  if (!ok && context.mounted) toast(context, 'Impossible d\'appeler ce numéro');
}

Future<void> openWhatsApp(BuildContext context, String? phone) async {
  if (phone == null || phone.trim().isEmpty) return;
  var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('0')) digits = '213${digits.substring(1)}';
  final ok = await launchUrl(Uri.parse('https://wa.me/$digits'),
      mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) toast(context, 'WhatsApp n\'a pas pu s\'ouvrir');
}

class PhoneActions extends StatelessWidget {
  final String? phone;
  const PhoneActions(this.phone, {super.key});

  @override
  Widget build(BuildContext context) {
    if (phone == null || phone!.trim().isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Appeler',
          icon: const Icon(Icons.call, color: AppColors.navy),
          onPressed: () => callPhone(context, phone),
        ),
        IconButton(
          tooltip: 'WhatsApp',
          icon: const Icon(Icons.chat, color: AppColors.green),
          onPressed: () => openWhatsApp(context, phone),
        ),
      ],
    );
  }
}
