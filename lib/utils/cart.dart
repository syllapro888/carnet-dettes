import 'format.dart';

/// Une ligne du panier : article × quantité au prix unitaire.
class CartItem {
  String name;
  double price;
  double qty;

  CartItem({required this.name, required this.price, this.qty = 1});

  double get total => price * qty;

  /// "Ampoule : 3 000 × 2 = 6 000"
  String get line =>
      '$name : ${moneyShort(price)} × ${qtyLabel(qty)} = ${moneyShort(total)}';
}

/// Quantité sans décimales inutiles : 2 → "2", 1.5 → "1,5".
String qtyLabel(double q) {
  if (q == q.roundToDouble()) return q.toInt().toString();
  return q.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll('.', ',');
}

/// Quantité saisie : "2", "1,5", "0.5".
double? parseQty(String input) {
  final s = input.trim().replaceAll(',', '.');
  if (s.isEmpty) return null;
  final v = double.tryParse(s);
  return (v == null || v <= 0) ? null : v;
}

double cartTotal(List<CartItem> items) =>
    items.fold(0, (sum, i) => sum + i.total);

/// Texte enregistré dans la note de l'achat : une ligne par article,
/// puis la note libre éventuelle.
String? cartNote(List<CartItem> items, String extra) {
  final parts = [
    for (final i in items) i.line,
    if (extra.trim().isNotEmpty) extra.trim(),
  ];
  return parts.isEmpty ? null : parts.join('\n');
}

const _num = r'[0-9][0-9\s  .,]*';
final _lineRe = RegExp('^(.+?) : ($_num) × ([0-9]+(?:[.,][0-9]+)?) = ($_num)\$');

/// Relit une note pour retrouver le panier (modification d'un achat).
/// Les lignes qui ne sont pas des articles restent dans la note libre.
({List<CartItem> items, String extra}) parseCartNote(String? note) {
  final items = <CartItem>[];
  final extra = <String>[];
  for (final raw in (note ?? '').split('\n')) {
    final l = raw.trim();
    if (l.isEmpty) continue;
    final m = _lineRe.firstMatch(l);
    final price = m == null ? null : parseAmount(m.group(2)!);
    final qty = m == null ? null : parseQty(m.group(3)!);
    if (m != null && price != null && qty != null) {
      items.add(CartItem(name: m.group(1)!.trim(), price: price, qty: qty));
    } else {
      extra.add(l);
    }
  }
  return (items: items, extra: extra.join('\n'));
}

final _quickRe = RegExp(
    r'^(.*?)\s*([0-9][0-9\s  .,]*)\s*(?:[x×*]\s*([0-9]+(?:[.,][0-9]+)?))?$',
    caseSensitive: false);

/// Saisie rapide dans le champ article : "ampoule 3000 x 2", "riz 500",
/// "pain 250*4". Renvoie null si aucun prix n'est trouvé.
CartItem? parseQuickEntry(String input) {
  final s = input.trim();
  final m = _quickRe.firstMatch(s);
  if (m == null) return null;
  final name = m.group(1)!.trim();
  final price = parseAmount(m.group(2)!);
  if (name.isEmpty || price == null || price <= 0) return null;
  final qty = m.group(3) == null ? 1.0 : parseQty(m.group(3)!);
  if (qty == null) return null;
  return CartItem(name: capitalize(name), price: price, qty: qty);
}

String capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
