// filepath: lib/services/user_identity_service.dart
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class UserIdentity {
  final String userId;
  final String displayName;
  const UserIdentity({required this.userId, required this.displayName});
}

class UserIdentityService {
  static const _kUserIdKey = 'user_identity.userId';
  static const _kDisplayNameKey = 'user_identity.displayName';

  const UserIdentityService();

  Future<UserIdentity> getOrCreateIdentity() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_kUserIdKey);
    var name = prefs.getString(_kDisplayNameKey);

    if (id == null || id.isEmpty) {
      id = const Uuid().v4();
      await prefs.setString(_kUserIdKey, id);
    }
    if (name == null || name.isEmpty) {
      name = 'Usuario';
      await prefs.setString(_kDisplayNameKey, name);
    }
    return UserIdentity(userId: id, displayName: name);
  }

  Future<void> setDisplayName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDisplayNameKey, name);
  }
}

