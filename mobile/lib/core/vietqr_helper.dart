/// Ảnh mã VietQR (Napas 247) của img.vietqr.io, cùng tham số với Website.
class VietQrHelper {
  static String generateQrUrl({
    required double amount,
    required String orderCode,
    required String bankId,
    required String accountNo,
    required String accountName,
  }) {
    // Nội dung CK là mã đơn (GUxxxxx) để tiệm đối soát sao kê theo đúng mã trên Web.
    final info = Uri.encodeComponent(orderCode);
    final name = Uri.encodeComponent(accountName);
    return 'https://img.vietqr.io/image/$bankId-$accountNo-compact2.png'
        '?amount=${amount.toStringAsFixed(0)}&addInfo=$info&accountName=$name';
  }
}
