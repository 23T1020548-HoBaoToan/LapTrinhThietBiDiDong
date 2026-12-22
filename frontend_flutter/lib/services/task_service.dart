import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/task_model.dart';
import 'api_config.dart';
import 'auth_service.dart';

class TaskService {
  static _headers() async {
    final token = await AuthService.getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // Lấy danh sách công việc (có hỗ trợ lọc theo status & từ khóa)
  static getTasks({String? status, String? keyword}) async {
    final params = <String, String>{};
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (keyword != null && keyword.trim().isNotEmpty) params['keyword'] = keyword.trim();

    final uri = Uri.parse('${ApiConfig.baseUrl}/tasks/').replace(
      queryParameters: params.isEmpty ? null : params,
    );

    final res = await http.get(uri, headers: await _headers());
    if (res.statusCode == 200) {
      final List<dynamic> data = jsonDecode(utf8.decode(res.bodyBytes));
      return data.map((e) => TaskModel.fromJson(e)).toList();
    }
    throw Exception('Lỗi tải danh sách công việc (${res.statusCode})');
  }

  // Tạo công việc mới
  static createTask({
    required String title,
    String? description,
    int? subjectId,
    String priority = 'medium',
    String status = 'todo',
    bool isPinned = false,
    DateTime? dueDate,
  }) async {
    final body = {
      'title': title,
      'description': description,
      'subject_id': subjectId,
      'priority': priority,
      'status': status,
      'is_pinned': isPinned,
      'due_date': dueDate?.toIso8601String(),
    };

    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/tasks/'),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    return res.statusCode == 200 || res.statusCode == 201;
  }

  // Cập nhật trạng thái / ghim / nội dung công việc
  static updateTask(int id, Map<String, dynamic> fields) async {
    final res = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/tasks/$id'),
      headers: await _headers(),
      body: jsonEncode(fields),
    );
    return res.statusCode == 200;
  }

  // Xóa công việc
  static deleteTask(int id) async {
    final res = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/tasks/$id'),
      headers: await _headers(),
    );
    return res.statusCode == 200;
  }
}