import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/settings_service.dart';
import '../../models/models.dart';

/// Sheet "Gợi ý gói giặt": khách tả loại đồ / chất liệu, máy chủ đề xuất dịch vụ; chọn một gợi ý thì [onPick] mở đặt đơn với dịch vụ đó.
void showSuggestSheet(
  BuildContext context,
  List<ServiceModel> services,
  void Function(int serviceId) onPick,
) {
  final noteCtrl = TextEditingController();
  String itemType = 'quần áo';
  String material = 'cotton';
  bool urgent = false;
  bool loading = false;
  Map<String, dynamic>? result;
  String? error;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.cardSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        Future<void> runSuggest() async {
          setSheet(() {
            loading = true;
            error = null;
          });
          try {
            final res = await SettingsService.suggest(
              itemType: itemType,
              material: material,
              note: noteCtrl.text.trim(),
              urgent: urgent,
            );
            setSheet(() {
              result = res;
              loading = false;
            });
          } catch (e) {
            setSheet(() {
              error = e is ApiException
                  ? e.message
                  : 'Chưa gợi ý được lúc này, hãy thử lại.';
              loading = false;
            });
          }
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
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
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: brandGradient,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Gợi ý gói giặt phù hợp',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: context.headingColor,
                            ),
                          ),
                          Text(
                            'Chọn loại đồ và chất liệu để nhận đề xuất ngay',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.mutedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: itemType,
                        decoration: const InputDecoration(labelText: 'Loại đồ'),
                        items:
                            const [
                                  'quần áo',
                                  'vest',
                                  'đầm',
                                  'giày',
                                  'chăn',
                                  'gấu bông',
                                ]
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text(v),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) =>
                            setSheet(() => itemType = v ?? 'quần áo'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: material,
                        decoration: const InputDecoration(
                          labelText: 'Chất liệu',
                        ),
                        items:
                            const ['cotton', 'lụa', 'len', 'da', 'jean', 'dạ']
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text(v),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) =>
                            setSheet(() => material = v ?? 'cotton'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Mô tả thêm (tùy chọn)',
                    hintText: 'VD: Áo vest công sở, cổ áo hơi ố...',
                  ),
                ),
                CheckboxListTile(
                  value: urgent,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Cần lấy gấp trong ngày'),
                  onChanged: (v) => setSheet(() => urgent = v ?? false),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: loading ? null : runSuggest,
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: Text(loading ? 'Đang phân tích...' : 'Xem gợi ý'),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!, style: const TextStyle(color: Colors.red)),
                ],
                if (result != null) ...[
                  const SizedBox(height: 14),
                  if ((result!['tip']?.toString() ?? '').isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: paleBlue,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.tips_and_updates_outlined,
                            color: primaryBlue,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              result!['tip'].toString(),
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: darkBlue,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  ...((result!['suggestions'] as List?) ?? []).map((item) {
                    final map = item as Map<String, dynamic>;
                    final sid = (map['serviceId'] as num?)?.toInt();
                    final svc = services.where((s) => s.id == sid).firstOrNull;
                    if (svc == null) return const SizedBox.shrink();
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: paleBlue,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(svc.iconData, color: primaryBlue),
                      ),
                      title: Text(
                        svc.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(map['reason']?.toString() ?? ''),
                      trailing: Text(
                        '${svc.formattedPrice}đ',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: primaryBlue,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        onPick(svc.id);
                      },
                    );
                  }),
                ],
              ],
            ),
          ),
        );
      },
    ),
  ).whenComplete(noteCtrl.dispose);
}
