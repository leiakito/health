import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 自定义 AuthStore：将 PocketBase 的 Token 和用户模型持久化到本地磁盘，
/// 解决 App 重启后登录态丢失的问题。
class SharedPrefAuthStore extends AuthStore {
  final SharedPreferences _prefs;
  static const _tokenKey = 'pb_auth';
  static const _modelKey = 'pb_auth_model';

  SharedPrefAuthStore(this._prefs) {
    // 初始化时从本地恢复已保存的 Token
    final token = _prefs.getString(_tokenKey) ?? '';
    if (token.isNotEmpty) {
      // 尝试恢复缓存的用户模型
      RecordModel? record;
      final modelJson = _prefs.getString(_modelKey);
      if (modelJson != null && modelJson.isNotEmpty) {
        try {
          record = RecordModel.fromJson(
            jsonDecode(modelJson) as Map<String, dynamic>,
          );
        } catch (_) {
          // 模型数据损坏，忽略，Token 仍可用于恢复登录态
        }
      }
      super.save(token, record);
    }
  }

  @override
  void save(String newToken, RecordModel? newRecord) {
    super.save(newToken, newRecord);
    _prefs.setString(_tokenKey, newToken);
    if (newRecord != null) {
      _prefs.setString(_modelKey, jsonEncode(newRecord.toJson()));
    }
  }

  @override
  void clear() {
    super.clear();
    _prefs.remove(_tokenKey);
    _prefs.remove(_modelKey);
  }
}

/// 全局 PocketBase 客户端实例
late final PocketBase pb;

/// 初始化 PocketBase 客户端，必须在 runApp 之前调用。
Future<void> initPocketBase() async {
  final prefs = await SharedPreferences.getInstance();

  // Web 用 localhost；Android 模拟器用 10.0.2.2；其他平台用 localhost
  final host = kIsWeb
      ? 'localhost'
      : (defaultTargetPlatform == TargetPlatform.android ? '10.0.2.2' : 'localhost');
  const port = 8090;

  pb = PocketBase(
    'http://$host:$port',
    authStore: SharedPrefAuthStore(prefs),
  );

  // 如果之前有缓存的 Token，尝试用其验证登录态是否仍然有效
  if (pb.authStore.isValid) {
    try {
      await pb.collection('users').authRefresh();
    } catch (_) {
      // 用户 token 刷新失败，尝试管理员 token 刷新
      try {
        await pb.admins.authRefresh();
      } catch (_) {
        // Token 已过期或无效，清除本地缓存
        pb.authStore.clear();
      }
    }
  }
}
