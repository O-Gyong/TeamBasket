import 'package:team_basket/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// 스킬·전술 등록/수정 모달에서 사용하는 복수 참고 링크 입력 위젯.
class LinkInputList extends StatefulWidget {
  const LinkInputList({
    super.key,
    required this.initialLinks,
    required this.onChanged,
    this.label = '참고 링크 (유튜브 / 기사 등)',
    this.hintText = 'https://...',
  });

  final List<String> initialLinks;
  final ValueChanged<List<String>> onChanged;
  final String label;
  final String hintText;

  @override
  State<LinkInputList> createState() => _LinkInputListState();
}

class _LinkInputListState extends State<LinkInputList> {
  final List<TextEditingController> _controllers = [];

  @override
  void initState() {
    super.initState();
    final seed = widget.initialLinks.isEmpty ? [''] : widget.initialLinks;
    for (final link in seed) {
      _controllers.add(_createController(link));
    }
  }

  TextEditingController _createController(String text) {
    final controller = TextEditingController(text: text);
    controller.addListener(_emitChange);
    return controller;
  }

  void _emitChange() {
    widget.onChanged(
      _controllers
          .map((c) => c.text.trim())
          .where((v) => v.isNotEmpty)
          .toList(growable: false),
    );
  }

  void _addLinkField() {
    setState(() {
      _controllers.add(_createController(''));
    });
  }

  void _removeLinkField(int index) {
    if (_controllers.length <= 1) {
      _controllers.first.clear();
      _emitChange();
      return;
    }
    final removed = _controllers.removeAt(index);
    removed.removeListener(_emitChange);
    removed.dispose();
    setState(() {});
    _emitChange();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.removeListener(_emitChange);
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              widget.label,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: c.textSecondary),
            ),
            TextButton.icon(
              onPressed: _addLinkField,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('링크 추가'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < _controllers.length; i++) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controllers[i],
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    prefixIcon: Icon(
                      Icons.link_rounded,
                      size: 18,
                      color: c.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: '링크 삭제',
                onPressed: () => _removeLinkField(i),
                icon: Icon(
                  Icons.remove_circle_outline_rounded,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
          if (i < _controllers.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}
