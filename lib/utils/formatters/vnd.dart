
/// Đọc số thập phân từ JSON cũ. Nửa đồng làm tròn ra xa số 0.
int? readVnd(Object? value) {
  final number = value is num ? value : num.tryParse(value?.toString().trim() ?? '');
  return number != null && number.isFinite ? number.round() : null;
}
