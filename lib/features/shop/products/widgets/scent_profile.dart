import 'package:flutter/material.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';

/// Thông tin mùi hương lấy từ `products.scent`.
class ScentProfile extends StatelessWidget {
  const ScentProfile({super.key, required this.scent});

  final Map<String, dynamic> scent;

  String? _text(String key) {
    final value = scent[key];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  List<String> _list(String key) {
    final value = scent[key];
    return value is List ? value.map((e) => e.toString()).toList() : const [];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    final accords = _list('mui_chinh');
    final seasons = _list('mua');
    final styles = _list('phong_cach');
    final occasions = _list('dip');
    final timeOfDay = _text('thoi_diem');
    final mainNotes = _text('huong_chinh');
    final suits = _text('phu_hop');
    final howTo = _text('cach_dung');
    final rawEvolution = scent['dien_bien'];
    final evolutionMap =
        rawEvolution is Map ? rawEvolution : const <String, dynamic>{};
    String? stage(String key) {
      final value = evolutionMap[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    final evolution =
        <(String, String?, Color)>[
              ('Khi vừa xịt', stage('mo_dau'), colors.tertiary),
              ('Sau khoảng 30 phút', stage('khi_kho'), colors.primary),
              ('Cuối ngày', stage('luu_lai'), colors.secondary),
            ]
            .where((step) => step.$2 != null)
            .map((step) => (step.$1, step.$2!, step.$3))
            .toList();

    final tiers =
        <(String, String, String?, Color)>[
          ('Hương đầu', '5–15 phút', _text('huong_dau'), colors.tertiary),
          ('Hương giữa', '20–60 phút', _text('huong_giua'), colors.primary),
          ('Hương cuối', 'trên 6 giờ', _text('huong_cuoi'), colors.secondary),
        ].where((tier) => tier.$3 != null).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Thông tin mùi hương', style: theme.textTheme.titleLarge),
        SizedBox(height: insets.md),

        Wrap(
          spacing: insets.sm,
          runSpacing: insets.sm,
          children: [
            if (_text('luu_huong') case final value?)
              _Badge(icon: Icons.schedule, label: 'Lưu hương', value: value),
            if (_text('toa_huong') case final value?)
              _Badge(icon: Icons.waves, label: 'Toả hương', value: value),
            if (timeOfDay != null)
              _Badge(
                icon:
                    timeOfDay == 'Đêm'
                        ? Icons.nightlight_round
                        : timeOfDay == 'Ngày'
                        ? Icons.wb_sunny_outlined
                        : Icons.brightness_6_outlined,
                label: 'Thời điểm',
                value: timeOfDay,
              ),
            if (seasons.isNotEmpty)
              _Badge(
                icon: Icons.eco_outlined,
                label: 'Mùa',
                value: seasons.length == 4 ? 'Quanh năm' : seasons.join(', '),
              ),
          ],
        ),

        if (accords.isNotEmpty) ...[
          SizedBox(height: insets.lg),
          Text('Mùi hương chính', style: theme.textTheme.titleSmall),
          SizedBox(height: insets.sm),
          Wrap(
            spacing: insets.xs,
            runSpacing: insets.xs,
            children: [
              for (final (index, accord) in accords.indexed)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: insets.sm,
                    vertical: insets.xs,
                  ),
                  decoration: BoxDecoration(
                    // Mùi đầu danh sách có màu đậm nhất.
                    color: colors.primary.withValues(
                      alpha: (0.22 - index * 0.035).clamp(0.06, 0.22),
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(accord, style: theme.textTheme.labelMedium),
                ),
            ],
          ),
        ],

        SizedBox(height: insets.lg),
        Text('Tháp hương', style: theme.textTheme.titleSmall),
        SizedBox(height: insets.sm),
        if (mainNotes != null)
          _Tier(
            title: 'Nốt hương chính',
            timing: null,
            notes: mainNotes,
            color: colors.primary,
          )
        else
          for (final tier in tiers)
            _Tier(
              title: tier.$1,
              timing: tier.$2,
              notes: tier.$3!,
              color: tier.$4,
            ),

        if (evolution.isNotEmpty) ...[
          SizedBox(height: insets.lg),
          Text('Cảm nhận theo thời gian', style: theme.textTheme.titleSmall),
          SizedBox(height: insets.sm),
          for (final (index, step) in evolution.indexed)
            _Step(
              title: step.$1,
              text: step.$2,
              color: step.$3,
              last: index == evolution.length - 1,
            ),
        ],
        if (suits != null)
          _Advice(icon: Icons.person_outline, title: 'Hợp với ai', text: suits),
        if (howTo != null)
          _Advice(
            icon: Icons.tips_and_updates_outlined,
            title: 'Mẹo dùng',
            text: howTo,
          ),

        SizedBox(height: insets.md),
        _InfoTable(
          rows: [
            if (_text('nong_do') case final value?) ('Nồng độ', value),
            if (_text('nhom_huong') case final value?) ('Nhóm hương', value),
            if (styles.isNotEmpty) ('Phong cách', styles.join(', ')),
            if (occasions.isNotEmpty) ('Dịp sử dụng', occasions.join(', ')),
          ],
        ),
        SizedBox(height: insets.sm),
        Text(
          'Nốt hương theo trang chính hãng mykonos.vn. Lưu hương và toả hương là '
          'ước tính theo nồng độ; phần cảm nhận và mẹo dùng do shop viết để tham '
          'khảo. Mùi thực tế thay đổi tuỳ làn da và thời tiết.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: insets.sm, vertical: insets.xs),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(insets.sm),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: colors.primary),
          SizedBox(width: insets.xs),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Text(value, style: theme.textTheme.labelLarge),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tier extends StatelessWidget {
  const _Tier({
    required this.title,
    required this.timing,
    required this.notes,
    required this.color,
  });

  final String title;
  final String? timing;
  final String notes;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final insets = AppInsets.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: insets.sm),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(width: insets.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: title,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (timing != null)
                          TextSpan(
                            text: '  ·  $timing',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(notes, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoTable extends StatelessWidget {
  const _InfoTable({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(insets.sm),
      ),
      child: Column(
        children: [
          for (final (index, row) in rows.indexed)
            Container(
              color: index.isEven ? colors.surfaceContainerLow : null,
              padding: EdgeInsets.symmetric(
                horizontal: insets.sm,
                vertical: insets.sm,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(
                      row.$1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(row.$2, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.title,
    required this.text,
    required this.color,
    required this.last,
  });

  final String title;
  final String text;
  final Color color;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final insets = AppInsets.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                SizedBox(height: insets.xs / 2),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: color.withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: insets.sm),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : insets.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: insets.xs / 2),
                  Text(text, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Advice extends StatelessWidget {
  const _Advice({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(top: insets.md),
      padding: EdgeInsets.all(insets.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: colors.primary),
          SizedBox(width: insets.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                SizedBox(height: insets.xs / 2),
                Text(text, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
