class TaskModel {
  final int id;
  final int userId;
  final int? subjectId;
  final String title;
  final String? description;
  final String priority; // 'low' | 'medium' | 'high'
  final String status;   // 'todo' | 'doing' | 'done'
  final bool isPinned;
  final DateTime? dueDate;
  final DateTime createdAt;

  TaskModel({
    required this.id,
    required this.userId,
    this.subjectId,
    required this.title,
    this.description,
    required this.priority,
    required this.status,
    required this.isPinned,
    this.dueDate,
    required this.createdAt,
  });

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    return TaskModel(
      id: json['id'],
      userId: json['user_id'],
      subjectId: json['subject_id'],
      title: json['title'],
      description: json['description'],
      priority: json['priority'] ?? 'medium',
      status: json['status'] ?? 'todo',
      isPinned: json['is_pinned'] ?? false,
      dueDate: json['due_date'] != null ? DateTime.tryParse(json['due_date']) : null,
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}