import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import '../../domain/tag_editor.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/widgets.dart';
import 'logic/file_name_pattern.dart';
import 'logic/tag_form.dart';
import 'tag_editor_ports.dart';
import 'tag_editor_report.dart';
import 'tag_editor_widgets.dart';

/// Default pattern offered by «Из имени файла».
const String defaultFileNamePattern = '%artist% - %title%';

enum _Phase { loading, error, editing, preview, writing, report }

/// Batch tag editor (§10.2, screen 04). [trackIds] are in selection order.
class TagEditorScreen extends ConsumerStatefulWidget {
  const TagEditorScreen({super.key, required this.trackIds});

  static const String location = '/tags';

  final List<int> trackIds;

  @override
  ConsumerState<TagEditorScreen> createState() => _TagEditorScreenState();
}

class _TagEditorScreenState extends ConsumerState<TagEditorScreen> {
  final Map<TagKey, TextEditingController> _controllers = {for (final k in TagKey.values) k: TextEditingController()};
  _Phase _phase = _Phase.loading;
  TagFormState? _form;
  Uint8List? _initialCover;
  BatchInfo? _lastBatch;
  BatchReport? _report;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TagEditorRepository get _repo => ref.read(tagEditorRepositoryProvider);

  Future<void> _load() async {
    try {
      final tracks = await _repo.loadTracks(widget.trackIds);
      if (tracks.isEmpty) throw StateError('no tracks');
      final form = TagFormState.fromTracks(tracks);
      final sameCover = tracks.every((t) => t.coverRef == tracks.first.coverRef);
      final cover = sameCover ? await _repo.trackCover(tracks.first.id) : null;
      final last = await _repo.lastBatchInfo();
      if (!mounted) return;
      setState(() {
        _form = form;
        _initialCover = cover;
        _lastBatch = last;
        _phase = _Phase.editing;
      });
      _syncControllers();
    } on Object {
      if (mounted) setState(() => _phase = _Phase.error);
    }
  }

