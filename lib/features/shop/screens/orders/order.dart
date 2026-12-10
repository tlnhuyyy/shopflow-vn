import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../order_successful_screen/controllers/order_controller.dart';
import 'widgets/order_list.dart';

/// Tải danh sách đơn một lần rồi dùng chung cho tất cả các tab.
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key});

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  final _controller = Get.put(OrderController());

  /// Gộp `confirmed` với `packing`, và `delivered` với `completed` để khách dễ theo dõi.
  static const _tab = <({String ten, Set<String>? nhom})>[
    (ten: 'Tất cả', nhom: null),
    (ten: 'Chờ thanh toán', nhom: {'pending_payment'}),
    (ten: 'Chờ giao hàng', nhom: {'confirmed', 'packing'}),
    (ten: 'Đang giao', nhom: {'shipping'}),
    (ten: 'Đã giao', nhom: {'delivered', 'completed'}),
    (ten: 'Đã hủy', nhom: {'cancelled'}),
    // Đơn đã trả tiền nhưng hết hàng có tab riêng vì vẫn có thể được bổ sung hàng.
    // Nếu chuyển sang chờ hoàn tiền, đơn sẽ hiện ở tab Đã hủy.
    (ten: 'Đã trả tiền, thiếu hàng', nhom: {'paid_out_of_stock'}),
  ];

  @override
  void initState() {
    super.initState();
    _controller.fetchOrders();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _tab.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Đơn hàng'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final t in _tab)
                Tab(
                  // Đếm từ cùng danh sách dùng để hiện đơn trong tab.
                  child: Obx(() {
                    final dem = t.nhom == null
                        ? _controller.orders.length
                        : _controller.orders
                            .where((o) => t.nhom!.contains(o.orderStatus ?? ''))
                            .length;
                    return Text(dem == 0 ? t.ten : '${t.ten} ($dem)');
                  }),
                ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            for (final t in _tab)
              TOrderListItems(
                nhomTrangThai: t.nhom,
                tuDongTai: false,
                tieuDe: '',
              ),
          ],
        ),
      ),
    );
  }
}
