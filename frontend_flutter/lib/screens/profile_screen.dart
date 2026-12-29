import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/task_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';
import '../services/task_service.dart';

class _SubjectStat {
  final String label;
  final int total;
  final int done;
  final int overdue;

  const _SubjectStat({
    required this.label,
    required this.total,
    required this.done,
    required this.overdue,
  });

  int get open => total - done;
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _fullName = 'Đang tải...';
  String _email = '';

  // Thống kê công việc
  int _totalTasks = 0;
  int _todoTasks = 0;
  int _doingTasks = 0;
  int _doneTasks = 0;
  int _overdueTasks = 0;
  int _pinnedTasks = 0;

  // Thống kê môn học
  int _totalSubjects = 0;
  int _assignedTasks = 0;
  int _unassignedTasks = 0;
  List<_SubjectStat> _subjectStats = [];
  String? _subjectsError;

  bool _isLoading = true;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  int? _toInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }

  bool _isOverdue(TaskModel task, DateTime today) {
    if (task.status == 'done' || task.dueDate == null) return false;
    final local = task.dueDate!.toLocal();
    final dueDay = DateTime(local.year, local.month, local.day);
    return dueDay.isBefore(today);
  }

  Future<void> _handleUnauthorized() async {
    if (_loggingOut) return;
    _loggingOut = true;
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  Future<void> _loadProfileData() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final user = await AuthService.getMe();
      final tasks = await TaskService.getTasks();

      // Tính thống kê công việc
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      int todoCount = 0;
      int doingCount = 0;
      int doneCount = 0;
      int overdueCount = 0;
      int pinnedCount = 0;

      for (final task in tasks) {
        if (task.status == 'todo') todoCount++;
        if (task.status == 'doing') doingCount++;
        if (task.status == 'done') doneCount++;
        if (task.isPinned) pinnedCount++;
        if (_isOverdue(task, today)) overdueCount++;
      }

      // Tải danh sách môn học (lỗi phụ không chặn màn hình hồ sơ)
      final subjectLabels = <int, String>{};
      String? subjectsError;
      try {
        final token = await AuthService.getToken();
        final res = await http
            .get(
              Uri.parse('${ApiConfig.baseUrl}/subjects/'),
              headers: {
                'Content-Type': 'application/json',
                if (token != null && token.isNotEmpty)
                  'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 15));

        if (res.statusCode == 401) {
          await _handleUnauthorized();
          return;
        }

        if (res.statusCode == 200) {
          final decoded = jsonDecode(utf8.decode(res.bodyBytes));
          if (decoded is List) {
            for (final item in decoded) {
              if (item is! Map) continue;
              final id = _toInt(item['id']);
              if (id == null) continue;
              final code = item['subject_code']?.toString().trim() ?? '';
              final name = item['subject_name']?.toString().trim() ?? '';
              final label = code.isNotEmpty
                  ? (name.isNotEmpty ? '$code - $name' : code)
                  : (name.isNotEmpty ? name : 'Môn #$id');
              subjectLabels[id] = label;
            }
          } else {
            subjectsError = 'Dữ liệu môn học không đúng định dạng.';
          }
        } else {
          subjectsError = 'Không tải được môn học (mã ${res.statusCode}).';
        }
      } on TimeoutException {
        subjectsError = 'Tải môn học quá thời gian chờ.';
      } catch (_) {
        subjectsError = 'Không kết nối được API môn học.';
      }

      // Gom thống kê theo từng môn
      final totalBySubject = <int, int>{};
      final doneBySubject = <int, int>{};
      final overdueBySubject = <int, int>{};
      int assignedCount = 0;
      int unassignedCount = 0;

      for (final task in tasks) {
        final sid = task.subjectId;
        if (sid != null && subjectLabels.containsKey(sid)) {
          assignedCount++;
          totalBySubject[sid] = (totalBySubject[sid] ?? 0) + 1;
          if (task.status == 'done') {
            doneBySubject[sid] = (doneBySubject[sid] ?? 0) + 1;
          }
          if (_isOverdue(task, today)) {
            overdueBySubject[sid] = (overdueBySubject[sid] ?? 0) + 1;
          }
        } else {
          unassignedCount++;
        }
      }

      final stats = subjectLabels.entries.map((entry) {
        final id = entry.key;
        return _SubjectStat(
          label: entry.value,
          total: totalBySubject[id] ?? 0,
          done: doneBySubject[id] ?? 0,
          overdue: overdueBySubject[id] ?? 0,
        );
      }).toList()
        ..sort((a, b) {
          final openCmp = b.open.compareTo(a.open);
          if (openCmp != 0) return openCmp;
          final totalCmp = b.total.compareTo(a.total);
          if (totalCmp != 0) return totalCmp;
          return a.label.toLowerCase().compareTo(b.label.toLowerCase());
        });

      if (!mounted) return;
      setState(() {
        _fullName = user['full_name']?.toString() ?? 'Sinh viên';
        _email = user['email']?.toString() ?? '';
        _totalTasks = tasks.length;
        _todoTasks = todoCount;
        _doingTasks = doingCount;
        _doneTasks = doneCount;
        _overdueTasks = overdueCount;
        _pinnedTasks = pinnedCount;
        _totalSubjects = subjectLabels.length;
        _assignedTasks = assignedCount;
        _unassignedTasks = unassignedCount;
        _subjectStats = stats;
        _subjectsError = subjectsError;
        _isLoading = false;
      });
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await _handleUnauthorized();
        return;
      }
      if (!mounted) return;
      setState(() {
        _fullName = 'Không tải được thông tin';
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi tải hồ sơ: $e')),
      );
    }
  }

  Future<void> _openEditProfileDialog() async {
    final result = await showDialog>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EditProfileDialog(
        initialName: _fullName,
        email: _email,
        onNameUpdated: (newName) {
          if (mounted) {
            setState(() => _fullName = newName);
          }
        },
        onUnauthorized: _handleUnauthorized,
      ),
    );

    if (!mounted || result == null) return;
    final message = result['message'];
    if (message != null && message.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _logout() async {
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  Widget _buildSubjectStatsCard() {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.menu_book_outlined, color: Colors.blue),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Thống kê theo môn học',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  _subjectsError == null ? '$_totalSubjects môn' : 'Lỗi tải',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: _subjectsError == null
                        ? Colors.blue
                        : Colors.redAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_subjectsError != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$_subjectsError Kéo xuống để thử lại.',
                  style: TextStyle(fontSize: 13, color: Colors.orange.shade900),
                ),
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _MiniChip(
                    label: 'Tổng môn: $_totalSubjects',
                    color: Colors.blue,
                  ),
                  _MiniChip(
                    label: 'Đã gắn môn: $_assignedTasks',
                    color: Colors.indigo,
                  ),
                  _MiniChip(
                    label: 'Chưa gắn môn: $_unassignedTasks',
                    color: Colors.blueGrey,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_subjectStats.isEmpty)
                const Text(
                  'Chưa có môn học nào. Hãy thêm môn học ở tab Môn học để xem phân bố công việc.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                )
              else
                ..._subjectStats.map((stat) {
                  final ratio = stat.total == 0 ? 0.0 : stat.done / stat.total;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                stat.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (stat.overdue > 0) ...[
                              Text(
                                '${stat.overdue} quá hạn · ',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.redAccent,
                                ),
                              ),
                            ],
                            Text(
                              '${stat.done}/${stat.total} xong',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(6),
                          color: stat.overdue > 0
                              ? Colors.orange
                              : (stat.total > 0 && stat.open == 0
                                  ? Colors.green
                                  : Colors.blue),
                          backgroundColor: Colors.grey.shade200,
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double progress = _totalTasks == 0 ? 0 : _doneTasks / _totalTasks;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hồ sơ cá nhân'),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadProfileData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Column(
                        children: [
                          Card(
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                Container(
                                  height: 110,
                                  width: double.infinity,
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Color(0xFF1976D2),
                                        Color(0xFF42A5F5),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 66,
                                    bottom: 20,
                                  ),
                                  child: Column(
                                    children: [
                                      CircleAvatar(
                                        radius: 44,
                                        backgroundColor: Colors.white,
                                        child: CircleAvatar(
                                          radius: 40,
                                          backgroundColor: Colors.blue.shade100,
                                          child: const Icon(
                                            Icons.person,
                                            size: 46,
                                            color: Colors.blue,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: Text(
                                          _fullName,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _email,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      const Divider(height: 1),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          12,
                                          16,
                                          12,
                                          12,
                                        ),
                                        child: Column(
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: _StatItem(
                                                    label: 'Tổng việc',
                                                    value: '$_totalTasks',
                                                    color: Colors.blue,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: _StatItem(
                                                    label: 'Cần làm',
                                                    value: '$_todoTasks',
                                                    color: Colors.orange,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: _StatItem(
                                                    label: 'Đang làm',
                                                    value: '$_doingTasks',
                                                    color: Colors.indigo,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: _StatItem(
                                                    label: 'Đã xong',
                                                    value: '$_doneTasks',
                                                    color: Colors.green,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: _StatItem(
                                                    label: 'Quá hạn',
                                                    value: '$_overdueTasks',
                                                    color: Colors.redAccent,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: _StatItem(
                                                    label: 'Đang ghim',
                                                    value: '$_pinnedTasks',
                                                    color: Colors.teal,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          4,
                                          16,
                                          16,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                const Text(
                                                  'Tiến độ hoàn thành',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                Text(
                                                  '${(progress * 100).toStringAsFixed(0)}% ($_doneTasks/$_totalTasks)',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.grey.shade700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            LinearProgressIndicator(
                                              value: progress,
                                              minHeight: 8,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                onPressed: _email.isEmpty
                                                    ? null
                                                    : _openEditProfileDialog,
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 20,
                                                ),
                                                label: const FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    'Chỉnh sửa hồ sơ',
                                                  ),
                                                ),
                                                style: ElevatedButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    vertical: 12,
                                                    horizontal: 10,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                onPressed: _logout,
                                                icon: const Icon(
                                                  Icons.logout,
                                                  color: Colors.red,
                                                  size: 20,
                                                ),
                                                label: const FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    'Đăng xuất',
                                                    style: TextStyle(
                                                      color: Colors.red,
                                                    ),
                                                  ),
                                                ),
                                                style: OutlinedButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    vertical: 12,
                                                    horizontal: 10,
                                                  ),
                                                  side: const BorderSide(
                                                    color: Colors.red,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildSubjectStatsCard(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _EditProfileDialog extends StatefulWidget {
  final String initialName;
  final String email;
  final ValueChanged<String> onNameUpdated;
  final Future<void> Function() onUnauthorized;

  const _EditProfileDialog({
    required this.initialName,
    required this.email,
    required this.onNameUpdated,
    required this.onUnauthorized,
  });

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  final TextEditingController _currentPassCtrl = TextEditingController();
  final TextEditingController _newPassCtrl = TextEditingController();
  final TextEditingController _confirmPassCtrl = TextEditingController();

  late String _savedName;
  bool _changePassword = false;
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _savedName = widget.initialName;
    _nameCtrl = TextEditingController(text: _savedName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  String _extractError(http.Response res, String fallback) {
    try {
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map && data['detail'] != null) {
        final detail = data['detail'];
        if (detail is List && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map && first['msg'] != null) {
            return first['msg'].toString();
          }
        }
        return detail.toString();
      }
    } catch (_) {}
    return '$fallback (mã lỗi ${res.statusCode})';
  }

  Future<void> _handleSave() async {
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    final newName = _nameCtrl.text.trim();
    final nameChanged = newName != _savedName;
    final wantsPasswordChange = _changePassword;

    if (!nameChanged && !wantsPasswordChange) {
      Navigator.pop(context);
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final token = await AuthService.getToken();
      final headers = {
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      bool nameUpdatedNow = false;

      if (nameChanged) {
        final nameRes = await http
            .put(
              Uri.parse('${ApiConfig.baseUrl}/auth/me'),
              headers: headers,
              body: jsonEncode({'full_name': newName}),
            )
            .timeout(const Duration(seconds: 15));

        if (nameRes.statusCode == 401) {
          if (!mounted) return;
          Navigator.pop(context);
          await widget.onUnauthorized();
          return;
        }

        if (nameRes.statusCode != 200) {
          if (!mounted) return;
          setState(() {
            _errorMessage = _extractError(nameRes, 'Cập nhật tên thất bại');
          });
          return;
        }

        _savedName = newName;
        nameUpdatedNow = true;
        widget.onNameUpdated(newName);
      }

      if (wantsPasswordChange) {
        final passRes = await http
            .put(
              Uri.parse('${ApiConfig.baseUrl}/auth/change-password'),
              headers: headers,
              body: jsonEncode({
                'current_password': _currentPassCtrl.text,
                'new_password': _newPassCtrl.text,
              }),
            )
            .timeout(const Duration(seconds: 15));

        if (passRes.statusCode == 401) {
          if (!mounted) return;
          Navigator.pop(context);
          await widget.onUnauthorized();
          return;
        }

        if (passRes.statusCode != 200) {
          if (!mounted) return;
          final err = _extractError(passRes, 'Đổi mật khẩu thất bại');
          setState(() {
            _errorMessage = nameUpdatedNow ? 'Đã lưu tên mới. $err' : err;
          });
          return;
        }
      }

      if (!mounted) return;
      final successMessage = nameUpdatedNow && wantsPasswordChange
          ? 'Đã cập nhật hồ sơ và đổi mật khẩu thành công.'
          : wantsPasswordChange
              ? 'Đã đổi mật khẩu thành công.'
              : 'Đã cập nhật hồ sơ cá nhân.';

      Navigator.pop>(context, {'message': successMessage});
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Yêu cầu quá thời gian chờ. Vui lòng thử lại.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Không thể kết nối đến server: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        title: const Text('Chỉnh sửa hồ sơ'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    initialValue: widget.email,
                    enabled: false,
                    decoration: const InputDecoration(
                      labelText: 'Email (không thể thay đổi)',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nameCtrl,
                    enabled: !_isSaving,
                    maxLength: 100,
                    textInputAction: _changePassword
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onFieldSubmitted: (_) {
                      if (!_changePassword && !_isSaving) _handleSave();
                    },
                    decoration: const InputDecoration(
                      labelText: 'Họ và tên *',
                      prefixIcon: Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Vui lòng nhập họ và tên';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      title: const Text(
                        'Đổi mật khẩu',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Bật nếu muốn cập nhật mật khẩu',
                        style: TextStyle(fontSize: 12),
                      ),
                      secondary: const Icon(Icons.lock_outline),
                      value: _changePassword,
                      onChanged: _isSaving
                          ? null
                          : (val) {
                              setState(() {
                                _changePassword = val;
                                _errorMessage = null;
                                if (!val) {
                                  _currentPassCtrl.clear();
                                  _newPassCtrl.clear();
                                  _confirmPassCtrl.clear();
                                }
                              });
                            },
                    ),
                  ),
                  if (_changePassword) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _currentPassCtrl,
                      enabled: !_isSaving,
                      obscureText: _obscureCurrent,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu hiện tại *',
                        prefixIcon: const Icon(Icons.key_outlined),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureCurrent
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscureCurrent = !_obscureCurrent;
                            });
                          },
                        ),
                      ),
                      validator: (value) {
                        if (!_changePassword) return null;
                        if (value == null || value.isEmpty) {
                          return 'Vui lòng nhập mật khẩu hiện tại';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _newPassCtrl,
                      enabled: !_isSaving,
                      obscureText: _obscureNew,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu mới *',
                        prefixIcon: const Icon(Icons.lock_reset_outlined),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureNew
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscureNew = !_obscureNew;
                            });
                          },
                        ),
                      ),
                      validator: (value) {
                        if (!_changePassword) return null;
                        if (value == null || value.length < 6) {
                          return 'Mật khẩu mới cần tối thiểu 6 ký tự';
                        }
                        if (utf8.encode(value).length > 72) {
                          return 'Mật khẩu mới vượt quá 72 byte';
                        }
                        if (value == _currentPassCtrl.text) {
                          return 'Mật khẩu mới phải khác mật khẩu hiện tại';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _confirmPassCtrl,
                      enabled: !_isSaving,
                      obscureText: _obscureConfirm,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) {
                        if (!_isSaving) _handleSave();
                      },
                      decoration: InputDecoration(
                        labelText: 'Xác nhận mật khẩu mới *',
                        prefixIcon: const Icon(Icons.check_circle_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscureConfirm = !_obscureConfirm;
                            });
                          },
                        ),
                      ),
                      validator: (value) {
                        if (!_changePassword) return null;
                        if (value != _newPassCtrl.text) {
                          return 'Mật khẩu xác nhận không khớp';
                        }
                        return null;
                      },
                    ),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: Colors.redAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                color: Colors.redAccent,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton.icon(
            onPressed: _isSaving ? null : _handleSave,
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined, size: 18),
            label: const Text('Lưu thay đổi'),
          ),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatItem({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}