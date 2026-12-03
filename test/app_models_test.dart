import 'package:flutter_test/flutter_test.dart';
import 'package:souzas_bar/main.dart';

void main() {
  group('helpers de valores', () {
    test('formata valores no padrão monetário brasileiro', () {
      expect(money(12.5), 'R\$ 12,50');
    });

    test('interpreta vírgula decimal e espaços', () {
      expect(number(' 12,50 '), 12.5);
    });

    test('usa zero para texto numérico inválido', () {
      expect(number('inválido'), 0);
    });

    test('rejeita valores não finitos', () {
      expect(parseNumber('NaN'), isNull);
      expect(parseNumber('Infinity'), isNull);
    });

    test('compara pagamento em centavos exibidos, sem erro de ponto flutuante', () {
      expect(coversTotal(0.30, 3 * 0.10), isTrue);
      expect(coversTotal(0.29, 3 * 0.10), isFalse);
    });
  });

  group('BarOrder', () {
    test('soma o total dos itens', () {
      final order = BarOrder('Cliente', [
        OrderItem('Suco', 2, 7.5),
        OrderItem('Água', 1, 4),
      ]);

      expect(order.total, 19);
    });

    test('reconstrói uma comanda persistida', () {
      final order = BarOrder.fromMap({
        'id': 12,
        'customer': 'Ana',
        'items': <Map<String, Object?>>[
          {'name': 'Suco', 'quantity': 2, 'price': 7.5},
        ],
        'created_at': '2025-01-02T15:04:00.000',
        'is_closed': 1,
        'payment_method': 'Pix',
        'amount_received': 20,
      });

      expect(order.id, 12);
      expect(order.customer, 'Ana');
      expect(order.total, 15);
      expect(order.isClosed, isTrue);
      expect(order.paymentMethod, 'Pix');
      expect(order.amountReceived, 20);
    });
  });
}
