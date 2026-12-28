import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/state/app_store.dart';
import '../../core/state/store_scope.dart';
import '../../core/theme/novium_theme.dart';
import 'gradient_button.dart';
import 'novium_toast.dart';

Future<void> showExportSnapshotDialog(BuildContext context) async {
  final store = StoreScope.of(context);
  final json = store.exportSnapshotJson();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final palette = dialogContext.palette;
      return AlertDialog(
        scrollable: true,
        title: Row(
          children: [
            Icon(Icons.data_object_rounded, color: palette.accent),
            const SizedBox(width: 10),
            const Expanded(child: Text('Export snapshot')),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Novium sync JSON with a desktop-compatible block (configs, achievement caches, playtime totals and dashboard summary). API keys are omitted.',
                style: dialogContext.texts.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                constraints: const BoxConstraints(
                  minHeight: 140,
                  maxHeight: 300,
                ),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.border),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    json,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          NoviumButton(
            label: 'Copy JSON',
            icon: Icons.copy_rounded,
            compact: true,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: json));
              if (context.mounted) {
                showNoviumToast(
                  context,
                  'Snapshot copied to clipboard.',
                  success: true,
                );
              }
            },
          ),
        ],
      );
    },
  );
}

Future<void> showImportSnapshotDialog(BuildContext context) async {
  if (!context.mounted) return;
  final summary = await showDialog<ImportSummary>(
    context: context,
    builder: (_) => const _ImportSnapshotDialog(),
  );
  if (summary != null && context.mounted) {
    final warningSuffix = summary.warnings.isEmpty
        ? ''
        : ' ${summary.warnings.first}';
    showNoviumToast(
      context,
      '${summary.description}$warningSuffix',
      success: true,
    );
  }
}

class _ImportSnapshotDialog extends StatefulWidget {
  const _ImportSnapshotDialog();

  @override
  State<_ImportSnapshotDialog> createState() => _ImportSnapshotDialogState();
}

class _ImportSnapshotDialogState extends State<_ImportSnapshotDialog> {
  final _controller = TextEditingController();
  bool _merge = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not read from the clipboard.');
      }
      return;
    }
    if (!mounted) return;
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      setState(() => _error = 'Your clipboard does not contain text.');
      return;
    }
    setState(() {
      _controller.text = text;
      _error = null;
    });
  }

  Future<void> _import() async {
    if (_busy) return;
    final store = StoreScope.of(context);
    if (_controller.text.trim().isEmpty) {
      setState(() => _error = 'Paste a snapshot JSON first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final summary = await store.importSnapshotJson(
        _controller.text,
        merge: _merge,
      );
      if (mounted) Navigator.of(context).pop(summary);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = store.describeError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.file_upload_outlined, color: palette.accent),
          const SizedBox(width: 10),
          const Expanded(child: Text('Import snapshot')),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Paste a Novium sync snapshot, a desktop dashboard-summary.json, or a combined desktop export bundle.',
                style: context.texts.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                maxLines: 9,
                minLines: 6,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: InputDecoration(
                  hintText:
                      '{ "app": "Novium", "schema": "novium.sync.v1", ... }',
                  errorText: _error,
                  errorMaxLines: 3,
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy ? null : _paste,
                  icon: const Icon(Icons.content_paste_rounded, size: 16),
                  label: const Text('Paste from clipboard'),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceHigh.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Merge with my library',
                            style: context.texts.titleSmall?.copyWith(
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            _merge
                                ? 'Keeps existing games and adds snapshot data.'
                                : 'Replaces games and accounts in this library.',
                            style: context.texts.bodySmall?.copyWith(
                              color: palette.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      label: 'Merge with my library',
                      child: Switch(
                        value: _merge,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() => _merge = value),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        NoviumButton(
          label: _merge ? 'Import & merge' : 'Replace library',
          icon: Icons.download_done_rounded,
          compact: true,
          loading: _busy,
          variant: _merge
              ? NoviumButtonVariant.primary
              : NoviumButtonVariant.danger,
          onPressed: _import,
        ),
      ],
    );
  }
}
