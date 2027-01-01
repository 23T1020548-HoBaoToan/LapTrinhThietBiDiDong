import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/task_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';
import '../services/task_service.dart';
import 'subject_timetable_view.dart';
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
  int _subjectViewMode = 0; // 0 = Danh sách | 1 = Thời khóa biểu

  // Dữ liệu Công việc
  List _tasks = [];
  List _allTasks = [];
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

  DateTime? _parseIsoDate(dynamic value) {
    if (value == null) return null;
    final parts = value.toString().trim().split('T').first.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  String _buildSubjectSummaryText(Map subject) {
    final start = _parseIsoDate(subject['start_date']);
    final end = _parseIsoDate(subject['end_date']);
    final schedules = subject['schedules'];
    final sessionCount = schedules is List ? schedules.length : 0;

    final parts = [];
    if (start != null && end != null) {
      parts.add('${_formatDate(start)} – ${_formatDate(end)}');
    } else if (start != null) {
      parts.add('Từ ${_formatDate(start)}');
    } else if (end != null) {
      parts.add('Đến ${_formatDate(end)}');
    }

    if (sessionCount > 0) {
      parts.add('$sessionCount buổi/tuần');
    } else {
      parts.add('Chưa thiết lập lịch học');
    }

    return parts.join(' · ');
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

  Future<void> _loadAllTasksForTimetable() async {
    try {
      final allData = await TaskService.getTasks();
      if (!mounted) return;
      setState(() => _allTasks = allData);
    } catch (e) {
      if (e.toString().contains('UNAUTHORIZED')) {
        await _handleUnauthorized();
      }
    }
  }

  _loadTasks({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() => _isLoadingTasks = true);
    }
    try {
      final isUnfiltered =
          _selectedStatus == null && _searchController.text.trim().isEmpty;
      final data = await TaskService.getTasks(
        status: _selectedStatus,
        keyword: _searchController.text,
      );
      if (!mounted) return;
      setState(() {
        _tasks = data;
        if (isUnfiltered) {
          _allTasks = data;
        }
      });
      if (!isUnfiltered && !showLoading) {
        await _loadAllTasksForTimetable();
      }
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

  Future _openSubjectDialog({Map? subject}) async {
    final isEdit = subject != null;
    final subjectId = isEdit ? _toInt(subject['id']) : null;
    if (isEdit && subjectId == null) return;

    final result = await showDialog(
      context: context,
      builder: (_) => _SubjectFormDialog(initialSubject: subject),
    );

    if (result is! Map) return;
    final name = result['subject_name']?.toString().trim() ?? '';
    if (name.isEmpty) return;

    await _saveSubject(subjectId: subjectId, payload: result);
  }

  Future _saveSubject({
    int? subjectId,
    required Map payload,
  }) async {
    final isEdit = subjectId != null;
    try {
      final token = await AuthService.getToken();
      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final body = jsonEncode({
        'subject_code': payload['subject_code'],
        'subject_name': payload['subject_name'],
        'start_date': payload['start_date'],
        'end_date': payload['end_date'],
        'schedules': payload['schedules'] ?? [],
      });

      final res = await (isEdit
          ? http.put(
              Uri.parse('${ApiConfig.baseUrl}/subjects/$subjectId'),
              headers: headers,
              body: body,
            )
          : http.post(
              Uri.parse('${ApiConfig.baseUrl}/subjects/'),
              headers: headers,
              body: body,
            ));

      if (res.statusCode == 401) {
        await _handleUnauthorized();
        return;
      }

      if (!mounted) return;

      if (res.statusCode == 200 || res.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEdit ? 'Đã cập nhật môn học.' : 'Đã thêm môn học mới.',
            ),
            backgroundColor: Colors.green,
          ),
        );
        await _loadSubjects(showLoading: false);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _extractError(
                res,
                isEdit ? 'Cập nhật môn học thất bại' : 'Thêm môn học thất bại',
              ),
            ),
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

    final hasDatedTasks = _allTasks.any(
      (t) => t is TaskModel && t.dueDate != null,
    );

    if (_subjects.isEmpty && !hasDatedTasks) {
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: 0,
                  label: Text(
                    'Danh sách',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  icon: Icon(Icons.list_alt_outlined, size: 18),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text(
                    'Thời khóa biểu',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  icon: Icon(Icons.calendar_month_outlined, size: 18),
                ),
              ],
              selected: {_subjectViewMode},
              onSelectionChanged: (selection) {
                if (selection.isEmpty) return;
                setState(() => _subjectViewMode = selection.first);
              },
            ),
          ),
        ),
        Expanded(
          child: _subjectViewMode == 1
              ? SubjectTimetableView(
                  subjects: _subjects,
                  tasks: _allTasks,
                  subjectNames: _subjectNames,
                  onTapSubject: (subject) =>
                      _openSubjectDialog(subject: subject),
                  onTapTask: (task) => _openTaskForm(task: task),
                )
              : _subjects.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Chưa có môn học nào.\nChuyển sang "Thời khóa biểu" để xem công việc đến hạn.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                  onRefresh: () async {
                    await _loadSubjects(showLoading: false);
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                    itemCount: _subjects.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final rawSubject = _subjects[index];
                      if (rawSubject is! Map) return const SizedBox.shrink();
                      final subject = rawSubject;
                      final code =
                          subject['subject_code']?.toString().trim() ?? '';
                      final name =
                          subject['subject_name']?.toString().trim() ??
                              'Không tên';
                      final schedules = subject['schedules'];
                      final sessionCount =
                          schedules is List ? schedules.length : 0;
                      final summaryText = _buildSubjectSummaryText(subject);

                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                        child: ListTile(
                          onTap: () => _openSubjectDialog(subject: subject),
                          leading: CircleAvatar(
                            backgroundColor: Colors.blue.shade50,
                            child: const Icon(
                              Icons.book_outlined,
                              color: Colors.blue,
                            ),
                          ),
                          title: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (code.isNotEmpty)
                                Text(
                                  'Mã học phần: $code',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              const SizedBox(height: 2),
                              Text(
                                summaryText,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: sessionCount > 0
                                      ? Colors.blueGrey.shade700
                                      : Colors.orange.shade800,
                                ),
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Chỉnh sửa môn học',
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  color: Colors.blue,
                                ),
                                onPressed: () =>
                                    _openSubjectDialog(subject: subject),
                              ),
                              IconButton(
                                tooltip: 'Xóa môn học',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.redAccent,
                                ),
                                onPressed: () =>
                                    _confirmDeleteSubject(subject),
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


  int _countPendingTasksForToday() {
    final now = DateTime.now();
    int count = 0;
    for (final raw in _allTasks) {
      if (raw is! TaskModel) continue;
      if (raw.status.toLowerCase() == 'done' || raw.dueDate == null) continue;
      final local = raw.dueDate!.toLocal();
      if (local.year == now.year &&
          local.month == now.month &&
          local.day == now.day) {
        count++;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final isTasksTab = _currentIndex == 0;
    final todayPendingCount = _countPendingTasksForToday();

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
              onPressed: () => _openSubjectDialog(),
              icon: const Icon(Icons.add),
              label: const Text('Thêm môn học'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() => _currentIndex = index);
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.checklist_outlined),
            selectedIcon: Icon(Icons.checklist),
            label: 'Công việc',
          ),
          NavigationDestination(
            icon: Badge.count(
              count: todayPendingCount,
              isLabelVisible: todayPendingCount > 0,
              child: const Icon(Icons.menu_book_outlined),
            ),
            selectedIcon: Badge.count(
              count: todayPendingCount,
              isLabelVisible: todayPendingCount > 0,
              child: const Icon(Icons.menu_book),
            ),
            label: 'Môn học',
          ),
        ],
      ),
    );
  }
}

