import 'package:flutter_test/flutter_test.dart';
import 'package:souzas_bar/main.dart';
import 'package:souzas_bar/database.dart';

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

  group('Histórico', () {
    BarOrder orderAt(DateTime date, {bool closed = true}) => BarOrder(
      'Cliente de teste', [OrderItem('Item fictício', 1, 10)],
      createdAt: date,
      isClosed: closed,
    );

    test('inclui somente comandas finalizadas', () {
      final openOrder = orderAt(DateTime(2025, 3, 4), closed: false);
      final closedOrder = orderAt(DateTime(2025, 3, 4));

      expect(completedOrders([openOrder, closedOrder]), [closedOrder]);
    });

    test('filtra por Hoje usando limites locais inclusivo/exclusivo', () {
      final today = orderAt(DateTime(2025, 3, 10));
      final tomorrow = orderAt(DateTime(2025, 3, 11));
      final before = orderAt(DateTime(2025, 3, 9, 23, 59));
      final now = DateTime(2025, 3, 10, 12);

      expect(filterCompletedOrdersForPeriod(
          [today, tomorrow, before], HistoryPeriod.today, now: now), [today]);
      final range = historyDateRange(HistoryPeriod.today, now: now);
      expect(range.startInclusive, DateTime(2025, 3, 10));
      expect(range.endExclusive, DateTime(2025, 3, 11));
    });

    test('7 e 30 dias incluem a data inicial e excluem um dia anterior', () {
      final now = DateTime(2025, 3, 10, 12);
      final sevenStart = orderAt(DateTime(2025, 3, 4));
      final sevenOutside = orderAt(DateTime(2025, 3, 3, 23, 59));
      expect(filterCompletedOrdersForPeriod(
          [sevenStart, sevenOutside], HistoryPeriod.last7Days, now: now),
          [sevenStart]);

      final thirtyStart = orderAt(DateTime(2025, 2, 9));
      final thirtyOutside = orderAt(DateTime(2025, 2, 8, 23, 59));
      expect(filterCompletedOrdersForPeriod(
          [thirtyStart, thirtyOutside], HistoryPeriod.last30Days, now: now),
          [thirtyStart]);
    });

    test('Todas não impõe limites e lista vazia continua vazia', () {
      final range = historyDateRange(HistoryPeriod.all,
          now: DateTime(2025, 3, 10, 12));
      expect(range.startInclusive, isNull);
      expect(range.endExclusive, isNull);
      expect(filterCompletedOrdersForPeriod(
          const <BarOrder>[], HistoryPeriod.all), isEmpty);
      final oldOrder = orderAt(DateTime(2000, 1, 1));
      expect(filterCompletedOrdersForPeriod(
          [oldOrder], HistoryPeriod.all), [oldOrder]);
    });

    test('datas UTC são avaliadas e formatadas no fuso local', () {
      final openedUtc = DateTime.utc(2025, 3, 10, 1);
      final local = openedUtc.toLocal();
      final localNoon = DateTime(local.year, local.month, local.day, 12);
      final order = orderAt(openedUtc);
      final expected = '${local.day.toString().padLeft(2, '0')}/'
          '${local.month.toString().padLeft(2, '0')}/${local.year} '
          '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

      expect(filterCompletedOrdersForPeriod(
          [order], HistoryPeriod.today, now: localNoon), [order]);
      expect(formatOpeningDate(openedUtc), expected);
    });

    test('filtra e ordena registros com fusos antes de buscar itens', () {
      final utc = DateTime.utc(2025, 3, 10, 1);
      final local = utc.toLocal();
      final start = DateTime(local.year, local.month, local.day);
      final end = DateTime(local.year, local.month, local.day + 1);
      final rows = <Map<String, Object?>>[
        {'id': 1, 'created_at': utc.toIso8601String()},
        {'id': 2, 'created_at': '2025-03-09T22:15:00-03:00'},
        {'id': 3, 'created_at': start.subtract(const Duration(days: 2)).toIso8601String()},
      ];
      final selected = selectHistoryRows(rows, startInclusive: start, endExclusive: end);
      expect(selected.map((row) => row['id']), [2, 1]);
      final all = selectHistoryRows(rows);
      expect(all.map((row) => row['id']), [2, 1, 3]);
    });

    test('data inválida produz erro em vez de ocultar a comanda', () {
      expect(() => selectHistoryRows([{'id': 1, 'created_at': 'inválida'}]),
          throwsFormatException);
    });

    test('rotula e formata explicitamente a data de abertura', () {
      expect(formatOpeningDate(DateTime(2025, 3, 4, 7, 6)), '04/03/2025 07:06');
    });
  });
}
