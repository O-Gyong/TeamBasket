import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/link_input_list.dart';
import 'package:team_basket/core/widgets/media_preview_grid.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:material_ui/material_ui.dart';

/// 스킬 추가/수정 모달 다이얼로그 (`index.html #skill-modal` 1:1 포팅).
class SkillFormDialog extends StatefulWidget {
  const SkillFormDialog({
    super.key,
    required this.onPickImages,
    this.initialSkill,
    this.suggestedCategories = const [],
  });

  final Future<List<MediaItem>> Function() onPickImages;
  final SkillItem? initialSkill;
  final List<String> suggestedCategories;

  static Future<SkillItem?> show(
    BuildContext context, {
    required Future<List<MediaItem>> Function() onPickImages,
    SkillItem? initialSkill,
    List<String> suggestedCategories = const [],
  }) {
    return showDialog<SkillItem>(
      context: context,
      builder: (_) => SkillFormDialog(
        onPickImages: onPickImages,
        initialSkill: initialSkill,
        suggestedCategories: suggestedCategories,
      ),
    );
  }

  @override
  State<SkillFormDialog> createState() => _SkillFormDialogState();
}

class _SkillFormDialogState extends State<SkillFormDialog> {
  static const List<String> _defaultCategoryChips = [
    '슈팅',
    '드리블',
    '패스',
    '수비',
    '팀 전술',
  ];

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _categoryController;
  late final TextEditingController _nameController;
  late final TextEditingController _descController;

  late List<String> _links;
  late List<MediaItem> _media;
  bool _isPickingMedia = false;

  bool get _isEdit => widget.initialSkill != null;

  List<String> get _categorySuggestions {
    final seen = <String>{};
    final result = <String>[];
    for (final c in [...widget.suggestedCategories, ..._defaultCategoryChips]) {
      final trimmed = c.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
    return result;
  }

  @override
  void initState() {
    super.initState();
    final skill = widget.initialSkill;
    _categoryController = TextEditingController(text: skill?.category ?? '');
    _nameController = TextEditingController(text: skill?.name ?? '');
    _descController = TextEditingController(text: skill?.desc ?? '');
    _links = List<String>.from(skill?.links ?? const []);
    _media = List<MediaItem>.from(skill?.media ?? const []);
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _handlePickImages() async {
    if (_isPickingMedia) return;
    setState(() => _isPickingMedia = true);
    try {
      final picked = await widget.onPickImages();
      if (!mounted) return;
      if (picked.isNotEmpty) {
        setState(() {
          _media = [..._media, ...picked];
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('사진을 불러오는 중 오류가 발생했습니다: $e')));
    } finally {
      if (mounted) {
        setState(() => _isPickingMedia = false);
      }
    }
  }

  void _removeMediaAt(int index) {
    setState(() {
      final copy = List<MediaItem>.from(_media)..removeAt(index);
      _media = copy;
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final category = _categoryController.text.trim().isEmpty
        ? '기타'
        : _categoryController.text.trim();

    final result = SkillItem(
      id: widget.initialSkill?.id ?? '',
      category: category,
      name: _nameController.text.trim(),
      desc: _descController.text.trim(),
      checked: widget.initialSkill?.checked ?? false,
      links: List<String>.unmodifiable(_links),
      media: List<MediaItem>.unmodifiable(_media),
    );

    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      backgroundColor: c.surfaceSolid,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(22, 16, 12, 16),
              decoration: BoxDecoration(
                color: c.bg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
                border: Border(bottom: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEdit ? '스킬 항목 수정' : '새로운 스킬 추가',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '닫기',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const Key('field-skill-category'),
                        controller: _categoryController,
                        decoration: const InputDecoration(
                          labelText: '카테고리',
                          hintText: '예: 슈팅, 드리블, 팀 전술 (미입력 시 기타)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final cat in _categorySuggestions)
                            ActionChip(
                              label: Text(cat),
                              labelStyle: TextStyle(
                                fontSize: 12,
                                color: c.textSecondary,
                              ),
                              backgroundColor: c.bg,
                              side: BorderSide(color: c.borderStrong),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              onPressed: () {
                                setState(() {
                                  _categoryController.text = cat;
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('field-skill-name'),
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: '스킬 이름 *',
                          hintText: '예: 풀업 점퍼',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? '스킬 이름을 입력해 주세요.'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('field-skill-desc'),
                        controller: _descController,
                        maxLines: 3,
                        minLines: 2,
                        decoration: const InputDecoration(
                          labelText: '상세 설명',
                          hintText: '예: 드리블 돌파 중 멈춰서 빠르고 안정적인 점퍼 쏘기',
                        ),
                      ),
                      const SizedBox(height: 16),
                      LinkInputList(
                        initialLinks: _links,
                        label: '참고 링크 (유튜브 등)',
                        hintText: '예: https://youtube.com/watch?v=...',
                        onChanged: (links) => _links = links,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '참고 사진 첨부',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('btn-pick-skill-media'),
                        onPressed: _isPickingMedia ? null : _handlePickImages,
                        icon: _isPickingMedia
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: c.primary,
                                ),
                              )
                            : const Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 18,
                              ),
                        label: Text(
                          _isPickingMedia ? '사진 불러오는 중...' : '참고 사진 첨부',
                        ),
                      ),
                      if (_media.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        MediaPreviewGrid(
                          items: _media
                              .map(
                                (m) => MediaPreviewItem(
                                  url: m.hasRemoteUrl ? m.url : null,
                                  bytes: m.bytes,
                                  type: m.type,
                                  name: m.name,
                                ),
                              )
                              .toList(growable: false),
                          onRemove: _removeMediaAt,
                        ),
                      ],
                      const SizedBox(height: 22),
                      Container(
                        padding: const EdgeInsets.only(top: 14),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: c.border)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('취소'),
                            ),
                            const SizedBox(width: 10),
                            FilledButton(
                              key: const Key('btn-save-skill'),
                              onPressed: _submit,
                              child: Text(_isEdit ? '수정 저장' : '스킬 항목 추가'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
