import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/entry.dart';

/// 云端连接配置（由「我的 → 云端同步设置」填写，保存在本机）。
/// [baseUrl] 为后端 API 根地址，例如 https://api.example.com/v1
class CloudConfig {
  final String baseUrl;
  final String? token;

  const CloudConfig({required this.baseUrl, this.token});

  bool get isConfigured => baseUrl.trim().isNotEmpty;

  CloudConfig copyWith({String? baseUrl, String? token}) => CloudConfig(
        baseUrl: baseUrl ?? this.baseUrl,
        token: token ?? this.token,
      );
}

class CloudException implements Exception {
  final String message;
  final int? statusCode;
  const CloudException(this.message, {this.statusCode});
  @override
  String toString() => message;
}

/// 云端同步协议抽象。实现方只需对接以下 4 个端点，即可替换任意后端。
abstract class CloudApi {
  Future<String> login(String account, String password);
  Future<String> register(String account, String password);
  Future<void> logout();

  /// 双向增量同步：推送本地变更，拉取 [since] 之后的远端变更。
  Future<SyncResult> sync({
    required int since,
    required List<Entry> changes,
  });
}

class SyncResult {
  final int serverTime;
  final List<Entry> remoteChanges;
  const SyncResult({required this.serverTime, required this.remoteChanges});
}

/// 通用 REST 实现，协议见 README.md「云端同步协议」。
class RestCloudApi implements CloudApi {
  final CloudConfig config;
  final http.Client _client;

  RestCloudApi(this.config, {http.Client? client})
      : _client = client ?? http.Client();

  Uri _uri(String path) => Uri.parse(
        '${config.baseUrl.replaceAll(RegExp(r'/+$'), '')}$path',
      );

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (config.token != null && config.token!.isNotEmpty)
          'Authorization': 'Bearer ${config.token}',
      };

  Future<dynamic> _post(String path, Map<String, dynamic> body) async {
    final res = await _client
        .post(_uri(path), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 15));
    final data = res.body.isEmpty ? {} : jsonDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    throw CloudException(
      (data is Map && data['message'] != null)
          ? data['message'].toString()
          : '请求失败 (${res.statusCode})',
      statusCode: res.statusCode,
    );
  }

  @override
  Future<String> login(String account, String password) async {
    final data = await _post('/auth/login', {
      'account': account,
      'password': password,
    }) as Map<String, dynamic>;
    final token = data['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const CloudException('登录响应缺少 token');
    }
    return token;
  }

  @override
  Future<String> register(String account, String password) async {
    final data = await _post('/auth/register', {
      'account': account,
      'password': password,
    }) as Map<String, dynamic>;
    final token = data['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const CloudException('注册响应缺少 token');
    }
    return token;
  }

  @override
  Future<void> logout() async {
    try {
      await _post('/auth/logout', {});
    } catch (_) {
      // 登出即使网络失败也清除本地会话
    }
  }

  @override
  Future<SyncResult> sync({
    required int since,
    required List<Entry> changes,
  }) async {
    final data = await _post('/entries/sync', {
      'since': since,
      'changes': changes.map((e) => e.toMap()).toList(),
    }) as Map<String, dynamic>;

    final serverTime = (data['server_time'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    final raw = (data['changes'] as List?) ?? [];
    final remote = raw
        .whereType<Map>()
        .map((m) => Entry.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    return SyncResult(serverTime: serverTime, remoteChanges: remote);
  }
}
