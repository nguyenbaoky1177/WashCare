import 'package:flutter/foundation.dart';

import '../models/profile_model.dart';
import 'api_client.dart';

class ProfileCache {
  static Future<ProfileModel?> getProfile({bool forceNetwork = false}) async {
    final api = ApiClient.instance;
    if (!api.isLoggedIn) return null;
    if (!forceNetwork && api.currentUser != null) {
      // Làm mới ngầm; lỗi (kể cả phiên bị thu hồi khiến currentUser = null) chỉ ghi log.
      api.fetchMe().then<void>(
        (_) {},
        onError: (Object e) => debugPrint('Profile refresh error: $e'),
      );
      return api.currentUser;
    }
    try {
      return await api.fetchMe();
    } catch (e) {
      debugPrint('ProfileCache fetch error: $e');
      return api.currentUser;
    }
  }

  static Future<void> updateCache(ProfileModel profile) async {
    await ApiClient.instance.updateLocalUser(profile);
  }
}
