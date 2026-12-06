import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:souzas_bar/main.dart';

void main() {
  for (var fieldIndex = 0; fieldIndex < 3; fieldIndex++) {
    testWidgets('cancelar novo produto com foco no campo $fieldIndex',
        (tester) async {
      final harness = await _mount(tester);
      await _openNewProduct(tester);
      final fields = _dialogFields();
      expect(fields, findsNWidgets(3));

      final field = fields.at(fieldIndex);
      await tester.enterText(field, 'rascunho-$fieldIndex');
      await tester.showKeyboard(field);
      expect(
        tester.widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        ).focusNode.hasFocus,
        isTrue,
      );

      harness.phase = 'cancelar com foco';
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancelar'),
      ));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Novo produto'), findsNothing,
          reason: 'rascunho novo cancelado não pode ficar na tabela');
      await harness.finish(tester);
    });
  }

  testWidgets('salvar produto preserva os valores no resumo', (tester) async {
    final harness = await _mount(tester);
    await _openNewProduct(tester);
    await _fillProduct(tester, name: 'Suco de caju', quantity: '2', price: '5,50');

    harness.phase = 'salvar produto';
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Salvar'),
    ));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Suco de caju'), findsOneWidget);
    expect(find.text('R\$ 11,00'), findsNWidgets(2));
    await harness.finish(tester);
  });

  testWidgets('editar e cancelar mantém os dados anteriores', (tester) async {
    final harness = await _mount(tester);
    await _addSavedProduct(tester);

    harness.phase = 'abrir edição';
    await tester.tap(find.text('Suco'));
    await tester.pumpAndSettle();
    expect(find.text('Editar produto'), findsOneWidget);
    await _fillProduct(tester, name: 'Alterado', quantity: '9', price: '99');

    harness.phase = 'cancelar edição';
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Cancelar'),
    ));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Suco'), findsOneWidget);
    expect(find.text('Alterado'), findsNothing);
    expect(find.text('R\$ 10,00'), findsNWidgets(2));
    await harness.finish(tester);
  });

  testWidgets('Remover descarta o produto existente', (tester) async {
    final harness = await _mount(tester);
    await _addSavedProduct(tester);
    await tester.tap(find.text('Suco'));
    await tester.pumpAndSettle();

    harness.phase = 'remover produto';
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Remover'),
    ));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Suco'), findsNothing);
    expect(find.text('R\$ 0,00'), findsOneWidget);
    await harness.finish(tester);
  });

  testWidgets('desmontar a tela enquanto o diálogo está aberto libera o rascunho',
      (tester) async {
    final harness = await _mount(tester);
    await _openNewProduct(tester);
    await tester.enterText(_dialogFields().first, 'rascunho aberto');

    harness.phase = 'desmontagem com diálogo aberto';
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await harness.finish(tester);
  });

  testWidgets('barreira fecha diálogo enquanto um campo está focado',
      (tester) async {
    final harness = await _mount(tester);
    await _openNewProduct(tester);
    final field = _dialogFields().first;
    await tester.enterText(field, 'não salvo');
    await tester.showKeyboard(field);
    expect(
      tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      ).focusNode.hasFocus,
      isTrue,
    );

    harness.phase = 'fechar pela barreira';
    await tester.tapAt(const Offset(2, 2));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Novo produto'), findsNothing,
        reason: 'fechar a barreira descarta o item ainda não salvo');
    await harness.finish(tester);
  });
}

Finder _dialogFields() => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );

Future<void> _openNewProduct(WidgetTester tester) async {
  await tester.tap(find.text('Adicionar'));
  await tester.pumpAndSettle();
  expect(find.text('Adicionar produto'), findsOneWidget);
  expect(tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable, isTrue,
      reason: 'a montagem CI deve preservar scrollable: true dos fragmentos');
}

Future<void> _fillProduct(
  WidgetTester tester, {
  required String name,
  required String quantity,
  required String price,
}) async {
  final fields = _dialogFields();
  expect(fields, findsNWidgets(3));
  await tester.enterText(fields.at(0), name);
  await tester.enterText(fields.at(1), quantity);
  await tester.enterText(fields.at(2), price);
}

Future<void> _addSavedProduct(WidgetTester tester) async {
  await _openNewProduct(tester);
  await _fillProduct(tester, name: 'Suco', quantity: '2', price: '5');
  await tester.tap(find.descendant(
    of: find.byType(AlertDialog),
    matching: find.text('Salvar'),
  ));
  await tester.pump();
  await tester.pumpAndSettle();
  expect(find.text('Suco'), findsOneWidget);
}

Future<_LifecycleHarness> _mount(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 720);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetViewInsets);

  final previous = FlutterError.onError;
  final harness = _LifecycleHarness();
  FlutterError.onError = (details) {
    harness.errors.add(_CapturedError(harness.phase, details.exception.toString()));
  };
  addTearDown(() => FlutterError.onError = previous);

  await tester.pumpWidget(const MaterialApp(home: NewOrderScreen()));
  await tester.pumpAndSettle();
  harness.phase = 'interação';
  return harness;
}

class _LifecycleHarness {
  final List<_CapturedError> errors = [];
  String phase = 'fundo';

  Future<void> finish(WidgetTester tester) async {
    phase = 'desmontagem';
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(errors, isEmpty,
        reason: 'erro Flutter durante interação/desmontagem: $errors');
  }
}

class _CapturedError {
  const _CapturedError(this.phase, this.message);

  final String phase;
  final String message;

  @override
  String toString() => '$phase: $message';
}
