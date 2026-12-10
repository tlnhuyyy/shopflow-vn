import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:flutter/material.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/helpers/models/order_model.dart';


class TPriceList extends StatelessWidget {
  const TPriceList({super.key, this.orderModel});

  final OrderModel? orderModel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(TSizes.defaultSpace),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.withOpacity(0.3)),
          borderRadius: BorderRadius.circular(5)
        ),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Tiền hàng', style: Theme.of(context).textTheme.titleSmall,),
                  AppPriceText(orderModel?.subTotal ?? 0),
                ],
              ),
              const Divider(thickness: 0.1,),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Giảm giá', style: Theme.of(context).textTheme.titleSmall,),
                  AppPriceText(-(orderModel?.discount ?? 0)),
                ],
              ),
              const Divider(thickness: 0.1,),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Phí giao hàng', style: Theme.of(context).textTheme.titleSmall,),
                  AppPriceText(orderModel?.shippingCost ?? 0),
                ],
              ),
              const Divider(thickness: 0.1,),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Phương thức thanh toán', style: Theme.of(context).textTheme.titleSmall,),
                  Text('${orderModel!.paymentMethod}', style: Theme.of(context).textTheme.titleMedium,)
                ],
              ),
              const Divider(thickness: 0.1,),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Tổng thanh toán', style: Theme.of(context).textTheme.titleLarge,),
                  AppPriceText(orderModel?.totalPrice ?? 0, role: AppPriceRole.total),


                ],
              ),

            ],
          ),
        ),
      ),
    );
  }
}
