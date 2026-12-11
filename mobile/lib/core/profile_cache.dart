import 'package:flutter/foundation.dart';

import '../models/profile_model.dart';
import 'api_client.dart';

class ProfileCache {
  static Future<ProfileModel?> getProfile({bool forceNetwork = false}) async {
    final api = ApiClient.instance;
    if (!api.isLoggedIn) return null;
    if (!forceNetwork && api.currentUser != null) {
      api.fetchMe().catchError((Object e) {
        debugPrint('Profile refresh error: $e');
        return api.currentUser!;
      });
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

  static Future<void> clear() async {}
}
