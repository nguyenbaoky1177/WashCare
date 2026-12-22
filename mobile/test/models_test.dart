import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washcare/models/models.dart';

void main() {
  group('ProfileModel Tests', () {
    test('fromJson & roleDisplayName test', () {
      final json = {
        'id': 'usr-123',
        'full_name': 'Nguyễn Văn A',
        'phone': '0901234567',
        'role': 'admin',
        'created_at': '2026-10-15T12:00:00Z',
      };

      final profile = ProfileModel.fromJson(json);

      expect(profile.id, 'usr-123');
      expect(profile.fullName, 'Nguyễn Văn A');
      expect(profile.phone, '0901234567');
      expect(profile.roleDisplayName, 'Quản trị viên');
      expect(profile.formattedCreatedAt, isNotEmpty);
    });

    test('roleDisplayName default fallback', () {
      const profile = ProfileModel(id: '1', fullName: 'Test', role: 'customer');
      expect(profile.roleDisplayName, 'Khách hàng');
    });

    test('display name uses the role only when the full name is blank', () {
      const profile = ProfileModel(id: '1', fullName: '  ', role: 'admin');
      expect(profile.displayName(), 'Quản trị viên');
      expect(profile.displayName(english: true), 'Administrator');
      expect(profile.copyWith(role: 'staff').displayName(), 'Nhân viên');
      expect(profile.copyWith(role: 'customer').displayName(), 'Khách hàng');
      expect(
        profile.copyWith(fullName: '  Nguyễn Văn A ').displayName(),
        'Nguyễn Văn A',
      );
    });
  });

  group('ServiceModel Tests', () {
    test('fromJson and formattedPrice', () {
      final json = {
        'id': 1,
        'name': 'Giặt sấy tiêu chuẩn',
        'description': 'Giặt sạch sấy khô thơm tho',
        'price': 25000,
        'unit': 'kg',
        'icon': 'local_laundry_service',
        'is_active': true,
      };

      final service = ServiceModel.fromJson(json);

      expect(service.id, 1);
      expect(service.name, 'Giặt sấy tiêu chuẩn');
      expect(service.formattedPrice, '25.000');
      expect(service.iconData, Icons.local_laundry_service_outlined);
      ServiceModel named(String n) => ServiceModel.fromJson({
        'id': 2,
        'name': n,
        'price': 1,
        'unit': 'cái',
      });
      expect(
        named('Giặt giày sneaker').iconData,
        Icons.cleaning_services_outlined,
      );
      expect(
        named('Giặt hấp vest / suit').iconData,
        Icons.dry_cleaning_outlined,
      );
      expect(named('Giặt chăn mền').iconData, Icons.bed_outlined);
    });
  });

  group('OrderItemModel Tests', () {
    test('fromJson with joined services', () {
      final json = {
        'id': 10,
        'order_id': 100,
        'service_id': 1,
        'quantity': 3.5,
        'subtotal': 87500,
        'services': {'name': 'Giặt sấy', 'unit': 'kg'},
      };

      final item = OrderItemModel.fromJson(json);

      expect(item.serviceName, 'Giặt sấy');
      expect(item.serviceUnit, 'kg');
      expect(item.formattedQuantity, '3.5');
      expect(item.formattedSubtotal, '87.500đ');
    });
  });

  group('OrderModel Tests', () {
    test('PendingConfirm or Paid orders cannot be cancelled', () {
      for (final state in ['PendingConfirm', 'Paid']) {
        final order = OrderModel.fromJson({
          'status': 'Pending',
          'paymentMethod': 'Transfer',
          'paymentStatus': state,
        });
        expect(order.canCancel, isFalse);
      }
      final unpaid = OrderModel.fromJson({
        'status': 'Pending',
        'paymentMethod': 'Transfer',
        'paymentStatus': 'Unpaid',
      });
      expect(unpaid.canCancel, isTrue);
      expect(OrderModel.fromJson(unpaid.toJson()).paymentStatus, 'unpaid');
    });

    test('ended unpaid order owes nothing; paid one keeps its status', () {
      OrderModel o(String status, String pay) => OrderModel.fromJson({
        'id': 1,
        'status': status,
        'paymentMethod': 'Cash',
        'paymentStatus': pay,
      });
      expect(o('Returned', 'Unpaid').isNoCharge, isTrue);
      expect(o('Cancelled', 'Unpaid').isNoCharge, isTrue);
      expect(o('Cancelled', 'Paid').isNoCharge, isFalse);
      expect(o('Washing', 'Unpaid').isNoCharge, isFalse);
    });

    test('payment method maps Transfer to vietqr and Cash to cod', () {
      final qr = OrderModel.fromJson({
        'id': 42,
        'paymentMethod': 'Transfer',
        'total': 95000,
      });
      expect(qr.paymentMethod, 'vietqr');
      expect(OrderModel.fromJson(qr.toJson()).paymentMethod, 'vietqr');
      expect(OrderModel.fromJson({'id': 1}).paymentMethod, 'cod');
    });

    test('washing and delivering remain visible in active orders', () {
      for (final status in ['washing', 'delivering']) {
        final order = OrderModel.fromJson({
          'id': 1,
          'user_id': 'customer',
          'status': status,
          'total_price': 95000,
        });
        expect(order.isActive, isTrue);
        expect(
          order.statusDisplayName,
          status == 'washing' ? 'Đang giặt' : 'Đang giao hàng',
        );
      }
      final completed = OrderModel.fromJson({'status': 'completed'});
      expect(completed.isActive, isFalse);
      expect(completed.isCompleted, isTrue);
    });

    test('fromJson and status helpers', () {
      final json = {
        'id': 55,
        'user_id': 'user-1',
        'customer_name': 'Trần Thị B',
        'phone': '0987654321',
        'address': '123 Lê Lợi, Q1',
        'note': 'Giao trước 5h chiều',
        'pickup_time': '2026-10-17T09:00:00Z',
        'status': 'pending',
        'total_price': 150000,
        'created_at': '2026-10-16T08:00:00Z',
        'order_items': [
          {
            'id': 1,
            'quantity': 2,
            'subtotal': 150000,
            'services': {'name': 'Giặt hấp', 'unit': 'chiếc'},
          },
        ],
      };

      final order = OrderModel.fromJson(json);

      expect(order.id, 55);
      expect(order.isPending, isTrue);
      expect(order.isActive, isTrue);
      expect(order.isCompleted, isFalse);
      expect(order.statusDisplayName, 'Chờ lấy đồ');
      expect(order.formattedTotalPrice, '150.000đ');
      expect(order.items.length, 1);
      expect(order.items.first.serviceName, 'Giặt hấp');
    });

    test('status colors match app design', () {
      const orderPending = OrderModel(
        id: 1,
        userId: 'u',
        customerName: 'C',
        phone: 'P',
        address: 'A',
        status: 'pending',
        totalPrice: 0,
      );
      const orderConfirmed = OrderModel(
        id: 2,
        userId: 'u',
        customerName: 'C',
        phone: 'P',
        address: 'A',
        status: 'confirmed',
        totalPrice: 0,
      );

      // Cùng mã màu với .pill-* trên Web.
      expect(orderPending.statusColor, const Color(0xFF5D6B82));
      expect(orderConfirmed.statusColor, const Color(0xFF0870A8));
    });
  });

  test('OrderModel đọc khoản tiệm đã hoàn (đồng bộ với Web)', () {
    final o = OrderModel.fromJson({
      'id': 5,
      'status': 'Completed',
      'total': 60000,
      'refundAmount': 10000,
      'refundNote': 'Áo bị phai màu',
    });
    expect(o.refundAmount, 10000);
    expect(o.refundNote, 'Áo bị phai màu');
    expect(OrderModel.fromJson({'id': 6}).refundAmount, 0);
  });
}
