import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:souzas_bar/main.dart';

void main() {
  for (final campo in [-1, 0, 1, 2]) {
    testWidgets('cancelar produto novo campo=$campo', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      final previous = FlutterError.onError;
      var phase = 'fundo';
      final errors = <String>[];
      FlutterError.onError = (details) {
        final message = details.exception.toString();
        errors.add('$phase: $message');
        debugPrint('ERRO $phase: $message');
      };
      addTearDown(() => FlutterError.onError = previous);
      await tester.pumpWidget(const MaterialApp(home: NewOrderScreen()));
      await tester.pumpAndSettle();
      final background = List<String>.of(errors);
      errors.clear();
      phase = 'abrir';
      await tester.tap(find.text('Adicionar'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      if (campo >= 0) {
        phase = 'focar campo $campo';
        final fields = find.descendant(of: dialog, matching: find.byType(TextField));
        expect(fields, findsNWidgets(3));
        final editable = find.descendant(of: fields.at(campo), matching: find.byType(EditableText));
        await tester.showKeyboard(editable);
        await tester.pumpAndSettle();
        expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
      }
      phase = 'cancelar';
      await tester.tap(find.descendant(of: dialog, matching: find.text('Cancelar')));
      await tester.pump();
      await tester.pumpAndSettle();
      final closed = find.byType(AlertDialog).evaluate().isEmpty;
      debugPrint('CANCELAMENTO campo=$campo janela_fechou=$closed erros=$errors fundo=$background');
      phase = 'desmontagem';
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      debugPrint('ERROS FINAL campo=$campo: $errors');
      FlutterError.onError = previous;
      expect(background.every((e) => e.contains('RenderFlex overflowed') && e.contains('on the right')), isTrue, reason: 'erro inesperado de fundo');
      expect(closed, isTrue, reason: 'a janela deve fechar');
      expect(errors, isEmpty, reason: 'erros ao abrir, focar ou cancelar');
    });
  }
}
