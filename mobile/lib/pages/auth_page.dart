import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/design_tokens.dart';
import '../widgets/washcare_illustrations.dart';
import '../widgets/washcare_ui.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isRegister = false;
  bool _isLoading = false;
  bool _hidePassword = true;
  String _googleClientId = '';

  @override
  void initState() {
    super.initState();
    _loadProviders();
  }

  Future<void> _loadProviders() async {
    final id = await ApiClient.instance.fetchGoogleClientId();
    if (mounted && id.isNotEmpty) {
      setState(() => _googleClientId = id);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading || _googleClientId.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      final gs = GoogleSignIn(
        scopes: const ['email', 'profile'],
        serverClientId: _googleClientId,
      );
      await gs.signOut();
      final account = await gs.signIn();
      if (account == null) return;
      final auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) {
        _showMessage('Không lấy được mã xác thực từ Google.');
        return;
      }
      final user = await ApiClient.instance.loginWithGoogle(idToken);
      if (user.role != 'customer') {
        await ApiClient.instance.signOut();
        if (!mounted) return;
        _showMessage(
          'Ứng dụng di động dành cho Khách hàng. ${user.roleDisplayName} vui lòng đăng nhập trên Web.',
        );
        return;
      }
      if (!mounted) return;
      _showMessage('Đăng nhập bằng Google thành công!');
    } on ApiException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      _showMessage('Không thể đăng nhập Google: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (_isLoading) return;

    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;

      if (_isRegister) {
        await ApiClient.instance.register(
          fullName: _nameController.text.trim(),
          email: email,
          phone: _phoneController.text.trim(),
          password: password,
        );

        if (!mounted) return;
        _showMessage('Đăng ký thành công!');
      } else {
        final user = await ApiClient.instance.login(email, password);
        if (user.role != 'customer') {
          await ApiClient.instance.signOut();
          if (!mounted) return;
          _showMessage(
            'Ứng dụng di động dành cho Khách hàng. ${user.roleDisplayName} vui lòng đăng nhập trên Web.',
          );
          return;
        }

        if (!mounted) return;
        _showMessage('Đăng nhập thành công!');
      }
    } on ApiException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      _showMessage('Có lỗi xảy ra: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _forgotPassword() async {
    if (_isLoading) return;

    // Hộp thoại tự quản lý controller và dispose đúng vòng đời.
    final email = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _ForgotPasswordDialog(initialEmail: _emailController.text.trim()),
    );

    if (!mounted || email == null || email.isEmpty) return;

    setState(() => _isLoading = true);

    try {
      final res = await ApiClient.instance.forgotPassword(email);

      if (!mounted) return;

      final demo = res['demoCode']?.toString();
      if (mounted) {
        setState(() => _isLoading = false);
      }
      final done = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ResetPasswordDialog(
          email: email,
          demoCode: demo,
          infoMessage: res['message']?.toString(),
        ),
      );
      if (!mounted || done != true) return;
      _showMessage(
        'Đã đặt lại mật khẩu thành công. Bạn có thể đăng nhập bằng mật khẩu mới.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message);
    } catch (e) {
      if (!mounted) return;
      _showMessage('Không thể gửi yêu cầu: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        gradient: heroGradient,
                        borderRadius: BorderRadius.circular(WashCareTokens.rXl),
                        boxShadow: WashCareTokens.heroShadow,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          const Positioned.fill(
                            child: WashCareBubblesBackdrop(),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              WashCareBrandMark(size: 38),
                                              SizedBox(width: 10),
                                              Text(
                                                'WashCare',
                                                style: TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                  letterSpacing: -0.4,
                                                ),
                                              ),
                                            ],
                                          ),
                                          SizedBox(height: 14),
                                          Text(
                                            'Đồ sạch thơm,',
                                            style: TextStyle(
                                              fontSize: 21,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                              height: 1.15,
                                            ),
                                          ),
                                          Text(
                                            'không cần ra khỏi nhà.',
                                            style: TextStyle(
                                              fontSize: 21,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF7DD3FC),
                                              height: 1.15,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    WashCareAnimatedWasher(size: 96),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _isRegister
                                      ? 'Tạo tài khoản để đặt giặt và theo dõi đơn theo thời gian thực.'
                                      : 'Đăng nhập để đặt lịch thu gom và theo dõi đơn giặt của bạn.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    if (_isRegister) ...[
                      TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Họ và tên',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (value) {
                          if (_isRegister &&
                              (value == null || value.trim().isEmpty)) {
                            return 'Vui lòng nhập họ tên';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Số điện thoại',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                        validator: (value) {
                          if (!_isRegister) return null;
                          if (value == null || value.trim().isEmpty) {
                            return 'Vui lòng nhập số điện thoại';
                          }
                          final clean = value.trim();
                          if (!RegExp(r'^(0[1-9][0-9]{8,9})$')
                              .hasMatch(clean)) {
                            return 'Số điện thoại không hợp lệ (10 chữ số, bắt đầu bằng 0)';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 16),
                    ],

                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (value) {
                        final email = value?.trim() ?? '';
                        if (email.isEmpty) return 'Nhập email đã đăng ký.';
                        if (!email.contains('@')) return 'Email chưa hợp lệ';
                        return null;
                      },
                    ),

                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _passwordController,
                      obscureText: _hidePassword,
                      textInputAction: TextInputAction.done,
                      // Bấm "Xong" trên bàn phím là gửi form, không phải chạm nút.
                      onFieldSubmitted: (_) => _isLoading ? null : _submit(),
                      autofillHints: _isRegister
                          ? const [AutofillHints.newPassword]
                          : const [AutofillHints.password],
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              _hidePassword = !_hidePassword;
                            });
                          },
                          icon: Icon(
                            _hidePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.length < 6) {
                          return 'Mật khẩu cần ít nhất 6 ký tự';
                        }
                        return null;
                      },
                    ),

                    if (!_isRegister)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _isLoading ? null : _forgotPassword,
                          child: const Text('Quên mật khẩu?'),
                        ),
                      ),

                    const SizedBox(height: 12),

                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _isLoading ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _isRegister ? 'Đăng ký' : 'Đăng nhập',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),

                    if (_googleClientId.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              'hoặc',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 50,
                        child: OutlinedButton.icon(
                          onPressed: _isLoading ? null : _signInWithGoogle,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black87,
                            side: BorderSide(color: Colors.grey.shade300),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(
                            Icons.g_mobiledata_rounded,
                            size: 28,
                            color: Color(0xFF1A73E8),
                          ),
                          label: const Text(
                            'Tiếp tục với Google',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () {
                              setState(() {
                                _isRegister = !_isRegister;
                              });
                            },
                      child: Text(
                        _isRegister
                            ? 'Đã có tài khoản? Đăng nhập'
                            : 'Chưa có tài khoản? Đăng ký',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hộp thoại riêng để quản lý vòng đời TextEditingController.
class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Quên mật khẩu'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(
          labelText: 'Email của bạn',
          prefixIcon: Icon(Icons.email_outlined),
        ),
        onSubmitted: (_) {
          Navigator.of(context).pop(_controller.text.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(context).pop(_controller.text.trim());
          },
          child: const Text('Gửi yêu cầu'),
        ),
      ],
    );
  }
}

