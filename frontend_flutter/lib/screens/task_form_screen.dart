import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/api_config.dart';
import '../services/auth_service.dart';
import 'subject_screen.dart';

class TaskFormScreen extends StatefulWidget {
  final Map? task;

  const TaskFormScreen({super.key, this.task});

  @override
  State createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State {
  static const _priorities = ['low', 'medium', 'high'];
  static const _statuses = ['todo', 'doing', 'done'];

  final _formKey = GlobalKey();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;

  List _subjects = [];
  int? _selectedSubjectId;
  String _priority = 'medium';
  String _status = 'todo';
  bool _isPinned = false;
  DateTime? _dueDate;

  bool _isLoadingSubjects = true;
  bool _isSaving = false;
  String? _subjectsWarning;

  Map? get _task {
    final currentWidget = widget;
    if (currentWidget is TaskFormScreen) {
      return currentWidget.task;
    }
    return null;
  }

  bool get _isEdit => _task != null;

  @override
  void initState() {
    super.initState();
    final t = _task;
    _titleController = TextEditingController(
      text: t?['title']?.toString() ?? '',
    );
    _descriptionController = TextEditingController(
      text: t?['description']?.toString() ?? '',
    );
    _selectedSubjectId = _toInt(t?['subject_id']);

    final rawPriority = t?['priority']?.toString().toLowerCase() ?? 'medium';
    _priority = _priorities.contains(rawPriority) ? rawPriority : 'medium';

    final rawStatus = t?['status']?.toString().toLowerCase() ?? 'todo';
    _status = _statuses.contains(rawStatus) ? rawStatus : 'todo';

    _isPinned = t?['is_pinned'] == true;

    final rawDue = t?['due_date']?.toString();
    if (rawDue != null && rawDue.isNotEmpty) {
      _dueDate = DateTime.tryParse(rawDue)?.toLocal();
    }

    _fetchSubjects();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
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

  String _toIsoLocal(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-${day}T23:59:00';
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

  _fetchSubjects() async {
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
        if (decoded is List && mounted) {
          final items = [];
          for (final item in decoded) {
            if (item is Map) {
              items.add(Map.from(item));
            }
          }
          setState(() {
            _subjects = items;
            _subjectsWarning = null;
          });
        }
      } else if (mounted) {
        setState(() {
          _subjectsWarning =
              'Không tải được danh sách môn học (${res.statusCode}).';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _subjectsWarning =
              'Không tải được môn học (vẫn có thể lưu công việc).';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingSubjects = false);
      }
    }
  }

  _openSubjectManager() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const SubjectScreen(),
      ),
    );
    if (!mounted) return;
    setState(() {
      _isLoadingSubjects = true;
      _subjectsWarning = null;
    });
    await _fetchSubjects();
  }

  _pickDueDate() async {
    final now = DateTime.now();
    final firstDate = DateTime(2020);
    final lastDate = DateTime(2035, 12, 31);
    var initialDate = _dueDate ?? now;
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(lastDate)) initialDate = lastDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (picked != null && mounted) {
      setState(() {
        _dueDate = DateTime(picked.year, picked.month, picked.day, 23, 59, 0);
      });
    }
  }

  _handleSave() async {
    final formState = _formKey.currentState;
    if (formState is! FormState || !formState.validate()) return;

    final currentTask = _task;
    final taskId = currentTask != null ? _toInt(currentTask['id']) : null;
    if (currentTask != null && taskId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không xác định được ID công việc cần sửa.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final desc = _descriptionController.text.trim();
      final body = jsonEncode({
        'title': _titleController.text.trim(),
        'description': desc.isEmpty ? null : desc,
        'subject_id': _selectedSubjectId,
        'priority': _priority,
        'status': _status,
        'is_pinned': _isPinned,
        'due_date': _dueDate != null ? _toIsoLocal(_dueDate!) : null,
      });

      final isEdit = currentTask != null;
      final uri = isEdit
          ? Uri.parse('${ApiConfig.baseUrl}/tasks/$taskId')
          : Uri.parse('${ApiConfig.baseUrl}/tasks/');

      final token = await AuthService.getToken();
      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final res = isEdit
          ? await http.put(uri, headers: headers, body: body)
          : await http.post(uri, headers: headers, body: body);

      if (res.statusCode == 401) {
        await _handleUnauthorized();
        return;
      }

      if (!mounted) return;

      if (res.statusCode == 200 || res.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEdit ? 'Đã cập nhật công việc.' : 'Đã thêm công việc mới.',
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_extractError(res, 'Lưu công việc thất bại')),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể kết nối đến server: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  String _priorityLabel(String value) {
    switch (value) {
      case 'high':
        return 'Cao (HIGH)';
      case 'low':
        return 'Thấp (LOW)';
      default:
        return 'Trung bình (MEDIUM)';
    }
  }

  String _statusLabel(String value) {
    switch (value) {
      case 'doing':
        return 'Đang làm';
      case 'done':
        return 'Đã xong';
      default:
        return 'Cần làm';
    }
  }

  String _statusExample(String value) {
    switch (value) {
      case 'doing':
        return 'VD: Đang viết báo cáo hoặc đang code đồ án';
      case 'done':
        return 'VD: Đã nộp bài trên LMS hoặc đã ôn thi xong';
      default:
        return 'VD: Bài tập mới giao, chưa bắt tay làm';
    }
  }

  IconData _statusIcon(String value) {
    switch (value) {
      case 'doing':
        return Icons.autorenew;
      case 'done':
        return Icons.check_circle_outline;
      default:
        return Icons.radio_button_unchecked;
    }
  }

  Color _statusColor(String value) {
    switch (value) {
      case 'doing':
        return Colors.indigo;
      case 'done':
        return Colors.green;
      default:
        return Colors.blueGrey;
    }
  }

  Widget _buildSubjectMenuContent(Map subject) {
    final code = subject['subject_code']?.toString().trim() ?? '';
    final name = subject['subject_name']?.toString().trim() ?? 'Không tên';

    return Row(
      children: [
        if (code.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              code,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.blue.shade700,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusMenuContent(String value) {
    final color = _statusColor(value);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(_statusIcon(value), color: color, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _statusLabel(value),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              Text(
                _statusExample(value),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final validSubjectIds = [];
    for (final s in _subjects) {
      if (s is Map) {
        final id = _toInt(s['id']);
        if (id != null) {
          validSubjectIds.add(id);
        }
      }
    }

    final int? safeSubjectId =
        (_selectedSubjectId != null && validSubjectIds.contains(_selectedSubjectId))
            ? _selectedSubjectId
            : null;

    final statusColor = _statusColor(_status);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Chỉnh sửa công việc' : 'Thêm công việc mới'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Đã lược bỏ hintText ví dụ để ô nhập tinh gọn hơn
                TextFormField(
                  controller: _titleController,
                  maxLength: 200,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Tiêu đề công việc *',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.title),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Vui lòng nhập tiêu đề công việc';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _descriptionController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Mô tả / Ghi chú',
                    hintText: 'Nội dung cần ôn tập, yêu cầu bài nộp...',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.notes_outlined),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),

                // Mục Môn học mở rộng chi tiết
                DropdownButtonFormField(
                  key: ValueKey(safeSubjectId),
                  initialValue: safeSubjectId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _isLoadingSubjects
                        ? 'Môn học (đang tải...)'
                        : 'Môn học',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.book_outlined),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Row(
                        children: [
                          Icon(
                            Icons.remove_circle_outline,
                            size: 18,
                            color: Colors.grey.shade600,
                          ),
                          const SizedBox(width: 8),
                          const Text('Không gắn môn học'),
                        ],
                      ),
                    ),
                    for (final s in _subjects)
                      if (s is Map && _toInt(s['id']) != null)
                        DropdownMenuItem(
                          value: _toInt(s['id']),
                          child: _buildSubjectMenuContent(s),
                        ),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedSubjectId = _toInt(value));
                  },
                ),
                if (_subjectsWarning != null) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _subjectsWarning!,
                        style: const TextStyle(color: Colors.orange, fontSize: 12),
                      ),
                      TextButton.icon(
                        onPressed: _fetchSubjects,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Tải lại'),
                      ),
                    ],
                  ),
                ] else if (!_isLoadingSubjects && _subjects.isEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Tài khoản này chưa có môn học nào trong bảng subjects.',
                          style: TextStyle(fontSize: 12, color: Colors.blue.shade900),
                        ),
                        TextButton.icon(
                          onPressed: _openSubjectManager,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Thêm môn học ngay'),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _openSubjectManager,
                      icon: const Icon(Icons.edit_note, size: 18),
                      label: const Text('Quản lý / Thêm môn học'),
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                InkWell(
                  onTap: _pickDueDate,
                  borderRadius: BorderRadius.circular(4),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Hạn nộp',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.calendar_today),
                      suffixIcon: _dueDate != null
                          ? IconButton(
                              tooltip: 'Xóa hạn nộp',
                              icon: const Icon(Icons.clear),
                              onPressed: () => setState(() => _dueDate = null),
                            )
                          : null,
                    ),
                    child: Text(
                      _dueDate != null
                          ? _formatDate(_dueDate!)
                          : 'Chọn ngày hạn nộp (tùy chọn)',
                      style: TextStyle(
                        color: _dueDate != null ? null : Colors.grey.shade600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField(
                  initialValue: _priority,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Mức độ ưu tiên',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.flag_outlined),
                  ),
                  items: _priorities
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(_priorityLabel(p)),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _priority = value.toString());
                    }
                  },
                ),
                const SizedBox(height: 16),

                // Mục Trạng thái có biểu tượng, màu và ví dụ minh họa nổi bật
                DropdownButtonFormField(
                  initialValue: _status,
                  isExpanded: true,
                  isDense: true,
                  itemHeight: 70,
                  decoration: InputDecoration(
                    labelText: 'Trạng thái',
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(
                      _statusIcon(_status),
                      color: statusColor,
                    ),
                  ),
                  selectedItemBuilder: (context) {
                    return _statuses.map((s) {
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _statusLabel(s),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _statusColor(s),
                          ),
                        ),
                      );
                    }).toList();
                  },
                  items: _statuses
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: _buildStatusMenuContent(s),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _status = value.toString());
                    }
                  },
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(_statusIcon(_status), size: 16, color: statusColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_statusLabel(_status)} — ${_statusExample(_status)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade400),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: SwitchListTile(
                    title: const Text('Ghim công việc lên đầu'),
                    secondary: const Icon(Icons.push_pin_outlined),
                    value: _isPinned,
                    onChanged: (value) {
                      setState(() => _isPinned = value);
                    },
                  ),
                ),
                const SizedBox(height: 24),

                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : _handleSave,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save),
                    label: Text(
                      _isEdit ? 'Lưu thay đổi' : 'Thêm công việc',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}