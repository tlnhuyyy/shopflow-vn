import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:online_shop/features/admin/admin_review.dart';

import 'package:online_shop/utils/theme/tokens/app_palette.dart';

/// Số liệu lấy từ bảng `orders` qua RLS và được tổng hợp trên máy.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  static const _gioiHan = 1000;

  final _client = Supabase.instance.client;
  late Future<_ThongKe> _thongKe = _doSo();

  Future<_ThongKe> _doSo() async {
    final rows = await _client
        .from('orders')
        .select(
          'status, payment_status, total_vnd, created_at, requires_manual_review',
        )
        .order('created_at', ascending: false)
        .limit(_gioiHan);

    final theoTrangThai = <String, int>{};
    var tongDon = 0;
    var doanhThu = 0;
    var donHomNay = 0;
    var canTraSoat = 0;

    final homNay = DateTime.now().toLocal();
    final dauNgay = DateTime(homNay.year, homNay.month, homNay.day);

    for (final row in rows) {
      tongDon++;
      final trangThai = (row['status'] ?? '').toString();
      theoTrangThai[trangThai] = (theoTrangThai[trangThai] ?? 0) + 1;

      if (row['requires_manual_review'] == true) canTraSoat++;

      // Đếm theo ngày đặt đơn (`created_at`). Thời điểm thu tiền có thể rơi vào ngày khác.
      final tao =
          DateTime.tryParse((row['created_at'] ?? '').toString())?.toLocal();
      if (tao != null && !tao.isBefore(dauNgay)) donHomNay++;

      // Chỉ cộng tiền từ các đơn đã thanh toán.
      if ((row['payment_status'] ?? '').toString() == 'paid') {
        doanhThu += (row['total_vnd'] as num?)?.toInt() ?? 0;
      }
    }

    return _ThongKe(
      tongDon: tongDon,
      doanhThu: doanhThu,
      donHomNay: donHomNay,
      canTraSoat: canTraSoat,
      theoTrangThai: theoTrangThai,
      chamNguong: rows.length >= _gioiHan,
    );
  }

  Future<void> _taiLai() async {
    final future = _doSo();
    setState(() => _thongKe = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder đã hiện thông báo lỗi mạng bên dưới.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tổng quan'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _taiLai,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _taiLai,
        child: FutureBuilder<_ThongKe>(
          future: _thongKe,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24),
                children: const [
                  SizedBox(height: 80),
                  Icon(Icons.error_outline, size: 48),
                  SizedBox(height: 12),
                  Text(
                    'Không đọc được số liệu đơn hàng.\n'
                    'Kiểm tra mạng, hoặc tài khoản này có thể đã bị thu quyền quản trị.',
                    textAlign: TextAlign.center,
                  ),
                ],
              );
            }

            final so = snapshot.data!;
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _The(
                        nhan: 'Đơn đặt hôm nay',
                        so: '${so.donHomNay}',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _The(
                        nhan: 'Tổng tiền đã thu',
                        so: _tien(so.doanhThu),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _The(nhan: 'Tổng số đơn', so: '${so.tongDon}'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _The(
                        nhan: 'Cần tra soát',
                        so: '${so.canTraSoat}',
                        canChuY: so.canTraSoat > 0,
                        onTap:
                            () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AdminReviewScreen(),
                              ),
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Đơn theo trạng thái',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final trangThai in AppOrderStatus.values)
                  if ((so.theoTrangThai[trangThai.code] ?? 0) > 0)
                    ListTile(
                      dense: true,
                      title: Text(trangThai.label),
                      trailing: Text(
                        '${so.theoTrangThai[trangThai.code]}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                const SizedBox(height: 16),
                Text(
                  '${so.chamNguong ? 'Chỉ tính trên $_gioiHan đơn gần nhất. ' : 'Tính trên toàn bộ đơn hiện có. '}'
                  '"Tiền đã thu" cộng mọi đơn có trạng thái đã thanh toán, '
                  'kể cả đơn sau đó bị hủy hoặc đang chờ hoàn tiền. '
                  '"Đơn đặt hôm nay" đếm theo giờ máy này.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static String _tien(int vnd) {
    // Tách dấu âm trước khi nhóm chữ số để tránh định dạng sai.
    final am = vnd < 0;
    final s = vnd.abs().toString();
    final buf = StringBuffer(am ? '-' : '');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return '$buf đ';
  }
}

class _ThongKe {
  const _ThongKe({
    required this.tongDon,
    required this.doanhThu,
    required this.donHomNay,
    required this.canTraSoat,
    required this.theoTrangThai,
    required this.chamNguong,
  });

  final int tongDon;

  /// Tổng tiền của các đơn đã thu được (`payment_status = 'paid'`).
  final int doanhThu;

  /// Số đơn đặt trong ngày, tính theo `created_at`.
  final int donHomNay;

  final int canTraSoat;
  final Map<String, int> theoTrangThai;

  /// Chạm giới hạn đọc nên tổng có thể còn thiếu.
  final bool chamNguong;
}

class _The extends StatelessWidget {
  const _The({
    required this.nhan,
    required this.so,
    this.canChuY = false,
    this.onTap,
  });

  final String nhan;
  final String so;
  final bool canChuY;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final mau = Theme.of(context).colorScheme;
    return Card(
      color: canChuY ? mau.errorContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nhan, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              Text(
                so,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: canChuY ? mau.onErrorContainer : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