class _SubjectFormDialog extends StatefulWidget {
  final Map? initialSubject;

  const _SubjectFormDialog({this.initialSubject});

  @override
  State createState() => _SubjectFormDialogState();
}

class _SubjectFormDialogState extends State {
  static const _dayLabels = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  final _formKey = GlobalKey();
  late final TextEditingController _codeController;
  late final TextEditingController _nameController;
  DateTime? _startDate;
  DateTime? _endDate;
  final List _sessions = [];
  String? _dateError;

  Map? get _initialSubject {
    final currentWidget = widget;
    if (currentWidget is _SubjectFormDialog) {
      return currentWidget.initialSubject;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final s = _initialSubject;
    _codeController = TextEditingController(
      text: s?['subject_code']?.toString() ?? '',
    );
    _nameController = TextEditingController(
      text: s?['subject_name']?.toString() ?? '',
    );
    _startDate = _parseIsoDate(s?['start_date']);
    _endDate = _parseIsoDate(s?['end_date']);

    final rawSchedules = s?['schedules'];
    if (rawSchedules is List) {
      for (final item in rawSchedules) {
        if (item is Map) {
          final rawDay = item['day_of_week'];
          final day = rawDay is int ? rawDay : (int.tryParse('$rawDay') ?? 1);
          _sessions.add({
            'day_of_week': day,
            'start_time': _normalizeTime(item['start_time']?.toString() ?? ''),
            'end_time': _normalizeTime(item['end_time']?.toString() ?? ''),
            'room': item['room']?.toString().trim() ?? '',
          });
        }
      }
      _sessions.sort(_compareSessions);
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  int _compareSessions(dynamic a, dynamic b) {
    if (a is! Map || b is! Map) return 0;
    final rawDa = a['day_of_week'];
    final rawDb = b['day_of_week'];
    final da = rawDa is int ? rawDa : (int.tryParse('$rawDa') ?? 1);
    final db = rawDb is int ? rawDb : (int.tryParse('$rawDb') ?? 1);
    if (da != db) return da.compareTo(db);
    final ta = a['start_time']?.toString() ?? '';
    final tb = b['start_time']?.toString() ?? '';
    return ta.compareTo(tb);
  }

  DateTime? _parseIsoDate(dynamic value) {
    if (value == null) return null;
    final parts = value.toString().trim().split('T').first.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  String _normalizeTime(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length < 2) return '07:00:00';
    final hh = parts[0].padLeft(2, '0');
    final mm = parts[1].padLeft(2, '0');
    return '$hh:$mm:00';
  }

  String _shortTime(String hhmmss) {
    return hhmmss.length >= 5 ? hhmmss.substring(0, 5) : hhmmss;
  }

  String _formatApiTime(TimeOfDay t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm:00';
  }

  String _formatDisplayTime(TimeOfDay t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String? _formatIsoDate(DateTime? d) {
    if (d == null) return null;
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  String _formatVnDate(DateTime? d) {
    if (d == null) return 'Chưa chọn';
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }

  Future _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final current = isStart ? _startDate : _endDate;
    final other = isStart ? _endDate : _startDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? other ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    final normalized = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      if (isStart) {
        _startDate = normalized;
      } else {
        _endDate = normalized;
      }
      _dateError = null;
    });
  }

  Widget _buildDateField({
    required String label,
    required DateTime? value,
    required VoidCallback onPick,
    required VoidCallback onClear,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onPick,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          prefixIcon: const Icon(Icons.event_outlined, size: 18),
          suffixIcon: value != null
              ? IconButton(
                  tooltip: 'Xóa ngày',
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: onClear,
                )
              : null,
        ),
        child: Text(
          _formatVnDate(value),
          style: TextStyle(
            color: value != null ? Colors.black87 : Colors.grey.shade600,
          ),
        ),
      ),
    );
  }

