import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/task_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';
import '../services/task_service.dart';
import 'task_form_screen.dart';

class HomeScreen extends StatefulWidget {
  final int initialTab;

  const HomeScreen({super.key, this.initialTab = 0});

  @override
  State createState() => _HomeScreenState();
}

class _HomeScreenState extends State {
  final TextEditingController _searchController = TextEditingController();

  int _currentIndex = 0;

  // Dữ liệu Công việc
  List _tasks = [];
  bool _isLoadingTasks = true;
  String? _selectedStatus; // null = Tất cả | 'todo' | 'doing' | 'done'

  // Dữ liệu Môn học (dùng chung cho cả 2 tab)
  List _subjects = [];
  Map _subjectNames = {};
  bool _isLoadingSubjects = true;
  String? _subjectsError;

  bool _loggingOut = false;

  int get _initialTab {
    final currentWidget = widget;
    if (currentWidget is HomeScreen) {
      return currentWidget.initialTab;
    }
    return 0;
  }

  @override
  void initState() {
    super.initState();
    _currentIndex = _initialTab == 1 ? 1 : 0;
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int? _toInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }

  String _formatDate(DateTime d) {
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    return '$day/$month/${d.year}';
  }

  Map _taskToMap(TaskModel task) {
    return {
      'id': task.id,
      'user_id': task.userId,
      'subject_id': task.subjectId,
      'title': task.title,
      'description': task.description,
      'priority': task.priority,
      'status': task.status,
      'is_pinned': task.isPinned,
      'due_date': task.dueDate?.toIso8601String(),
    };
  }

