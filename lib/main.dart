import 'database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const green = Color(0xFFB7F36B);
const muted = Color(0xFF929A94);
const panel = Color(0xFF1B201D);

void main() => runApp(const SouzasBarApp());

String money(double value) => 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';

double? parseNumber(String value) {
  final parsed = double.tryParse(value.trim().replaceAll(',', '.'));
  return parsed != null && parsed.isFinite ? parsed : null;
}

double number(String value) => parseNumber(value) ?? 0;

// Cash validation must use the same cent precision shown to the operator;
// raw doubles can make e.g. 3 × R$ 0,10 slightly exceed R$ 0,30.
bool coversTotal(double received, double total) =>
    double.parse(received.toStringAsFixed(2)) >=
    double.parse(total.toStringAsFixed(2));

bool _sameCalendarDay(DateTime first, DateTime second) {
  final localFirst = first.toLocal();
  final localSecond = second.toLocal();
  return localFirst.year == localSecond.year &&
      localFirst.month == localSecond.month &&
      localFirst.day == localSecond.day;
}

class OrderItem {
  String name;
  double quantity;
  double price;

  OrderItem(this.name, this.quantity, this.price);

  double get total => quantity * price;
}

class BarOrder {
  final int? id;
  final String customer;
  final List<OrderItem> items;
  final DateTime createdAt;
  final bool isClosed;
  final String paymentMethod;
  final double amountReceived;

  BarOrder(this.customer, this.items, {
    this.id,
    DateTime? createdAt,
    this.isClosed = false,
    this.paymentMethod = '',
    this.amountReceived = 0,
  }) : createdAt = createdAt ?? DateTime.now();

  double get total => items.fold(0, (sum, item) => sum + item.total);

  factory BarOrder.fromMap(Map<String, Object?> row) {
    final savedItems = row['items'] as List<Map<String, Object?>>;
    return BarOrder(
      row['customer'] as String,
      savedItems.map((item) => OrderItem(
        item['name'] as String,
        (item['quantity'] as num).toDouble(),
        (item['price'] as num).toDouble(),
      )).toList(),
      id: row['id'] as int,
      createdAt: DateTime.parse(row['created_at'] as String),
      isClosed: (row['is_closed'] as int) == 1,
      paymentMethod: row['payment_method'] as String? ?? '',
      amountReceived: (row['amount_received'] as num?)?.toDouble() ?? 0,
    );
  }
}

