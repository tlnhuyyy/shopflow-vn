import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:online_shop/utils/formatters/vnd.dart';
import 'package:online_shop/utils/helpers/models/monthly_sales_stats.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MonthlySalesController extends GetxController {
  final _client = Supabase.instance.client;

  /// Gộp các đơn đã thanh toán và chưa bị hủy theo tháng đặt đơn.
  Future<MonthlySalesStats> readMonth(DateTime month) async {
    final start = DateTime(month.year, month.month);
    final previous = DateTime(month.year, month.month - 1);
    final next = DateTime(month.year, month.month + 1);
    final current = await _totals(start, next);
    final prior = await _totals(previous, start);
    final label = DateFormat('yyyy-MM').format(start);
    final currentAverage = current.count == 0 ? 0 : (current.total + current.count ~/ 2) ~/ current.count;
    final priorAverage = prior.count == 0 ? 0 : (prior.total + prior.count ~/ 2) ~/ prior.count;
    return MonthlySalesStats(
      id: label,
      month: label,
      totalSales: current.total,
      totalOrders: current.count,
      visitors: 0,
      percentageGrowthTotalSales: _growth(current.total, prior.total),
      percentageGrowthTotalOrders: _growth(current.count, prior.count),
      percentageGrowthAverageOrderValue: _growth(currentAverage, priorAverage),
    );
  }

  double _growth(int current, int previous) => previous == 0 ? 0 : (current - previous) * 100 / previous;

  Future<({int total, int count})> _totals(DateTime start, DateTime end) async {
    const pageSize = 200;
    var offset = 0;
    var total = 0;
    var count = 0;
    while (true) {
      final rows = await _client.from('orders').select('total_vnd')
          .eq('payment_status', 'paid').neq('status', 'cancelled').eq('requires_manual_review', false)
          .gte('created_at', start.toUtc().toIso8601String())
          .lt('created_at', end.toUtc().toIso8601String())
          .order('id')
          .range(offset, offset + pageSize - 1);
      for (final row in rows) {
        total += readVnd(row['total_vnd']) ?? 0;
      }
      count += rows.length;
      if (rows.length < pageSize) return (total: total, count: count);
      offset += rows.length;
    }
  }
}
