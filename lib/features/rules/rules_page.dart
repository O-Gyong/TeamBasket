import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:team_basket/core/mvi/mvi.dart';
import 'package:team_basket/core/theme/app_colors.dart';
import 'package:team_basket/core/widgets/icf_badge.dart';
import 'package:team_basket/core/widgets/icf_card.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/rules/rules_bloc.dart';
import 'package:team_basket/features/rules/rules_effect.dart';
import 'package:team_basket/features/rules/rules_intent.dart';
import 'package:team_basket/features/rules/rules_state.dart';
import 'package:material_ui/material_ui.dart';

/// ICF 경기 규칙 탭 MVI 진입 페이지 (`index.html #rules` 1:1 포팅).
class RulesPage extends StatelessWidget {
  const RulesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<RulesBloc>(
      create: (context) =>
          RulesBloc(repository: context.read<TeamDataRepository>())
            ..dispatch(const RulesStarted()),
      child: const _RulesView(),
    );
  }
}

class _RulesView extends StatefulWidget {
  const _RulesView();

  @override
  State<_RulesView> createState() => _RulesViewState();
}

class _RulesViewState extends State<_RulesView> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _submitRule(RulesBloc bloc) {
    bloc.dispatch(
      RulesAddRequested(
        title: _titleController.text,
        desc: _descController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MviEffectListener<RulesBloc, RulesEffect>(
      onEffect: (context, effect) async {
        final bloc = context.read<RulesBloc>();
        switch (effect) {
          case RulesClearInputEffect():
            _titleController.clear();
            _descController.clear();
          case RulesConfirmDeleteEffect(:final rule):
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('로컬 규칙 삭제'),
                content: Text("'${rule.title}' 규칙을 리스트에서 삭제하시겠습니까?"),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('취소'),
                  ),
                  FilledButton(
                    key: const Key('btn-confirm-delete-rule'),
                    style: FilledButton.styleFrom(
                      backgroundColor: dialogContext.icfColors.danger,
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('삭제'),
                  ),
                ],
              ),
            );
            if (confirmed == true && context.mounted) {
              bloc.dispatch(RulesDeleteConfirmed(rule.id));
            }
          case RulesShowMessageEffect(:final message, :final isError):
            final c = context.icfColors;
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(message),
                  backgroundColor: isError ? c.danger : null,
                ),
              );
        }
      },
      child: BlocBuilder<RulesBloc, RulesState>(
        builder: (context, state) {
          final bloc = context.read<RulesBloc>();

          return LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 720;

              return SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BasicRulesSection(isWide: isWide),
                    const SizedBox(height: 18),
                    _LocalRulesSection(
                      rules: state.rules,
                      isSaving: state.isSaving,
                      isWide: isWide,
                      titleController: _titleController,
                      descController: _descController,
                      onAdd: () => _submitRule(bloc),
                      onDelete: (rule) =>
                          bloc.dispatch(RulesDeleteRequested(rule)),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _BasicRulesSection extends StatelessWidget {
  const _BasicRulesSection({required this.isWide});

  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final timeCard = _BasicRuleCard(
      title: '시간 관련 룰 (Time Rules)',
      icon: Icons.timer_outlined,
      items: const [
        ('24초 룰', '볼 획득 후 24초 이내에 슛 시도 (림을 맞아야 리셋).'),
        ('8초 룰', '백코트(자기 팀 수비구역)에서 8초 이내에 프론트코트로 공을 넘겨야 함.'),
        ('5초 룰', '볼을 쥐고 있는 선수는 5초 이내에 패스, 슛, 혹은 드리블을 해야 함. (인바운드 패스도 5초 제한).'),
        ('3초 룰', '공격수는 상대 팀 제한구역(페인트 존) 안에 연속해서 3초 이상 머무를 수 없음.'),
      ],
    );

    final foulCard = _BasicRuleCard(
      title: '파울 및 페널티 (Fouls)',
      icon: Icons.gavel_rounded,
      items: const [
        ('개인 파울', '한 경기 5회 파울 시 퇴장 (대회 규정에 따라 4회 퇴장 가능).'),
        ('팀 파울', '쿼터당 팀 누적 파울 4개부터(5개째부터) 상대 팀에 자유투 2개 부여.'),
        ('바이얼레이션', '파울 외 규칙 위반(워킹, 더블 드리블 등). 공격권이 상대방에게 넘어감.'),
      ],
    );

    return IcfCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '기본 경기 규칙 요약',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const IcfBadge(label: 'FIBA / 일반', variant: IcfBadgeVariant.cyan),
            ],
          ),
          const SizedBox(height: 16),
          if (isWide)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: timeCard),
                  const SizedBox(width: 14),
                  Expanded(child: foulCard),
                ],
              ),
            )
          else ...[
            timeCard,
            const SizedBox(height: 12),
            foulCard,
          ],
        ],
      ),
    );
  }
}

