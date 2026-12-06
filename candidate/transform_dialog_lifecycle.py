#!/usr/bin/env python3
"""Apply the isolated product-dialog lifecycle hypothesis to lib/main.dart.

Run from the project root. By default this script only prints and validates the
proposed patch; pass --apply in disposable CI to write it (CI=true is required).
"""
from __future__ import annotations

import argparse
import difflib
import os
from pathlib import Path
import sys


OPENING = """builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog("""
REPLACEMENT = """builder: (dialogContext) => _ItemDraftDialog(
        draft: draft,
        builder: (context, refresh) => AlertDialog("""
RESULT_TYPE = "final result = await showDialog<bool>("
RESULT_TYPE_REPLACEMENT = "final result = await showDialog<_ItemEditResult>("
REMOVE_POP = "Navigator.pop(dialogContext, false)"
REMOVE_POP_REPLACEMENT = "Navigator.pop(dialogContext, _ItemEditResult.remove)"
CANCEL_POP = "Navigator.pop(dialogContext)"
CANCEL_POP_REPLACEMENT = "Navigator.pop(dialogContext, _ItemEditResult.cancel)"
SAVE_POP = "Navigator.pop(dialogContext, true)"
SAVE_POP_REPLACEMENT = "Navigator.pop(dialogContext, _ItemEditResult.save(draft))"

UNMOUNTED_BRANCH = """    if (!mounted) {
      draft.dispose();
      return;
    }"""
UNMOUNTED_REPLACEMENT = """    if (!mounted) {
      return;
    }"""
FINAL_DISPOSE = """    draft.dispose();
  }

}"""
FINAL_DISPOSE_REPLACEMENT = """  }

}"""

SAVE_RESULT_BRANCH = """    if (result == true) {
      item.name.text = draft.name.text;
      item.quantityController.text = draft.quantityController.text;
      item.priceController.text = draft.priceController.text;
      setState(() {});
    } else if (result == false || isNew) {"""
SAVE_RESULT_BRANCH_REPLACEMENT = """    if (result != null && result.action == _ItemEditAction.save) {
      item.name.text = result.name;
      item.quantityController.text = result.quantity;
      item.priceController.text = result.price;
      setState(() {});
    } else if (result?.action == _ItemEditAction.remove || isNew) {"""

HELPER = """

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
"""


def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count != 1:
        raise RuntimeError(f"Esperava exatamente 1 ocorrência de {label}; encontrei {count}.")
    return source.replace(old, new, 1)


def transform(source: str) -> str:
    # Fail closed: this is a narrow candidate for the known implementation only.
    if source.count("Future<void> _editItem(int index, {bool isNew = false}) async {") != 1:
        raise RuntimeError("Método _editItem não corresponde à versão esperada.")
    if source.count("StatefulBuilder(") != 1:
        raise RuntimeError("Esperava uma única StatefulBuilder no editor de produto.")
    if source.count("draft.dispose();") != 2:
        raise RuntimeError("Esperava duas liberações manuais do draft no fluxo original.")
    if "_ItemDraftDialog" in source or "_ItemEditResult" in source:
        raise RuntimeError("A hipótese já parece aplicada; recusando transformação duplicada.")

    method_start = source.index("Future<void> _editItem(int index, {bool isNew = false}) async {")
    method_end = source.index("\nclass _ItemFields {", method_start)
    method = source[method_start:method_end]
    method = replace_once(method, OPENING, REPLACEMENT, "abertura do diálogo")
    method = replace_once(method, RESULT_TYPE, RESULT_TYPE_REPLACEMENT,
                          "tipo do resultado do diálogo")
    method = replace_once(method, REMOVE_POP, REMOVE_POP_REPLACEMENT, "ação remover")
    method = replace_once(method, CANCEL_POP, CANCEL_POP_REPLACEMENT, "ação cancelar")
    method = replace_once(method, SAVE_POP, SAVE_POP_REPLACEMENT, "captura dos valores ao salvar")
    method = replace_once(method, SAVE_RESULT_BRANCH, SAVE_RESULT_BRANCH_REPLACEMENT,
                          "consumo do resultado imutável")
    method = replace_once(method, UNMOUNTED_BRANCH, UNMOUNTED_REPLACEMENT,
                          "retorno após desmontagem da tela")
    method = replace_once(method, FINAL_DISPOSE, FINAL_DISPOSE_REPLACEMENT,
                          "liberação manual após cópia")
    result = source[:method_start] + method + source[method_end:]
    result = replace_once(result, "\nclass _NavItem extends StatelessWidget {",
                          HELPER + "\nclass _NavItem extends StatelessWidget {",
                          "ponto de inserção do proprietário do draft")

    if result.count("_ItemDraftDialog(") != 2:  # constructor declaration + invocation
        raise RuntimeError("Asserção final: wrapper do draft ausente ou duplicado.")
    if result.count("widget.draft.dispose();") != 1:
        raise RuntimeError("Asserção final: dispose não está exclusivamente no State auxiliar.")
    if "draft.dispose();" in result.replace("widget.draft.dispose();", ""):
        raise RuntimeError("Asserção final: restou dispose manual ou foi introduzido outro.")
    if "builder: (context, refresh) => AlertDialog(" not in result:
        raise RuntimeError("Asserção final: conteúdo/refresh visual do diálogo foi alterado.")
    if result.count("scrollable: true,") != source.count("scrollable: true,"):
        raise RuntimeError("Asserção final: scrollable: true dos fragmentos não foi preservado.")
    return result


def main() -> int:
    parser = argparse.ArgumentParser()
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--check", action="store_true",
                        help="validar e imprimir diff sem gravar (padrão)")
    action.add_argument("--apply", action="store_true",
                        help="gravar a hipótese; exige CI=true")
    args = parser.parse_args()

    root = Path.cwd()
    source_path = root / "lib" / "main.dart"
    if not (root / "pubspec.yaml").is_file() or not source_path.is_file():
        print("Execute na raiz do projeto Flutter (pubspec.yaml e lib/main.dart necessários).",
              file=sys.stderr)
        return 2

    original = source_path.read_text(encoding="utf-8")
    try:
        transformed = transform(original)
    except RuntimeError as error:
        print(f"ERRO: {error}", file=sys.stderr)
        return 1

    diff = "".join(difflib.unified_diff(
        original.splitlines(keepends=True), transformed.splitlines(keepends=True),
        fromfile="lib/main.dart (CI antes)", tofile="lib/main.dart (hipótese)",
    ))
    print(diff, end="")
    if not args.apply:
        print("\nValidação concluída; nenhum arquivo foi alterado.")
        return 0

    if os.environ.get("CI", "").lower() != "true":
        print("\nNão gravei: --apply só é permitido com CI=true.", file=sys.stderr)
        return 2
    source_path.write_text(transformed, encoding="utf-8")
    print("\nTransformação aplicada ao lib/main.dart temporário do CI.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
