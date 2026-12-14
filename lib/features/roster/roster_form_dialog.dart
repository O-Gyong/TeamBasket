import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/media_preview_grid.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:material_ui/material_ui.dart';

/// 선수 등록/수정 모달 다이얼로그 (`index.html #roster-modal` 1:1 포팅).
class RosterFormDialog extends StatefulWidget {
  const RosterFormDialog({
    super.key,
    required this.onPickImages,
    this.initialPlayer,
  });

  final Future<List<MediaItem>> Function() onPickImages;
  final RosterPlayer? initialPlayer;

  static Future<RosterPlayer?> show(
    BuildContext context, {
    required Future<List<MediaItem>> Function() onPickImages,
    RosterPlayer? initialPlayer,
  }) {
    return showDialog<RosterPlayer>(
      context: context,
      builder: (_) => RosterFormDialog(
        onPickImages: onPickImages,
        initialPlayer: initialPlayer,
      ),
    );
  }

  @override
  State<RosterFormDialog> createState() => _RosterFormDialogState();
}

class _RosterFormDialogState extends State<RosterFormDialog> {
  static const List<(String value, String label)> _positionOptions = [
    ('가드', '가드 (G)'),
    ('포워드', '포워드 (F)'),
    ('센터', '센터 (C)'),
    ('PG', 'PG (포인트 가드)'),
    ('SG', 'SG (슈팅 가드)'),
    ('SF', 'SF (스몰 포워드)'),
    ('PF', 'PF (파워 포워드)'),
    ('C', 'C (센터)'),
  ];

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _numberController;
  late String _selectedPosition;
  late List<MediaItem> _media;
  bool _isPickingMedia = false;

  bool get _isEdit => widget.initialPlayer != null;

  List<(String value, String label)> get _effectivePositionOptions {
    final exists = _positionOptions.any((o) => o.$1 == _selectedPosition);
    if (exists || _selectedPosition.isEmpty) return _positionOptions;
    return [(_selectedPosition, _selectedPosition), ..._positionOptions];
  }

  @override
  void initState() {
    super.initState();
    final player = widget.initialPlayer;
    _nameController = TextEditingController(text: player?.name ?? '');
    _numberController = TextEditingController(text: player?.number ?? '');
    _selectedPosition = (player?.position.trim().isNotEmpty ?? false)
        ? player!.position.trim()
        : _positionOptions.first.$1;
    _media = List<MediaItem>.from(player?.media ?? const []);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _numberController.dispose();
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

    final result = RosterPlayer(
      id: widget.initialPlayer?.id ?? '',
      name: _nameController.text.trim(),
      number: _numberController.text.trim(),
      position: _selectedPosition,
      height: widget.initialPlayer?.height ?? '',
      strengths: widget.initialPlayer?.strengths ?? '',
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
        constraints: const BoxConstraints(maxWidth: 500),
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
                      _isEdit ? '선수 정보 수정' : '선수 정보 등록',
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
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              key: const Key('field-roster-name'),
                              controller: _nameController,
                              decoration: const InputDecoration(
                                labelText: '이름 *',
                                hintText: '예: 홍길동',
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? '이름을 입력해 주세요.'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              key: const Key('field-roster-number'),
                              controller: _numberController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: '등번호 *',
                                hintText: '23',
                              ),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return '등번호 입력';
                                }
                                final parsed = int.tryParse(v.trim());
                                if (parsed == null ||
                                    parsed < 0 ||
                                    parsed > 99) {
                                  return '0~99 숫자';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        key: const Key('field-roster-position'),
                        initialValue: _selectedPosition,
                        decoration: const InputDecoration(labelText: '포지션 *'),
                        items: [
                          for (final opt in _effectivePositionOptions)
                            DropdownMenuItem<String>(
                              value: opt.$1,
                              child: Text(opt.$2),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _selectedPosition = value);
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '프로필 사진 첨부',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('btn-pick-roster-media'),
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
                            : const Icon(Icons.photo_camera_outlined, size: 18),
                        label: Text(
                          _isPickingMedia ? '사진 불러오는 중...' : '프로필 사진 첨부',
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
                              key: const Key('btn-save-roster'),
                              onPressed: _submit,
                              child: const Text('저장'),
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