  Future _addSession() async {
    int day = 1;
    TimeOfDay start = const TimeOfDay(hour: 7, minute: 30);
    TimeOfDay end = const TimeOfDay(hour: 9, minute: 10);
    String room = '';
    String? errorText;

    final result = await showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocalState) => AlertDialog(
          title: const Text('Thêm buổi học'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField(
                  initialValue: day,
                  decoration: const InputDecoration(
                    labelText: 'Thứ trong tuần',
                    border: OutlineInputBorder(),
                  ),
                  items: List.generate(
                    7,
                    (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text(i == 6 ? 'Chủ nhật' : 'Thứ ${i + 2}'),
                    ),
                  ),
                  onChanged: (value) {
                    if (value != null) {
                      setLocalState(() => day = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDialog<TimeOfDay>(
                            context: dialogContext,
                            builder: (_) => _WheelTimePickerDialog(initialTime: start),
                          );
                          if (picked != null && dialogContext.mounted) {
                            setLocalState(() {
                              start = picked;
                              errorText = null;
                            });
                          }
                        },
                        child: Text('Từ ${_formatDisplayTime(start)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDialog<TimeOfDay>(
                            context: dialogContext,
                            builder: (_) => _WheelTimePickerDialog(initialTime: end),
                          );
                          if (picked != null && dialogContext.mounted) {
                            setLocalState(() {
                              end = picked;
                              errorText = null;
                            });
                          }
                        },
                        child: Text('Đến ${_formatDisplayTime(end)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  maxLength: 50,
                  decoration: const InputDecoration(
                    labelText: 'Phòng học (tùy chọn)',
                    hintText: 'VD: E203',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) => room = value,
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    errorText!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () {
                final startMinutes = start.hour * 60 + start.minute;
                final endMinutes = end.hour * 60 + end.minute;
                if (endMinutes <= startMinutes) {
                  setLocalState(() {
                    errorText = 'Giờ kết thúc phải lớn hơn giờ bắt đầu';
                  });
                  return;
                }
                final trimmedRoom = room.trim();
                Navigator.pop(dialogContext, {
                  'day_of_week': day,
                  'start_time': _formatApiTime(start),
                  'end_time': _formatApiTime(end),
                  'room': trimmedRoom.isEmpty ? null : trimmedRoom,
                });
              },
              child: const Text('Thêm'),
            ),
          ],
        ),
      ),
    );