  void _syncControllers() {
    final form = _form!;
    for (final k in TagKey.values) {
      final text = form.field(k).text;
      final c = _controllers[k]!;
      if (c.text != text) {
        c.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
    }
  }

  void _setForm(TagFormState form) {
    setState(() => _form = form);
    _syncControllers();
  }

  void _onText(TagKey key, String text) => setState(() => _form = _form!.withText(key, text));

  Future<void> _pickGallery() async {
    final bytes = await ref.read(tagImagePickerProvider).pickImage();
    if (bytes != null && mounted) {
      _setForm(_form!.withCover(CoverOpSet(bytes)));
    }
  }

  Future<void> _copyCover() async {
    final form = _form!;
    final track = await showModalBottomSheet<Track>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => AppBottomSheet(
        title: context.l10n.tagEditorPickTrackTitle,
        child: Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final t in form.tracks)
                ListTile(
                  key: ValueKey('pick-${t.id}'),
                  title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(t.displayArtist, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.of(context).pop(t),
                ),
            ],
          ),
        ),
      ),
    );
    if (track == null || !mounted) return;
    final bytes = await _repo.trackCover(track.id);
    if (!mounted) return;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.tagEditorTrackNoCover)));
      return;
    }
    _setForm(_form!.withCover(CoverOpSet(bytes)));
  }

  Future<void> _fromFileName() async {
    final pattern = await showDialog<FileNamePattern>(context: context, builder: (_) => const _PatternDialog());
    if (pattern == null || !mounted) return;
    final result = _form!.fromFileName(pattern);
    _setForm(result.state);
    final l10n = context.l10n;
    final msg = result.matched == 0
        ? l10n.tagEditorTemplateNoMatch
        : l10n.tagEditorTemplateResult(result.matched, result.total);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _write() async {
    final edits = _form!.toEdits();
    setState(() => _phase = _Phase.writing);
    BatchReport report;
    try {
      report = await _repo.apply(edits);
    } on Object catch (e) {
      report = BatchReport(
        batchId: '',
        outcomes: [for (final t in _form!.tracks) TrackOutcome(trackId: t.id, path: t.path, error: e.toString())],
      );
    }
    final last = await _safeLastBatch();
    if (!mounted) return;
    setState(() {
      _report = report;
      _lastBatch = last;
      _phase = _Phase.report;
    });
  }

  Future<BatchInfo?> _safeLastBatch() async {
    try {
      return await _repo.lastBatchInfo();
    } on Object {
      return null;
    }
  }

  Future<void> _undo() async {
    final info = _lastBatch!;
    final l10n = context.l10n;
    final when = MaterialLocalizations.of(context).formatShortDate(info.createdAt);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.tagEditorUndoConfirm(l10n.commonTracks(info.trackCount), when)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          TextButton(
            key: const ValueKey('undo-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.tagEditorRestore),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _phase = _Phase.writing);
    BatchReport report;
    try {
      report = await _repo.undoLast();
    } on Object catch (e) {
      report = BatchReport(
        batchId: info.batchId,
        isUndo: true,
        outcomes: [TrackOutcome(trackId: -1, path: '', error: e.toString())],
      );
    }
    final last = await _safeLastBatch();
    if (!mounted) return;
    setState(() {
      _report = report;
      _lastBatch = last;
      _phase = _Phase.report;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final form = _form;
    final count = form?.tracks.length ?? widget.trackIds.length;
    final title = l10n.tagEditorTitle(l10n.commonTracks(count));
    final Widget body;
    switch (_phase) {
      case _Phase.loading:
        body = const Center(child: CircularProgressIndicator());
      case _Phase.error:
        body = Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s24),
            child: Text(l10n.tagEditorLoadError, style: AppTypography.body.copyWith(color: t.textSecondary)),
          ),
        );
      case _Phase.editing:
        body = _editing(context, form!);
      case _Phase.preview:
        body = _preview(context, form!);
      case _Phase.writing:
        body = Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: AppSpacing.s16),
              Text(l10n.tagEditorWriting, style: AppTypography.body.copyWith(color: t.textSecondary)),
            ],
          ),
        );
      case _Phase.report:
        body = TagEditorReport(report: _report!, onDone: () => Navigator.of(context).maybePop());
    }
    final backToEditing = _phase == _Phase.preview;
    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        children: [
          TagEditorAppBar(
            title: _phase == _Phase.report
                ? (_report!.isUndo ? l10n.tagEditorUndoneTitle : l10n.tagEditorReportTitle)
                : title,
            subtitle: _phase == _Phase.editing ? l10n.tagEditorChangedFields(form!.changedFieldCount) : null,
            backLabel: l10n.commonBack,
            onBack: backToEditing ? () => setState(() => _phase = _Phase.editing) : null,
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _editing(BuildContext context, TagFormState form) {
    final l10n = context.l10n;
    final previews = form.preview();
    final canSave = previews.isNotEmpty && !form.hasInvalid;
    Widget field(TagKey k, String label) {
      final f = form.field(k);
      return TagTextField(
        fieldKey: k,
        label: label,
        controller: _controllers[k]!,
        state: f,
        mixedHint: l10n.tagEditorMixed,
        errorText: f.invalid ? l10n.tagEditorInvalidNumber : null,
        onChanged: (v) => _onText(k, v),
      );
    }

    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: AppSpacing.s12),
        Expanded(child: b),
      ],
    );

    const gap = SizedBox(height: AppSpacing.s14);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, AppSpacing.s16),
            children: [
              TagCoverArea(
                cover: form.cover,
                initial: _initialCover == null ? null : MemoryImage(_initialCover!),
                seed: '${form.tracks.first.id}',
                onGallery: _pickGallery,
                onCopy: _copyCover,
                onRemove: () => _setForm(form.withCover(CoverOp.remove)),
              ),
              gap,
              field(TagKey.artist, l10n.tagEditorArtist),
              gap,
              field(TagKey.albumArtist, l10n.tagEditorAlbumArtist),
              gap,
              field(TagKey.album, l10n.tagEditorAlbum),
              gap,
              field(TagKey.title, l10n.tagEditorTrackTitle),
              gap,
              pair(field(TagKey.year, l10n.tagEditorYear), field(TagKey.genre, l10n.tagEditorGenre)),
              gap,
              pair(field(TagKey.trackNo, l10n.tagEditorTrackNo), field(TagKey.discNo, l10n.tagEditorDiscNo)),
              gap,
              Wrap(
                spacing: AppSpacing.s8,
                runSpacing: AppSpacing.s8,
                children: [
                  TagPill(
                    key: const ValueKey('pill-numbers'),
                    label: l10n.tagEditorNumberSequentially,
                    onTap: () => _setForm(form.numberSequentially()),
                  ),
                  TagPill(
                    key: const ValueKey('pill-filename'),
                    label: l10n.tagEditorFromFileName,
                    onTap: _fromFileName,
                  ),
                ],
              ),
              if (previews.isNotEmpty) ...[
                gap,
                TagCard(
                  key: const ValueKey('preview-card'),
                  heading: l10n.tagEditorPreview,
                  onTap: canSave ? () => setState(() => _phase = _Phase.preview) : null,
                  children: [
                    for (final p in previews.take(2))
                      DiffLineText(prefix: p.track.title, line: p.lines.isEmpty ? null : p.lines.first),
                    if (previews.length > 2)
                      Text(
                        l10n.tagEditorAndMore(previews.length - 2),
                        style: AppTypography.caption.copyWith(color: context.tokens.textTertiary),
                      ),
                  ],
                ),
              ],
              if (_lastBatch != null) ...[
                gap,
                TagPill(key: const ValueKey('undo-last'), label: l10n.tagEditorUndoLast, onTap: _undo),
              ],
            ],
          ),
        ),
        TagBottomBar(
          secondaryLabel: l10n.commonCancel,
          onSecondary: () => Navigator.of(context).maybePop(),
          primaryLabel: l10n.tagEditorSaveToFiles(previews.length),
          onPrimary: canSave ? () => setState(() => _phase = _Phase.preview) : null,
        ),
      ],
    );
  }

  Widget _preview(BuildContext context, TagFormState form) {
    final l10n = context.l10n;
    final t = context.tokens;
    final previews = form.preview();
    return Column(
      children: [
        Expanded(
          child: ListView(
            key: const ValueKey('preview-list'),
            padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.s8, AppSpacing.gutter, AppSpacing.s16),
            children: [
              Text(l10n.tagEditorPreviewTitle, style: AppTypography.sectionTitle.copyWith(color: t.textPrimary)),
              const SizedBox(height: AppSpacing.s10),
              if (previews.isEmpty)
                Text(l10n.tagEditorNoChanges, style: AppTypography.body.copyWith(color: t.textSecondary)),
              for (final p in previews)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s10),
                  child: TagCard(
                    heading: p.track.title,
                    children: [
                      for (final line in p.lines) DiffLineText(prefix: _keyLabel(l10n, line.key), line: line),
                      if (p.cover is CoverOpSet)
                        Text(
                          l10n.tagEditorCoverReplacedLine,
                          style: AppTypography.caption.copyWith(color: t.accentLight),
                        ),
                      if (p.cover is CoverOpRemove)
                        Text(
                          l10n.tagEditorCoverRemovedLine,
                          style: AppTypography.caption.copyWith(color: t.accentLight),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        TagBottomBar(
          secondaryLabel: l10n.commonBack,
          onSecondary: () => setState(() => _phase = _Phase.editing),
          primaryLabel: l10n.tagEditorWrite,
          onPrimary: previews.isEmpty ? null : _write,
        ),
      ],
    );
  }
}

String _keyLabel(AppLocalizations l10n, TagKey key) => switch (key) {
  TagKey.title => l10n.tagEditorTrackTitle,
  TagKey.artist => l10n.tagEditorArtist,
  TagKey.albumArtist => l10n.tagEditorAlbumArtist,
  TagKey.album => l10n.tagEditorAlbum,
  TagKey.year => l10n.tagEditorYear,
  TagKey.genre => l10n.tagEditorGenre,
  TagKey.trackNo => l10n.tagEditorTrackNo,
  TagKey.discNo => l10n.tagEditorDiscNo,
};

/// Pattern entry for «Из имени файла».
class _PatternDialog extends StatefulWidget {
  const _PatternDialog();

  @override
  State<_PatternDialog> createState() => _PatternDialogState();
}

class _PatternDialogState extends State<_PatternDialog> {
  final _controller = TextEditingController(text: defaultFileNamePattern);
  bool _invalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _apply() {
    final p = FileNamePattern.tryParse(_controller.text);
    if (p == null) {
      setState(() => _invalid = true);
    } else {
      Navigator.of(context).pop(p);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.tagEditorFromFileName),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('pattern-field'),
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.tagEditorPatternLabel,
                errorText: _invalid ? l10n.tagEditorPatternInvalid : null,
              ),
              onChanged: (_) => setState(() => _invalid = false),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(l10n.tagEditorPatternHelp, style: AppTypography.caption),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        TextButton(key: const ValueKey('pattern-apply'), onPressed: _apply, child: Text(l10n.tagEditorApplyTemplate)),
      ],
    );
  }
}
