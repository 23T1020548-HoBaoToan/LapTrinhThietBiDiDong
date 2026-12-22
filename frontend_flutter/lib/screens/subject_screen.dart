import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/api_config.dart';
import '../services/auth_service.dart';

class SubjectScreen extends StatefulWidget {
  const SubjectScreen({super.key});

  @override
  State createState() => _SubjectScreenState();
}

class _SubjectScreenState extends State {
  List _subjects = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchSubjects();
  }

  _handleUnauthorized() async {
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  String _extractError(http.Response res, String fallback) {
    try {
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map && data['detail'] != null) {
        return data['detail'].toString();
      }
    } catch (_) {}
    return '$fallback (mã lỗi ${res.statusCode})';
  }

  int? _toInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }

  _fetchSubjects() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await AuthService.getToken();
      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/subjects/'),
        headers: headers,
      );

      if (res.statusCode == 401) {
        await _handleUnauthorized();
        return;
      }

      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is List) {
          final items = [];
          for (final item in decoded) {
            if (item is Map) {
              items.add(Map.from(item));
            }
          }
          if (!mounted) return;
          setState(() {
            _subjects = items;
          });
        } else {
          throw Exception('Dữ liệu trả về không đúng định dạng danh sách');
        }
      } else {
        if (!mounted) return;
        setState(() {
          _errorMessage = _extractError(res, 'Không thể tải danh sách môn học');
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Không thể kết nối đến server: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  _openAddSubjectDialog() async {
    final result = await showDialog(
      context: context,
      builder: (_) => const _SubjectFormDialog(),
    );

    if (result is! Map) return;
    final name = result['subject_name']?.toString().trim() ?? '';
    if (name.isEmpty) return;

    final rawCode = result['subject_code']?.toString().trim() ?? '';
    await _createSubject(
      subjectCode: rawCode.isEmpty ? null : rawCode,
      subjectName: name,
    );
  }

  _createSubject({
    String? subjectCode,
    required String subjectName,
  }) async {
    try {
      final token = await AuthService.getToken();
      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/subjects/'),
        headers: headers,
        body: jsonEncode({
          'subject_code': subjectCode,
          'subject_name': subjectName,
        }),
      );

      if (res.statusCode == 401) {
        await _handleUnauthorized();
        return;
      }

      if (!mounted) return;

      if (res.statusCode == 200 || res.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã thêm môn học mới.'),
            backgroundColor: Colors.green,
          ),
        );
        await _fetchSubjects();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_extractError(res, 'Thêm môn học thất bại')),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi kết nối: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  _confirmDelete(Map subject) async {
    final id = _toInt(subject['id']);
    if (id == null) return;
    final code = subject['subject_code']?.toString().trim() ?? '';
    final name = subject['subject_name']?.toString().trim() ?? 'môn học này';
    final displayName = code.isNotEmpty ? '$code - $name' : name;

    final confirmed = await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa môn học'),
        content: Text(
          'Bạn có chắc muốn xóa "$displayName"? Các công việc gắn với môn này sẽ chuyển subject_id về trống (nếu DB đặt ON DELETE SET NULL).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final token = await AuthService.getToken();
      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final res = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/subjects/$id'),
        headers: headers,
      );

      if (res.statusCode == 401) {
        await _handleUnauthorized();
        return;
      }

      if (!mounted) return;

      if (res.statusCode == 200 || res.statusCode == 204) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã xóa môn học.'),
            backgroundColor: Colors.green,
          ),
        );
        await _fetchSubjects();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_extractError(res, 'Xóa môn học thất bại')),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi kết nối: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
              const SizedBox(height: 12),
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _fetchSubjects,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    if (_subjects.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.book_outlined, size: 56, color: Colors.grey),
              SizedBox(height: 12),
              Text(
                'Chưa có môn học nào',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 6),
              Text(
                'Nhấn nút "Thêm môn học" bên dưới để tạo môn học đầu tiên.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        await _fetchSubjects();
      },
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        itemCount: _subjects.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final rawSubject = _subjects[index];
          if (rawSubject is! Map) return const SizedBox.shrink();
          final subject = rawSubject;
          final code = subject['subject_code']?.toString().trim() ?? '';
          final name = subject['subject_name']?.toString().trim() ?? 'Không tên';

          return Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade300),
            ),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.blue.shade50,
                child: const Icon(Icons.book_outlined, color: Colors.blue),
              ),
              title: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: code.isNotEmpty
                  ? Text(
                      'Mã học phần: $code',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : null,
              trailing: IconButton(
                tooltip: 'Xóa môn học',
                icon: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
                onPressed: () => _confirmDelete(subject),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý Môn học'),
        leading: canPop
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/home',
                  (route) => false,
                ),
              ),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _fetchSubjects,
          ),
        ],
      ),
      body: SafeArea(child: _buildBody()),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddSubjectDialog,
        icon: const Icon(Icons.add),
        label: const Text('Thêm môn học'),
      ),
    );
  }
}

class _SubjectFormDialog extends StatefulWidget {
  const _SubjectFormDialog();

  @override
  State createState() => _SubjectFormDialogState();
}

class _SubjectFormDialogState extends State {
  final _formKey = GlobalKey();
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final formState = _formKey.currentState;
    if (formState is! FormState || !formState.validate()) return;
    final code = _codeController.text.trim();
    Navigator.pop(context, {
      'subject_code': code.isEmpty ? null : code,
      'subject_name': _nameController.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thêm môn học mới'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _codeController,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Mã học phần (tùy chọn)',
                  hintText: 'VD: TIN4012',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'Tên môn học *',
                  hintText: 'VD: Lập trình thiết bị di động',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vui lòng nhập tên môn học';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Thêm'),
        ),
      ],
    );
  }
}