  _handleUnauthorized() async {
    if (_loggingOut) return;
    _loggingOut = true;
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

  _loadSubjects({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoadingSubjects = true;
        _subjectsError = null;
      });
    }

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
          final names = {};
          for (final item in decoded) {
            if (item is Map) {
              final mapItem = Map.from(item);
              items.add(mapItem);

              final id = _toInt(mapItem['id']);
              if (id == null) continue;
              final code = mapItem['subject_code']?.toString().trim() ?? '';
              final name = mapItem['subject_name']?.toString().trim() ?? '';
              final label = code.isNotEmpty
                  ? (name.isNotEmpty ? '$code - $name' : code)
                  : name;
              if (label.isNotEmpty) {
                names[id] = label;
              }
            }
          }
          if (!mounted) return;
          setState(() {
            _subjects = items;
            _subjectNames = names;
            _subjectsError = null;
          });
        } else {
          throw Exception('Dữ liệu trả về không đúng định dạng danh sách');
        }
      } else {
        if (!mounted) return;
        setState(() {
          _subjectsError =
              _extractError(res, 'Không thể tải danh sách môn học');
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _subjectsError = 'Không thể kết nối đến server: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoadingSubjects = false);
      }
    }
  }

  _loadTasks({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() => _isLoadingTasks = true);
    }
    try {
      final data = await TaskService.getTasks(
        status: _selectedStatus,
        keyword: _searchController.text,
      );
      if (!mounted) return;
      setState(() => _tasks = data);
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await _handleUnauthorized();
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setState(() => _isLoadingTasks = false);
    }
  }

  _loadAll() async {
    if (mounted) {
      setState(() {
        _isLoadingTasks = true;
        _isLoadingSubjects = true;
        _subjectsError = null;
      });
    }
    await _loadSubjects(showLoading: false);
    if (_loggingOut || !mounted) return;
    await _loadTasks(showLoading: false);
  }

  // --- Thao tác CÔNG VIỆC ---

  _toggleDone(TaskModel task) async {
    final newStatus = task.status == 'done' ? 'todo' : 'done';
    try {
      final ok = await TaskService.updateTask(task.id, {'status': newStatus});
      if (ok && mounted) await _loadTasks(showLoading: false);
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await _handleUnauthorized();
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent),
      );
    }
  }

  _togglePin(TaskModel task) async {
    try {
      final ok = await TaskService.updateTask(
        task.id,
        {'is_pinned': !task.isPinned},
      );
      if (ok && mounted) await _loadTasks(showLoading: false);
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await _handleUnauthorized();
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent),
      );
    }
  }

  _confirmDeleteTask(TaskModel task) async {
    final confirmed = await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa công việc'),
        content: Text('Bạn có chắc muốn xóa "${task.title}"?'),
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
    await _deleteTask(task.id);
  }

  _deleteTask(int id) async {
    try {
      final ok = await TaskService.deleteTask(id);
      if (ok && mounted) await _loadTasks(showLoading: false);
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await _handleUnauthorized();
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent),
      );
    }
  }

  _openTaskForm({TaskModel? task}) async {
    final saved = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TaskFormScreen(
          task: task != null ? _taskToMap(task) : null,
        ),
      ),
    );
    if (saved == true && mounted) {
      await _loadAll();
    }
  }

  // --- Thao tác MÔN HỌC ---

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
        await _loadSubjects(showLoading: false);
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

  _confirmDeleteSubject(Map subject) async {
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
        // Tải lại cả 2 tab để nhãn môn học trên Công việc được gỡ ngay
        await _loadAll();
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

  // --- Helper giao diện ---

  Color _priorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'high':
        return Colors.redAccent;
      case 'low':
        return Colors.green;
      default:
        return Colors.orange;
    }
  }

  String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'doing':
        return 'Đang làm';
      case 'done':
        return 'Đã xong';
      default:
        return 'Cần làm';
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'doing':
        return Colors.indigo;
      case 'done':
        return Colors.green;
      default:
        return Colors.blueGrey;
    }
  }

  Widget _buildBadge({
    required String label,
    required Color color,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDueBadge(DateTime dueDate, bool isDone) {
    final local = dueDate.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(local.year, local.month, local.day);
    final soon = today.add(const Duration(days: 2));
    final dateText = _formatDate(local);

    if (isDone) {
      return _buildBadge(
        label: 'Hạn: $dateText',
        color: Colors.grey.shade600,
        icon: Icons.event_available,
      );
    }
    if (dueDay.isBefore(today)) {
      return _buildBadge(
        label: 'Quá hạn: $dateText',
        color: Colors.redAccent,
        icon: Icons.warning_amber_rounded,
      );
    }
    if (!dueDay.isAfter(soon)) {
      return _buildBadge(
        label: dueDay == today ? 'Hôm nay ($dateText)' : 'Sắp hạn: $dateText',
        color: Colors.deepOrange,
        icon: Icons.schedule,
      );
    }
    return _buildBadge(
      label: 'Hạn: $dateText',
      color: Colors.blueGrey,
      icon: Icons.calendar_today,
    );
  }

  Widget _buildFilterChip(String label, String? statusValue) {
    final selected = _selectedStatus == statusValue;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        setState(() => _selectedStatus = statusValue);
        _loadTasks();
      },
    );
  }

  // --- Giao diện TAB 1: CÔNG VIỆC ---

  Widget _buildTasksTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Tìm kiếm công việc...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchController.clear();
                  _loadTasks();
                },
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
            onSubmitted: (_) => _loadTasks(),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              _buildFilterChip('Tất cả', null),
              const SizedBox(width: 8),
              _buildFilterChip('Cần làm', 'todo'),
              const SizedBox(width: 8),
              _buildFilterChip('Đang làm', 'doing'),
              const SizedBox(width: 8),
              _buildFilterChip('Đã xong', 'done'),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _isLoadingTasks
              ? const Center(child: CircularProgressIndicator())
              : _tasks.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Chưa có công việc nào.\nNhấn nút + để thêm công việc đầu tiên!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        await _loadAll();
                      },
                      child: ListView.builder(
                        padding: const EdgeInsets.only(top: 6, bottom: 88),
                        itemCount: _tasks.length,
                        itemBuilder: (context, index) {
                          final rawTask = _tasks[index];
                          if (rawTask is! TaskModel) {
                            return const SizedBox.shrink();
                          }
                          final task = rawTask;
                          final isDone = task.status == 'done';
                          final subjectLabel = task.subjectId != null
                              ? _subjectNames[task.subjectId]?.toString()
                              : null;

                          return Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: ListTile(
                              onTap: () => _openTaskForm(task: task),
                              leading: Checkbox(
                                value: isDone,
                                onChanged: (_) => _toggleDone(task),
                              ),
                              title: Text(
                                task.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  decoration: isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (task.description != null &&
                                      task.description!.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      task.description!,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      _buildBadge(
                                        label: task.priority.toUpperCase(),
                                        color: _priorityColor(task.priority),
                                      ),
                                      _buildBadge(
                                        label: _statusLabel(task.status),
                                        color: _statusColor(task.status),
                                      ),
                                      if (subjectLabel != null &&
                                          subjectLabel.isNotEmpty)
                                        _buildBadge(
                                          label: subjectLabel,
                                          color: Colors.blue,
                                          icon: Icons.book_outlined,
                                        ),
                                      if (task.dueDate != null)
                                        _buildDueBadge(task.dueDate!, isDone),
                                    ],
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip:
                                        task.isPinned ? 'Bỏ ghim' : 'Ghim',
                                    icon: Icon(
                                      task.isPinned
                                          ? Icons.push_pin
                                          : Icons.push_pin_outlined,
                                      color: task.isPinned
                                          ? Colors.blue
                                          : Colors.grey,
                                    ),
                                    onPressed: () => _togglePin(task),
                                  ),
                                  IconButton(
                                    tooltip: 'Xóa',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.redAccent,
                                    ),
                                    onPressed: () => _confirmDeleteTask(task),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  // --- Giao diện TAB 2: MÔN HỌC ---

  Widget _buildSubjectsTab() {
    if (_isLoadingSubjects) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_subjectsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              Text(_subjectsError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loadSubjects,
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
        await _loadSubjects(showLoading: false);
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
                onPressed: () => _confirmDeleteSubject(subject),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTasksTab = _currentIndex == 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(isTasksTab ? 'Task & Study Manager' : 'Quản lý Môn học'),
        actions: [
          IconButton(
            tooltip: 'Hồ sơ',
            icon: const Icon(Icons.person_outline),
            onPressed: () {
              Navigator.pushNamed(context, '/profile');
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          _buildTasksTab(),
          _buildSubjectsTab(),
        ],
      ),
      floatingActionButton: isTasksTab
          ? FloatingActionButton(
              tooltip: 'Thêm công việc',
              onPressed: () => _openTaskForm(),
              child: const Icon(Icons.add),
            )
          : FloatingActionButton.extended(
              onPressed: _openAddSubjectDialog,
              icon: const Icon(Icons.add),
              label: const Text('Thêm môn học'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() => _currentIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.checklist_outlined),
            selectedIcon: Icon(Icons.checklist),
            label: 'Công việc',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Môn học',
          ),
        ],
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