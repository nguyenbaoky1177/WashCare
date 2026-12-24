import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/settings_service.dart';
import '../../core/vietqr_helper.dart';
import '../../core/format.dart';
import '../../models/models.dart';

import 'order_progress_cards.dart';

/// Dịch vụ, số lượng và các khoản phí; ghi "Tạm tính" khi tiệm chưa cân.
class OrderCostCard extends StatelessWidget {
  const OrderCostCard({super.key, required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    return DetailSection(
      icon: Icons.receipt_outlined,
      title: 'Dịch vụ trong đơn',
      child: Column(
        children: [
          if (order.items.isEmpty)
            Text(
              order.servicesSummary ?? 'Dịch vụ giặt ủi WashCare',
              style: TextStyle(color: context.detailColor),
            )
          else
            ...order.items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.serviceName,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: context.headingColor,
                            ),
                          ),
                          Text(
                            '${item.formattedQuantity} ${item.serviceUnit}',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.mutedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      item.formattedSubtotal,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: context.headingColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // Cùng cách trình bày với Web để khách đối chiếu được tổng tiền.
          _feeRow(
            context,
            'Phí giao nhận',
            order.shippingFee == 0 ? 'Miễn phí' : order.formattedShippingFee,
          ),
          if (order.loyaltyDiscount > 0)
            _feeRow(
              context,
              'Ưu đãi khách thân thiết',
              order.formattedLoyaltyDiscount,
              color: const Color(0xFF16845B),
            ),
          if (order.voucherDiscount > 0)
            _feeRow(
              context,
              'Mã giảm giá (${order.voucherCode})',
              '-${formatVnd(order.voucherDiscount)}',
              color: const Color(0xFF16845B),
            ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tổng cộng',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: context.headingColor,
                ),
              ),
              Text(
                order.formattedTotalPrice,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: primaryBlue,
                ),
              ),
            ],
          ),
          if (order.refundAmount > 0) ...[
            const SizedBox(height: 8),
            _feeRow(
              context,
              'Tiệm đã hoàn lại',
              formatVnd(order.refundAmount),
              color: const Color(0xFFB42318),
            ),
            if ((order.refundNote ?? '').isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  order.refundNote!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: context.mutedColor),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _feeRow(
    BuildContext context,
    String label,
    String value, {
    Color? color,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: color ?? context.mutedColor)),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: color ?? context.headingColor,
          ),
        ),
      ],
    ),
  );
}

/// Thanh toán chuyển khoản: QR VietQR (thu gọn với đơn tiền mặt) và nút báo đã chuyển.
class TransferCard extends StatefulWidget {
  const TransferCard({
    super.key,
    required this.order,
    required this.shop,
    required this.busy,
    required this.onReportTransfer,
  });

  final OrderModel order;
  final ShopSettingsModel shop;
  final bool busy;
  final VoidCallback onReportTransfer;

  @override
  State<TransferCard> createState() => _TransferCardState();
}

class _TransferCardState extends State<TransferCard> {
  bool _showQr = false;

