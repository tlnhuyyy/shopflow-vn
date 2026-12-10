import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_empty_state.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/common/widgets/app/app_section_heading.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/common/widgets/app/app_status_chip.dart';
import 'package:online_shop/utils/theme/tokens/app_palette.dart';

import '../../order_successful_screen/controllers/order_controller.dart';
import '../ordered_item_detail.dart/ordered_item_detail.dart';
import 'order_payment_retry.dart';

class TOrderListItems extends StatefulWidget {
  const TOrderListItems({
    super.key,
    this.nhomTrangThai,
    this.tuDongTai = true,
    this.tieuDe = 'Đơn hàng của tôi',
  });

  /// Chỉ hiện đơn có `status` nằm trong tập này. Để `null` là hiện tất cả.
  /// Lọc ngay trên danh sách đã tải, không gọi thêm lượt mạng nào.
  final Set<String>? nhomTrangThai;

  /// Đặt `false` khi màn cha đã tự tải, để các tab không cùng gọi lại một lượt.
  final bool tuDongTai;

  final String tieuDe;

  @override
  State<TOrderListItems> createState() => _TOrderListItemsState();
}

class _TOrderListItemsState extends State<TOrderListItems> {
  final _controller = Get.put(OrderController());

  @override
  void initState() {
    super.initState();
    if (widget.tuDongTai) _controller.fetchOrders();
  }

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);
    final theme = Theme.of(context);

    return Obx(() {
      if (_controller.loading.value) {
        return const Center(child: CircularProgressIndicator());
      }
      final nhom = widget.nhomTrangThai;
      final danhSach = nhom == null
          ? _controller.orders.toList()
          : _controller.orders
              .where((o) => nhom.contains(o.orderStatus ?? ''))
              .toList();

      return RefreshIndicator(
        onRefresh: _controller.fetchOrders,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(insets.lg),
          children: [
            if (widget.tieuDe.isNotEmpty) ...[
              AppSectionHeading(title: widget.tieuDe),
              SizedBox(height: insets.md),
            ],
            if (_controller.error.value case final message?)
              AppEmptyState(
                title: message,
                actionLabel: 'Thử lại',
                onAction: _controller.fetchOrders,
              )
            else if (danhSach.isEmpty)
              AppEmptyState(
                title: nhom == null
                    ? 'Bạn chưa có đơn hàng'
                    : 'Không có đơn nào ở mục này',
                icon: Icons.receipt_long_outlined,
              ),
            for (final order in danhSach)
              Padding(
                padding: EdgeInsets.only(bottom: insets.md),
                child: AppPanel(
                  children: [
                    Row(
                      spacing: insets.sm,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            order.orderID ?? '',
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        if (!order.requiresManualReview)
                          if (AppOrderStatus.fromCode(order.orderStatus ?? '')
                              case final status?)
                            Flexible(
                              child: AppStatusChip(
                                status: status,
                                paymentMethod: order.paymentMethod,
                              ),
                            )
                          else
                            const Flexible(child: Text('Đang cập nhật')),
                      ],
                    ),
                    if (order.requiresManualReview)
                      const Text('Đơn cần nhân viên xác nhận'),
                    Text(
                      [
                        if (order.paymentMethod?.isNotEmpty ?? false)
                          order.paymentMethod!.toUpperCase() == 'VNPAY'
                              ? 'VNPay'
                              : 'Thanh toán khi nhận hàng',
                        if (order.orderDate case final date?)
                          'Đặt lúc ${DateFormat('HH:mm · dd/MM/yyyy').format(date.toLocal())}',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                    Row(
                      spacing: insets.sm,
                      children: [
                        Expanded(child: AppPriceText(order.totalPrice ?? 0)),
                        Flexible(
                          child: AppButton(
                            label: 'Xem lịch sử đơn',
                            variant: AppButtonVariant.text,
                            onPressed: () async {
                              await Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder:
                                      (_) => OrderItemDetailScreen(
                                        orderModel: order,
                                      ),
                                ),
                              );
                              if (mounted) await _controller.fetchOrders();
                            },
                          ),
                        ),
                      ],
                    ),
                    if (OrderPaymentRetry.isEligible(order))
                      OrderPaymentRetry(
                        key: ValueKey(order.id),
                        order: order,
                        onRefresh: _controller.fetchOrders,
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    });
  }
}
