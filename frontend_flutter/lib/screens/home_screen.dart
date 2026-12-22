import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/task_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';
import '../services/task_service.dart';
import 'task_form_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State createState() => _HomeScreenState();
}

class _HomeScreenState extends State {
  final TextEditingController _searchController = TextEditingController();
  List _tasks = [];
  Map _subjectNames = {};
  bool _isLoading = true;
  bool _loggingOut = false;
  String? _selectedStatus; // null = Tất cả | 'todo' | 'doing' | 'done'

  @override
  void initState() {
    super.initState();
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

  _loadSubjects() async {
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
          final names = {};
          for (final item in decoded) {
            if (item is Map) {
              final id = _toInt(item['id']);
              if (id == null) continue;
              final code = item['subject_code']?.toString().trim() ?? '';
              final name = item['subject_name']?.toString().trim() ?? '';
              final label = code.isNotEmpty
                  ? (name.isNotEmpty ? '$code - $name' : code)
                  : name;
              if (label.isNotEmpty) {
                names[id] = label;
              }
            }
          }
          if (mounted) {
            setState(() => _subjectNames = names);
          }
        }
      }
    } catch (_) {
      // Bỏ qua lỗi tải nhãn môn học để vẫn hiển thị danh sách công việc
    }
  }

  _loadTasks({bool showLoading = true}) async {
    if (showLoading) {
      setState(() => _isLoading = true);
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  _loadAll() async {
    setState(() => _isLoading = true);
    await _loadSubjects();
    if (_loggingOut || !mounted) return;
    await _loadTasks(showLoading: false);
  }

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
      final ok = await TaskService.updateTask(task.id, {'is_pinned': !task.isPinned});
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

  _openSubjects() async {
    await Navigator.pushNamed(context, '/subjects');
    if (mounted) {
      await _loadAll();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Task & Study Manager'),
        actions: [
          IconButton(
            icon: const Icon(Icons.book_outlined),
            tooltip: 'Môn học',
            onPressed: _openSubjects,
          ),
          IconButton(
            icon: const Icon(Icons.person_outline),
            tooltip: 'Hồ sơ',
            onPressed: () {
              Navigator.pushNamed(context, '/profile');
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Ô tìm kiếm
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

          // Bộ lọc trạng thái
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

          // Danh sách công việc
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _tasks.isEmpty
                    ? const Center(
                        child: Text(
                          'Chưa có công việc nào.\nNhấn nút + để thêm công việc đầu tiên!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () async {
                          await _loadAll();
                        },
                        child: ListView.builder(
                          padding: const EdgeInsets.only(bottom: 84),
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
                                      tooltip: task.isPinned ? 'Bỏ ghim' : 'Ghim',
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
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Thêm công việc',
        onPressed: () => _openTaskForm(),
        child: const Icon(Icons.add),
      ),
    );
  }
}