import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_event.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_state.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_history_bloc.dart';

class TrustScoreHistoryScreen extends StatefulWidget {
  const TrustScoreHistoryScreen({super.key});

  @override
  State<TrustScoreHistoryScreen> createState() => _TrustScoreHistoryScreenState();
}

class _TrustScoreHistoryScreenState extends State<TrustScoreHistoryScreen> {
  @override
  void initState() {
    super.initState();
    context.read<TrustHistoryBloc>().add(const LoadTrustHistory());
  }

  Future<void> _reload() async {
    final bloc = context.read<TrustHistoryBloc>();
    bloc.add(const LoadTrustHistory());
    context.read<ProfileBloc>().add(LoadProfileData());
    await bloc.stream
        .firstWhere((s) => !s.isLoading)
        .timeout(const Duration(seconds: 8), onTimeout: () => bloc.state);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Lịch sử Điểm Tín Nhiệm',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: BlocBuilder<TrustHistoryBloc, TrustHistoryState>(
        builder: (context, state) {
          final profileState = context.watch<ProfileBloc>().state;
          final currentScore = profileState is ProfileLoaded ? profileState.trustScore : null;
          final list = state.filteredItems;

          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                // Thẻ tổng quan gọn gàng
                Card(
                  elevation: 0,
                  color: theme.cardColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.15)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SummaryTile(
                            label: 'Điểm hiện tại',
                            value: currentScore != null ? '$currentScore / 200' : '--',
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Expanded(
                          child: _SummaryTile(
                            label: 'Tổng cộng',
                            value: '+${state.totalBonus}',
                            color: Colors.green,
                          ),
                        ),
                        Expanded(
                          child: _SummaryTile(
                            label: 'Tổng trừ',
                            value: '-${state.totalDeduction}',
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Bộ lọc gọn
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in const [
                        (TrustHistoryFilter.all, 'Tất cả'),
                        (TrustHistoryFilter.bonus, 'Cộng điểm'),
                        (TrustHistoryFilter.deduction, 'Trừ điểm'),
                        (TrustHistoryFilter.autoSystem, 'Hệ thống tự động'),
                        (TrustHistoryFilter.admin, 'Quản trị viên'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                            selected: state.filter == entry.$1,
                            onSelected: (_) => context
                                .read<TrustHistoryBloc>()
                                .add(ChangeTrustHistoryFilter(entry.$1)),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (state.isLoading && state.items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (state.errorMessage != null && state.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Column(
                      children: [
                        const Icon(Icons.error_outline, color: Colors.red, size: 40),
                        const SizedBox(height: 8),
                        Text(state.errorMessage!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _reload,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  )
                else if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 64),
                    child: Column(
                      children: [
                        Icon(
                          Icons.history_toggle_off,
                          size: 56,
                          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Chưa có biến động điểm tín nhiệm nào.',
                          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  )
                else
                  ...list.map((item) {
                    final Color deltaColor = item.isBonus
                        ? Colors.green
                        : (item.isDeduction ? Colors.red : Colors.orange);
                    final String deltaText =
                        item.pointsDelta > 0 ? '+${item.pointsDelta} đ' : '${item.pointsDelta} đ';
                    final String sourceTag = item.isAutoSystem ? 'Hệ thống tự động' : 'Admin';

                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 10),
                      color: theme.cardColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.15)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        leading: CircleAvatar(
                          backgroundColor: deltaColor.withValues(alpha: 0.12),
                          child: Icon(
                            item.isAutoSystem ? Icons.smart_toy_outlined : Icons.gavel_rounded,
                            color: deltaColor,
                            size: 20,
                          ),
                        ),
                        title: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                item.actionType,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              deltaText,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: deltaColor,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(item.reason, style: const TextStyle(fontSize: 12)),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  sourceTag,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  item.createdAt.toLocal().toString().substring(0, 16),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color),
        ),
      ],
    );
  }
}
