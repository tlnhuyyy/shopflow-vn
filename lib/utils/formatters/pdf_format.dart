import 'package:online_shop/utils/formatters/formatters.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:online_shop/features/shop/screens/cart/controller/cart_item_model.dart';
import 'package:online_shop/utils/helpers/models/address_model.dart';
import 'package:online_shop/utils/constants/text_strings.dart';

class TPDFFormateGenerator {
  Future<void> generatePdfBill({
    required List<CartItem> products,
    required AddressModel address,
    required bool? isShipping,
    required int totalAmount, // Tổng tiền đã lưu cùng đơn hàng.
    required int shippingCost,
  }) async {
    final pdf = pw.Document();
    // Nhúng font Raleway từ assets để PDF có đủ ký tự tiếng Việt và vẫn xuất được khi mất mạng.
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Raleway-Regular.ttf'));
    final boldFont = pw.Font.ttf(await rootBundle.load('assets/fonts/Raleway-Bold.ttf'));

    pdf.addPage(
      pw.Page(
        margin: const pw.EdgeInsets.all(20),
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                width: double.infinity,
                color: PdfColors.grey300,
                padding: const pw.EdgeInsets.all(12),
                child: pw.Text(
                  TText.appName,
                  style: pw.TextStyle(
                    font: boldFont,
                    fontSize: 22,
                    color: PdfColors.black,
                  ),
                ),
              ),
              pw.SizedBox(height: 16),

              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                "HOÁ ĐƠN",
                style: pw.TextStyle(
                  font: boldFont,
                  fontSize: 24,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                TFormatters.formatDate(DateTime.now()),
                style: pw.TextStyle(font: font, fontSize: 12),
              ),
                ]
              ),
              pw.Divider(),

              pw.SizedBox(height: 10),
              pw.Text("Thông tin khách hàng", style: pw.TextStyle(font: boldFont, fontSize: 14)),
              pw.SizedBox(height: 4),
              pw.Text("Họ và tên: ${address.name}", style: pw.TextStyle(font: font)),
              pw.Text("Địa chỉ: ${address.street}, ${address.city}", style: pw.TextStyle(font: font)),
              pw.Text("Điện thoại: ${address.phone}", style: pw.TextStyle(font: font)),
              pw.Text("Tỉnh/thành phố: ${address.state}", style: pw.TextStyle(font: font)),

              pw.SizedBox(height: 20),

              pw.Container(
                color: PdfColors.grey300,
                padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                child: pw.Row(
                  children: [
                    pw.Expanded(child: pw.Text("Sản phẩm", style: pw.TextStyle(font: boldFont))),
                    pw.Text("SL", style: pw.TextStyle(font: boldFont)),
                    pw.SizedBox(width: 20),
                    pw.Text("Giá", style: pw.TextStyle(font: boldFont)),
                  ],
                ),
              ),

              if(isShipping == true)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                child: pw.Text("Phí giao hàng: ${AppPriceText.formatVnd(shippingCost)}", style: pw.TextStyle(font: font)),
              ),

              ...products.map(
                (product) => pw.Container(
                  padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
                  ),
                  child: pw.Row(
                    children: [
                      pw.Expanded(
                        child: pw.Text(product.title, style: pw.TextStyle(font: font)),
                      ),
                      pw.Text("${product.quantity}", style: pw.TextStyle(font: font)),
                      pw.SizedBox(width: 20),
                      pw.Text("${AppPriceText.formatVnd(product.price * product.quantity)}", style: pw.TextStyle(font: font)),
                    ],
                  ),
                ),
              ),

              pw.SizedBox(height: 12),

              pw.Divider(),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Text(
                  "Total: ${AppPriceText.formatVnd(totalAmount)}",
                  style: pw.TextStyle(font: boldFont, fontSize: 16),
                ),
              ),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) => pdf.save());
  }
}
