import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Danh sách tài khoản lấy qua `admin_list_accounts` vì app không đọc trực tiếp được `auth.users`.
/// RPC kiểm quyền bằng `is_admin()`.
class AdminAccountsScreen extends StatefulWidget {
  const AdminAccountsScreen({super.key});

  @override
  State<AdminAccountsScreen> createState() => _AdminAccountsScreenState();
}

class _TaiKhoan {
  _TaiKhoan.fromJson(Map<String, dynamic> j)
    : email = (j['email'] ?? '') as String,
      ten = (j['full_name'] ?? '') as String,
      sdt = (j['phone'] ?? '') as String,
      laAdmin = j['role'] == 'admin',
      taoLuc = DateTime.tryParse('${j['created_at']}')?.toLocal(),
      daXacNhan = j['email_confirmed_at'] != null,
      dangNhapCuoi = DateTime.tryParse('${j['last_sign_in_at']}')?.toLocal();

  final String email, ten, sdt;
  final bool laAdmin, daXacNhan;
  final DateTime? taoLuc, dangNhapCuoi;
}

enum _Loc { tatCa, chuaXacNhan, admin }

class _AdminAccountsScreenState extends State<AdminAccountsScreen> {
  late Future<List<_TaiKhoan>> _ds = _tai();
  _Loc _loc = _Loc.tatCa;

  Future<List<_TaiKhoan>> _tai() async {
    final rows =
        await Supabase.instance.client.rpc('admin_list_accounts') as List;
    return rows
        .map((r) => _TaiKhoan.fromJson(Map<String, dynamic>.from(r as Map)))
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

  static String _ngay(DateTime? d) {
    if (d == null) return '—';
    String h(int n) => n.toString().padLeft(2, '0');
    return '${h(d.day)}/${h(d.month)}/${d.year} ${h(d.hour)}:${h(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tài khoản đăng ký'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _lamMoi,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<_TaiKhoan>>(
        future: _ds,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Không tải được danh sách tài khoản.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _lamMoi,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            );
          }
          final tatCa = snap.data ?? const <_TaiKhoan>[];
          final chuaXacNhan = tatCa.where((t) => !t.daXacNhan).length;
          final soAdmin = tatCa.where((t) => t.laAdmin).length;
          final hienThi = switch (_loc) {
            _Loc.tatCa => tatCa,
            _Loc.chuaXacNhan => tatCa.where((t) => !t.daXacNhan).toList(),
            _Loc.admin => tatCa.where((t) => t.laAdmin).toList(),
          };

          return RefreshIndicator(
            onRefresh: _lamMoi,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                // Giữ ba ô cao bằng nhau dù nhãn dài ngắn khác nhau.
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SoLieu(nhan: 'Tổng tài khoản', so: tatCa.length),
                      const SizedBox(width: 8),
                      _SoLieu(nhan: 'Chưa xác nhận email', so: chuaXacNhan),
                      const SizedBox(width: 8),
                      _SoLieu(nhan: 'Quản trị viên', so: soAdmin),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SegmentedButton<_Loc>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _Loc.tatCa,
                      label: Text(
                        'Tất cả',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment(
                      value: _Loc.chuaXacNhan,
                      label: Text(
                        'Chưa xác nhận',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment(
                      value: _Loc.admin,
                      label: Text(
                        'Quản trị',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  selected: {_loc},
                  onSelectionChanged: (s) => setState(() => _loc = s.first),
                ),
                const SizedBox(height: 8),
                if (hienThi.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: Text('Không có tài khoản nào.')),
                  ),
                for (final t in hienThi)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Icon(
                          t.laAdmin
                              ? Icons.admin_panel_settings
                              : Icons.person_outline,
                        ),
                      ),
                      title: Text(
                        t.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              if (t.ten.isNotEmpty) t.ten,
                              if (t.sdt.isNotEmpty) t.sdt,
                              'Đăng ký: ${_ngay(t.taoLuc)}',
                              'Đăng nhập gần nhất: ${_ngay(t.dangNhapCuoi)}',
                            ].join('\n'),
                          ),
                          const SizedBox(height: 6),
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              t.daXacNhan ? 'Đã xác nhận' : 'Chưa xác nhận',
                            ),
                            backgroundColor:
                                t.daXacNhan
                                    ? theme.colorScheme.secondaryContainer
                                    : theme.colorScheme.errorContainer,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SoLieu extends StatelessWidget {
  const _SoLieu({required this.nhan, required this.so});
  final String nhan;
  final int so;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$so',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(nhan, style: theme.textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}