    if (result is! Map || !mounted) return;
    setState(() {
      _sessions.add(result);
      _sessions.sort(_compareSessions);
    });
  }

  void _submit() {
    final formState = _formKey.currentState;
    if (formState is! FormState || !formState.validate()) return;
    if (_startDate != null &&
        _endDate != null &&
        _endDate!.isBefore(_startDate!)) {
      setState(() {
        _dateError = 'Ngày kết thúc phải lớn hơn hoặc bằng ngày bắt đầu';
      });
      return;
    }

    final code = _codeController.text.trim();
    final normalizedSchedules = [];
    for (final item in _sessions) {
      if (item is! Map) continue;
      final room = item['room']?.toString().trim() ?? '';
      normalizedSchedules.add({
        'day_of_week': item['day_of_week'],
        'start_time': item['start_time'],
        'end_time': item['end_time'],
        'room': room.isEmpty ? null : room,
      });
    }

    Navigator.pop(context, {
      'subject_code': code.isEmpty ? null : code,
      'subject_name': _nameController.text.trim(),
      'start_date': _formatIsoDate(_startDate),
      'end_date': _formatIsoDate(_endDate),
      'schedules': normalizedSchedules,
    });
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = _initialSubject != null;

    return AlertDialog(
      title: Text(isEdit ? 'Chỉnh sửa môn học' : 'Thêm môn học mới'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _codeController,
                  autofocus: !isEdit,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Mã học phần (tùy chọn)',
                    hintText: 'VD: TIN4012',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value != null && value.trim().length > 20) {
                      return 'Mã học phần tối đa 20 ký tự';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Tên môn học *',
                    hintText: 'VD: Lập trình thiết bị di động',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Vui lòng nhập tên môn học';
                    }
                    if (value.trim().length > 100) {
                      return 'Tên môn học tối đa 100 ký tự';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                _buildDateField(
                  label: 'Ngày bắt đầu học (tùy chọn)',
                  value: _startDate,
                  onPick: () => _pickDate(isStart: true),
                  onClear: () => setState(() {
                    _startDate = null;
                    _dateError = null;
                  }),
                ),
                const SizedBox(height: 12),
                _buildDateField(
                  label: 'Ngày kết thúc học (tùy chọn)',
                  value: _endDate,
                  onPick: () => _pickDate(isStart: false),
                  onClear: () => setState(() {
                    _endDate = null;
                    _dateError = null;
                  }),
                ),
                if (_dateError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _dateError!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Lịch học hằng tuần',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    TextButton.icon(
                      onPressed: () => _addSession(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Thêm buổi'),
                    ),
                  ],
                ),
                if (_sessions.isEmpty)
                  const Text(
                    'Chưa có buổi học nào.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: List.generate(_sessions.length, (i) {
                      final raw = _sessions[i];
                      if (raw is! Map) return const SizedBox.shrink();
                      final rawDay = raw['day_of_week'];
                      final dayVal =
                          rawDay is int ? rawDay : (int.tryParse('$rawDay') ?? 1);
                      final dIdx = (dayVal - 1).clamp(0, 6);
                      final st = _shortTime(raw['start_time']?.toString() ?? '');
                      final et = _shortTime(raw['end_time']?.toString() ?? '');
                      final room = raw['room']?.toString().trim() ?? '';
                      final label =
                          '${_dayLabels[dIdx]} $st-$et${room.isNotEmpty ? ' ($room)' : ''}';
                      return InputChip(
                        label: Text(
                          label,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onDeleted: () => setState(() => _sessions.removeAt(i)),
                      );
                    }),
                  ),
              ],
            ),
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
          child: Text(isEdit ? 'Lưu' : 'Thêm'),
        ),
      ],
    );
  }
}
class _WheelTimePickerDialog extends StatefulWidget {
  final TimeOfDay initialTime;

