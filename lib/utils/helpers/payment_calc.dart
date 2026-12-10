class PaymentCalculator {
  /// Đổi điểm cơ bản sang tiền đồng. Một điểm bằng 0,01%, nửa đồng làm tròn lên.
  static int calculateFee(int amountVnd, int feeBasisPoints) {
    if (amountVnd < 0 || feeBasisPoints < 0) throw ArgumentError('Negative fee input');
    final scaled = BigInt.from(amountVnd) * BigInt.from(feeBasisPoints);
    return ((scaled + BigInt.from(5000)) ~/ BigInt.from(10000)).toInt();
  }
}
