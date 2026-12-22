import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_config.dart';
import 'auth_service.dart';

class SubjectService {
  static _headers() async {
    final token = await AuthService.getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static getSubjects() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/subjects/'),
      headers: await _headers(),
    );
    if (res.statusCode == 401) throw Exception('UNAUTHORIZED');
    if (res.statusCode == 200) {
      return jsonDecode(utf8.decode(res.bodyBytes));
    }
    throw Exception('Không thể tải danh sách môn học (${res.statusCode})');
  }

  static createSubject(String name, {String? code}) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/subjects/'),
      headers: await _headers(),
      body: jsonEncode({
        'name': name,
        if (code != null && code.isNotEmpty) 'code': code,
      }),
    );
    if (res.statusCode == 401) throw Exception('UNAUTHORIZED');
    return res.statusCode == 200 || res.statusCode == 201;
  }

  static updateSubject(int id, String name, {String? code}) async {
    final res = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/subjects/$id'),
      headers: await _headers(),
      body: jsonEncode({
        'name': name,
        if (code != null && code.isNotEmpty) 'code': code,
      }),
    );
    if (res.statusCode == 401) throw Exception('UNAUTHORIZED');
    return res.statusCode == 200;
  }

  static deleteSubject(int id) async {
    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/subjects/$id'),
      headers: await _headers(),
    );
    if (res.statusCode == 401) throw Exception('UNAUTHORIZED');
    return res.statusCode == 200 || res.statusCode == 204;
  }
}