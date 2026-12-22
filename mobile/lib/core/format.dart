/// Số tiền kiểu Việt Nam, dùng chung cho mọi màn: 75000 -> "75.000đ" (unit: false -> "75.000").
String formatVnd(num amount, {bool unit = true}) {
  final digits = amount.round().abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return '${amount < 0 ? '-' : ''}$digits${unit ? 'đ' : ''}';
}
