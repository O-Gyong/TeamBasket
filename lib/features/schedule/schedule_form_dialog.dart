import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:material_ui/material_ui.dart';

/// 경기 일정 등록/수정 모달 다이얼로그 (`index.html #schedule-modal` 1:1 포팅).
class ScheduleFormDialog extends StatefulWidget {
  const ScheduleFormDialog({super.key, this.initialGame, this.now});

  final ScheduleGame? initialGame;
  final DateTime? now;

  static Future<ScheduleGame?> show(
    BuildContext context, {
    ScheduleGame? initialGame,
    DateTime? now,
  }) {
    return showDialog<ScheduleGame>(
      context: context,
      builder: (_) => ScheduleFormDialog(initialGame: initialGame, now: now),
    );
  }

  @override
  State<ScheduleFormDialog> createState() => _ScheduleFormDialogState();
}

class _ScheduleFormDialogState extends State<ScheduleFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _opponentController;
  late final TextEditingController _dateController;
  late final TextEditingController _timeStartController;
  late final TextEditingController _timeEndController;
  late final TextEditingController _locationController;
  late final TextEditingController _participantsController;
  late final TextEditingController _ourScoreController;
  late final TextEditingController _oppScoreController;

  late bool _finished;

  bool get _isEdit => widget.initialGame != null;

  @override
  void initState() {
    super.initState();
    final game = widget.initialGame;
    final today = widget.now ?? DateTime.now();
    final defaultDate =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    _opponentController = TextEditingController(text: game?.opponent ?? '');
    _dateController = TextEditingController(
      text: (game?.date.isNotEmpty ?? false) ? game!.date : defaultDate,
    );

    final (startTime, endTime) = splitTimeRange(game?.time ?? '');
    _timeStartController = TextEditingController(text: startTime);
    _timeEndController = TextEditingController(text: endTime);

    _locationController = TextEditingController(text: game?.location ?? '');
    _participantsController = TextEditingController(
      text: game?.participants ?? '',
    );
    _finished = game?.finished ?? false;
    _ourScoreController = TextEditingController(
      text: game?.ourScore?.toString() ?? '',
    );
    _oppScoreController = TextEditingController(
      text: game?.oppScore?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _opponentController.dispose();
    _dateController.dispose();
    _timeStartController.dispose();
    _timeEndController.dispose();
    _locationController.dispose();
    _participantsController.dispose();
    _ourScoreController.dispose();
    _oppScoreController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial =
        parseScheduleDate(_dateController.text) ?? widget.now ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      _dateController.text =
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _pickTime(TextEditingController target) async {
    TimeOfDay initial = const TimeOfDay(hour: 19, minute: 0);
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(target.text.trim());
    if (match != null) {
      final h = int.tryParse(match.group(1)!);
      final m = int.tryParse(match.group(2)!);
      if (h != null && m != null && h >= 0 && h < 24 && m >= 0 && m < 60) {
        initial = TimeOfDay(hour: h, minute: m);
      }
    }

    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    setState(() {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      target.text = '$hh:$mm';
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ourScore = _finished
        ? (int.tryParse(_ourScoreController.text.trim()) ?? 0)
        : null;
    final oppScore = _finished
        ? (int.tryParse(_oppScoreController.text.trim()) ?? 0)
        : null;

    final result = ScheduleGame(
      id: widget.initialGame?.id ?? '',
      opponent: _opponentController.text.trim(),
      date: _dateController.text.trim(),
      time: formatTimeRange(_timeStartController.text, _timeEndController.text),
      location: _locationController.text.trim(),
      participants: _participantsController.text.trim(),
      finished: _finished,
      ourScore: ourScore,
      oppScore: oppScore,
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
        constraints: const BoxConstraints(maxWidth: 520),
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
                      _isEdit ? '경기 일정 수정' : '새 경기 일정 등록',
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
                        key: const Key('field-schedule-opponent'),
                        controller: _opponentController,
                        decoration: const InputDecoration(
                          labelText: '상대 팀 이름 *',
                          hintText: '예: 스나이퍼스 BB',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? '상대 팀 이름을 입력해 주세요.'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('field-schedule-date'),
                        controller: _dateController,
                        decoration: InputDecoration(
                          labelText: '경기 일자 * (YYYY-MM-DD)',
                          hintText: '2026-12-20',
                          suffixIcon: IconButton(
                            tooltip: '날짜 선택',
                            onPressed: _pickDate,
                            icon: const Icon(Icons.calendar_today_outlined),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return '경기 일자를 입력해 주세요.';
                          }
                          if (parseScheduleDate(v) == null) {
                            return 'YYYY-MM-DD 형식으로 입력해 주세요.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              key: const Key('field-schedule-time-start'),
                              controller: _timeStartController,
                              decoration: InputDecoration(
                                labelText: '시작 시간 *',
                                hintText: '19:00',
                                suffixIcon: IconButton(
                                  tooltip: '시작 시간 선택',
                                  onPressed: () =>
                                      _pickTime(_timeStartController),
                                  icon: const Icon(
                                    Icons.access_time_rounded,
                                    size: 18,
                                  ),
                                ),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? '시작 시간 입력'
                                  : null,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              '~',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Expanded(
                            child: TextFormField(
                              key: const Key('field-schedule-time-end'),
                              controller: _timeEndController,
                              decoration: InputDecoration(
                                labelText: '종료 시간 *',
                                hintText: '21:00',
                                suffixIcon: IconButton(
                                  tooltip: '종료 시간 선택',
                                  onPressed: () =>
                                      _pickTime(_timeEndController),
                                  icon: const Icon(
                                    Icons.access_time_rounded,
                                    size: 18,
                                  ),
                                ),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? '종료 시간 입력'
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('field-schedule-location'),
                        controller: _locationController,
                        decoration: const InputDecoration(
                          labelText: '경기 장소 *',
                          hintText: '예: 인창체육관 (경기 구리시 인창동 123)',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? '경기 장소를 입력해 주세요.'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('field-schedule-participants'),
                        controller: _participantsController,
                        decoration: const InputDecoration(
                          labelText: '참가자 (쉼표로 구분)',
                          hintText: '예: 선수6, 선수1, 선수4',
                        ),
                      ),
                      const SizedBox(height: 10),
                      CheckboxListTile(
                        key: const Key('checkbox-schedule-finished'),
                        value: _finished,
                        onChanged: (v) {
                          setState(() {
                            _finished = v ?? false;
                          });
                        },
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: c.primary,
                        title: const Text('경기가 이미 종료됨 (점수 입력)'),
                      ),
                      if (_finished) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                key: const Key('field-schedule-our-score'),
                                controller: _ourScoreController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: '우리 팀 점수',
                                  hintText: '0',
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                key: const Key('field-schedule-opp-score'),
                                controller: _oppScoreController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: '상대 팀 점수',
                                  hintText: '0',
                                ),
                              ),
                            ),
                          ],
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
                              key: const Key('btn-save-schedule'),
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
