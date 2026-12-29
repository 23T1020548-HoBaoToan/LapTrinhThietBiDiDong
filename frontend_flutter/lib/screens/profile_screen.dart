import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/api_config.dart';
import '../services/auth_service.dart';
import '../services/task_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State {
  String _fullName = 'Đang tải...';
  String _email = '';
  int _totalTasks = 0;
  int _todoTasks = 0;
  int _doneTasks = 0;
  bool _isLoading = true;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  _handleUnauthorized() async {
    if (_loggingOut) return;
    _loggingOut = true;
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  _loadProfileData() async {
    setState(() => _isLoading = true);
    try {
      final user = await AuthService.getMe();
      final tasks = await TaskService.getTasks();

      if (!mounted) return;
      setState(() {
        _fullName = user['full_name']?.toString() ?? 'Sinh viên';
        _email = user['email']?.toString() ?? '';
        _totalTasks = tasks.length;
        _todoTasks = tasks.where((t) => t.status == 'todo').length;
        _doneTasks = tasks.where((t) => t.status == 'done').length;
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

  _openEditProfileDialog() async {
    final result = await showDialog(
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

    if (!mounted || result is! Map) return;
    final message = result['message']?.toString();
    if (message != null && message.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  _logout() async {
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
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
              onRefresh: () async {
                await _loadProfileData();
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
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
                              colors: [Color(0xFF1976D2), Color(0xFF42A5F5)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 66, bottom: 20),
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
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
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
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    _StatItem(
                                      label: 'Tổng công việc',
                                      value: '$_totalTasks',
                                      color: Colors.blue,
                                    ),
                                    _StatItem(
                                      label: 'Cần làm',
                                      value: '$_todoTasks',
                                      color: Colors.orange,
                                    ),
                                    _StatItem(
                                      label: 'Đã xong',
                                      value: '$_doneTasks',
                                      color: Colors.green,
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Tiến độ hoàn thành: ${(progress * 100).toStringAsFixed(0)}%',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    LinearProgressIndicator(
                                      value: progress,
                                      minHeight: 8,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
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
                                          child: Text('Chỉnh sửa hồ sơ'),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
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
                                            style: TextStyle(color: Colors.red),
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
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
                ],
              ),
            ),
    );
  }
}

class _EditProfileDialog extends StatefulWidget {
  final String initialName;
  final String email;
  final Function(String) onNameUpdated;
  final VoidCallback onUnauthorized;

  const _EditProfileDialog({
    required this.initialName,
    required this.email,
    required this.onNameUpdated,
    required this.onUnauthorized,
  });

  @override
  State createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State {
  final _formKey = GlobalKey();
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

  _EditProfileDialog? get _cfg {
    final w = widget;
    return w is _EditProfileDialog ? w : null;
  }

  @override
  void initState() {
    super.initState();
    _savedName = _cfg?.initialName ?? '';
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

  _handleSave() async {
    final formState = _formKey.currentState;
    if (formState is! FormState || !formState.validate()) return;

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
        if (token != null) 'Authorization': 'Bearer $token',
      };

      bool nameUpdatedNow = false;

      if (nameChanged) {
        final nameRes = await http.put(
          Uri.parse('${ApiConfig.baseUrl}/auth/me'),
          headers: headers,
          body: jsonEncode({'full_name': newName}),
        );

        if (nameRes.statusCode == 401) {
          if (!mounted) return;
          Navigator.pop(context);
          _cfg?.onUnauthorized();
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
        _cfg?.onNameUpdated(newName);
      }

      if (wantsPasswordChange) {
        final passRes = await http.put(
          Uri.parse('${ApiConfig.baseUrl}/auth/change-password'),
          headers: headers,
          body: jsonEncode({
            'current_password': _currentPassCtrl.text,
            'new_password': _newPassCtrl.text,
          }),
        );

        if (passRes.statusCode == 401) {
          if (!mounted) return;
          Navigator.pop(context);
          _cfg?.onUnauthorized();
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

      Navigator.pop(context, {'message': successMessage});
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
    final email = _cfg?.email ?? '';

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
                    initialValue: email,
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
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey.shade700,
          ),
        ),
      ],
    );
  }
}