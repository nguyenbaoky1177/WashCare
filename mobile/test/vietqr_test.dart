import 'package:flutter_test/flutter_test.dart';
import 'package:washcare/core/vietqr_helper.dart';

void main() {
  test(
    'VietQR URL dùng tài khoản của tiệm và mã đơn làm nội dung CK (giống Web)',
    () {
      final url = VietQrHelper.generateQrUrl(
        amount: 150000.5,
        orderCode: 'GU11006',
        bankId: 'VCB',
        accountNo: '1234567890',
        accountName: 'NGUYEN VAN A',
      );

      expect(
        url,
        startsWith('https://img.vietqr.io/image/VCB-1234567890-compact2.png?'),
      );
      expect(url, contains('amount=150001'));
      expect(url, contains('addInfo=GU11006'));
      expect(url, contains('accountName=NGUYEN%20VAN%20A'));
    },
  );
}
