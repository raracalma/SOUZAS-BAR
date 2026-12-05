import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:souzas_bar/main.dart';

void main() {
  for (final config in [
    (name: 'sem teclado, 390x720', width: 390.0, height: 720.0, inset: 0.0),
    (name: 'teclado simulado, 390x720', width: 390.0, height: 720.0, inset: 250.0),
    (name: 'teclado simulado, 360x640', width: 360.0, height: 640.0, inset: 250.0),
  ]) {
    testWidgets('janela: ${config.name}', (tester) async {
      tester.view.physicalSize = Size(config.width, config.height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final originalHandler = FlutterError.onError;
      final errosDeFundo = <String>[];
      FlutterError.onError = (details) {
        errosDeFundo.add(details.exception.toString());
        FlutterError.dumpErrorToConsole(details, forceReport: true);
      };
      addTearDown(() => FlutterError.onError = originalHandler);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            viewInsets: EdgeInsets.only(bottom: config.inset),
          ),
          child: child!,
        ),
        home: const NewOrderScreen(),
      ));
      await tester.pumpAndSettle();
      FlutterError.onError = originalHandler;
      debugPrint('FUNDO ${config.name}: $errosDeFundo');
      // Registrar cada erro da tela antes do modal, aceitando exclusivamente
      // overflows horizontais. Quaisquer outros erros interrompem este caso.
      for (final erro in errosDeFundo) {
        expect(erro, contains('A RenderFlex overflowed'));
        expect(erro, contains('on the right'));
      }
      await tester.tap(find.text('Adicionar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'ao abrir a janela');
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      final dialogRect = tester.getRect(dialog);
      final visible = Rect.fromLTWH(0, 0, config.width, config.height - config.inset);
      debugPrint('JANELA ${config.name}: $dialogRect; área visível: $visible');
      expect(dialogRect.top, greaterThanOrEqualTo(visible.top));
      expect(dialogRect.bottom, lessThanOrEqualTo(visible.bottom));

      final buttonRects = <Rect>[];
      for (final label in ['Remover', 'Cancelar', 'Salvar']) {
        final text = find.descendant(of: dialog, matching: find.text(label));
        expect(text, findsOneWidget);
        final button = find.ancestor(
          of: text,
          matching: find.byWidgetPredicate((w) => w is TextButton || w is FilledButton),
        ).first;
        final rect = tester.getRect(button);
        debugPrint('BOTÃO $label: $rect');
        expect(rect.left, greaterThanOrEqualTo(visible.left));
        expect(rect.right, lessThanOrEqualTo(visible.right));
        expect(rect.top, greaterThanOrEqualTo(visible.top));
        expect(rect.bottom, lessThanOrEqualTo(visible.bottom));
        for (final previous in buttonRects) {
          expect(rect.overlaps(previous), isFalse, reason: 'botões não devem se sobrepor');
        }
        buttonRects.add(rect);
      }

      final fields = find.descendant(of: dialog, matching: find.byType(TextField));
      expect(fields, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        final field = fields.at(i);
        await tester.ensureVisible(field);
        final editable = find.descendant(of: field, matching: find.byType(EditableText));
        expect(editable, findsOneWidget);
        await tester.showKeyboard(editable);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'foco no campo $i');
        expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
        final rect = tester.getRect(field);
        final viewports = find.ancestor(of: field, matching: find.byType(Viewport));
        if (viewports.evaluate().isNotEmpty) {
          final viewportRect = tester.getRect(viewports.first);
          debugPrint('ÁREA ROLÁVEL DO CAMPO $i: $viewportRect');
          expect(rect.top, greaterThanOrEqualTo(viewportRect.top - 0.1));
          expect(rect.bottom, lessThanOrEqualTo(viewportRect.bottom + 0.1));
        }
        debugPrint('CAMPO $i: $rect');
        expect(rect.top, greaterThanOrEqualTo(visible.top));
        expect(rect.bottom, lessThanOrEqualTo(visible.bottom));
        for (final buttonRect in buttonRects) {
          expect(rect.overlaps(buttonRect), isFalse, reason: 'campo $i sobre botão');
        }
      }
      await tester.tap(find.descendant(of: dialog, matching: find.text('Cancelar')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull, reason: 'ao cancelar');
    });
  }
}
