import 'package:floor/floor.dart';
import '../entities/todo_item.dart';

@dao
abstract class TodoItemDao {
  @Query(
    'SELECT * FROM todo_items WHERE is_completed = 0 ORDER BY due_date ASC',
  )
  Future<List<TodoItem>> findAllActive();

  @Query(
    'SELECT * FROM todo_items WHERE is_completed = 1 ORDER BY updated_at DESC',
  )
  Future<List<TodoItem>> findAllCompleted();

  @Query('SELECT * FROM todo_items ORDER BY created_at DESC')
  Future<List<TodoItem>> findAll();

  @Query('SELECT * FROM todo_items WHERE id = :id')
  Future<TodoItem?> findById(String id);

  @Query(
    'SELECT * FROM todo_items WHERE is_completed = 0 ORDER BY due_date ASC',
  )
  Stream<List<TodoItem>> watchAllActive();

  @Query('SELECT * FROM todo_items ORDER BY created_at DESC')
  Stream<List<TodoItem>> watchAll();

  @insert
  Future<void> insertTodoItem(TodoItem todoItem);

  @update
  Future<void> updateTodoItem(TodoItem todoItem);

  @delete
  Future<void> deleteTodoItem(TodoItem todoItem);

  @Query('DELETE FROM todo_items WHERE id = :id')
  Future<void> deleteById(String id);
}