  const _WheelTimePickerDialog({required this.initialTime});

  @override
  State<_WheelTimePickerDialog> createState() => _WheelTimePickerDialogState();
}

class _WheelTimePickerDialogState extends State<_WheelTimePickerDialog> {
  late int _selectedHour;
  late int _selectedMinute;
  late final FixedExtentScrollController _hourController;
  late final FixedExtentScrollController _minuteController;

  @override
  void initState() {
    super.initState();
    _selectedHour = widget.initialTime.hour;
    _selectedMinute = widget.initialTime.minute;
    _hourController = FixedExtentScrollController(initialItem: _selectedHour);
    _minuteController =
        FixedExtentScrollController(initialItem: _selectedMinute);
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  Widget _buildWheel({
    required FixedExtentScrollController controller,
    required int count,
    required ValueChanged<int> onChanged,
  }) {
    return SizedBox(
      width: 68,
      child: CupertinoPicker(
        scrollController: controller,
        itemExtent: 40,
        looping: true,
        diameterRatio: 1.2,
        squeeze: 1.15,
        selectionOverlay: const SizedBox.shrink(),
        onSelectedItemChanged: (index) => onChanged(index % count),
        children: List.generate(
          count,
          (i) => Center(
            child: Text(
              i.toString().padLeft(2, '0'),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: Colors.black87,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select time'),
      content: SizedBox(
        width: 220,
        height: 210,
        child: ScrollConfiguration(
          behavior: const MaterialScrollBehavior().copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
            },
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              IgnorePointer(
                child: Container(
                  height: 40,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildWheel(
                    controller: _hourController,
                    count: 24,
                    onChanged: (value) => _selectedHour = value,
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      ':',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  _buildWheel(
                    controller: _minuteController,
                    count: 60,
                    onChanged: (value) => _selectedMinute = value,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            TimeOfDay(hour: _selectedHour, minute: _selectedMinute),
          ),
          child: const Text('OK'),
        ),
      ],
    );
  }
}