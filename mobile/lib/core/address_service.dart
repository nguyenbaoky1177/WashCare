import 'dart:convert';

import 'account_storage.dart';
import 'api_client.dart';
import '../models/address_model.dart';

/// Sổ địa chỉ lưu theo tài khoản trên máy chủ (dùng chung với Web).
/// Lần đầu chạy bản mới, địa chỉ cũ lưu trên máy được chuyển lên tài khoản (máy chủ bỏ qua địa chỉ trùng);
/// dữ liệu cũ trên máy được giữ nguyên, không xóa.
class AddressService {
  static const _legacyKey = 'saved_addresses_v1';
  static const _migratedKey = 'addresses_migrated_v2';

  static List<AddressModel> _parse(dynamic res) => (res as List<dynamic>? ?? [])
      .whereType<Map<String, dynamic>>()
      .map(AddressModel.fromApi)
      .toList();

  static Future<List<AddressModel>> getAddresses() async {
    await _migrateLocal();
    return _parse(await ApiClient.instance.get('/addresses'));
  }

  static bool _isServerId(String id) =>
      int.tryParse(id) != null && !id.startsWith('addr_');

  static Map<String, dynamic> _body(AddressModel a) => {
    'label': a.label,
    'recipientName': a.recipientName,
    'phone': a.phoneNumber,
    'fullAddress': a.fullAddress,
    'isDefault': a.isDefault,
  };

  static Future<List<AddressModel>> saveAddress(AddressModel address) async =>
      _parse(
        _isServerId(address.id)
            ? await ApiClient.instance.put(
                '/addresses/${address.id}',
                body: _body(address),
              )
            : await ApiClient.instance.post('/addresses', body: _body(address)),
      );

  static Future<List<AddressModel>> deleteAddress(String id) async =>
      _parse(await ApiClient.instance.delete('/addresses/$id'));

  static Future<List<AddressModel>> setDefaultAddress(String id) async =>
      _parse(await ApiClient.instance.post('/addresses/$id/default'));

  static Future<AddressModel?> getDefaultAddress() async {
    final addresses = await getAddresses();
    if (addresses.isEmpty) return null;
    return addresses.firstWhere(
      (a) => a.isDefault,
      orElse: () => addresses.first,
    );
  }

  /// Chuyển sổ địa chỉ cũ (chỉ lưu trên máy) lên tài khoản, chạy một lần cho mỗi tài khoản.
  static Future<void> _migrateLocal() async {
    final storage = AccountStorage.current;
    final user = ApiClient.instance.currentUser;
    if (storage == null ||
        user == null ||
        await storage.readString(_migratedKey) == '1') {
      return;
    }
    final local = <AddressModel>[];
    final raw = await storage.readString(_legacyKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          local.addAll(
            decoded.whereType<Map<String, dynamic>>().map(
              AddressModel.fromJson,
            ),
          );
        }
      } on FormatException {
        // Dữ liệu hỏng: bỏ qua, không chặn người dùng.
      }
    }
    final single = (await storage.readString('saved_address'))?.trim() ?? '';
    if (local.isEmpty && single.isNotEmpty) {
      local.add(
        AddressModel(
          id: 'legacy',
          label: 'Nhà riêng',
          recipientName: '',
          phoneNumber: '',
          fullAddress: single,
          isDefault: true,
        ),
      );
    }
    if (local.isNotEmpty) {
      // Địa chỉ cũ có thể thiếu người nhận / SĐT: lấy theo hồ sơ tài khoản.
      final items = local
          .where((a) => a.fullAddress.trim().length >= 5)
          .map(
            (a) => _body(
              a.copyWith(
                recipientName: a.recipientName.trim().isEmpty
                    ? user.fullName
                    : a.recipientName,
                phoneNumber: RegExp(r'^0\d{9}$').hasMatch(a.phoneNumber)
                    ? a.phoneNumber
                    : user.phone,
              ),
            ),
          )
          .toList();
      await ApiClient.instance.post('/addresses/import', body: items);
    }
    await storage.writeString(_migratedKey, '1');
  }
}
