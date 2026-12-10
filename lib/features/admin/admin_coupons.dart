import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Các RPC quản lý mã giảm giá tự kiểm quyền bằng `is_admin()`.
class AdminCouponsScreen extends StatefulWidget {
  const AdminCouponsScreen({super.key});

  @override
  State<AdminCouponsScreen> createState() => _AdminCouponsScreenState();
}

class _Ma {
  _Ma.fromJson(Map<String, dynamic> j)
    : code = j['code'] as String,
      loai = j['type'] as String,
      phanTram = (j['percent_off'] as num?)?.toInt(),
      soTien = _so(j['amount_off_vnd']),
      giamToiDa = _so(j['max_discount_vnd']),
      donToiThieu = _so(j['min_order_vnd']) ?? 0,
      batDau = DateTime.parse('${j['starts_at']}').toLocal(),
      ketThuc = DateTime.parse('${j['ends_at']}').toLocal(),
      gioiHan = _so(j['usage_limit']),
      daDung = _so(j['used_count']) ?? 0,
      dangGiu = _so(j['holds']) ?? 0,
      batBat = j['is_active'] == true;

  static int? _so(Object? v) => v == null ? null : int.parse('$v');

  final String code, loai;
  final int? phanTram, soTien, giamToiDa, gioiHan;
  final int donToiThieu, daDung, dangGiu;
  final DateTime batDau, ketThuc;
  final bool batBat;

  bool get hetHan => DateTime.now().isAfter(ketThuc);

  String get moTa => switch (loai) {
    'percent' =>
      'Giảm $phanTram%${giamToiDa != null ? ', tối đa ${_vnd(giamToiDa!)}' : ''}',
    'fixed' => 'Giảm ${_vnd(soTien ?? 0)}',
    _ =>
      'Miễn phí vận chuyển${giamToiDa != null ? ', tối đa ${_vnd(giamToiDa!)}' : ''}',
  };
}

String _vnd(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '$b đ';
}

String _ngay(DateTime d) {
  String h(int n) => n.toString().padLeft(2, '0');
  return '${h(d.day)}/${h(d.month)}/${d.year}';
}

String _loiMa(Object e) {
  final m = e is PostgrestException ? e.message : '$e';
  return switch (m) {
    'FORBIDDEN' => 'Tài khoản này không có quyền quản trị.',
    'COUPON_CODE_INVALID' => 'Mã chỉ gồm chữ in hoa và số, dài 3–20 ký tự.',
    'COUPON_TYPE_LOCKED' => 'Mã đã có người dùng nên không đổi loại được.',
    'COUPON_LIMIT_BELOW_USED' =>
      'Giới hạn lượt không được nhỏ hơn số lượt đã dùng.',
    'COUPON_DATA_INVALID' =>
      'Dữ liệu chưa hợp lệ: kiểm tra phần trăm (1–100), số tiền > 0, ngày kết thúc sau ngày bắt đầu.',
    'COUPON_NOT_FOUND' => 'Không tìm thấy mã này.',
    _ => 'Không lưu được. Thử lại sau.',
  };
}

class _AdminCouponsScreenState extends State<AdminCouponsScreen> {
  final _client = Supabase.instance.client;
  late Future<List<_Ma>> _ds = _tai();

  Future<List<_Ma>> _tai() async {
    final rows = await _client.rpc('admin_list_coupons') as List;
    return rows
        .map((r) => _Ma.fromJson(Map<String, dynamic>.from(r as Map)))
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

  void _bao(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _batTat(_Ma ma, bool bat) async {
    try {
      await _client.rpc(
        'admin_set_coupon_active',
        params: {'p_code': ma.code, 'p_active': bat},
      );
      _bao(bat ? 'Đã bật mã ${ma.code}.' : 'Đã tắt mã ${ma.code}.');
      await _lamMoi();
    } catch (e) {
      _bao(_loiMa(e));
    }
  }

  Future<void> _moForm([_Ma? ma]) async {
    final daLuu = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FormMa(ma: ma),
    );
    if (daLuu == true) {
      _bao(ma == null ? 'Đã tạo mã mới.' : 'Đã lưu mã ${ma.code}.');
      await _lamMoi();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mã giảm giá'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _lamMoi,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _moForm(),
        icon: const Icon(Icons.add),
        label: const Text('Tạo mã'),
      ),
      body: FutureBuilder<List<_Ma>>(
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
                  const Text('Không tải được danh sách mã.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _lamMoi,
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            );
          }
          final ds = snap.data ?? const <_Ma>[];
          if (ds.isEmpty) {
            return const Center(child: Text('Chưa có mã nào.'));
          }
          return RefreshIndicator(
            onRefresh: _lamMoi,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: ds.length,
              itemBuilder: (context, i) {
                final ma = ds[i];
                final luot =
                    ma.gioiHan == null
                        ? '${ma.daDung} lượt đã dùng (không giới hạn)'
                        : '${ma.daDung}/${ma.gioiHan} lượt đã dùng';
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _moForm(ma),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            ma.loai == 'freeship'
                                ? Icons.local_shipping_outlined
                                : ma.loai == 'percent'
                                ? Icons.percent
                                : Icons.sell_outlined,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ma.code,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(ma.moTa),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if (ma.donToiThieu > 0)
                                      'Đơn từ ${_vnd(ma.donToiThieu)}',
                                    '${_ngay(ma.batDau)} – ${_ngay(ma.ketThuc)}',
                                    luot,
                                    if (ma.dangGiu > 0)
                                      '${ma.dangGiu} đơn đang giữ mã',
                                  ].join(' · '),
                                  style: theme.textTheme.bodySmall,
                                ),
                                if (ma.hetHan)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Đã hết hạn',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: theme.colorScheme.error,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Switch(
                            value: ma.batBat,
                            onChanged: (v) => _batTat(ma, v),
                          ),
                        ],
                      ),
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

