import 'package:floor/floor.dart';

@Entity(tableName: 'todo_items')
class TodoItem {
  @PrimaryKey()
  final String id; // UUID del todo

  final String title;

  @ColumnInfo(name: 'due_date')
  final int? dueDate; // Unix timestamp en milisegundos (nullable)

  @ColumnInfo(name: 'is_completed')
  final bool isCompleted;

  @ColumnInfo(name: 'created_at')
  final int createdAt; // Unix timestamp en milisegundos

  @ColumnInfo(name: 'updated_at')
  final int updatedAt; // Unix timestamp en milisegundos

  TodoItem({
    required this.id,
    required this.title,
    this.dueDate,
    required this.isCompleted,
    required this.createdAt,
    required this.updatedAt,
  });

  TodoItem copyWith({
    String? id,
    String? title,
    int? dueDate,
    bool? isCompleted,
    int? createdAt,
    int? updatedAt,
  }) {
    return TodoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      dueDate: dueDate ?? this.dueDate,
      isCompleted: isCompleted ?? this.isCompleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'due_date': dueDate,
      'is_completed': isCompleted,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory TodoItem.fromJson(Map<String, dynamic> json) {
    return TodoItem(
      id: json['id'] as String,
      title: json['title'] as String,
      dueDate: json['due_date'] as int?,
      isCompleted: json['is_completed'] == 1 || json['is_completed'] == true,
      createdAt: json['created_at'] as int,
      updatedAt: json['updated_at'] as int,
    );
  }
}
