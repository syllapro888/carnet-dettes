import 'package:flutter/material.dart';

import '../data/db.dart';
import '../theme.dart';
import '../utils/cart.dart';
import '../utils/format.dart';

/// Ouvre la feuille de saisie d'un achat ou d'un paiement.
Future<Tx?> showTxSheet(
  BuildContext context, {
  required int clientId,
  required TxType type,
  required double balance,
  Tx? existing,
}) {
  return showModalBottomSheet<Tx>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TxSheet(
      clientId: clientId,
      type: existing?.type ?? type,
      balance: balance,
      existing: existing,
    ),
  );
}

class _TxSheet extends StatefulWidget {
  final int clientId;
  final TxType type;
  final double balance;
  final Tx? existing;

  const _TxSheet({
    required this.clientId,
    required this.type,
    required this.balance,
    this.existing,
  });

  @override
  State<_TxSheet> createState() => _TxSheetState();
}

class _TxSheetState extends State<_TxSheet> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late DateTime _date;
  String? _error;

  // Panier (achats uniquement)
  final _cart = <CartItem>[];
  final _itemName = TextEditingController();
  final _itemPrice = TextEditingController();
  final _itemQty = TextEditingController(text: '1');
  final _nameFocus = FocusNode();
  List<Article> _articles = [];
  String? _itemError;

  bool get _isPurchase => widget.type == TxType.achat;
  Color get _color => _isPurchase ? AppColors.debt : AppColors.paid;

  static const _quick = [500, 1000, 2000, 5000, 10000];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(text: e == null ? '' : moneyShort(e.amount));
    var note = e?.note ?? '';
    if (_isPurchase) {
      // Modification : on retrouve le panier enregistré dans la note
      final parsed = parseCartNote(note);
      if (parsed.items.isNotEmpty &&
          (cartTotal(parsed.items) - e!.amount).abs() < 1) {
        _cart.addAll(parsed.items);
        note = parsed.extra;
      }
      _loadArticles();
    }
    _note = TextEditingController(text: note);
    _date = e?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _itemName.dispose();
    _itemPrice.dispose();
    _itemQty.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _setAmount(double v) {
    final text = moneyShort(v);
    _amount.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() => _error = null);
  }

  void _addQuick(int v) => _setAmount((parseAmount(_amount.text) ?? 0) + v);

  // ---------- Panier ----------

  Future<void> _loadArticles() async {
    try {
      final a = await AppDb.instance.articles();
      if (mounted) setState(() => _articles = a);
    } catch (_) {}
  }

  void _cartChanged() {
    if (_cart.isEmpty) {
      _amount.clear();
      setState(() => _error = null);
    } else {
      _setAmount(cartTotal(_cart));
    }
  }

  /// Ajoute l'article (ou augmente sa quantité s'il est déjà dans le panier).
  void _addToCart(CartItem item) {
    final i = _cart.indexWhere((c) =>
        c.name.toLowerCase() == item.name.toLowerCase() && c.price == item.price);
    if (i >= 0) {
      _cart[i].qty += item.qty;
    } else {
      _cart.add(item);
    }
    _cartChanged();
  }

  void _addFromFields() {
    var name = _itemName.text.trim();
    var price = parseAmount(_itemPrice.text);
    var qty = parseQty(_itemQty.text) ?? 1;

    // Saisie rapide dans le champ article : "ampoule 3000 x 2"
    if (price == null) {
      final quick = parseQuickEntry(name);
      if (quick != null) {
        name = quick.name;
        price = quick.price;
        qty = quick.qty;
      }
    }
    if (name.isEmpty) name = 'Article';
    if (price == null || price <= 0) {
      setState(() => _itemError = 'Prix ?');
      return;
    }
    _addToCart(CartItem(name: capitalize(name), price: price, qty: qty));
    _itemName.clear();
    _itemPrice.clear();
    _itemQty.text = '1';
    setState(() => _itemError = null);
    _nameFocus.requestFocus();
  }

  void _changeQty(CartItem item, double delta) {
    item.qty += delta;
    if (item.qty <= 0) _cart.remove(item);
    _cartChanged();
  }

  void _stepQty(double delta) {
    final q = (parseQty(_itemQty.text) ?? 1) + delta;
    if (q <= 0) return;
    setState(() => _itemQty.text = qtyLabel(q));
  }

  /// Article connu tapé en entier → son prix est proposé.
  void _onNameChanged(String v) {
    final known = _articles
        .where((a) => a.name.toLowerCase() == v.trim().toLowerCase())
        .firstOrNull;
    if (known != null && _itemPrice.text.isEmpty) {
      _itemPrice.text = moneyShort(known.price);
    }
    setState(() => _itemError = null);
  }

  Future<void> _forgetArticle(Article a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Retirer « ${a.name} » ?'),
        content: const Text("L'article ne sera plus proposé dans le panier."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Retirer')),
        ],
      ),
    );
    if (ok != true) return;
    await AppDb.instance.deleteArticle(a.name);
    setState(() => _articles.remove(a));
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    setState(() {
      _date = DateTime(d.year, d.month, d.day, t?.hour ?? _date.hour,
          t?.minute ?? _date.minute);
    });
  }

  Future<void> _save() async {
    // Un article tapé mais pas encore ajouté : on l'ajoute pour ne pas l'oublier
    if (_isPurchase &&
        (_itemPrice.text.trim().isNotEmpty ||
            parseQuickEntry(_itemName.text) != null)) {
      _addFromFields();
      if (_itemError != null) return;
    }
    final v = _cart.isNotEmpty ? cartTotal(_cart) : parseAmount(_amount.text);
    if (v == null || v <= 0) {
      setState(() => _error = 'Entrez un montant valide');
      return;
    }
    final extra = _note.text.trim();
    final note = _isPurchase ? cartNote(_cart, extra) : (extra.isEmpty ? null : extra);
    if (_cart.isNotEmpty) {
      try {
        await AppDb.instance.rememberArticles(
            _cart.map((c) => (name: c.name, price: c.price)));
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.pop(
      context,
      Tx(
        id: widget.existing?.id,
        clientId: widget.clientId,
        type: widget.type,
        amount: v,
        note: note,
        date: _date,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final title = _isPurchase
        ? (editing ? "Modifier l'achat" : 'Nouvel achat à crédit')
        : (editing ? 'Modifier le paiement' : 'Nouveau paiement');

    // Pour "Tout payer", on ignore le montant de la transaction modifiée
    var remaining = widget.balance;
    if (editing && !_isPurchase) remaining += widget.existing!.amount;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              CircleAvatar(
                backgroundColor: _color.withOpacity(0.14),
                child: Icon(
                  _isPurchase ? Icons.add_shopping_cart : Icons.payments_outlined,
                  color: _color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              ),
            ]),
            if (widget.balance >= 1)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 52),
                child: Text('Dette actuelle : ${money(widget.balance)}',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
            const SizedBox(height: 18),
            if (_isPurchase) ...[
              _buildCart(context),
              const SizedBox(height: 14),
            ],
            TextField(
              controller: _amount,
              readOnly: _cart.isNotEmpty,
              autofocus: !editing,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              style: TextStyle(
                  fontSize: 30, fontWeight: FontWeight.w800, color: _color),
              decoration: InputDecoration(
                hintText: '0',
                suffixText: kCurrency,
                errorText: _error,
                helperText: _cart.isNotEmpty ? 'Total du panier' : null,
                suffixIcon: _amount.text.isEmpty || _cart.isNotEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.backspace_outlined),
                        onPressed: () => setState(() => _amount.clear()),
                      ),
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            if (_cart.isEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in _quick)
                  ActionChip(
                    label: Text('+${moneyShort(q)}'),
                    onPressed: () => _addQuick(q),
                  ),
                if (!_isPurchase && remaining >= 1)
                  ActionChip(
                    avatar: const Icon(Icons.done_all, size: 18, color: AppColors.paid),
                    label: Text('Tout payer (${moneyShort(remaining)})'),
                    onPressed: () => _setAmount(remaining),
                  ),
              ],
            ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: _isPurchase && _cart.isEmpty
                    ? 'Articles (ex : 2 kg de riz, 1 L d’huile…)'
                    : 'Note (facultatif)',
                prefixIcon: Icon(
                    _isPurchase ? Icons.shopping_bag_outlined : Icons.notes),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(fullDate(_date)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _color,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: Text(
                  editing
                      ? 'Enregistrer'
                      : (_isPurchase ? 'Ajouter la dette' : 'Enregistrer le paiement'),
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Interface du panier ----------

  Widget _buildCart(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final q = _itemName.text.trim().toLowerCase();
    final suggestions = _articles
        .where((a) => q.isEmpty || a.name.toLowerCase().contains(q))
        .take(20)
        .toList();
    const dense = InputDecoration(
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.calculate_outlined, color: _color, size: 20),
            const SizedBox(width: 6),
            Text(
              _cart.isEmpty ? 'Panier' : 'Panier (${_cart.length})',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const Spacer(),
            if (_cart.isNotEmpty)
              TextButton.icon(
                onPressed: () {
                  _cart.clear();
                  _cartChanged();
                },
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Vider'),
              )
            else
              const SizedBox(height: 40),
          ]),

          // Articles déjà vendus : un appui = +1 dans le panier
          if (suggestions.isNotEmpty) ...[
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: suggestions.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final a = suggestions[i];
                  return GestureDetector(
                    onLongPress: () => _forgetArticle(a),
                    child: ActionChip(
                      label: Text('${a.name} · ${moneyShort(a.price)}'),
                      onPressed: () {
                        _addToCart(CartItem(name: a.name, price: a.price));
                        _itemName.clear();
                        _itemPrice.clear();
                      },
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Saisie : article, prix, quantité
          Row(children: [
            Expanded(
              flex: 5,
              child: TextField(
                controller: _itemName,
                focusNode: _nameFocus,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: dense.copyWith(
                    hintText: 'Article (ex : ampoule 3000 x 2)'),
                onChanged: _onNameChanged,
                onSubmitted: (v) {
                  if (_itemPrice.text.isEmpty && parseQuickEntry(v) != null) {
                    _addFromFields();
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: TextField(
                controller: _itemPrice,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.done,
                decoration: dense.copyWith(
                    hintText: 'Prix', errorText: _itemError),
                onChanged: (_) => setState(() => _itemError = null),
                onSubmitted: (_) => _addFromFields(),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            IconButton.outlined(
              onPressed: () => _stepQty(-1),
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 56,
              child: TextField(
                controller: _itemQty,
                textAlign: TextAlign.center,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontWeight: FontWeight.w700),
                decoration: dense.copyWith(hintText: 'Qté'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            IconButton.outlined(
              onPressed: () => _stepQty(1),
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _addFromFields,
                icon: const Icon(Icons.add_shopping_cart, size: 20),
                label: Text(_previewLabel()),
              ),
            ),
          ]),

          // Contenu du panier
          if (_cart.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(height: 1),
            for (final item in _cart)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 15)),
                        Text(
                          '${moneyShort(item.price)} × ${qtyLabel(item.qty)}',
                          style: TextStyle(
                              color: cs.onSurfaceVariant, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(item.qty <= 1
                        ? Icons.delete_outline
                        : Icons.remove_circle_outline),
                    onPressed: () => _changeQty(item, -1),
                  ),
                  Text(qtyLabel(item.qty),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () => _changeQty(item, 1),
                  ),
                  SizedBox(
                    width: 72,
                    child: Text(
                      moneyShort(item.total),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ]),
              ),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(children: [
              const Text('Total',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const Spacer(),
              Text(
                money(cartTotal(_cart)),
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 18, color: _color),
              ),
            ]),
          ],
        ],
      ),
    );
  }

  /// Texte du bouton : "Ajouter" ou "= 6 000" quand le prix est saisi.
  String _previewLabel() {
    final price = parseAmount(_itemPrice.text);
    final qty = parseQty(_itemQty.text) ?? 1;
    if (price == null || price <= 0) return 'Ajouter';
    return '= ${moneyShort(price * qty)}';
  }
}
