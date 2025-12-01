import 'package:flutter/material.dart';
import '../database/entities/todo_item.dart';
import '../main.dart';
import '../services/todo_service.dart';
import '../services/background_sync_service.dart';
import '../services/device_discovery_service.dart';
import '../pages/home.dart';

class TodoListPage extends StatefulWidget {
  final TodoService todoService;

  const TodoListPage({super.key, required this.todoService});

  @override
  State<TodoListPage> createState() => _TodoListPageState();
}

class _TodoListPageState extends State<TodoListPage>
    with WidgetsBindingObserver {
  final _titleController = TextEditingController();
  DateTime? _selectedDueDate;
  bool _isSyncing = false;
  final _discoveryService = DeviceDiscoveryService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _discoveryService.setForegroundState(true);
    _initializeDiscoveryService();
    _initializeSync();
  }

  Future<void> _initializeDiscoveryService() async {
    try {
      await _discoveryService.startBase();
      debugPrint('✅ Servicio de anuncio iniciado');
    } catch (e) {
      debugPrint('❌ Error iniciando servicio de descubrimiento: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    final isInForeground = state == AppLifecycleState.resumed;
    _discoveryService.setForegroundState(isInForeground);

    if (isInForeground) {
      debugPrint('📱 App resumida, manteniendo descubrimiento activo');
    } else {
      debugPrint('📱 App pausada/en background');
    }
  }

  Future<void> _initializeSync() async {
    syncService.onSyncCompleted = () {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Sincronización completada'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    };

    setState(() => _isSyncing = true);
    await BackgroundSyncService.instance.syncNow();
    if (mounted) {
      setState(() => _isSyncing = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _discoveryService.setForegroundState(false);
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _addTodo() async {
    if (_titleController.text.trim().isEmpty) return;

    await widget.todoService.createTodo(
      title: _titleController.text.trim(),
      dueDate: _selectedDueDate?.millisecondsSinceEpoch,
    );

    _titleController.clear();
    _selectedDueDate = null;
    setState(() {});

    if (mounted) {
      Navigator.of(context).pop();

      _syncAfterChange();
    }
  }

  Future<void> _selectDueDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDueDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (date != null) {
      setState(() {
        _selectedDueDate = date;
      });
    }
  }

  void _showAddDialog() {
    _titleController.clear();
    _selectedDueDate = null;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Nueva Tarea'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Título',
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.calendar_today),
                title: Text(
                  _selectedDueDate == null
                      ? 'Sin fecha límite'
                      : 'Vence: ${_formatDate(_selectedDueDate!)}',
                ),
                onTap: () async {
                  await _selectDueDate();
                  setDialogState(() {});
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(onPressed: _addTodo, child: const Text('Crear')),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  String _formatDueDate(int? timestamp) {
    if (timestamp == null) return '';
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final now = DateTime.now();
    final diff = date.difference(now).inDays;

    if (diff < 0) return 'Vencida';
    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Mañana';
    return _formatDate(date);
  }

  Future<void> _syncAfterChange() async {
    setState(() => _isSyncing = true);
    await BackgroundSyncService.instance.syncNow();
    if (mounted) {
      setState(() => _isSyncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Mis Tareas'),
            if (_isSyncing) ...[
              const SizedBox(width: 12),
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
        elevation: 2,
        actions: [
          IconButton(
            icon: const Icon(Icons.devices),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HomePage()),
              );
            },
            tooltip: 'Ver dispositivos',
          ),
          IconButton(
            icon: _isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            onPressed: _isSyncing
                ? null
                : () async {
                    setState(() => _isSyncing = true);

                    try {
                      await _discoveryService.startTemporary(
                        duration: const Duration(seconds: 30),
                      );

                      await Future.delayed(const Duration(seconds: 3));

                      await syncService.syncWithAllDevices();

                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Sincronización completada. Dispositivos encontrados: ${_discoveryService.devices.length}',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error: $e'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    } finally {
                      if (mounted) {
                        setState(() => _isSyncing = false);
                      }
                    }
                  },
            tooltip: 'Sincronizar ahora',
          ),
        ],
      ),
      body: StreamBuilder<List<TodoItem>>(
        stream: widget.todoService.watchActiveTodos(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final todos = snapshot.data ?? [];

          if (todos.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 64,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No hay tareas pendientes',
                    style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Toca + para agregar una nueva',
                    style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            itemCount: todos.length,
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemBuilder: (context, index) {
              final todo = todos[index];
              final isOverdue =
                  todo.dueDate != null &&
                  DateTime.fromMillisecondsSinceEpoch(
                    todo.dueDate!,
                  ).isBefore(DateTime.now());

              return Dismissible(
                key: Key(todo.id),
                background: Container(
                  color: Colors.red,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 16),
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                direction: DismissDirection.endToStart,
                onDismissed: (_) async {
                  await widget.todoService.deleteTodo(todo.id);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Tarea eliminada')),
                    );
                    _syncAfterChange();
                  }
                },
                child: Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: ListTile(
                    leading: Checkbox(
                      value: todo.isCompleted,
                      onChanged: (_) async {
                        await widget.todoService.toggleTodoComplete(todo.id);
                        _syncAfterChange();
                      },
                    ),
                    title: Text(
                      todo.title,
                      style: TextStyle(
                        decoration: todo.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    subtitle: todo.dueDate != null
                        ? Text(
                            _formatDueDate(todo.dueDate),
                            style: TextStyle(
                              color: isOverdue ? Colors.red : Colors.grey[600],
                              fontWeight: isOverdue ? FontWeight.bold : null,
                            ),
                          )
                        : null,
                    trailing: todo.dueDate != null && isOverdue
                        ? const Icon(Icons.warning, color: Colors.red)
                        : null,
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