class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog({
    required this.email,
    this.demoCode,
    this.infoMessage,
  });

  final String email;
  final String? demoCode;
  final String? infoMessage;

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  final _passController = TextEditingController();
  bool _hidePass = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController(text: widget.demoCode ?? '');
  }

  @override
  void dispose() {
    _codeController.dispose();
    _passController.dispose();
    super.dispose();
  }

  // Gửi ngay trong hộp thoại: mã sai thì báo tại chỗ để nhập lại, không phải xin mã mới.
  Future<void> _confirm() async {
    if (_sending || !_formKey.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ApiClient.instance.resetPassword(
        email: widget.email,
        code: _codeController.text.trim(),
        newPassword: _passController.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không kết nối được máy chủ. Thử lại sau.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hint = (widget.demoCode != null && widget.demoCode!.isNotEmpty)
        ? 'Mã OTP (chế độ dev): ${widget.demoCode}'
        : (widget.infoMessage ??
              'Nhập mã OTP 6 chữ số đã gửi tới ${widget.email}');
    return AlertDialog(
      title: const Text('Đặt lại mật khẩu'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(hint, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            TextFormField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Mã OTP (6 chữ số)',
                prefixIcon: Icon(Icons.pin_outlined),
              ),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.length < 6) return 'Nhập đủ 6 chữ số OTP';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passController,
              obscureText: _hidePass,
              decoration: InputDecoration(
                labelText: 'Mật khẩu mới',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(
                    _hidePass
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _hidePass = !_hidePass),
                ),
              ),
              validator: (v) {
                if (v == null || v.length < 6) {
                  return 'Mật khẩu tối thiểu 6 ký tự';
                }
                return null;
              },
              onFieldSubmitted: (_) => _confirm(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _sending ? null : _confirm,
          child: const Text('Xác nhận'),
        ),
      ],
    );
  }
}