  @override
  Widget build(BuildContext context) {
    // Khách chọn tiền mặt: chỉ gợi ý chuyển khoản, mở mã QR khi khách muốn.
    if (widget.order.paymentMethod != 'vietqr' && !_showQr) {
      return DetailSection(
        icon: Icons.qr_code_2_rounded,
        title: 'Muốn chuyển khoản trước?',
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _showQr = true),
            icon: const Icon(Icons.expand_more_rounded),
            label: const Text('Hiện mã VietQR'),
          ),
        ),
      );
    }
    final qrUrl = VietQrHelper.generateQrUrl(
      amount: widget.order.totalPrice,
      orderCode: widget.order.displayCode,
      bankId: widget.shop.bankCode,
      accountNo: widget.shop.bankAccountNo,
      accountName: widget.shop.bankAccountName,
    );
    return DetailSection(
      icon: Icons.qr_code_2_rounded,
      title: 'Chuyển khoản VietQR',
      child: Column(
        children: [
          Text(
            '${widget.shop.bankCode} · ${widget.shop.bankAccountNo} · ${widget.shop.bankAccountName}',
            style: TextStyle(fontSize: 12.5, color: context.mutedColor),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              qrUrl,
              height: 220,
              fit: BoxFit.contain,
              // Mất mạng / dịch vụ QR lỗi: vẫn chuyển tay được theo số tài khoản và nội dung bên dưới.
              errorBuilder: (_, _, _) => Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Chưa tải được mã QR. Bạn có thể chuyển khoản theo thông tin bên dưới.',
                  style: TextStyle(color: context.mutedColor),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Giống Web: khách chuyển tay cần biết số tiền và nội dung (mã đơn) để tiệm đối soát.
          SelectableText.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Số tiền '),
                TextSpan(
                  text: formatVnd(widget.order.totalPrice),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' · Nội dung '),
                TextSpan(
                  text: widget.order.displayCode,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: widget.busy ? null : widget.onReportTransfer,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Tôi đã chuyển khoản'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Địa chỉ, người liên hệ, giờ lấy/giao; đổi giờ lấy khi tiệm chưa lấy đồ.
class DeliveryInfoCard extends StatelessWidget {
  const DeliveryInfoCard({
    super.key,
    required this.order,
    required this.busy,
    required this.onReschedule,
  });

  final OrderModel order;
  final bool busy;
  final VoidCallback onReschedule;

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, String val) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: primaryBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11.5, color: context.mutedColor),
                ),
                Text(
                  val,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: context.headingColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return DetailSection(
      icon: Icons.location_on_outlined,
      title: 'Thông tin giao nhận',
      child: Column(
        children: [
          row(
            Icons.person_outline,
            'Người liên hệ',
            '${order.customerName} · ${order.phone}',
          ),
          row(Icons.home_outlined, 'Địa chỉ', order.address),
          row(
            Icons.schedule_outlined,
            'Giờ thu gom',
            order.formattedPickupTime,
          ),
          if (order.deliveryTime != null)
            row(
              Icons.local_shipping_outlined,
              'Dự kiến giao trả',
              order.formattedDeliveryTime,
            ),
          if (order.note?.isNotEmpty ?? false)
            row(Icons.note_outlined, 'Ghi chú', order.note!),
          if (order.isPending)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy ? null : onReschedule,
                icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                label: const Text('Đổi giờ lấy đồ'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Khiếu nại sau khi nhận đồ và trạng thái xử lý của tiệm.
class ComplaintCard extends StatelessWidget {
  const ComplaintCard({
    super.key,
    required this.order,
    required this.shop,
    required this.busy,
    required this.onComplain,
  });

  final OrderModel order;
  final ShopSettingsModel shop;
  final bool busy;
  final VoidCallback onComplain;

  @override
  Widget build(BuildContext context) {
    final hasComplaint = (order.complaintStatus ?? '').isNotEmpty;
    return DetailSection(
      icon: Icons.verified_user_outlined,
      title: 'Khiếu nại & Chính sách bồi hoàn',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (shop.compensationPolicy.isNotEmpty) ...[
            Text(
              shop.compensationPolicy,
              style: TextStyle(fontSize: 12.5, color: context.mutedColor),
            ),
            const SizedBox(height: 10),
          ],
          if (hasComplaint) ...[
            Text(
              'Trạng thái: ${order.complaintStatus == 'Resolved' ? 'Đã xử lý' : 'Đang chờ tiệm xử lý'}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (order.complaintNote?.isNotEmpty ?? false)
              Text('${order.complaintType}: ${order.complaintNote}'),
            if (order.complaintResolution?.isNotEmpty ?? false)
              Text(
                'Phản hồi tiệm: ${order.complaintResolution}',
                style: const TextStyle(color: Color(0xFF0B7A50)),
              ),
          ] else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Color(0xFFFCA5A5)),
              ),
              onPressed: busy ? null : onComplain,
              icon: const Icon(Icons.report_problem_outlined, size: 18),
              label: const Text('Báo thiếu đồ / hư hại / khiếu nại'),
            ),
        ],
      ),
    );
  }
}
