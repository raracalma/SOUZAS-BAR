import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:souzas_bar/main.dart';

void main() {
  for (final size in [const Size(390, 720), const Size(360, 640)]) {
    for (final campo in [-1, 0, 1, 2]) {
      testWidgets('medicao $size campo=$campo', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetViewInsets);
        final previous = FlutterError.onError;
        final errors = <String>[];
        var phase = 'fundo';
        FlutterError.onError = (details) {
          final message = details.exception.toString();
          errors.add('$phase: $message');
          debugPrint('ERRO $phase: $message');
        };
        addTearDown(() => FlutterError.onError = previous);
        await tester.pumpWidget(const MaterialApp(home: NewOrderScreen()));
        await tester.pumpAndSettle();
        final backgroundErrors = List<String>.of(errors);
        errors.clear();
        phase = 'abrir';
        await tester.tap(find.text('Adicionar'));
        await tester.pumpAndSettle();
        final dialog = find.byType(AlertDialog);
        expect(dialog, findsOneWidget);
        final panel = find.descendant(
          of: dialog,
          matching: find.byWidgetPredicate((w) => w is Material && w.type == MaterialType.card),
        ).first;
        expect(panel, findsOneWidget);
        final fields = find.descendant(of: dialog, matching: find.byType(TextField));
        expect(fields, findsNWidgets(3));
        if (campo >= 0) {
          phase = 'foco';
          final editable = find.descendant(of: fields.at(campo), matching: find.byType(EditableText));
          await tester.showKeyboard(editable);
          await tester.pumpAndSettle();
          expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
          phase = 'inset';
          tester.view.viewInsets = const FakeViewPadding(bottom: 250);
          await tester.pumpAndSettle();
          debugPrint('INSET da view: ${tester.view.viewInsets.bottom}; MediaQuery dentro do dialogo: ${MediaQuery.of(tester.element(editable)).viewInsets.bottom}');
          // Dialog consome o inset no layout e o remove do MediaQuery interno.
          expect(tester.view.viewInsets.bottom, 250);
        }
        final visible = Rect.fromLTWH(0, 0, size.width, size.height - (campo < 0 ? 0 : 250));
        final box = tester.getRect(panel);
        debugPrint('CAIXA $size campo=$campo: $box; area disponivel=$visible');
        final problems = <String>[];
        bool fits(Rect r, Rect area) => r.left >= area.left - .1 && r.right <= area.right + .1 && r.top >= area.top - .1 && r.bottom <= area.bottom + .1;
        if (!fits(box, visible)) problems.add('caixa fora da area disponivel');
        final buttonRects = <Rect>[];
        for (final name in ['Remover', 'Cancelar', 'Salvar']) {
          final text = find.descendant(of: dialog, matching: find.text(name));
          final button = find.ancestor(of: text, matching: find.byWidgetPredicate((w) => w is TextButton || w is FilledButton)).first;
          final rect = tester.getRect(button);
          debugPrint('BOTAO $name: $rect');
          if (!fits(rect, visible) || !fits(rect, box)) problems.add('botao $name fora da area');
          for (final other in buttonRects) {
            if (rect.overlaps(other)) problems.add('botoes sobrepostos');
          }
          buttonRects.add(rect);
        }
        for (var i = 0; i < 3; i++) {
          final field = fields.at(i);
          final rect = tester.getRect(field);
          final v = find.ancestor(of: field, matching: find.byType(SingleChildScrollView));
          final vr = v.evaluate().isEmpty ? null : tester.getRect(v.first);
          debugPrint('CAMPO $i: $rect; viewport=$vr; na area=${fits(rect, visible)}; no viewport=${vr == null ? 'sem viewport' : fits(rect, vr)}');
          if (i == campo && (!fits(rect, visible) || (vr != null && !fits(rect, vr)))) problems.add('campo focado $i nao esta totalmente visivel');
          final visiblePart = vr == null ? rect : rect.intersect(vr);
          if (!visiblePart.isEmpty && buttonRects.any(visiblePart.overlaps)) problems.add('parte visivel do campo $i sobre botao');
        }
        // Uma rolagem explicita e investigada depois das medidas, nunca antes.
        if (campo >= 0) {
          phase = 'rolagem explicita';
          await tester.ensureVisible(fields.at(campo));
          await tester.pumpAndSettle();
          debugPrint('CAMPO $campo APOS ensureVisible: ${tester.getRect(fields.at(campo))}');
        }
        // Nao fechar aqui: a vida util dos controllers tem um teste proprio.
        phase = 'desmontagem';
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        debugPrint('FUNDO REGISTRADO: $backgroundErrors');
        debugPrint('PROBLEMAS DE GEOMETRIA: $problems');
        debugPrint('ERROS POSTERIORES: $errors');
        FlutterError.onError = previous;
        expect(backgroundErrors.every((e) => e.contains('RenderFlex overflowed') && e.contains('on the right')), isTrue, reason: 'erro inesperado na tela de fundo');
        expect(problems, isEmpty, reason: 'geometria da janela');
        expect(errors, isEmpty, reason: 'erros durante ou apos abrir');
      });
    }
  }
}
