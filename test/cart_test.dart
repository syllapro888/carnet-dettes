import 'package:carnet_dettes/utils/cart.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('total du panier', () {
    final items = [
      CartItem(name: 'Ampoule', price: 3000, qty: 2),
      CartItem(name: 'Riz', price: 500, qty: 3),
    ];
    expect(cartTotal(items), 7500);
  });

  test('saisie rapide "ampoule 3000 x 2"', () {
    final a = parseQuickEntry('ampoule 3000 x 2')!;
    expect(a.name, 'Ampoule');
    expect(a.price, 3000);
    expect(a.qty, 2);

    final b = parseQuickEntry('pain 250*4')!;
    expect(b.name, 'Pain');
    expect(b.price, 250);
    expect(b.qty, 4);

    final c = parseQuickEntry('Sucre 1 500')!;
    expect(c.name, 'Sucre');
    expect(c.price, 1500);
    expect(c.qty, 1);

    expect(parseQuickEntry('ampoule'), isNull);
    expect(parseQuickEntry('3000'), isNull);
  });

  test('la note du panier se relit pour la modification', () {
    final items = [
      CartItem(name: 'Ampoule', price: 3000, qty: 2),
      CartItem(name: 'Huile', price: 1250, qty: 1.5),
    ];
    final note = cartNote(items, 'Payera samedi')!;
    final parsed = parseCartNote(note);
    expect(parsed.items.length, 2);
    expect(parsed.items[0].name, 'Ampoule');
    expect(parsed.items[0].price, 3000);
    expect(parsed.items[0].qty, 2);
    expect(parsed.items[1].qty, 1.5);
    expect(parsed.extra, 'Payera samedi');
  });

  test('une ancienne note reste une note libre', () {
    final parsed = parseCartNote('2 kg de riz, 1 L d’huile');
    expect(parsed.items, isEmpty);
    expect(parsed.extra, '2 kg de riz, 1 L d’huile');
  });

  test('affichage de la quantité', () {
    expect(qtyLabel(2), '2');
    expect(qtyLabel(1.5), '1,5');
  });
}