class SouzasBarApp extends StatelessWidget {
  const SouzasBarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: "Souza's Bar",
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101211),
        colorScheme: const ColorScheme.dark(
          primary: green,
          surface: panel,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<BarOrder> orders = [];
  bool loadingOrders = true;

  @override
  void initState() {
    super.initState();
    loadSavedOrders();
  }

  Future<void> loadSavedOrders() async {
    try {
      final rows = await BarDatabase.instance.loadOrders();
      final loaded = rows.map((row) => BarOrder.fromMap(row)).toList();
      if (!mounted) return;
      setState(() {
        orders
          ..clear()
          ..addAll(loaded);
        loadingOrders = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loadingOrders = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao carregar comandas: $e')),
      );
    }
  }

  // Não existe timestamp de fechamento; usa created_at como proxy, em data local.
  double get closedTodayTotal {
    final today = DateTime.now();
    return orders
        .where((order) => order.isClosed && _sameCalendarDay(order.createdAt, today))
        .fold(0, (sum, order) => sum + order.total);
  }

  Future<void> newOrder() async {
    await Navigator.push<BarOrder>(
      context,
      MaterialPageRoute(builder: (_) => const NewOrderScreen()),
    );

    await loadSavedOrders();
  }

  Future<void> confirmDeleteOrder(BarOrder order) async {
    if (order.id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Excluir comanda?'),
        content: Text(
          'Deseja remover da lista a comanda de ${order.customer.isEmpty ? 'cliente sem nome' : order.customer}? Os dados permanecem no banco, mas o aplicativo não oferece uma opção para restaurá-los.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF5C5C),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('REMOVER DA LISTA'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await BarDatabase.instance.deleteOrder(order.id!);
      await loadSavedOrders();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Comanda removida da lista.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao excluir comanda: $e')),
      );
    }
  }

  Future<void> editOrder(int index) async {
    await Navigator.push<BarOrder>(context,
      MaterialPageRoute(builder: (_) => NewOrderScreen(
        order: orders[index],
        readOnly: orders[index].isClosed,
      )));
    await loadSavedOrders();
  }

  @override
  Widget build(BuildContext context) {
    final date = DateTime.now();
    const weekdays = [
      'SEGUNDA-FEIRA', 'TERÇA-FEIRA', 'QUARTA-FEIRA',
      'QUINTA-FEIRA', 'SEXTA-FEIRA', 'SÁBADO', 'DOMINGO'
    ];
    const months = [
      'JANEIRO', 'FEVEREIRO', 'MARÇO', 'ABRIL', 'MAIO', 'JUNHO',
      'JULHO', 'AGOSTO', 'SETEMBRO', 'OUTUBRO', 'NOVEMBRO', 'DEZEMBRO'
    ];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: green.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Image.asset(
                    'assets/images/souzas_bar_logo.png',
                    width: 42,
                    height: 42,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("SOUZA'S BAR",
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
                      SizedBox(height: 3),
                      Text("PAINEL DE COMANDAS",
                          style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.5)),
                    ],
                  ),
                ),
                const Icon(Icons.notifications_none_rounded, color: muted),
              ],
            ),
            const SizedBox(height: 30),
            Text(
              '${weekdays[date.weekday - 1]}, ${date.day} DE ${months[date.month - 1]}',
              style: const TextStyle(color: muted, fontSize: 11, letterSpacing: 1.2),
            ),
            const SizedBox(height: 7),
            const Text('Movimento de hoje',
                style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(21),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: .05)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('TOTAL EM VENDAS',
                      style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.3)),
                  const SizedBox(height: 8),
                  Text(money(closedTodayTotal),
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 5),
                  const Text(
                    'Comandas criadas hoje e já fechadas (sem data de fechamento)',
                    style: TextStyle(color: muted, fontSize: 10),
                  ),
                  const SizedBox(height: 19),
                  Row(
                    children: [
                      _metric('TODAS AS COMANDAS', '${orders.length}'),
                      const SizedBox(width: 28),
                      _metric('COMANDAS ABERTAS', '${orders.where((order) => !order.isClosed).length}'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            SizedBox(
              height: 56,
              child: FilledButton.icon(
                onPressed: newOrder,
                icon: const Icon(Icons.add_rounded),
                label: const Text('NOVA COMANDA',
                    style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: .8)),
                style: FilledButton.styleFrom(
                  backgroundColor: green,
                  foregroundColor: const Color(0xFF17200F),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                ),
              ),
            ),
            const SizedBox(height: 29),
            Row(
              children: [
                const Expanded(
                  child: Text('Comandas registradas',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                ),
                TextButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('Buscar'),
                  style: TextButton.styleFrom(foregroundColor: green),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (orders.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
                decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
                child: const Column(
                  children: [
                    Icon(Icons.receipt_long_rounded, color: Color(0xFF68736B), size: 38),
                    SizedBox(height: 12),
                    Text('Nenhuma comanda por enquanto',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    SizedBox(height: 6),
                    Text('As comandas registradas aparecerão aqui.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFFFFD45A), fontSize: 12)),
                  ],
                ),
              )
            else
              ...List.generate(orders.length, (i) => _orderCard(orders[i], i)),
            const SizedBox(height: 25),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _NavItem(icon: Icons.receipt_long, label: 'Comandas', active: true),
                _NavItem(icon: Icons.calendar_month, label: 'Histórico'),
                _NavItem(icon: Icons.bar_chart_rounded, label: 'Relatórios'),
                _NavItem(icon: Icons.settings_outlined, label: 'Ajustes'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _metric(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 3),
      Text(label, style: const TextStyle(color: muted, fontSize: 9, letterSpacing: 1)),
    ],
  );

  Widget _orderCard(BarOrder order, int index) => InkWell(
    onTap: () => editOrder(index),
    borderRadius: BorderRadius.circular(20),
    child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          const Icon(Icons.receipt_long, color: green, size: 27),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(order.customer, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(
                  '${order.items.length} itens • ${order.isClosed ? 'FINALIZADO' : 'Em andamento'}',
                  style: TextStyle(
                    color: order.isClosed ? const Color(0xFFFF5C5C) : const Color(0xFFFFD45A),
                    fontSize: 12,
                    fontWeight: order.isClosed ? FontWeight.w800 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          Text(money(order.total),
              style: const TextStyle(color: green, fontWeight: FontWeight.w800)),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Excluir comanda',
            onPressed: () => confirmDeleteOrder(order),
            icon: const Icon(Icons.delete_outline_rounded,
                color: Color(0xFFFF5C5C), size: 21),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    ),
  );
}

class NewOrderScreen extends StatefulWidget {
  final BarOrder? order;
  final bool readOnly;
  const NewOrderScreen({super.key, this.order, this.readOnly = false});

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  final customerController = TextEditingController();
  final receivedController = TextEditingController();
  String paymentMethod = '';
  late final List<_ItemFields> items;
  int? databaseOrderId;
  bool isSaving = false;
  Future<void> _saveQueue = Future<void>.value();
  late final DateTime orderCreatedAt;

  @override
  void initState() {
    super.initState();
    databaseOrderId = widget.order?.id;
    orderCreatedAt = widget.order?.createdAt ?? DateTime.now();
    if (widget.order == null) {
      items = [];
    } else {
      customerController.text = widget.order!.customer;
      paymentMethod = widget.order!.paymentMethod;
      if (widget.order!.amountReceived > 0) {
        receivedController.text = widget.order!.amountReceived.toStringAsFixed(2);
      }
      items = widget.order!.items.map((item) => _ItemFields.fromItem(item)).toList();
    }
  }

  double get total => items.fold(0, (sum, item) => sum + item.total);

  Future<bool> persistOrder({bool finalize = false}) {
    if (widget.readOnly) return Future.value(false);

    final now = DateTime.now();
    final orderData = <String, Object?>{
      'customer': customerController.text.trim(),
      'created_at': orderCreatedAt.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'is_closed': finalize || widget.order?.isClosed == true ? 1 : 0,
      'payment_method': paymentMethod,
      'amount_received': number(receivedController.text),
    };

    final productData = items.map((item) => <String, Object?>{
      'name': item.name.text.trim(),
      'quantity': item.quantity,
      'price': item.price,
    }).toList();

    final task = _saveQueue.then((_) async {
      if (databaseOrderId == null) {
        databaseOrderId = await BarDatabase.instance.createOrder(
          orderData,
          productData,
        );
      } else {
        await BarDatabase.instance.updateOrder(
          databaseOrderId!,
          orderData,
          productData,
        );
      }
    });

    _saveQueue = task.then<void>(
      (_) {},
      onError: (Object error) {
        if (mounted) {
          _message('Não foi possível gravar a comanda: $error');
        }
      },
    );

    return task.then<bool>(
      (_) => true,
      onError: (Object error) => false,
    );
  }

  @override
  void dispose() {
    customerController.dispose();
    receivedController.dispose();
    for (final item in items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> addItem() async {
    setState(() => items.add(_ItemFields()));
    await _editItem(items.length - 1, isNew: true);
  }

  void removeItem(int index) {
    setState(() {
      items[index].dispose();
      items.removeAt(index);
    });
  }

  Future<void> save({bool finalize = false}) async {
    if (isSaving) return;
    final customer = customerController.text.trim();
    if (customer.isEmpty) {
      _message('Informe o nome do cliente.');
      return;
    }
    if (items.isEmpty) {
      _message('Adicione pelo menos um produto.');
      return;
    }

    final validItems = <OrderItem>[];
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final name = item.name.text.trim();
      final quantity = parseNumber(item.quantityController.text);
      final price = parseNumber(item.priceController.text);
      if (name.isEmpty || quantity == null || quantity <= 0 ||
          price == null || price <= 0 || !(quantity * price).isFinite) {
        _message('Revise o produto ${index + 1}: nome, quantidade e preço válidos são obrigatórios.');
        return;
      }
      validItems.add(OrderItem(name, quantity, price));
    }

    final orderTotal = validItems.fold<double>(0, (sum, item) => sum + item.total);
    if (!orderTotal.isFinite) {
      _message('O total da comanda excede o valor permitido.');
      return;
    }

    final receivedText = receivedController.text.trim();
    final received = receivedText.isEmpty ? null : parseNumber(receivedText);
    if (receivedText.isNotEmpty && received == null) {
      _message('Informe um valor recebido válido.');
      return;
    }
    if (finalize) {
      if (!['Dinheiro', 'Pix', 'Cartão'].contains(paymentMethod)) {
        _message('Selecione a forma de pagamento antes de finalizar.');
        return;
      }
      if (paymentMethod == 'Dinheiro' &&
          (received == null || !coversTotal(received, orderTotal))) {
        _message('O valor recebido em dinheiro deve cobrir o total da comanda.');
        return;
      }
    }

    setState(() => isSaving = true);
    final saved = await persistOrder(finalize: finalize);
    if (!mounted) return;
    setState(() => isSaving = false);
    if (!saved) return;

    Navigator.pop(context, BarOrder(
      customer,
      validItems,
      id: databaseOrderId ?? widget.order?.id,
      createdAt: orderCreatedAt,
      isClosed: finalize || (widget.order?.isClosed ?? false),
      paymentMethod: paymentMethod,
      amountReceived: received ?? 0,
    ));
  }

  Future<void> finalizeOrder() async {
    if (isSaving) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Tem certeza?'),
        content: const Text('Deseja realmente finalizar esta comanda?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: const Color(0xFF17200F)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('SIM'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) await save(finalize: true);
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  InputDecoration decoration(String label, {String? hint}) => InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: const Color(0xFF202622),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: green),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final createdAt = widget.order?.createdAt ?? DateTime.now();
    const weekdays = [
      'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'
    ];
    final orderDate = '${weekdays[createdAt.weekday - 1]}, '
        '${createdAt.day.toString().padLeft(2, '0')}/'
        '${createdAt.month.toString().padLeft(2, '0')}/${createdAt.year}';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.readOnly ? 'Comanda finalizada' :
          widget.order == null ? 'Nova comanda' : 'Editar comanda',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: const Color(0xFF101211),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('DADOS DO CLIENTE',
                  style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.3)),
              Text(orderDate,
                  style: const TextStyle(color: muted, fontSize: 11, letterSpacing: .5)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: customerController,
            readOnly: widget.readOnly,
            textCapitalization: TextCapitalization.words,
            decoration: decoration('Nome do cliente', hint: 'Ex.: João'),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              const Expanded(
                child: Text('Produtos da comanda',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              ),
              TextButton.icon(
                onPressed: widget.readOnly ? null : addItem,
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('Adicionar'),
                style: TextButton.styleFrom(foregroundColor: green),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _productTable(),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text('TOTAL DA COMANDA',
                    style: TextStyle(color: muted, fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                Text(money(total),
                  style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900, color: green)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('FORMA DE PAGAMENTO',
                  style: TextStyle(color: muted, fontSize: 11,
                    fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: ['Dinheiro', 'Pix', 'Cartão'].map((method) {
                    return ChoiceChip(
                      label: Text(method),
                      selected: paymentMethod == method,
                      onSelected: widget.readOnly ? null : (selected) {
                        setState(() {
                          paymentMethod = selected ? method : '';
                          if (paymentMethod != 'Dinheiro') {
                            receivedController.clear();
                          }
                        });
                      },
                      selectedColor: green,
                      labelStyle: TextStyle(
                        color: paymentMethod == method
                            ? const Color(0xFF17200F) : Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    );
                  }).toList(),
                ),
                if (paymentMethod == 'Dinheiro') ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: receivedController,
                    readOnly: widget.readOnly,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
                    ],
                    decoration: decoration('Valor recebido (R\$)', hint: '200,00'),
                    onChanged: (_) {
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 12),
                  Builder(builder: (context) {
                    final received = number(receivedController.text);
                    final difference = received - total;
                    final hasValue = receivedController.text.trim().isNotEmpty;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          difference >= 0 ? 'TROCO' : 'FALTA',
                          style: const TextStyle(
                            color: muted, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          hasValue ? money(difference.abs()) : money(0),
                          style: TextStyle(
                            color: difference >= 0 ? green : const Color(0xFFFFD45A),
                            fontSize: 22, fontWeight: FontWeight.w900),
                        ),
                      ],
                    );
                  }),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!widget.readOnly && widget.order?.isClosed != true)
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                onPressed: isSaving ? null : finalizeOrder,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('FINALIZAR PEDIDO',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF5C5C),
                  side: const BorderSide(color: Color(0xFFFF5C5C)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            )
          else if (widget.readOnly)
            const Text('PEDIDO FINALIZADO',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFFF5C5C), fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          if (!widget.readOnly)
            SizedBox(
            height: 56,
            child: FilledButton.icon(
              onPressed: isSaving ? null : save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('SALVAR COMANDA',
                  style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: .7)),
              style: FilledButton.styleFrom(
                backgroundColor: green,
                foregroundColor: const Color(0xFF17200F),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: isSaving ? null : () => Navigator.pop(context),
            child: Text(widget.readOnly ? 'Voltar' : 'Cancelar',
                style: const TextStyle(color: muted)),
          ),
        ],
      ),
    );
  }


  Widget _productTable() {
    return Container(
      decoration: BoxDecoration(
        color: panel,
        border: Border.all(color: muted.withValues(alpha: .35)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 17),
            decoration: const BoxDecoration(
              color: Color(0xFF252820),
              borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: const Row(
              children: [
                Expanded(flex: 5, child: Text('Produto', style: TextStyle(fontWeight: FontWeight.w800))),
                Expanded(flex: 1, child: Text('Qtd.', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800))),
                Expanded(flex: 2, child: Text('Valor', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w800))),
              ],
            ),
          ),
          ...List.generate(items.length, (index) {
            final item = items[index];
            return InkWell(
              onTap: widget.readOnly ? null : () => _editItem(index),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 19),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        item.name.text.isEmpty ? 'Novo produto' : item.name.text,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        item.quantityController.text,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        money(item.total),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _editItem(int index, {bool isNew = false}) async {
    final item = items[index];
    final draft = _ItemFields()
      ..name.text = item.name.text
      ..quantityController.text = item.quantityController.text
      ..priceController.text = item.priceController.text;
    final result = await showDialog<_ItemEditResult>(
      context: context,
      builder: (dialogContext) => _ItemDraftDialog(
        draft: draft,
        builder: (context, refresh) => AlertDialog(
          backgroundColor: panel,
          title: Text(isNew ? 'Adicionar produto' : 'Editar produto'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: draft.name,
                textCapitalization: TextCapitalization.sentences,
                decoration: decoration('Produto', hint: 'Nome do produto'),
                onChanged: (_) => refresh(() {}),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: draft.quantityController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))],
                decoration: decoration('Quantidade', hint: '1'),
                onChanged: (_) => refresh(() {}),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: draft.priceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))],
                decoration: decoration('Preço unitário', hint: '0,00'),
                onChanged: (_) => refresh(() {}),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Subtotal: ${money(draft.total)}',
                  style: const TextStyle(color: green, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, _ItemEditResult.remove),
              child: const Text('Remover', style: TextStyle(color: Colors.redAccent)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, _ItemEditResult.cancel),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, _ItemEditResult.save(draft)),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );

    if (!mounted) {
      return;
    }
    if (result != null && result.action == _ItemEditAction.save) {
      item.name.text = result.name;
      item.quantityController.text = result.quantity;
      item.priceController.text = result.price;
      setState(() {});
    } else if (result?.action == _ItemEditAction.remove || isNew) {
      removeItem(index);
    }
  }

}

class _ItemFields {
  _ItemFields();
  _ItemFields.fromItem(OrderItem item) {
    name.text = item.name;
    quantityController.text = item.quantity.toString();
    priceController.text = item.price.toString();
  }
  final name = TextEditingController();
  final quantityController = TextEditingController(text: '1');
  final priceController = TextEditingController();

  double get quantity => number(quantityController.text);
  double get price => number(priceController.text);
  double get total => quantity * price;

  void clear() {
    name.clear();
    quantityController.text = '1';
    priceController.clear();
  }

  void dispose() {
    name.dispose();
    quantityController.dispose();
    priceController.dispose();
  }
}


/// Owns the temporary product controllers for exactly the dialog's lifetime.
class _ItemDraftDialog extends StatefulWidget {
  final _ItemFields draft;
  final Widget Function(BuildContext, void Function(VoidCallback)) builder;

  const _ItemDraftDialog({required this.draft, required this.builder});

  @override
  State<_ItemDraftDialog> createState() => _ItemDraftDialogState();
}

class _ItemDraftDialogState extends State<_ItemDraftDialog> {
  void _refresh(VoidCallback callback) {
    if (mounted) setState(callback);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _refresh);

  @override
  void dispose() {
    widget.draft.dispose();
    super.dispose();
  }
}

enum _ItemEditAction { save, remove, cancel }

/// Immutable values cross the route boundary before its controllers are disposed.
class _ItemEditResult {
  const _ItemEditResult._(this.action,
      {this.name = '', this.quantity = '', this.price = ''});

  factory _ItemEditResult.save(_ItemFields draft) => _ItemEditResult._(
        _ItemEditAction.save,
        name: draft.name.text,
        quantity: draft.quantityController.text,
        price: draft.priceController.text,
      );

  static const remove = _ItemEditResult._(_ItemEditAction.remove);
  static const cancel = _ItemEditResult._(_ItemEditAction.cancel);

  final _ItemEditAction action;
  final String name;
  final String quantity;
  final String price;
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;

  const _NavItem({required this.icon, required this.label, this.active = false});

  @override
  Widget build(BuildContext context) {
    final color = active ? green : muted;
    return Column(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(height: 5),
        Text(label, style: TextStyle(color: color, fontSize: 10)),
      ],
    );
  }
}