class _BasicRuleCard extends StatelessWidget {
  const _BasicRuleCard({
    required this.title,
    required this.icon,
    required this.items,
  });

  final String title;
  final IconData icon;
  final List<(String label, String detail)> items;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: c.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: c.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textSecondary, height: 1.5),
                      children: [
                        TextSpan(
                          text: '${items[i].$1}: ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        TextSpan(text: items[i].$2),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (i < items.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _LocalRulesSection extends StatelessWidget {
  const _LocalRulesSection({
    required this.rules,
    required this.isSaving,
    required this.isWide,
    required this.titleController,
    required this.descController,
    required this.onAdd,
    required this.onDelete,
  });

  final List<RuleItem> rules;
  final bool isSaving;
  final bool isWide;
  final TextEditingController titleController;
  final TextEditingController descController;
  final VoidCallback onAdd;
  final ValueChanged<RuleItem> onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.icfColors;

    final titleField = TextField(
      key: const Key('input-local-rule-title'),
      controller: titleController,
      decoration: const InputDecoration(
        labelText: '규칙 제목',
        hintText: '예: 경기 시간 규정',
      ),
    );

    final descField = TextField(
      key: const Key('input-local-rule-desc'),
      controller: descController,
      decoration: const InputDecoration(
        labelText: '규칙 설명',
        hintText: '예: 전/후반 각 10분, 데드타임 적용 없음',
      ),
      onSubmitted: (_) => onAdd(),
    );

    final addButton = FilledButton.icon(
      key: const Key('btn-add-local-rule'),
      onPressed: isSaving ? null : onAdd,
      icon: const Icon(Icons.add_rounded, size: 18),
      label: const Text('추가'),
    );

    return IcfCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '우리 대회용 로컬 규칙 & 메모',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '참가하려는 대회 특유의 로컬 규정이나 메모를 추가해보세요.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IcfBadge(
                label: '${rules.length}건',
                variant: IcfBadgeVariant.accent,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 3, child: titleField),
                const SizedBox(width: 10),
                Expanded(flex: 5, child: descField),
                const SizedBox(width: 10),
                addButton,
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                titleField,
                const SizedBox(height: 10),
                descField,
                const SizedBox(height: 10),
                addButton,
              ],
            ),
          const SizedBox(height: 18),
          if (rules.isEmpty)
            const IcfEmptyState(
              icon: Icons.rule_outlined,
              message: '등록된 로컬 규칙이 없습니다.',
            )
          else
            Column(
              children: [
                for (var i = 0; i < rules.length; i++) ...[
                  Container(
                    key: Key('local-rule-${rules[i].id}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: c.bg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '📌 ${rules[i].title}',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                rules[i].desc,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          key: Key('btn-delete-rule-${rules[i].id}'),
                          tooltip: '삭제',
                          onPressed: () => onDelete(rules[i]),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < rules.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
