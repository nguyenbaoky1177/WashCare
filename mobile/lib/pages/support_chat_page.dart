import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/app_colors.dart';
import '../core/order_service.dart';
import '../core/realtime_service.dart';

/// Màn hình nhắn tin hỗ trợ trực tiếp với tiệm WashCare (đồng bộ realtime với /tin-nhan của Nhân viên).
class SupportChatPage extends StatefulWidget {
  const SupportChatPage({super.key});

  @override
  State<SupportChatPage> createState() => _SupportChatPageState();
}

class _SupportChatPageState extends State<SupportChatPage> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    RealtimeService.chatTick.addListener(_load);
  }

  @override
  void dispose() {
    RealtimeService.chatTick.removeListener(_load);
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!ApiClient.instance.isLoggedIn) return;
    try {
      final items = await OrderService.getSupportMessages();
      if (!mounted) return;
      setState(() {
        _messages = items;
        _loading = false;
      });
      _scrollBottom();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _scrollBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final saved = await OrderService.sendSupportMessage(text);
      if (!mounted) return;
      _ctrl.clear();
      setState(() {
        if (!_messages.any((m) => m['id'] == saved['id'])) {
          _messages = [..._messages, saved];
        }
      });
      _scrollBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không gửi được tin nhắn: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _fmtTime(dynamic raw) {
    final dt = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (dt == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)} ${two(dt.day)}/${two(dt.month)}';
  }

  @override
  Widget build(BuildContext context) {
    final myId = ApiClient.instance.currentUser?.id;
    final token = ApiClient.instance.token ?? '';

    return Scaffold(
      backgroundColor: context.pageSurface,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Nhắn tin với WashCare',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            Text(
              'Tư vấn dịch vụ & hỗ trợ trực tiếp',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 52,
                            color: primaryBlue.withValues(alpha: 0.7),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Bạn cần tư vấn gói giặt hay hỗ trợ?',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: context.headingColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Nhắn ngay bên dưới, nhân viên WashCare sẽ phản hồi tức thì.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: context.mutedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: _scroll,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final m = _messages[idx];
                      final isMine =
                          myId != null && m['senderId']?.toString() == myId;
                      final img = m['imageUrl']?.toString() ?? '';
                      final fullImg = img.startsWith('http')
                          ? img
                          : (img.isNotEmpty ? '${ApiClient.hostUrl}$img' : '');
                      final text = m['content']?.toString() ?? '';
                      return Align(
                        alignment: isMine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 275),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: isMine ? primaryBlue : context.cardSurface,
                            borderRadius: BorderRadius.circular(16),
                            border: isMine
                                ? null
                                : Border.all(color: context.cardOutline),
                          ),
                          child: Column(
                            crossAxisAlignment: isMine
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              Text(
                                isMine
                                    ? 'Bạn · ${_fmtTime(m['createdAt'])}'
                                    : '${m['senderName'] ?? 'WashCare'} · ${_fmtTime(m['createdAt'])}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: isMine
                                      ? Colors.white.withValues(alpha: 0.8)
                                      : context.mutedColor,
                                ),
                              ),
                              if (fullImg.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(
                                    fullImg,
                                    headers: token.isNotEmpty
                                        ? {'Authorization': 'Bearer $token'}
                                        : null,
                                    width: 210,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Text(
                                      '[Không tải được ảnh]',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                              if (text.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  text,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: isMine
                                        ? Colors.white
                                        : context.headingColor,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: context.cardSurface,
                border: Border(top: BorderSide(color: context.cardOutline)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      maxLength: 500,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Nhập tin nhắn cho WashCare...',
                        counterText: '',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _sending ? null : _send,
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryBlue,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
