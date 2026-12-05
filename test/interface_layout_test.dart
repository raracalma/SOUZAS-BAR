import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:souzas_bar/main.dart';

void main() {
  testWidgets('a tela inicial mantém conteúdo e abas no rodapé', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SouzasBarApp());
    await tester.pumpAndSettle();

    expect(find.text('Movimento de hoje'), findsOneWidget);
    expect(find.text('NOVA COMANDA'), findsOneWidget);
    final nav = tester.widget<Scaffold>(find.byType(Scaffold).first).bottomNavigationBar!;
    final navFinder = find.byWidget(nav);
    expect(tester.getSize(navFinder).height, lessThan(150));
    expect(tester.getBottomLeft(navFinder).dy, greaterThan(700));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tela de histórico mantém filtros e abas no rodapé', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: HistoryScreen()));
    await tester.pumpAndSettle();

    expect(find.text('PERÍODO DA ABERTURA'), findsOneWidget);
    final nav = tester.widget<Scaffold>(find.byType(Scaffold).first).bottomNavigationBar!;
    final navFinder = find.byWidget(nav);
    expect(tester.getSize(navFinder).height, lessThan(150));
    expect(tester.getBottomLeft(navFinder).dy, greaterThan(700));
    expect(tester.takeException(), isNull);
  });

  testWidgets('diálogo de produto permanece utilizável com teclado', (tester) async {
    tester.view.physicalSize = const Size(390, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(viewInsets: const EdgeInsets.only(bottom: 250)),
        child: child!,
      ),
      home: const NewOrderScreen(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();
    expect(find.text('Adicionar produto'), findsOneWidget);
    expect(tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable, isTrue);
    final dialog = find.byType(AlertDialog);
    final save = find.descendant(of: dialog, matching: find.text('Salvar'));
    final remove = find.descendant(of: dialog, matching: find.text('Remover'));
    expect(save, findsOneWidget);
    expect(remove, findsOneWidget);
    expect(tester.getRect(save).overlaps(tester.getRect(remove)), isFalse);
    expect(tester.takeException(), isNull);
    await tester.tap(find.descendant(of: dialog, matching: find.text('Cancelar')));
    await tester.pumpAndSettle();
    expect(find.text('Adicionar produto'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
