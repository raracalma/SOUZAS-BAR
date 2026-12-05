import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:souzas_bar/main.dart';

void main() {
  testWidgets('diagnostica onde ocorre o overflow de produto', (tester) async {
    tester.view.physicalSize = const Size(390, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final originalHandler = FlutterError.onError;
    var etapa = 'início';
    FlutterError.onError = (details) {
      debugPrintSynchronously('DIAGNÓSTICO ETAPA: $etapa');
      FlutterError.dumpErrorToConsole(details, forceReport: true);
      originalHandler?.call(details);
    };
    addTearDown(() => FlutterError.onError = originalHandler);

    etapa = 'montagem da tela, antes de abrir produto';
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(viewInsets: const EdgeInsets.only(bottom: 250)),
        child: child!,
      ),
      home: const NewOrderScreen(),
    ));
    await tester.pumpAndSettle();
    final erroInicial = tester.takeException();
    debugPrintSynchronously('DIAGNÓSTICO ERRO INICIAL: $erroInicial');

    etapa = 'abrindo diálogo de produto';
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();
    final erroDialogo = tester.takeException();
    debugPrintSynchronously('DIAGNÓSTICO ERRO DIÁLOGO: $erroDialogo');
    expect(find.text('Adicionar produto'), findsOneWidget);
    expect(erroInicial, isNull, reason: 'overflow na tela antes do diálogo');
    expect(erroDialogo, isNull, reason: 'overflow ao abrir o diálogo');
  });
}
