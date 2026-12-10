import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Hiện đơn có cờ `requires_manual_review` hoặc còn đối soát VNPay.
/// Quản trị viên xử lý bên ngoài app rồi lưu kết quả vào lịch sử đơn.
class AdminReviewScreen extends StatefulWidget {
  const AdminReviewScreen({super.key});

  @override
  State<AdminReviewScreen> createState() => _AdminReviewScreenState();
}

class _Don {
  _Don.fromJson(Map<String, dynamic> j)
    : id = (j['order_id'] as num).toInt(),
      ma = j['order_code'] as String,
      khach = '${j['customer'] ?? '—'}',
      trangThai = '${j['status']}',
      thanhToan = '${j['payment_status']}',
      phuongThuc = '${j['method']}',
      tong = int.parse('${j['total_vnd']}'),
      lyDo = j['reason'] as String?,
      capNhat = DateTime.tryParse('${j['updated_at']}')?.toLocal(),
      giaoDich = List<Map<String, dynamic>>.from(
        (j['payments'] as List? ?? const []).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      ),
      doiSoat = List<Map<String, dynamic>>.from(
        (j['open_reconciliations'] as List? ?? const []).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      );

  final int id, tong;
  final String ma, khach, trangThai, thanhToan, phuongThuc;
  final String? lyDo;
  final DateTime? capNhat;
  final List<Map<String, dynamic>> giaoDich, doiSoat;
}

String _vnd(Object v) {
  final s = '$v';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '$b đ';
}

String _ngay(DateTime? d) {
  if (d == null) return '—';
  String h(int n) => n.toString().padLeft(2, '0');
  return '${h(d.day)}/${h(d.month)} ${h(d.hour)}:${h(d.minute)}';
}

const _trangThaiDon = {
  'pending_payment': 'Chờ thanh toán',
  'confirmed': 'Đã xác nhận',
  'shipping': 'Đang giao',
  'delivered': 'Đã giao',
  'completed': 'Hoàn tất',
  'cancelled': 'Đã huỷ',
};

const _trangThaiTien = {
  'unpaid': 'chưa thu tiền',
  'paid': 'đã thu tiền',
  'refund_pending': 'chờ hoàn tiền',
  'refunded': 'đã hoàn tiền',
};

const _lyDoDoiSoat = {
  'gateway_pending': 'VNPay báo đang xử lý',
  'reversed': 'Giao dịch bị đảo',
  'ipn_failed': 'IPN lỗi',
  'retry_requested': 'Khách bấm thanh toán lại',
};

class _AdminReviewScreenState extends State<AdminReviewScreen> {
  final _client = Supabase.instance.client;
  late Future<List<_Don>> _ds = _tai();

  Future<List<_Don>> _tai() async {
    final rows = await _client.rpc('admin_review_queue') as List;
    return rows
        .map((r) => _Don.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  Future<void> _lamMoi() async {
    final f = _tai();
    setState(() => _ds = f);
    try {
      await f;
    } catch (_) {
      // Giữ lỗi trong Future để FutureBuilder hiện nút Thử lại.
    }
  }

  Future<void> _xuLy(_Don don) async {
    final ghiChu = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('Đã xử lý ${don.ma}?'),
            content: TextField(
              controller: ghiChu,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Đã làm gì',
                hintText: 'VD: Đã hoàn 229.000 đ trên cổng VNPay ngày 11/12',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Huỷ'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Lưu'),
              ),
            ],
          ),
    );
    final note = ghiChu.text;
    ghiChu.dispose();
    if (ok != true || !mounted) return;
    try {
      await _client.rpc(
        'admin_resolve_review',
        params: {'p_order_id': don.id, 'p_note': note},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã đóng tra soát đơn ${don.ma}.')),
      );
      await _lamMoi();
    } catch (e) {
      if (!mounted) return;
      final m = e is PostgrestException ? e.message : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            m == 'REVIEW_NOTE_REQUIRED'
                ? 'Ghi rõ đã xử lý thế nào (ít nhất 5 ký tự).'
                : 'Không lưu được. Thử lại sau.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cần tra soát'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _lamMoi,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<_Don>>(
        future: _ds,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Không tải được danh sách.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _lamMoi,
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            );
          }
          final ds = snap.data ?? const <_Don>[];
          if (ds.isEmpty) {
            return const Center(child: Text('Không có đơn nào cần tra soát.'));
          }
          return RefreshIndicator(
            onRefresh: _lamMoi,
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: ds.length,
              itemBuilder: (context, i) {
                final don = ds[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                don.ma,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              _vnd(don.tong),
                              style: theme.textTheme.titleSmall,
                            ),
                          ],
                        ),
                        Text(
                          '${don.khach} · ${don.phuongThuc.toUpperCase()} · '
                          '${_trangThaiDon[don.trangThai] ?? don.trangThai}, ${_trangThaiTien[don.thanhToan] ?? don.thanhToan} · ${_ngay(don.capNhat)}',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (don.lyDo != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              don.lyDo!,
                              style: TextStyle(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                        for (final g in don.giaoDich)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Giao dịch ${g['txn_ref']}: ${g['status']}, ${_vnd(g['amount_vnd'] ?? 0)}'
                              '${g['vnp_transaction_no'] != null ? ', mã VNPay ${g['vnp_transaction_no']}' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        for (final r in don.doiSoat)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Đối soát mở (${r['txn_ref']}): '
                              '${_lyDoDoiSoat[r['reason']] ?? r['reason']}, đã hỏi ${r['attempts']} lần',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonalIcon(
                            onPressed: () => _xuLy(don),
                            icon: const Icon(Icons.task_alt),
                            label: const Text('Đã xử lý'),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
