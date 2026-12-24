import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/order_service.dart';
import '../../core/realtime_service.dart';
import 'order_progress_cards.dart';

/// Khung trao đổi trực tiếp giữa khách hàng và tiệm gắn liền với từng đơn hàng (realtime qua SignalR).
class OrderChatCard extends StatefulWidget {
  const OrderChatCard({super.key, required this.orderId});

  final int orderId;

  @override
  State<OrderChatCard> createState() => _OrderChatCardState();
}

class _OrderChatCardState extends State<OrderChatCard> {
  final _ctrl = TextEditingController();
  List<Map<String, dynamic>> _messages = [];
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
    super.dispose();
  }

  Future<void> _load() async {
    if (!ApiClient.instance.isLoggedIn) return;
    try {
      final items = await OrderService.getOrderMessages(widget.orderId);
      if (mounted) setState(() => _messages = items);
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final saved = await OrderService.sendOrderMessage(widget.orderId, text);
      if (!mounted) return;
      _ctrl.clear();
      setState(() {
        if (!_messages.any((m) => m['id'] == saved['id'])) {
          _messages = [..._messages, saved];
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gửi tin nhắn thất bại: $e')),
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
    return DetailSection(
      icon: Icons.chat_bubble_outline_rounded,
      title: 'Trao đổi với tiệm (${_messages.length})',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_messages.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.insetSurface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Chưa có tin nhắn. Bạn có thể nhắn trực tiếp cho nhân viên về vết bẩn, đồ dễ ra màu hoặc giờ giao nhận.',
                style: TextStyle(fontSize: 12.5, color: context.mutedColor),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _messages.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final m = _messages[idx];
                  final senderId = m['senderId']?.toString();
                  final isMine = myId != null && senderId == myId;
                  return Align(
                    alignment:
                        isMine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 260),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isMine ? primaryBlue : context.insetSurface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: isMine
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMine
                                ? 'Bạn · ${_fmtTime(m['createdAt'])}'
                                : '${m['senderName'] ?? 'Tiệm'} · ${_fmtTime(m['createdAt'])}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: isMine
                                  ? Colors.white.withValues(alpha: 0.8)
                                  : context.mutedColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          if ((m['imageUrl']?.toString() ?? '').isNotEmpty) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                m['imageUrl'].toString().startsWith('http')
                                    ? m['imageUrl'].toString()
                                    : '${ApiClient.hostUrl}${m['imageUrl']}',
                                headers:
                                    (ApiClient.instance.token ?? '').isNotEmpty
                                    ? {
                                        'Authorization':
                                            'Bearer ${ApiClient.instance.token}',
                                      }
                                    : null,
                                width: 190,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Text(
                                  '[Không tải được ảnh]',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                          if ((m['content']?.toString() ?? '').isNotEmpty)
                            Text(
                              m['content']?.toString() ?? '',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: isMine
                                    ? Colors.white
                                    : context.headingColor,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  maxLength: 500,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                    hintText: 'Nhập tin nhắn cho tiệm...',
                    counterText: '',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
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
        ],
      ),
    );
  }
}
