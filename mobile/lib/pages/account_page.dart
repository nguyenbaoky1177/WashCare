import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/design_tokens.dart';
import '../core/profile_cache.dart';
import '../core/settings_service.dart';
import '../models/models.dart';
import '../widgets/settings/theme_bottom_sheet.dart';
import '../widgets/push_denied_card.dart';
import '../widgets/washcare_illustrations.dart';
import '../widgets/washcare_ui.dart';
import 'saved_addresses_page.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  ProfileModel? _profile;
  ShopSettingsModel _shop = const ShopSettingsModel();
  LoyaltyModel? _loyalty;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    try {
      final results = await Future.wait<Object?>([
        ProfileCache.getProfile(forceNetwork: force),
        SettingsService.getSettings(force: force),
        SettingsService.getLoyalty(),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = results[0] as ProfileModel?;
        _shop = results[1] as ShopSettingsModel;
        _loyalty = results[2] as LoyaltyModel?;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'WC';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts[parts.length - 2][0]}${parts.last[0]}'.toUpperCase();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _editProfile() async {
    final nameCtrl = TextEditingController(text: _profile?.fullName ?? '');
    final phoneCtrl = TextEditingController(text: _profile?.phone ?? '');
    final addrCtrl = TextEditingController(text: _profile?.address ?? '');
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Chỉnh sửa hồ sơ',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: context.headingColor,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Họ và tên',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: addrCtrl,
              decoration: const InputDecoration(
                labelText: 'Địa chỉ mặc định',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              // Họ tên bắt buộc: không cho bấm Lưu khi để trống (trước đây đóng mà không lưu).
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: nameCtrl,
                builder: (_, value, _) => FilledButton(
                  onPressed: value.text.trim().isEmpty
                      ? null
                      : () => Navigator.pop(ctx, true),
                  child: const Text('Lưu thay đổi'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final name = nameCtrl.text.trim();
    final phone = phoneCtrl.text.trim();
    final addr = addrCtrl.text.trim();
    disposeAfterClose([nameCtrl, phoneCtrl, addrCtrl]);
    if (saved != true || name.isEmpty || !mounted) return;

    setState(() => _busy = true);
    try {
      final updated = await ApiClient.instance.updateMe(
        fullName: name,
        phone: phone,
        address: addr,
      );
      if (!mounted) return;
      setState(() => _profile = updated);
      _toast('Đã cập nhật thông tin cá nhân.');
    } catch (e) {
      _toast('Cập nhật thất bại: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePassword() async {
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final cfmCtrl = TextEditingController();
    String? error;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      // Kiểm tra ngay trong sheet: đóng rồi mới báo lỗi thì khách phải gõ lại cả 3 ô.
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Đổi mật khẩu',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.headingColor,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: curCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Mật khẩu hiện tại',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Mật khẩu mới (từ 6 ký tự)',
                  prefixIcon: Icon(Icons.key_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cfmCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Xác nhận mật khẩu mới',
                  prefixIcon: Icon(Icons.key_outlined),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final problem = curCtrl.text.isEmpty
                        ? 'Nhập mật khẩu hiện tại.'
                        : newCtrl.text.length < 6
                        ? 'Mật khẩu mới cần ít nhất 6 ký tự.'
                        : newCtrl.text != cfmCtrl.text
                        ? 'Mật khẩu mới nhập lại không khớp.'
                        : null;
                    if (problem != null) return setSheet(() => error = problem);
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Cập nhật mật khẩu'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final cur = curCtrl.text;
    final nw = newCtrl.text;
    disposeAfterClose([curCtrl, newCtrl, cfmCtrl]);
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ApiClient.instance.changePassword(
        currentPassword: cur,
        newPassword: nw,
      );
      _toast('Đã đổi mật khẩu thành công!');
    } catch (e) {
      _toast('Đổi mật khẩu thất bại: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Đăng xuất'),
        content: const Text('Bạn có chắc muốn đăng xuất khỏi WashCare?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ApiClient.instance.signOut();
  }

  Future<void> _callHotline() async {
    final phone = _shop.shopPhone.isNotEmpty ? _shop.shopPhone : '19001234';
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final name = _profile?.displayName() ?? 'Khách hàng';
    final email =
        _profile?.email ?? ApiClient.instance.currentUser?.email ?? '';
    final phone = _profile?.phone ?? '';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDarkTheme
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.pageSurface,
        body: StatusBarScrim(
          child: RefreshIndicator(
            edgeOffset: topPad + 20,
            onRefresh: () => _load(force: true),
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                // 1. AIRY LIGHT EDITORIAL PROFILE HEADER (lets VIP Card be the dark jewel centerpiece)
                Container(
                  color: context.cardSurface,
                  padding: EdgeInsets.fromLTRB(20, topPad + 18, 20, 20),
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: brandGradient,
                          shape: BoxShape.circle,
                          boxShadow: WashCareTokens.brandShadow,
                        ),
                        child: Text(
                          _initials(name),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                color: context.headingColor,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            if (email.isNotEmpty)
                              Text(
                                email,
                                style: TextStyle(
                                  color: context.mutedColor,
                                  fontSize: 13,
                                ),
                              ),
                            if (phone.isNotEmpty)
                              Text(
                                phone,
                                style: TextStyle(
                                  color: context.mutedColor,
                                  fontSize: 12.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _editProfile,
                        style: TextButton.styleFrom(
                          backgroundColor: paleBlue,
                          foregroundColor: brandDark,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Sửa',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),

                const PushDeniedCard(),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: WashCareSkeletonList(count: 3, cardHeight: 84),
                  )
                else
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      MediaQuery.paddingOf(context).bottom + 128,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 2. HOLOGRAPHIC VIP CARD
                        if (_loyalty != null && _loyalty!.everyOrders > 0) ...[
                          WashCareVipCard(loyalty: _loyalty!),
                          const SizedBox(height: 18),
                        ],

                        // 3. GROUPED ACCOUNT SETTINGS
                        _groupLabel('TÀI KHOẢN'),
                        _settingsGroup([
                          _tile(
                            icon: Icons.person_outline_rounded,
                            title: 'Thông tin cá nhân',
                            subtitle: _profile?.address.isNotEmpty == true
                                ? _profile!.address
                                : 'Cập nhật tên, SĐT, địa chỉ',
                            onTap: _editProfile,
                          ),
                          _tile(
                            icon: Icons.bookmark_outline_rounded,
                            title: 'Sổ địa chỉ giao nhận',
                            subtitle: 'Quản lý địa chỉ nhận & trả đồ',
                            onTap: () => Navigator.push(
                              context,
                              washCareRoute(const SavedAddressesPage()),
                            ),
                          ),
                          _tile(
                            icon: Icons.lock_outline_rounded,
                            title: 'Đổi mật khẩu',
                            subtitle: 'Bảo mật tài khoản WashCare',
                            onTap: _changePassword,
                          ),
                        ]),
                        const SizedBox(height: 16),

                        // 4. GROUPED PREFERENCES & SUPPORT
                        _groupLabel('TIỆN ÍCH & HỖ TRỢ'),
                        _settingsGroup([
                          _tile(
                            icon: Icons.palette_outlined,
                            title: 'Giao diện',
                            subtitle: 'Chế độ sáng / tối',
                            onTap: () => ThemeBottomSheet.show(context),
                          ),
                          _tile(
                            icon: Icons.call_outlined,
                            title: 'Gọi hotline tiệm',
                            subtitle: _shop.shopPhone.isNotEmpty
                                ? '${_shop.shopPhone} · ${_shop.hoursLabel}'
                                : 'Hỗ trợ khách hàng ${_shop.hoursLabel}',
                            onTap: _callHotline,
                          ),
                        ]),
                        const SizedBox(height: 18),

                        // 5. SIGN OUT PILL BUTTON
                        WashCareScaleTap(
                          onTap: _signOut,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFFFCA5A5),
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.logout_rounded,
                                  color: Color(0xFFB91C1C),
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Đăng xuất',
                                  style: TextStyle(
                                    color: Color(0xFFB91C1C),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _groupLabel(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.3,
        color: context.mutedColor,
      ),
    ),
  );

  Widget _settingsGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: context.cardSurface,
        borderRadius: BorderRadius.circular(WashCareTokens.rLg),
        border: Border.all(color: context.cardOutline),
        boxShadow: WashCareTokens.cardShadow(context.isDarkTheme),
      ),
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(height: 1, indent: 64, color: context.cardOutline),
          ],
        ],
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(WashCareTokens.rLg),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: paleBlue,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: primaryBlue, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: context.headingColor,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: context.mutedColor),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.mutedColor),
          ],
        ),
      ),
    );
  }
}