class _FormMa extends StatefulWidget {
  const _FormMa({this.ma});
  final _Ma? ma;

  @override
  State<_FormMa> createState() => _FormMaState();
}

class _FormMaState extends State<_FormMa> {
  late final _code = TextEditingController(text: widget.ma?.code ?? '');
  late final _giaTri = TextEditingController(
    text: '${widget.ma?.phanTram ?? widget.ma?.soTien ?? ''}',
  );
  late final _toiDa = TextEditingController(
    text: '${widget.ma?.giamToiDa ?? ''}',
  );
  late final _toiThieu = TextEditingController(
    text: '${widget.ma?.donToiThieu ?? 0}',
  );
  late final _gioiHan = TextEditingController(
    text: '${widget.ma?.gioiHan ?? ''}',
  );
  late String _loai = widget.ma?.loai ?? 'fixed';
  late DateTime _batDau = widget.ma?.batDau ?? DateTime.now();
  late DateTime _ketThuc =
      widget.ma?.ketThuc ?? DateTime.now().add(const Duration(days: 30));
  late bool _bat = widget.ma?.batBat ?? true;
  bool _dangLuu = false;
  String? _loi;

  @override
  void dispose() {
    for (final c in [_code, _giaTri, _toiDa, _toiThieu, _gioiHan]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _so(TextEditingController c) =>
      c.text.trim().isEmpty ? null : int.tryParse(c.text.trim());

  Future<void> _chonNgay(bool batDau) async {
    final hienTai = batDau ? _batDau : _ketThuc;
    final d = await showDatePicker(
      context: context,
      initialDate: hienTai,
      firstDate: DateTime(2025),
      lastDate: DateTime(2035),
    );
    if (d == null) return;
    setState(() {
      if (batDau) {
        _batDau = d;
      } else {
        _ketThuc = DateTime(d.year, d.month, d.day, 23, 59, 59);
      }
    });
  }

  Future<void> _luu() async {
    setState(() {
      _dangLuu = true;
      _loi = null;
    });
    try {
      await Supabase.instance.client.rpc(
        'admin_upsert_coupon',
        params: {
          'p_code': _code.text,
          'p_type': _loai,
          'p_percent_off': _loai == 'percent' ? _so(_giaTri) : null,
          'p_amount_off_vnd': _loai == 'fixed' ? _so(_giaTri) : null,
          'p_max_discount_vnd': _loai == 'fixed' ? null : _so(_toiDa),
          'p_min_order_vnd': _so(_toiThieu) ?? 0,
          'p_starts_at': _batDau.toUtc().toIso8601String(),
          'p_ends_at': _ketThuc.toUtc().toIso8601String(),
          'p_usage_limit': _so(_gioiHan),
          'p_is_active': _bat,
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _loi = _loiMa(e));
    } finally {
      if (mounted) setState(() => _dangLuu = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final soNguyen = [FilteringTextInputFormatter.digitsOnly];
    final suaMa = widget.ma != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              suaMa ? 'Sửa mã ${widget.ma!.code}' : 'Tạo mã mới',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            TextField(
              controller: _code,
              enabled: !suaMa,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Mã',
                hintText: 'VD: GIAM30K',
              ),
            ),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'fixed', label: Text('Số tiền')),
                ButtonSegment(value: 'percent', label: Text('Phần trăm')),
                ButtonSegment(value: 'freeship', label: Text('Freeship')),
              ],
              selected: {_loai},
              onSelectionChanged: (s) => setState(() => _loai = s.first),
            ),
            if (_loai != 'freeship')
              TextField(
                controller: _giaTri,
                keyboardType: TextInputType.number,
                inputFormatters: soNguyen,
                decoration: InputDecoration(
                  labelText:
                      _loai == 'percent'
                          ? 'Phần trăm giảm (1–100)'
                          : 'Số tiền giảm (đ)',
                ),
              ),
            if (_loai != 'fixed')
              TextField(
                controller: _toiDa,
                keyboardType: TextInputType.number,
                inputFormatters: soNguyen,
                decoration: const InputDecoration(
                  labelText: 'Giảm tối đa (đ, để trống nếu không giới hạn)',
                ),
              ),
            TextField(
              controller: _toiThieu,
              keyboardType: TextInputType.number,
              inputFormatters: soNguyen,
              decoration: const InputDecoration(labelText: 'Đơn tối thiểu (đ)'),
            ),
            TextField(
              controller: _gioiHan,
              keyboardType: TextInputType.number,
              inputFormatters: soNguyen,
              decoration: const InputDecoration(
                labelText: 'Tổng số lượt (để trống nếu không giới hạn)',
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _chonNgay(true),
                    icon: const Icon(Icons.event),
                    label: Text('Từ ${_ngay(_batDau)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _chonNgay(false),
                    icon: const Icon(Icons.event_busy),
                    label: Text('Đến ${_ngay(_ketThuc)}'),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Đang bật'),
              value: _bat,
              onChanged: (v) => setState(() => _bat = v),
            ),
            if (_loi != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _loi!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: _dangLuu ? null : _luu,
              child: Text(_dangLuu ? 'Đang lưu…' : 'Lưu'),
            ),
          ],
        ),
      ),
    );
  }
}
